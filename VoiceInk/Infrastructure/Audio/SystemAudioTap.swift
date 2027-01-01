import CoreAudio
import Foundation
import os

/// Records what the Mac plays through a Core Audio process tap, exposed as a private input device.
/// Created for one recording and destroyed after it, so nothing listens outside that window.
// Touched only from the main actor, then the serial audio setup queue, one recording at a time.
final class SystemAudioTap: @unchecked Sendable {
    static let aggregateUIDPrefix = "com.prakashjoshipax.VoiceInk.SystemAudioTap"

    private let logger = Logger(subsystem: "com.prakashjoshipax.voiceink", category: "SystemAudioTap")
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private(set) var deviceID = AudioObjectID(kAudioObjectUnknown)

    init() throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: Self.ownProcessObject().map { [$0] } ?? [])
        description.uuid = UUID()
        description.name = "Murmur System Audio"
        description.isPrivate = true
        description.muteBehavior = .unmuted

        var status = AudioHardwareCreateProcessTap(description, &tapID)
        guard status == noErr else {
            logger.error("AudioHardwareCreateProcessTap failed: \(status, privacy: .public)")
            throw CoreAudioRecorderError.failedToSetDevice(status: status)
        }

        // No subdevice: adding the output device would also expose its microphone (AirPods) as input.
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Murmur System Audio",
            kAudioAggregateDeviceUIDKey: "\(Self.aggregateUIDPrefix).\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [] as [Any],
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]
            ],
        ]
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &deviceID)
        guard status == noErr else {
            logger.error("AudioHardwareCreateAggregateDevice failed: \(status, privacy: .public)")
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
            throw CoreAudioRecorderError.failedToSetDevice(status: status)
        }
        logger.notice("System audio tap ready, device \(self.deviceID, privacy: .public)")
    }

    func invalidate() {
        if deviceID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(deviceID)
            deviceID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    deinit {
        invalidate()
    }

    static func isTapDevice(uid: String) -> Bool {
        uid.hasPrefix(aggregateUIDPrefix)
    }

    private static func ownProcessObject() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pid = ProcessInfo.processInfo.processIdentifier
        var processObject = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address,
            UInt32(MemoryLayout<pid_t>.size), &pid, &size, &processObject
        )
        return status == noErr && processObject != kAudioObjectUnknown ? processObject : nil
    }
}
