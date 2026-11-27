import CoreAudio
import Foundation
import os.log

private let logger = Logger(subsystem: "com.emil.levelly", category: "ProcessTap")

/// Wraps a Core Audio "process tap" (macOS 14.4+) that captures the audio
/// a single process renders, without touching the system default output
/// device. This is what lets Levelly avoid the echo/duplication bug that
/// classic "swap the default output device" mixers cause in apps like
/// Discord: the tapped process keeps talking to the real output device,
/// we just mute its direct playback and re-render a processed copy ourselves.
final class ProcessTap {
    let process: AudioProcess
    private(set) var tapID: AudioObjectID = .unknown
    private(set) var tapUID: String?
    private(set) var tapFormat: AudioStreamBasicDescription?

    private var invalidated = false

    init(process: AudioProcess) {
        self.process = process
    }

    func activate() throws {
        guard tapID == .unknown else { return }

        let description = CATapDescription(stereoMixdownOfProcesses: [process.objectID])
        description.name = "Levelly-Tap-\(process.pid)"
        description.isPrivate = true
        // CATapMutedWhenTapped = 2 (CoreAudio/CATapDescription.h): audio still plays normally
        // until something reads the tap, at which point direct playback mutes. Using the raw
        // value avoids relying on how the Swift importer happens to name these enum cases.
        description.muteBehavior = CATapMuteBehavior(rawValue: 2)!

        var newTapID: AudioObjectID = .unknown
        try checkStatus(AudioHardwareCreateProcessTap(description, &newTapID), "AudioHardwareCreateProcessTap")
        tapID = newTapID

        tapUID = try CAProperty.readCFString(tapID, kAudioTapPropertyUID)

        var format = AudioStreamBasicDescription()
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try checkStatus(
            AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &format),
            "AudioObjectGetPropertyData(kAudioTapPropertyFormat)"
        )
        tapFormat = format

        logger.info("Activated tap \(self.tapUID ?? "?") for pid \(self.process.pid) (\(self.process.name))")
    }

    func invalidate() {
        guard !invalidated, tapID != .unknown else { return }
        invalidated = true
        let status = AudioHardwareDestroyProcessTap(tapID)
        if status != noErr {
            logger.error("Failed to destroy tap for pid \(self.process.pid): \(status)")
        }
        tapID = .unknown
        tapUID = nil
        tapFormat = nil
    }

    deinit {
        invalidate()
    }
}

extension AudioObjectID {
    static let unknown: AudioObjectID = kAudioObjectUnknown
}
