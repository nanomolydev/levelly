import AppKit
import CoreAudio
import Foundation

/// A running process that Core Audio knows produces (or can produce) audio,
/// discovered via `kAudioHardwarePropertyProcessObjectList`.
struct AudioProcess: Identifiable, Hashable {
    /// The Core Audio object id representing this process (NOT the pid).
    let objectID: AudioObjectID
    let pid: pid_t
    let bundleID: String?
    let name: String
    let icon: NSImage?

    var id: pid_t { pid }

    static func == (lhs: AudioProcess, rhs: AudioProcess) -> Bool { lhs.pid == rhs.pid }
    func hash(into hasher: inout Hasher) { hasher.combine(pid) }
}

enum AudioProcessDiscovery {
    /// Returns all audio-capable processes that are currently (or recently) producing output audio.
    static func fetchOutputProcesses() -> [AudioProcess] {
        guard let objectIDs = try? CAProperty.readArray(
            AudioObjectID(kAudioObjectSystemObject),
            kAudioHardwarePropertyProcessObjectList,
            scope: kAudioObjectPropertyScopeGlobal
        ) as [AudioObjectID] else {
            return []
        }

        var result: [AudioProcess] = []
        let myPID = ProcessInfo.processInfo.processIdentifier

        for objectID in objectIDs {
            guard let pid: pid_t = try? CAProperty.read(objectID, kAudioProcessPropertyPID, defaultValue: pid_t(0)),
                  pid > 0, pid != myPID else { continue }

            let isRunningOutput: UInt32 = (try? CAProperty.read(objectID, kAudioProcessPropertyIsRunningOutput, defaultValue: UInt32(0))) ?? 0
            guard isRunningOutput != 0 else { continue }

            let bundleID = try? CAProperty.readCFString(objectID, kAudioProcessPropertyBundleID)
            let runningApp = NSRunningApplication(processIdentifier: pid)

            let name = runningApp?.localizedName ?? bundleID ?? "PID \(pid)"
            let icon = runningApp?.icon

            result.append(AudioProcess(objectID: objectID, pid: pid, bundleID: bundleID ?? nil, name: name, icon: icon))
        }

        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
