// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz

import Testing

@testable import MullionHelperCore

/// Records spawns; children run until finishAll(failing:) is called. A
/// killed child that finishes counts as failed, as a signal would.
final class FakeSpawner: Spawner {
  var spawned: [Bool] = []
  var running: Set<Int32> = []
  var killed: [Int32] = []
  var failing: Set<Int32> = []
  /// While true, spawn refuses (posix_spawn failed).
  var refuse = false
  private var next: Int32 = 100

  func spawn(active: Bool) -> Int32? {
    spawned.append(active)
    guard !refuse else { return nil }
    next += 1
    running.insert(next)
    return next
  }

  func reap(_ pid: Int32) -> ChildStatus {
    if running.contains(pid) { return .running }
    return failing.contains(pid) || killed.contains(pid) ? .failed : .succeeded
  }

  func kill(_ pid: Int32) { killed.append(pid) }

  func finishAll(failing fail: Bool = false) {
    if fail { failing.formUnion(running) }
    running.removeAll()
  }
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
  // The latest state is the one that just went out: not started again.
  #expect(!publisher.pump(now: 0.03))
  #expect(spawner.spawned == [true])
}

@Test func differentLatestStateGoesOutAfterChild() {
  let spawner = FakeSpawner()
  let publisher = Publisher(spawner: spawner)
  publisher.publish(true, now: 0)
  publisher.publish(false, now: 0.01)
  #expect(spawner.spawned == [true])
  spawner.finishAll()
  #expect(publisher.pump(now: 0.02))
  #expect(spawner.spawned == [true, false])
  spawner.finishAll()
  #expect(!publisher.pump(now: 0.03))
}

@Test func failedChildDoesNotDropTheSameLatestState() {
  let spawner = FakeSpawner()
  let publisher = Publisher(spawner: spawner)
  publisher.publish(true, now: 0)
  publisher.publish(false, now: 0.01)
  publisher.publish(true, now: 0.02)
  spawner.finishAll(failing: true)
  #expect(publisher.pump(now: 0.03))
  #expect(spawner.spawned == [true, true])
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

@Test func failedSpawnIsRetriedWithBackoffThenGivenUp() {
  let spawner = FakeSpawner()
  spawner.refuse = true
  let publisher = Publisher(spawner: spawner)
  publisher.publish(true, now: 0)
  #expect(spawner.spawned == [true])
  #expect(publisher.pump(now: 0.2))  // waiting for 0.25
  #expect(spawner.spawned == [true])
  #expect(publisher.pump(now: 0.25))
  #expect(spawner.spawned == [true, true])
  #expect(publisher.pump(now: 0.7))  // next at 0.75
  #expect(spawner.spawned.count == 2)
  #expect(publisher.pump(now: 0.75))
  #expect(spawner.spawned.count == 3)
  // The third retry fails too: given up until the next state.
  #expect(!publisher.pump(now: 1.75))
  #expect(spawner.spawned.count == 4)
  #expect(!publisher.pump(now: 10))
  #expect(spawner.spawned.count == 4)
}

@Test func failedHideIsRetriedSoHintsDoNotStay() {
  let spawner = FakeSpawner()
  let publisher = Publisher(spawner: spawner)
  publisher.publish(true, now: 0)
  spawner.finishAll()
  #expect(!publisher.pump(now: 0.05))
  publisher.publish(false, now: 0.1)
  spawner.finishAll(failing: true)  // omniwmctl exited non-zero
  #expect(publisher.pump(now: 0.15))
  #expect(spawner.spawned == [true, false])
  #expect(publisher.pump(now: 0.4))
  #expect(spawner.spawned == [true, false, false])
  spawner.finishAll()
  #expect(!publisher.pump(now: 0.45))
  #expect(!publisher.pump(now: 5))
  #expect(spawner.spawned == [true, false, false])
}

@Test func successNeedsNoRetry() {
  let spawner = FakeSpawner()
  let publisher = Publisher(spawner: spawner)
  publisher.publish(false, now: 0)
  spawner.finishAll()
  #expect(!publisher.pump(now: 0.1))
  #expect(!publisher.pump(now: 5))
  #expect(spawner.spawned == [false])
}

@Test func killedChildIsRetried() {
  let spawner = FakeSpawner()
  let publisher = Publisher(spawner: spawner)
  publisher.publish(false, now: 0)
  #expect(publisher.pump(now: 1.1))
  #expect(spawner.killed == [101])
  spawner.finishAll()
  #expect(publisher.pump(now: 1.2))  // reaped as failed: retry at 1.45
  #expect(spawner.spawned == [false])
  #expect(publisher.pump(now: 1.45))
  #expect(spawner.spawned == [false, false])
}

@Test func failedOlderStateIsNotRetried() {
  let spawner = FakeSpawner()
  let publisher = Publisher(spawner: spawner)
  publisher.publish(true, now: 0)
  publisher.publish(false, now: 0.01)  // waits for the first child
  spawner.finishAll(failing: true)
  #expect(publisher.pump(now: 0.02))
  #expect(spawner.spawned == [true, false])
  spawner.finishAll()
  #expect(!publisher.pump(now: 0.03))
  #expect(!publisher.pump(now: 5))
  #expect(spawner.spawned == [true, false])
}

@Test func newStateResetsRetries() {
  let spawner = FakeSpawner()
  spawner.refuse = true
  let publisher = Publisher(spawner: spawner)
  publisher.publish(true, now: 0)
  _ = publisher.pump(now: 0.25)
  _ = publisher.pump(now: 0.75)
  #expect(spawner.spawned == [true, true, true])
  spawner.refuse = false
  publisher.publish(false, now: 0.8)
  #expect(spawner.spawned == [true, true, true, false])
  spawner.finishAll()
  // The pending retry of true is dropped: false is the latest state.
  #expect(!publisher.pump(now: 0.9))
  #expect(!publisher.pump(now: 5))
  #expect(spawner.spawned == [true, true, true, false])
}

@Test func worstCaseCoversEveryTry() {
  let publisher = Publisher(spawner: FakeSpawner())
  #expect(publisher.worstCaseDuration == 5.75)
}

@Test func killedChildIsReapedThenPendingSpawns() {
  let spawner = FakeSpawner()
  let publisher = Publisher(spawner: spawner)
  publisher.publish(true, now: 0)
  publisher.publish(false, now: 0.5)
  #expect(publisher.pump(now: 1.1))
  #expect(spawner.killed == [101])
  #expect(spawner.spawned == [true])
  spawner.finishAll()  // the kill took: the child exits
  #expect(publisher.pump(now: 1.2))
  #expect(spawner.spawned == [true, false])
  spawner.finishAll()
  #expect(!publisher.pump(now: 1.3))
}

@Test func sendsNothingOnceStopped() {
  // watch-hyper after SIGTERM: a show from the tap or the hold timer, or a
  // retry, must not land after the next watcher's hide.
  let spawner = FakeSpawner()
  var stopped = false
  let publisher = Publisher(spawner: spawner) { stopped }
  spawner.refuse = true
  publisher.publish(false, now: 0)
  #expect(spawner.spawned == [false])
  spawner.refuse = false
  stopped = true
  #expect(!publisher.pump(now: 5))
  publisher.publish(true, now: 5)
  #expect(!publisher.pump(now: 10))
  #expect(spawner.spawned == [false])
}
