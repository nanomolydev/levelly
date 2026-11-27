import AppKit
import AudioToolbox
import Combine
import CoreAudio
import Foundation
import os.log

private let logger = Logger(subsystem: "com.emil.levelly", category: "MixerEngine")

/// Per-app mixer state exposed to the UI.
final class AppMixerState: ObservableObject, Identifiable {
    let process: AudioProcess
    var id: pid_t { process.pid }

    @Published var volume: Float {
        didSet { persist() }
    }
    @Published var isMuted: Bool {
        didSet { persist() }
    }
    @Published var normalizeEnabled: Bool {
        didSet {
            if !normalizeEnabled { dynamics.reset() }
            persist()
        }
    }

    let tap: ProcessTap
    let dynamics = DynamicsProcessor()

    init(process: AudioProcess) {
        self.process = process
        self.tap = ProcessTap(process: process)
        let settings = AppSettingsStore.settings(forBundleID: process.bundleID)
        self.volume = settings.volume
        self.isMuted = settings.isMuted
        self.normalizeEnabled = settings.normalizeEnabled
    }

    private func persist() {
        AppSettingsStore.save(
            .init(volume: volume, isMuted: isMuted, normalizeEnabled: normalizeEnabled),
            forBundleID: process.bundleID
        )
    }
}

/// Stabilization for the combined mix of every app, as opposed to
/// `AppMixerState.normalizeEnabled` which only touches one app's stream.
final class MasterMixerState: ObservableObject {
    @Published var normalizeEnabled: Bool {
        didSet {
            if !normalizeEnabled { dynamics.reset() }
            UserDefaults.standard.set(normalizeEnabled, forKey: "com.emil.levelly.masterNormalize")
        }
    }

    let dynamics = DynamicsProcessor()

    init() {
        normalizeEnabled = UserDefaults.standard.bool(forKey: "com.emil.levelly.masterNormalize")
    }
}

@MainActor
final class MixerEngine: ObservableObject {
    @Published private(set) var apps: [AppMixerState] = []
    @Published private(set) var isRunning = false
    @Published var permissionDenied = false
    @Published var lastErrorMessage: String?

    @Published var masterVolume: Float = 1.0 {
        didSet { masterVolumeBox.value = masterVolume }
    }

    let master = MasterMixerState()

    private let masterVolumeBox = FloatBox(1.0)

    private var aggregateDeviceID: AudioObjectID = .unknown
    private var ioProcID: AudioDeviceIOProcID?
    private var refreshTimer: Timer?
    private var defaultDeviceListenerBlock: AudioObjectPropertyListenerBlock?

    private let aggregateUID = "com.emil.levelly.aggregate"

