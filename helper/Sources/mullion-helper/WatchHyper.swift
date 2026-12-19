// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper watch-hyper <path-to-omniwmctl> [modifiers]
//
// Watches the Hyper modifier chord (default Command+Control+Option+Shift, or
// the modifiers given, such as OmniWM's hyperKeyModifiers =
// "Control+Option+Command") and OmniWM's system Hyper trigger key (F18,
// virtual keyCode 79, which OmniWM maps Caps Lock to with hidutil).
// Publishes whether it is held, after an 80 ms hold (HoldState), with:
//   omniwmctl shell set mullion.hyper '{"enabled":true,"hyper":true|false}'
//
// A listen-only head event tap (no CPU at rest, and it sees F18 before
// OmniWM swallows it); without one (no Input Monitoring), it polls the
// keyboard state every 25 ms instead, trying for a tap again every few
// seconds, so Input Monitoring granted later takes effect. Ends on SIGTERM,
// SIGINT or SIGHUP, or when its parent (the provider) goes away, hiding the
// hints first, except on SIGTERM (HyperWatcher.finish).

import CoreFoundation
import CoreGraphics
import Darwin
import MullionHelperCore
import Synchronization

private let triggerKey: CGKeyCode = 79  // kVK_F18
private let pollInterval = 0.025
private let pumpInterval = 0.02
private let watchdogInterval = 0.5
private let tapRetryInterval = 5.0

/// The signal that asked to stop, 0 for none. Set from the signal handler;
/// read by the run loop's watchdog, the poll and finish. watchHyper sets
/// it before installing the handlers: a global is set up lazily on first
/// use, which is not safe to do inside a signal handler. Atomic, and
/// lock-free, so a signal handler may store to it.
private let stopSignal = Atomic<Int32>(0)

/// Runs omniwmctl with stdin, stdout and stderr on /dev/null, SIGPIPE back
/// to its default (this process ignores it), no other descriptors, and
/// none of OmniWM's permissions (ChildSpawn): it only talks to OmniWM.
private final class OmniWMCtlSpawner: Spawner {
  let ctl: String

  init(ctl: String) {
    self.ctl = ctl
  }

  func spawn(active: Bool) -> Int32? {
    let value = active ? #"{"enabled":true,"hyper":true}"# : #"{"enabled":true,"hyper":false}"#
    let (status, pid) = ChildSpawn.spawn(
      ctl, [ctl, "shell", "set", "mullion.hyper", value], .quiet)
    guard status == 0, pid > 0 else { return nil }
    return pid
  }

  func reap(_ pid: Int32) -> ChildStatus {
    var status: Int32 = 0
    let r = unsafe waitpid(pid, &status, WNOHANG)
    if r == 0 || (r < 0 && errno == EINTR) { return .running }
    // Lost (ECHILD) counts as failed: the publish is tried again.
    guard r == pid else { return .failed }
    return Exit.succeeded(waitStatus: status) ? .succeeded : .failed
  }

  func kill(_ pid: Int32) {
    _ = Darwin.kill(pid, SIGKILL)
  }
}

/// Times for HoldState and Publisher: the steady clock.
private func now() -> Double { monotonicSeconds() }

/// A run loop timer's fire date (wall-clock CFAbsoluteTime) for `delay`
/// seconds from now.
private func fireDate(in delay: Double) -> CFAbsoluteTime {
  CFAbsoluteTimeGetCurrent() + max(0, delay)
}

@MainActor
private final class HyperWatcher {
  let mask: CGEventFlags
  let parent = getppid()
  let publisher: Publisher
  var state = HoldState()
  var modsHeld = false
  var triggerHeld = false
  var useRunLoop = false
  var tap: CFMachPort?
  var holdTimer: CFRunLoopTimer?
  var pumpTimer: CFRunLoopTimer?

