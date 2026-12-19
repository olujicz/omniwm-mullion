// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// mullion-helper idevices --route usb|network
//
// Prints the battery of every iPhone and iPad libimobiledevice reaches on
// the route, one JSON line each (DeviceLine), and after each iPhone the
// Apple Watches paired with it (kind "watch"), read through the iPhone's
// companion proxy. Each device is read on its own thread; the command ends
// when all are read or the deadline (8 s) passes, so a device asleep on Wi-Fi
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
/// How long the command waits for the devices; the provider stops it at 10 s.
private let deadline = 8.0
private let printer = Mutex(())
/// Set when a device listed on the route could not be reached.
private let unreachable = Atomic<Bool>(false)

private func emit(_ line: String) {
  printer.withLock { _ in print(line) }
}

private func emit(_ reading: DeviceReading) {
  emit(DeviceLine.json(reading))
}

/// The handle a libimobiledevice call makes through its out parameter, or
/// nil when it fails (non-zero) or makes none.
private func handle(_ make: (UnsafeMutablePointer<Handle?>) -> Int32) -> Handle? {
  var out: Handle?
  guard unsafe make(&out) == 0 else { return nil }
  return unsafe out
}

/// `body` with a new companion proxy client on `device`, freed after it;
/// nil when the service cannot be started.
private func withCompanion(
  _ md: MobileDevice, _ device: Handle, _ body: (Handle) -> Handle?
) -> Handle? {
  guard let client = unsafe handle({ unsafe md.companionStart(device, $0, label) }) else {
    return nil
  }
  defer { _ = unsafe md.companionFree(client) }
  return unsafe body(client)
}

/// One value from a paired watch's registry, copied; the caller frees it.
/// The iPhone closes the service after each reply: one connection each.
private func watchValue(_ md: MobileDevice, _ device: Handle, _ watch: String, _ key: String)
  -> Handle?
{
  unsafe withCompanion(md, device) { client in
    guard let reply = unsafe handle({ unsafe md.companionValue(client, watch, key, $0) }) else {
      return nil
    }
    defer { unsafe md.plistFree(reply) }
    let item = unsafe md.nodeType(reply) == PlistType.dict ? md.dictItem(reply, key) : reply
    return unsafe item.flatMap(md.copy)
  }
}

private func readWatches(_ md: MobileDevice, _ device: Handle) {
  let registry = unsafe withCompanion(md, device) { client in
    var registry: Handle?
    _ = unsafe md.companionRegistry(client, &registry)
    return unsafe registry
  }
  guard let registry = unsafe registry else { return }
  defer { unsafe md.plistFree(registry) }
  guard unsafe md.nodeType(registry) == PlistType.array else { return }
  for index in unsafe 0..<md.arraySize(registry) {
    guard let watch = unsafe DeviceLine.id(md.string(md.arrayItem(registry, index))) else {
      continue
    }
    let levelNode = unsafe watchValue(md, device, watch, "BatteryCurrentCapacity")
    defer { unsafe md.plistFree(levelNode) }
    guard let level = unsafe md.level(levelNode) else { continue }
    let chargingNode = unsafe watchValue(md, device, watch, "BatteryIsCharging")
    let nameNode = unsafe watchValue(md, device, watch, "DeviceName")
    defer {
      unsafe md.plistFree(chargingNode)
      unsafe md.plistFree(nameNode)
    }
    unsafe emit(
      DeviceReading(
        id: watch, name: md.string(nameNode), kind: .watch, level: level,
        charging: md.bool(chargingNode) ?? false))
  }
}