    func start() {
        guard refreshTimer == nil else { return }
        observeDefaultOutputChanges()
        refreshProcesses()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshProcesses() }
        }
    }

    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        removeDefaultOutputListener()
        tearDownAggregate()
        for app in apps { app.tap.invalidate() }
        apps = []
        isRunning = false
    }

    // MARK: - Process discovery

    private func refreshProcesses() {
        let discovered = AudioProcessDiscovery.fetchOutputProcesses()
        let discoveredPIDs = Set(discovered.map(\.pid))
        let currentPIDs = Set(apps.map(\.id))

        guard discoveredPIDs != currentPIDs else { return }

        var next: [AppMixerState] = []
        for process in discovered {
            if let existing = apps.first(where: { $0.id == process.pid }) {
                next.append(existing)
            } else {
                next.append(AppMixerState(process: process))
            }
        }

        let removed = apps.filter { !discoveredPIDs.contains($0.id) }
        for app in removed {
            app.tap.invalidate()
        }

        apps = next
        rebuildAggregate()
    }

    // MARK: - Aggregate device / IO

    private func rebuildAggregate() {
        tearDownAggregate()

        guard !apps.isEmpty else { return }

        var activated: [AppMixerState] = []
        for app in apps {
            do {
                try app.tap.activate()
                activated.append(app)
            } catch {
                logger.error("Failed to activate tap for \(app.process.name): \(String(describing: error))")
                if isPermissionError(error) {
                    permissionDenied = true
                }
            }
        }

        guard !activated.isEmpty else { return }

        do {
            let outputUID = try defaultOutputDeviceUID()
            let aggregateID = try createAggregateDevice(outputUID: outputUID, taps: activated)
            aggregateDeviceID = aggregateID
            try installIOProc(on: aggregateID, apps: activated)
            try checkStatus(AudioDeviceStart(aggregateID, ioProcID), "AudioDeviceStart")
            isRunning = true
            permissionDenied = false
            lastErrorMessage = nil
        } catch {
            logger.error("Failed to build aggregate device: \(String(describing: error))")
            lastErrorMessage = String(describing: error)
            tearDownAggregate()
        }
    }

    private func tearDownAggregate() {
        if let ioProcID, aggregateDeviceID != .unknown {
            AudioDeviceStop(aggregateDeviceID, ioProcID)
            AudioDeviceDestroyIOProcID(aggregateDeviceID, ioProcID)
        }
        ioProcID = nil
        if aggregateDeviceID != .unknown {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = .unknown
        }
        isRunning = false
    }

    private func createAggregateDevice(outputUID: String, taps: [AppMixerState]) throws -> AudioObjectID {
        let subDevice: [String: Any] = [
            kAudioSubDeviceUIDKey: outputUID
        ]
        let tapDicts: [[String: Any]] = taps.compactMap { app in
            guard let uid = app.tap.tapUID else { return nil }
            return [kAudioSubTapUIDKey: uid]
        }

        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Levelly",
            kAudioAggregateDeviceUIDKey: aggregateUID,
            kAudioAggregateDeviceIsPrivateKey: NSNumber(value: 1),
            kAudioAggregateDeviceIsStackedKey: NSNumber(value: 0),
            kAudioAggregateDeviceSubDeviceListKey: [subDevice],
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceTapListKey: tapDicts,
            kAudioAggregateDeviceTapAutoStartKey: NSNumber(value: 1)
        ]

        var newID: AudioObjectID = .unknown
        try checkStatus(
            AudioHardwareCreateAggregateDevice(description as CFDictionary, &newID),
            "AudioHardwareCreateAggregateDevice"
        )
        return newID
    }

    private func installIOProc(on deviceID: AudioObjectID, apps: [AppMixerState]) throws {
        let masterBox = masterVolumeBox
        let master = self.master
        var newProcID: AudioDeviceIOProcID?
        let status = AudioDeviceCreateIOProcIDWithBlock(&newProcID, deviceID, nil) { _, inputData, _, outputData, _ in
            MixerEngine.render(
                apps: apps,
                master: master,
                masterVolume: masterBox.value,
                inputData: inputData,
                outputData: outputData
            )
        }
        try checkStatus(status, "AudioDeviceCreateIOProcIDWithBlock")
        ioProcID = newProcID
    }

    /// Runs on the realtime audio IO thread. No allocations, no locks, no UI calls.
    /// `static` + explicit params (rather than capturing `self`) keeps this clear of
    /// main-actor isolation entirely.
    nonisolated private static func render(
        apps: [AppMixerState],
        master: MasterMixerState,
        masterVolume: Float,
        inputData: UnsafePointer<AudioBufferList>,
        outputData: UnsafeMutablePointer<AudioBufferList>
    ) {
        let outList = UnsafeMutableAudioBufferListPointer(outputData)
        guard let outBuffer = outList.first, let outRaw = outBuffer.mData else { return }
        let outChannels = max(Int(outBuffer.mNumberChannels), 1)
        let outFrameCount = Int(outBuffer.mDataByteSize) / MemoryLayout<Float>.size / outChannels
        let outPtr = outRaw.assumingMemoryBound(to: Float.self)
        memset(outRaw, 0, Int(outBuffer.mDataByteSize))

        let inList = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inputData))

        for (index, app) in apps.enumerated() {
            guard index < inList.count else { break }
            let inBuffer = inList[index]
            guard let inRaw = inBuffer.mData else { continue }
            let inChannels = max(Int(inBuffer.mNumberChannels), 1)
            let inFrameCount = Int(inBuffer.mDataByteSize) / MemoryLayout<Float>.size / inChannels
            let inPtr = inRaw.assumingMemoryBound(to: Float.self)

            if app.normalizeEnabled {
                app.dynamics.process(inPtr, frameCount: inFrameCount, channelCount: inChannels)
            }

            let gain = app.isMuted ? 0 : app.volume
            guard gain > 0 else { continue }

            let frames = min(inFrameCount, outFrameCount)
            let channels = min(inChannels, outChannels)
            for frame in 0..<frames {
                for ch in 0..<channels {
                    outPtr[frame * outChannels + ch] += inPtr[frame * inChannels + ch] * gain
                }
            }
        }

        if master.normalizeEnabled {
            master.dynamics.process(outPtr, frameCount: outFrameCount, channelCount: outChannels)
        }

        let totalSamples = outFrameCount * outChannels
        for i in 0..<totalSamples {
            outPtr[i] = max(-1, min(1, outPtr[i] * masterVolume))
        }
    }

    // MARK: - Default output device changes

    private func observeDefaultOutputChanges() {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.rebuildAggregate() }
        }
        defaultDeviceListenerBlock = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, nil, block)
    }

    private func removeDefaultOutputListener() {
        guard let block = defaultDeviceListenerBlock else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, nil, block)
        defaultDeviceListenerBlock = nil
    }

    private func defaultOutputDeviceUID() throws -> String {
        let deviceID: AudioObjectID = try CAProperty.read(
            AudioObjectID(kAudioObjectSystemObject),
            kAudioHardwarePropertyDefaultOutputDevice,
            defaultValue: AudioObjectID.unknown
        )
        guard let uid = try CAProperty.readCFString(deviceID, kAudioDevicePropertyDeviceUID) else {
            throw CoreAudioError.status("defaultOutputDeviceUID", -1)
        }
        return uid
    }

    private func isPermissionError(_ error: Error) -> Bool {
        if case CoreAudioError.status(_, let status) = error {
            return status == kAudioHardwareNotRunningError || status == kAudioHardwareIllegalOperationError
        }
        return false
    }
}

/// Lets the realtime IO block read the master volume knob without touching
/// the main-actor-isolated `MixerEngine` from the audio thread.
final class FloatBox {
    private let lock = NSLock()
    private var _value: Float
    init(_ value: Float) { _value = value }
    var value: Float {
        get { lock.lock(); defer { lock.unlock() }; return _value }
        set { lock.lock(); defer { lock.unlock() }; _value = newValue }
    }
}
