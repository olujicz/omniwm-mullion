// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing
@testable import MullionHelperCore

/// Records spawns; children run until finish(_:) is called.
final class FakeSpawner: Spawner {
    var spawned: [Bool] = []
    var running: Set<Int32> = []
    var killed: [Int32] = []
    private var next: Int32 = 100

    func spawn(active: Bool) -> Int32? {
        spawned.append(active)
        next += 1
        running.insert(next)
        return next
    }

    func reap(_ pid: Int32) -> Bool { !running.contains(pid) }

    func kill(_ pid: Int32) { killed.append(pid) }

    func finishAll() { running.removeAll() }
}

@Test func publishesAtOnceWhenIdle() {
    let spawner = FakeSpawner()
    let publisher = Publisher(spawner: spawner)
    publisher.publish(true, now: 0)
    #expect(spawner.spawned == [true])
}

@Test func latestStateWinsWhileChildRuns() {
    let spawner = FakeSpawner()
    let publisher = Publisher(spawner: spawner)
    publisher.publish(true, now: 0)
    publisher.publish(false, now: 0.01)
    publisher.publish(true, now: 0.02)
    #expect(spawner.spawned == [true])
    spawner.finishAll()
    #expect(publisher.pump(now: 0.03))
    #expect(spawner.spawned == [true, true])
    spawner.finishAll()
    #expect(!publisher.pump(now: 0.04))
}

@Test func overdueChildIsKilledOnce() {
    let spawner = FakeSpawner()
    let publisher = Publisher(spawner: spawner)
    publisher.publish(true, now: 0)
    #expect(publisher.pump(now: 0.5))
    #expect(spawner.killed.isEmpty)
    #expect(publisher.pump(now: 1.01))
    #expect(spawner.killed.count == 1)
    #expect(publisher.pump(now: 1.5))
    #expect(spawner.killed.count == 1)
}

@Test func failedSpawnLeavesNoWork() {
    final class Refusing: Spawner {
        func spawn(active: Bool) -> Int32? { nil }
        func reap(_ pid: Int32) -> Bool { true }
        func kill(_ pid: Int32) {}
    }
    let publisher = Publisher(spawner: Refusing())
    publisher.publish(true, now: 0)
    #expect(!publisher.pump(now: 0.1))
}

@Test func killedChildIsReapedThenPendingSpawns() {
    let spawner = FakeSpawner()
    let publisher = Publisher(spawner: spawner)
    publisher.publish(true, now: 0)
    publisher.publish(false, now: 0.5)
    #expect(publisher.pump(now: 1.1))
    #expect(spawner.killed == [101])
    #expect(spawner.spawned == [true])
    spawner.finishAll() // the kill took: the child exits
    #expect(publisher.pump(now: 1.2))
    #expect(spawner.spawned == [true, false])
    spawner.finishAll()
    #expect(!publisher.pump(now: 1.3))
}