/// One device: its battery, name and class in one lockdown session, then
/// its watches when it is an iPhone. A device that does not answer, or
/// reports no level, prints nothing. One that does not trust this Mac (no
/// pair record, MobileDevice.hasPairRecord) is not asked to: on USB it
/// prints DeviceLine.untrusted, on Wi-Fi nothing.
private func readDevice(_ md: MobileDevice, udid: String, lookup: Int32) {
  guard unsafe md.hasPairRecord(udid) else {
    if lookup == Lookup.usbmux { emit(DeviceLine.untrusted(udid)) }
    return
  }
  guard let device = unsafe handle({ unsafe md.deviceNew($0, udid, lookup) }) else {
    unreachable.store(true, ordering: .relaxed)
    return
  }
  defer { _ = unsafe md.deviceFree(device) }
  guard let lockdown = unsafe handle({ unsafe md.lockdownNew(device, $0, label) }) else {
    unreachable.store(true, ordering: .relaxed)
    return
  }
  var battery: Handle?
  var name: Handle?
  var deviceClass: Handle?
  _ = unsafe md.lockdownGetValue(lockdown, "com.apple.mobile.battery", nil, &battery)
  _ = unsafe md.lockdownGetValue(lockdown, nil, "DeviceName", &name)
  _ = unsafe md.lockdownGetValue(lockdown, nil, "DeviceClass", &deviceClass)
  _ = unsafe md.lockdownFree(lockdown)
  defer {
    unsafe md.plistFree(battery)
    unsafe md.plistFree(name)
    unsafe md.plistFree(deviceClass)
  }
  guard let battery = unsafe battery, unsafe md.nodeType(battery) == PlistType.dict,
    let level = unsafe md.level(md.dictItem(battery, "BatteryCurrentCapacity"))
  else { return }
  let kind = unsafe DeviceLine.kind(deviceClass: md.string(deviceClass))
  unsafe emit(
    DeviceReading(
      id: udid, name: md.string(name), kind: kind, level: level,
      charging: md.bool(md.dictItem(battery, "BatteryIsCharging")) ?? false))
  if kind == .iphone { unsafe readWatches(md, device) }
}

/// The udids on one connection type, without repeats.
private func udids(_ md: MobileDevice, connection: Int32) -> [String] {
  var list: DeviceList?
  var count: Int32 = 0
  guard unsafe md.deviceListExtended(&list, &count) == 0, let list = unsafe list else { return [] }
  defer { _ = unsafe md.deviceListExtendedFree(list) }
  var out: [String] = []
  for index in 0..<Int(count) {
    guard let raw = unsafe list[index] else { continue }
    let info = unsafe IDeviceInfo(raw)
    guard info.connType == connection, let id = DeviceLine.id(info.udid) else { continue }
    if !out.contains(id) { out.append(id) }
  }
  return out
}

func idevices(route: IDevicesCommand.Route) -> Never {
  let end = monotonicSeconds() + deadline
  unsafe setvbuf(stdout, nil, _IOLBF, 0)
  guard let md = unsafe MobileDevice.load() else { exit(Exit.unavailable) }
  let network = route == .network
  let lookup = network ? Lookup.network : Lookup.usbmux
  let connection = network ? Connection.network : Connection.usbmuxd
  let group = DispatchGroup()
  // The listing asks usbmuxd too, so it runs inside the group as well:
  // a wedged usbmuxd cannot hold the command past the deadline.
  DispatchQueue.global().async(group: group) {
    for udid in unsafe udids(md, connection: connection) {
      DispatchQueue.global().async(group: group) {
        unsafe readDevice(md, udid: udid, lookup: lookup)
      }
    }
  }
  _ = group.wait(timeout: .now() + max(0, end - monotonicSeconds()))
  // macOS shows no Local Network alert for a process that exits right
  // after the connection is refused (FB16131937, TN3179). This one has no
  // permission of its own until the user allows it, so when a device on
  // Wi-Fi could not be reached, stay until the deadline.
  if network, unreachable.load(ordering: .relaxed) {
    sleep(seconds: max(0, end - monotonicSeconds()))
  }
  // Under the print lock, so no line is cut off. _exit, not exit: threads
  // still inside libimobiledevice must not race atexit handlers and
  // destructors tearing down what they use.
  printer.withLock { _ -> Never in
    unsafe fflush(stdout)
    _exit(Exit.ok)
  }
}
