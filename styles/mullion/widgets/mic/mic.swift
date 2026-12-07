// mic [get|toggle|mute|unmute]: mute switch of the default input device.
// Prints {"muted":bool,"device":name} or {"error":code[,"device":name]}.
// Built by provider.zsh.
import CoreAudio
import Foundation

func reply(_ fields: [String: Any]) -> Never {
    let data = (try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])) ?? Data("{}".utf8)
    FileHandle.standardOutput.write(data + Data("\n".utf8))
    exit(0)
}

func address(_ selector: AudioObjectPropertySelector,
             _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

var defaultInput = address(kAudioHardwarePropertyDefaultInputDevice)
var device = AudioDeviceID(0)
var size = UInt32(MemoryLayout<AudioDeviceID>.size)
guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultInput, 0, nil, &size, &device) == noErr,
      device != kAudioObjectUnknown
else { reply(["error": "no-input"]) }

var nameAddress = address(kAudioObjectPropertyName)
var name: Unmanaged<CFString>?
size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
let deviceName = AudioObjectGetPropertyData(device, &nameAddress, 0, nil, &size, &name) == noErr
    ? (name?.takeRetainedValue() as String?) ?? "Microphone" : "Microphone"

var mute = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
var settable = DarwinBoolean(false)
guard AudioObjectHasProperty(device, &mute),
      AudioObjectIsPropertySettable(device, &mute, &settable) == noErr, settable.boolValue
else { reply(["error": "no-mute", "device": deviceName]) }

var muted = UInt32(0)
size = UInt32(MemoryLayout<UInt32>.size)
guard AudioObjectGetPropertyData(device, &mute, 0, nil, &size, &muted) == noErr else {
    reply(["error": "read-failed", "device": deviceName])
}

let command = CommandLine.arguments.dropFirst().first ?? "get"
var next: UInt32
switch command {
case "get": reply(["muted": muted != 0, "device": deviceName])
case "mute": next = 1
case "unmute": next = 0
case "toggle": next = muted == 0 ? 1 : 0
default: reply(["error": "unknown-command", "device": deviceName])
}
guard AudioObjectSetPropertyData(device, &mute, 0, nil, size, &next) == noErr else {
    reply(["error": "set-failed", "device": deviceName])
}
reply(["muted": next != 0, "device": deviceName])
