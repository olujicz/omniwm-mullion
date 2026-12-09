// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

/// Starts and watches the processes that publish a state.
public protocol Spawner: AnyObject {
    /// Starts one publish; its pid, or nil when it could not start.
    func spawn(active: Bool) -> Int32?
    /// Whether the child has exited (and is reaped). Must not block.
    func reap(_ pid: Int32) -> Bool
    func kill(_ pid: Int32)
}

/// Publishes Hyper's state through one child at a time, never waiting on
/// it, so a wedged omniwmctl cannot stall the event tap. A state asked for
/// while a child runs waits, and only the latest one goes out, so the last
/// state always lands last. A child still running after `timeout` seconds
/// is killed, once.
public final class Publisher {
    private let spawner: Spawner
    private let timeout: Double
    private var child: Int32?
    private var started = 0.0
    private var killed = false
    private var pending: Bool?

    public init(spawner: Spawner, timeout: Double = 1.0) {
        self.spawner = spawner
        self.timeout = timeout
    }

    public func publish(_ active: Bool, now: Double) {
        pending = active
        _ = pump(now: now)
    }

    /// Reaps or kills the running child, then starts the pending state.
    /// True while work is left: call again soon.
    public func pump(now: Double) -> Bool {
        if let pid = child {
            if spawner.reap(pid) {
                child = nil
            } else if !killed && now - started > timeout {
                spawner.kill(pid)
                killed = true
            }
        }
        if child == nil, let state = pending {
            pending = nil
            child = spawner.spawn(active: state)
            started = now
            killed = false
        }
        return child != nil || pending != nil
    }
}
