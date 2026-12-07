// mic [get|toggle|mute|unmute]: mute switch of the default input device.
// Prints {"muted":bool,"device":name} or {"error":code}. Built by provider.zsh.
import CoreAudio
import Foundation

func out(_ s: String) { print(s); fflush(stdout) }
func esc(_ s: String) -> String {
    let d = try! JSONSerialization.data(withJSONObject: [s]); let t = String(data: d, encoding: .utf8)!
    return String(t.dropFirst().dropLast())
}
var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
    mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
var dev = AudioDeviceID(0); var size = UInt32(MemoryLayout<AudioDeviceID>.size)
guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr, dev != 0 else {
    out("{\"error\":\"no-input\"}"); exit(0) }
var nameAddr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
var name: Unmanaged<CFString>?; size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
AudioObjectGetPropertyData(dev, &nameAddr, 0, nil, &size, &name)
let device = (name?.takeRetainedValue() as String?) ?? "Microphone"
var mute = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
guard AudioObjectHasProperty(dev, &mute) else { out("{\"error\":\"no-mute\",\"device\":\(esc(device))}"); exit(0) }
var value = UInt32(0); size = UInt32(MemoryLayout<UInt32>.size)
AudioObjectGetPropertyData(dev, &mute, 0, nil, &size, &value)
let cmd = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "get"
if cmd != "get" {
    var next: UInt32 = cmd == "mute" ? 1 : cmd == "unmute" ? 0 : (value == 0 ? 1 : 0)
    if AudioObjectSetPropertyData(dev, &mute, 0, nil, size, &next) == noErr { value = next }
    else { out("{\"error\":\"set-failed\",\"device\":\(esc(device))}"); exit(0) }
}
out("{\"muted\":\(value != 0),\"device\":\(esc(device))}")