  init(ctl: String, modifiers: Modifiers) {
    mask = CGEventFlags(rawValue: modifiers.eventFlags)
    // Nothing goes out after SIGTERM (see finish): a show from the tap or
    // the hold timer could land after the next watcher's hide.
    publisher = Publisher(spawner: OmniWMCtlSpawner(ctl: ctl)) {
      stopSignal.load(ordering: .relaxed) == SIGTERM
    }
  }

  /// A signal asked to stop, or the parent went away (watcherShouldStop).
  var shouldStop: Bool {
    watcherShouldStop(
      parent: parent, current: getppid(), stopRequested: stopSignal.load(ordering: .relaxed) != 0)
  }

  func publish(_ active: Bool) {
    publisher.publish(active, now: now())
    startPumping()
  }

  /// In run loop mode, a timer pumps the publisher while it has work.
  func startPumping() {
    guard useRunLoop, pumpTimer == nil, publisher.pump(now: now()) else { return }
    let first = fireDate(in: pumpInterval)
    let timer = CFRunLoopTimerCreateWithHandler(nil, first, pumpInterval, 0, 0) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        if !self.publisher.pump(now: now()), let timer = self.pumpTimer {
          CFRunLoopTimerInvalidate(timer)
          self.pumpTimer = nil
        }
      }
    }
    pumpTimer = timer
    CFRunLoopAddTimer(CFRunLoopGetMain(), timer, .commonModes)
  }

  func cancelHold() {
    if let timer = holdTimer {
      CFRunLoopTimerInvalidate(timer)
      holdTimer = nil
    }
  }

  func apply(_ action: HoldState.Action) {
    switch action {
    case .none:
      break
    case .show:
      publish(true)
    case .hide:
      publish(false)
    case .armTimer(let at):
      cancelHold()
      // `at` is on the steady clock; the run loop wants a wall-clock date.
      let timer = CFRunLoopTimerCreateWithHandler(nil, fireDate(in: at - now()), 0, 0, 0) {
        [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          self.holdTimer = nil
          // Fired early while still held: tick arms the timer again.
          self.apply(self.state.tick(now: now()))
        }
      }
      holdTimer = timer
      CFRunLoopAddTimer(CFRunLoopGetMain(), timer, .commonModes)
    }
  }

  func update() {
    let held = modsHeld || triggerHeld
    if !held { cancelHold() }
    apply(state.update(held: held, now: now()))
  }

  /// Reads the keyboard's state instead of trusting events.
  func readKeyboard() {
    modsHeld = CGEventSource.flagsState(.combinedSessionState).contains(mask)
    triggerHeld = CGEventSource.keyState(.combinedSessionState, key: triggerKey)
  }

  func handle(type: CGEventType, event: CGEvent) {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
      if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
      // Events missed while disabled (a key-up, say) would leave Hyper
      // shown: read the keyboard now.
      readKeyboard()
      update()
    case .flagsChanged:
      modsHeld = event.flags.contains(mask)
      update()
    case .keyDown, .keyUp:
      if CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode)) == triggerKey {
        triggerHeld = type == .keyDown
        update()
      }
    default:
      break
    }
  }

  /// A listen-only head tap with its run loop source, or nil without
  /// Input Monitoring (or when the source cannot be made). It sits where
  /// events enter the window server: OmniWM swallows the Hyper trigger in a
  /// session tap, and one it adds later goes ahead of ours there. The session
  /// tap is for a macOS that refuses the first.
  func makeTap() -> (CFMachPort, CFRunLoopSource)? {
    let events: CGEventMask =
      (1 << CGEventType.flagsChanged.rawValue)
      | (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, refcon in
      if let refcon = unsafe refcon {
        let watcher = unsafe Unmanaged<HyperWatcher>.fromOpaque(refcon).takeUnretainedValue()
        MainActor.assumeIsolated { watcher.handle(type: type, event: event) }
      }
      return unsafe Unmanaged.passUnretained(event)
    }
    func create(_ location: CGEventTapLocation) -> CFMachPort? {
      unsafe CGEvent.tapCreate(
        tap: location, place: .headInsertEventTap,
        options: .listenOnly, eventsOfInterest: events,
        callback: callback,
        userInfo: Unmanaged.passUnretained(self).toOpaque())
    }
    guard let tap = create(.cghidEventTap) ?? create(.cgSessionEventTap) else { return nil }
    guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
      CFMachPortInvalidate(tap)
      return nil
    }
    return (tap, source)
  }

  /// Runs on the tap until asked to stop.
  func runTap(_ tap: CFMachPort, _ source: CFRunLoopSource) {
    self.tap = tap
    useRunLoop = true
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    let first = fireDate(in: watchdogInterval)
    let watchdog = CFRunLoopTimerCreateWithHandler(nil, first, watchdogInterval, 0, 0) {
      [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        if self.shouldStop { CFRunLoopStop(CFRunLoopGetMain()) }
      }
    }
    CFRunLoopAddTimer(CFRunLoopGetMain(), watchdog, .commonModes)
    // The tap reports only changes from now on: Hyper already held (at
    // start, or since the last poll) would stay hidden until the next key
    // event, so read the keyboard once the tap is on.
    readKeyboard()
    update()
    // Coming from polling: a hold under way needs its timer, and a
    // publish under way its pump.
    apply(state.tick(now: now()))
    startPumping()

    CFRunLoopRun()

    CFRunLoopTimerInvalidate(watchdog)
    cancelHold()
    if let timer = pumpTimer {
      CFRunLoopTimerInvalidate(timer)
      pumpTimer = nil
    }
    useRunLoop = false
    CFMachPortInvalidate(tap)
    CFRunLoopSourceInvalidate(source)
    self.tap = nil
  }

  /// Polls the keyboard until asked to stop, trying for a tap every
  /// tapRetryInterval; once one is made, runs on it instead.
  func run() {
    var nextTapTry = 0.0
    while !shouldStop {
      if now() >= nextTapTry {
        if let (tap, source) = makeTap() {
          runTap(tap, source)
          return
        }
        nextTapTry = now() + tapRetryInterval
      }
      _ = publisher.pump(now: now())
      readKeyboard()
      // poll never asks for a timer, so apply only publishes.
      apply(state.poll(held: modsHeld || triggerHeld, now: now()))
      sleep(seconds: pollInterval)
    }
  }

  /// At exit: hide the hints, and let that last state go out, retries
  /// included (Publisher.worstCaseDuration). Not on SIGTERM: that is how
  /// the provider stops the watcher, to restart it or when it stops
  /// itself, and then the provider or the new watcher publishes the state.
  /// A hide from here could land after the new watcher's show, and hide
  /// the hints while Hyper is held; nor are pending retries sent. On
  /// SIGINT, SIGHUP or the parent going away, no one else will.
  func finish() {
    if stopSignal.load(ordering: .relaxed) == SIGTERM { return }
    if state.shown { publish(false) }
    let until = now() + publisher.worstCaseDuration + 0.1
    while publisher.pump(now: now()), now() < until {
      sleep(seconds: 0.01)
    }
  }
}

@MainActor
func watchHyper(ctl: String, modifiers: String?) -> Never {
  // Touch the flag first, so the handler never sets up the global.
  stopSignal.store(0, ordering: .relaxed)
  // No SA_RESTART: a signal ends the polling sleep at once.
  var action = sigaction()
  unsafe action.__sigaction_u.__sa_handler = { sig in stopSignal.store(sig, ordering: .relaxed) }
  unsafe sigemptyset(&action.sa_mask)
  action.sa_flags = 0
  for sig in [SIGTERM, SIGINT, SIGHUP] { unsafe sigaction(sig, &action, nil) }
  signal(SIGPIPE, SIG_IGN)

  let watcher = HyperWatcher(ctl: ctl, modifiers: Modifiers.parse(modifiers))
  // Start from hidden: a watcher stopped by SIGTERM to restart leaves the
  // state as it was (finish), and this one shows the hints only once it
  // sees Hyper held, so hints its predecessor showed must go now.
  watcher.publish(false)
  watcher.run()
  watcher.finish()
  exit(Exit.ok)
}
