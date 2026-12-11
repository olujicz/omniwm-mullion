// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper idevices --route usb|network [--deadline <seconds>]
//
// Prints the battery of every iPhone and iPad libimobiledevice reaches on
// the route, one JSON line each (DeviceLine), and after each iPhone the
// Apple Watches paired with it (kind "watch"), read through the iPhone's
// companion proxy. Each device is read on its own thread; the command ends
// when all are read or the deadline passes, so a device asleep on Wi-Fi
// cannot hold back the others. Lines are written whole and line-buffered,
// so the ones printed survive the provider stopping the command.
// Exit 69 when libimobiledevice cannot be loaded, or its file is not
// trusted, nor any library it loads, nor a folder above one
// (MobileDevice.load).

import Darwin
import Dispatch
import MullionHelperCore
import Synchronization

private let label = "mullion"
private let printer = Mutex(())
/// Set when a device listed on the route could not be reached.
private let unreachable = Atomic<Bool>(false)

private func emit(_ reading: DeviceReading) {
    let line = DeviceLine.json(reading)
    printer.withLock { _ in print(line) }
}

/// One value from a paired watch's registry, copied; the caller frees it.
/// The iPhone closes the service after each reply: one connection each.
private func watchValue(_ md: MobileDevice, _ device: Handle, _ watch: String, _ key: String) -> Handle? {
    var client: Handle?
    guard md.companionStart(device, &client, label) == 0, let client else { return nil }
    defer { _ = md.companionFree(client) }
    var reply: Handle?
    guard md.companionValue(client, watch, key, &reply) == 0, let reply else { return nil }
    defer { md.plistFree(reply) }
    let item = md.nodeType(reply) == PlistType.dict ? md.dictItem(reply, key) : reply
    return item.flatMap(md.copy)
}

private func readWatches(_ md: MobileDevice, _ device: Handle) {
    var client: Handle?
    guard md.companionStart(device, &client, label) == 0, let client else { return }
    var registry: Handle?
    _ = md.companionRegistry(client, &registry)
    _ = md.companionFree(client)
    guard let registry else { return }
    defer { md.plistFree(registry) }
    guard md.nodeType(registry) == PlistType.array else { return }
    for index in 0..<md.arraySize(registry) {
        guard let watch = md.string(md.arrayItem(registry, index)) else { continue }
        let levelNode = watchValue(md, device, watch, "BatteryCurrentCapacity")
        defer { md.plistFree(levelNode) }
        guard let level = md.level(levelNode) else { continue }
        let chargingNode = watchValue(md, device, watch, "BatteryIsCharging")
        let nameNode = watchValue(md, device, watch, "DeviceName")
        defer {
            md.plistFree(chargingNode)
            md.plistFree(nameNode)
        }
        emit(DeviceReading(id: watch, name: md.string(nameNode), kind: .watch, level: level,
                           charging: md.bool(chargingNode) ?? false))
    }
}

/// One device: its battery, name and class in one lockdown session, then
/// its watches when it is an iPhone. A device that does not answer, or
/// reports no level, prints nothing.
private func readDevice(_ md: MobileDevice, udid: String, lookup: Int32) {
    var device: Handle?
    guard md.deviceNew(&device, udid, lookup) == 0, let device else {
        unreachable.store(true, ordering: .relaxed)
        return
    }
    defer { _ = md.deviceFree(device) }
    var lockdown: Handle?
    guard md.lockdownNew(device, &lockdown, label) == 0, let lockdown else {
        unreachable.store(true, ordering: .relaxed)
        return
    }
    var battery: Handle?
    var name: Handle?
    var deviceClass: Handle?
    _ = md.lockdownGetValue(lockdown, "com.apple.mobile.battery", nil, &battery)
    _ = md.lockdownGetValue(lockdown, nil, "DeviceName", &name)
    _ = md.lockdownGetValue(lockdown, nil, "DeviceClass", &deviceClass)
    _ = md.lockdownFree(lockdown)
    defer {
        md.plistFree(battery)
        md.plistFree(name)
        md.plistFree(deviceClass)
    }
    guard let battery, md.nodeType(battery) == PlistType.dict,
          let level = md.level(md.dictItem(battery, "BatteryCurrentCapacity"))
    else { return }
    let kind = DeviceLine.kind(deviceClass: md.string(deviceClass))
    emit(DeviceReading(id: udid, name: md.string(name), kind: kind, level: level,
                       charging: md.bool(md.dictItem(battery, "BatteryIsCharging")) ?? false))
    if kind == .iphone { readWatches(md, device) }
}

/// The udids on one connection type, without repeats.
private func udids(_ md: MobileDevice, connection: Int32) -> [String] {
    var list: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
    var count: Int32 = 0
    guard md.deviceListExtended(&list, &count) == 0, let list else { return [] }
    defer { _ = md.deviceListExtendedFree(list) }
    var out: [String] = []
    for index in 0..<Int(count) {
        guard let raw = list[index] else { continue }
        let info = IDeviceInfo(raw)
        guard info.connType == connection, let udid = info.udid else { continue }
        let id = String(cString: udid)
        if !out.contains(id) { out.append(id) }
    }
    return out
}

func idevices(network: Bool, deadline seconds: Double) -> Never {
    let deadline = Deadline(seconds: seconds, start: monotonicSeconds())
    setvbuf(stdout, nil, _IOLBF, 0)
    guard let md = MobileDevice.load() else { exit(Exit.unavailable) }
    let lookup = network ? Lookup.network : Lookup.usbmux
    let connection = network ? Connection.network : Connection.usbmuxd
    let group = DispatchGroup()
    // The listing asks usbmuxd too, so it runs inside the group as well:
    // a wedged usbmuxd cannot hold the command past the deadline.
    DispatchQueue.global().async(group: group) {
        for udid in udids(md, connection: connection) {
            DispatchQueue.global().async(group: group) {
                readDevice(md, udid: udid, lookup: lookup)
            }
        }
    }
    _ = group.wait(timeout: .now() + deadline.remaining(now: monotonicSeconds()))
    // macOS shows no Local Network alert for a process that exits right
    // after the connection is refused (FB16131937, TN3179). This one has no
    // permission of its own until the user allows it, so when a device on
    // Wi-Fi could not be reached, stay until the deadline.
    if network, unreachable.load(ordering: .relaxed) {
        let left = deadline.remaining(now: monotonicSeconds())
        sleep(seconds: left)
    }
    // Under the print lock, so no line is cut off. _exit, not exit: threads
    // still inside libimobiledevice must not race atexit handlers and
    // destructors tearing down what they use.
    printer.withLock { _ -> Never in
        fflush(stdout)
        _exit(Exit.ok)
    }
}
