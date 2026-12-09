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
// keyboard state every 25 ms instead. Ends on SIGTERM, SIGINT or SIGHUP, or
// when its parent (the provider) goes away, hiding the hints first.

import CoreFoundation
import CoreGraphics
import Darwin
import MullionHelperCore

private let triggerKey: CGKeyCode = 79 // kVK_F18
private let pollInterval = 0.025
private let pumpInterval = 0.02
private let watchdogInterval = 0.5
private let publishTimeout = 1.0

/// Set from the signal handler; read by the run loop's watchdog and the poll.
nonisolated(unsafe) private var stopRequested: sig_atomic_t = 0

/// Runs omniwmctl with stdout and stderr to /dev/null.
private final class OmniWMCtlSpawner: Spawner {
    let ctl: String

    init(ctl: String) {
        self.ctl = ctl
    }

    func spawn(active: Bool) -> Int32? {
        let value = active ? #"{"enabled":true,"hyper":true}"# : #"{"enabled":true,"hyper":false}"#
        var actions: posix_spawn_file_actions_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else { return nil }
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
        let argv: [UnsafeMutablePointer<CChar>?] = [ctl, "shell", "set", "mullion.hyper", value].map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        var pid: pid_t = 0
        guard posix_spawn(&pid, ctl, &actions, nil, argv, environ) == 0, pid > 0 else { return nil }
        return pid
    }

    func reap(_ pid: Int32) -> Bool {
        var status: Int32 = 0
        let r = waitpid(pid, &status, WNOHANG)
        return r == pid || (r < 0 && errno == ECHILD)
    }

    func kill(_ pid: Int32) {
        _ = Darwin.kill(pid, SIGKILL)
    }
}

private func now() -> Double { CFAbsoluteTimeGetCurrent() }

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
        var mask: CGEventFlags = []
        if modifiers.contains(.command) { mask.insert(.maskCommand) }
        if modifiers.contains(.control) { mask.insert(.maskControl) }
        if modifiers.contains(.option) { mask.insert(.maskAlternate) }
        if modifiers.contains(.shift) { mask.insert(.maskShift) }
        self.mask = mask
        publisher = Publisher(spawner: OmniWMCtlSpawner(ctl: ctl), timeout: publishTimeout)
    }

    var parentGone: Bool { stopRequested != 0 || getppid() != parent }

    func publish(_ active: Bool) {
        publisher.publish(active, now: now())
        guard useRunLoop, pumpTimer == nil, publisher.pump(now: now()) else { return }
        let timer = CFRunLoopTimerCreateWithHandler(nil, now() + pumpInterval, pumpInterval, 0, 0) { [unowned self] _ in
            MainActor.assumeIsolated {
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
        case let .armTimer(at):
            cancelHold()
            let timer = CFRunLoopTimerCreateWithHandler(nil, at, 0, 0, 0) { [unowned self] _ in
                MainActor.assumeIsolated {
                    self.holdTimer = nil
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

    /// True when the tap ran; false when it could not be created.
    func runTap() -> Bool {
        let events: CGEventMask = (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            if let refcon {
                let watcher = Unmanaged<HyperWatcher>.fromOpaque(refcon).takeUnretainedValue()
                MainActor.assumeIsolated { watcher.handle(type: type, event: event) }
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .listenOnly, eventsOfInterest: events,
                                          callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        self.tap = tap
        useRunLoop = true
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        let watchdog = CFRunLoopTimerCreateWithHandler(nil, now() + watchdogInterval, watchdogInterval, 0, 0) { [unowned self] _ in
            MainActor.assumeIsolated {
                if self.parentGone { CFRunLoopStop(CFRunLoopGetMain()) }
            }
        }
        CFRunLoopAddTimer(CFRunLoopGetMain(), watchdog, .commonModes)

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
        return true
    }

    func runPolling() {
        while !parentGone {
            _ = publisher.pump(now: now())
            readKeyboard()
            let held = modsHeld || triggerHeld
            if state.update(held: held, now: now()) == .hide { publish(false) }
            if state.tick(now: now()) == .show { publish(true) }
            usleep(useconds_t(pollInterval * 1e6))
        }
    }

    /// At exit: hide the hints, and let that last state go out, for at most
    /// two publish timeouts.
    func finish() {
        if state.shown { publish(false) }
        let until = now() + 2 * publishTimeout + 0.1
        while publisher.pump(now: now()), now() < until {
            usleep(10_000)
        }
    }
}

@MainActor
func watchHyper(ctl: String, modifiers: String?) -> Never {
    // No SA_RESTART: a signal ends the polling sleep at once.
    var action = sigaction()
    action.__sigaction_u.__sa_handler = { _ in stopRequested = 1 }
    sigemptyset(&action.sa_mask)
    action.sa_flags = 0
    for sig in [SIGTERM, SIGINT, SIGHUP] { sigaction(sig, &action, nil) }
    signal(SIGPIPE, SIG_IGN)

    let watcher = HyperWatcher(ctl: ctl, modifiers: Modifiers.parse(modifiers))
    if !watcher.runTap() { watcher.runPolling() }
    watcher.finish()
    exit(Exit.ok)
}
