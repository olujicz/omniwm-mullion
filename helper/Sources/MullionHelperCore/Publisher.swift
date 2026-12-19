// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// How a publishing child stands.
public enum ChildStatus: Equatable, Sendable {
  case running
  /// Exited 0.
  case succeeded
  /// Exited non-zero, was killed, or was lost.
  case failed
}

/// Starts and watches the processes that publish a state.
public protocol Spawner: AnyObject {
  /// Starts one publish; its pid, or nil when it could not start.
  func spawn(active: Bool) -> Int32?
  /// The child's status, reaping it once it has exited. Must not block.
  func reap(_ pid: Int32) -> ChildStatus
  func kill(_ pid: Int32)
}

/// Publishes Hyper's state through one child at a time, never waiting on
/// it, so a wedged omniwmctl cannot stall the event tap. A state asked for
/// while a child runs waits, and only the latest one goes out, so the last
/// state always lands last; not at all when it is the state that child
/// just published successfully. A child still running after `timeout` seconds
/// is killed, once.
///
/// When publishing the latest state fails (the child could not start,
/// exited non-zero or was killed), it is tried again after each delay in
/// `retryDelays`, then given up until the next state: hints must not stay
/// shown because one omniwmctl failed. A failed older state is not retried;
/// the newer one supersedes it.
///
/// Once `stopped` says so, nothing more goes out, retries included: the
/// watcher was stopped to make way for another, and a state from it could
/// land after its successor's.
public final class Publisher {
  private let timeout = 1.0
  private let retryDelays = [0.25, 0.5, 1.0]
  private let spawner: any Spawner
  private let stopped: () -> Bool
  private var child: Int32?
  private var childState = false
  private var started = 0.0
  private var killed = false
  /// The state to start as soon as no child runs.
  private var pending: Bool?
  /// The state last asked for, and the retries spent on it.
  private var latest: Bool?
  private var failures = 0
  private var retryAt: Double?

  public init(spawner: any Spawner, stopped: @escaping () -> Bool = { false }) {
    self.spawner = spawner
    self.stopped = stopped
  }

  /// The longest a publish can keep working: every try timing out, and
  /// the waits between them.
  public var worstCaseDuration: Double {
    Double(retryDelays.count + 1) * timeout + retryDelays.reduce(0, +)
  }

  public func publish(_ active: Bool, now: Double) {
    guard !stopped() else { return }
    pending = active
    latest = active
    failures = 0
    retryAt = nil
    _ = pump(now: now)
  }

  /// Reaps or kills the running child, retries a failed latest state when
  /// its time comes, then starts the pending state. True while work is
  /// left: call again soon.
  public func pump(now: Double) -> Bool {
    guard !stopped() else { return false }
    if let pid = child {
      switch spawner.reap(pid) {
      case .running:
        if !killed, now - started > timeout {
          spawner.kill(pid)
          killed = true
        }
      case .succeeded:
        child = nil
        // The state waiting is the one that just went out: starting it
        // again would only run the same omniwmctl twice.
        if pending == childState { pending = nil }
      case .failed:
        child = nil
        failed(childState, now: now)
      }
    }
    if child == nil, pending == nil, let at = retryAt, now >= at {
      retryAt = nil
      pending = latest
    }
    if child == nil, let state = pending {
      pending = nil
      if let pid = spawner.spawn(active: state) {
        child = pid
        childState = state
        started = now
        killed = false
      } else {
        failed(state, now: now)
      }
    }
    return child != nil || pending != nil || retryAt != nil
  }

  /// Publishing `state` failed: schedule another try when it is still the
  /// latest, nothing newer waits, and retries are left.
  private func failed(_ state: Bool, now: Double) {
    guard state == latest, pending == nil, failures < retryDelays.count else { return }
    retryAt = now + retryDelays[failures]
    failures += 1
  }
}
