import CoreAudio
import Foundation

enum CoreAudioError: Error, CustomStringConvertible {
    case status(String, OSStatus)

    var description: String {
        switch self {
        case .status(let op, let status):
            return "\(op) failed with OSStatus \(status)"
        }
    }
}

func checkStatus(_ status: OSStatus, _ op: String) throws {
    guard status == noErr else {
        throw CoreAudioError.status(op, status)
    }
}

/// Generic helpers for reading Core Audio object properties.
enum CAProperty {
    static func exists(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        return AudioObjectHasProperty(objectID, &address)
    }

    static func dataSize(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) throws -> UInt32 {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        try checkStatus(AudioObjectGetPropertyDataSize(objectID, &address, 0, nil, &size), "AudioObjectGetPropertyDataSize(\(selector))")
        return size
    }

    static func read<T>(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                         defaultValue: T) throws -> T {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = defaultValue
        var size = UInt32(MemoryLayout<T>.size)
        try checkStatus(AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &value), "AudioObjectGetPropertyData(\(selector))")
        return value
    }

    static func readArray<T>(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector,
                              scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) throws -> [T] {
        let size = try dataSize(objectID, selector, scope: scope)
        let count = Int(size) / MemoryLayout<T>.size
        guard count > 0 else { return [] }
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var buffer = [T](repeating: zeroed(), count: count)
        var actualSize = size
        try checkStatus(AudioObjectGetPropertyData(objectID, &address, 0, nil, &actualSize, &buffer), "AudioObjectGetPropertyData(\(selector)) array")
        return buffer
    }

    static func readCFString(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector,
                              scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) throws -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: CFString? = nil
        let status = withUnsafeMutablePointer(to: &value) { ptr -> OSStatus in
            AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, ptr)
        }
        guard status == noErr else { return nil }
        return value as String?
    }

    static func write<T>(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector,
                          scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                          value: T) throws {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var v = value
        let size = UInt32(MemoryLayout<T>.size)
        try checkStatus(AudioObjectSetPropertyData(objectID, &address, 0, nil, size, &v), "AudioObjectSetPropertyData(\(selector))")
    }
}

private func zeroed<T>() -> T {
    withUnsafeTemporaryAllocation(of: T.self, capacity: 1) { buf -> T in
        memset(buf.baseAddress!, 0, MemoryLayout<T>.size)
        return buf[0]
    }
}
