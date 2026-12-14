import AnotherNotchCore
import AudioToolbox
import CoreAudio
import Foundation
import os

/// Listens to one app's sound (and its helper processes') through a Core Audio process tap, so the
/// waveform can follow the music. Private and unmuted: nothing changes for what you hear. macOS asks
/// once for permission to capture audio from other apps; without it the tap hears silence.
@available(macOS 14.2, *)
final class MusicTap {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let bands: OSAllocatedUnfairLock<AudioBands>
    private let queue = DispatchQueue(label: "Another Notch audio", qos: .userInteractive)

    struct Failed: Error { let step: String; let status: OSStatus }

    init(bundleID: String) throws {
        let processes = Self.processObjects(matching: bundleID)
        guard !processes.isEmpty else { throw Failed(step: "no audio process for \(bundleID)", status: 0) }

        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.uuid = UUID()
        description.name = "Another Notch waveform"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        var status = AudioHardwareCreateProcessTap(description, &tapID)
        guard status == noErr else { throw Failed(step: "create tap", status: status) }

        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        status = AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &format)
        guard status == noErr else { AudioHardwareDestroyProcessTap(tapID); throw Failed(step: "tap format", status: status) }
        bands = OSAllocatedUnfairLock(initialState: AudioBands(sampleRate: format.mSampleRate > 0 ? format.mSampleRate : 48000))

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Another Notch waveform",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]],
        ]
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
        guard status == noErr else { AudioHardwareDestroyProcessTap(tapID); throw Failed(step: "aggregate", status: status) }

        // Big buffers: the bars update 20 times a second, so ~20 callbacks a second is plenty, and
        // each callback is a trip through the kernel (the default ~100 a second cost ~10% CPU).
        var frames = UInt32(format.mSampleRate > 0 ? format.mSampleRate / 20 : 2400)
        var frameAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyBufferFrameSize,
                                                      mScope: kAudioObjectPropertyScopeGlobal,
                                                      mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(aggregateID, &frameAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)

        let interleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
        let isFloat = format.mFormatFlags & kAudioFormatFlagIsFloat != 0 && format.mBitsPerChannel == 32
        let bands = self.bands
        status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { _, input, _, _, _ in
            guard isFloat else { return }
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let first = list.first, let data = first.mData else { return }
            // The left channel is plenty for the bars.
            let stride = interleaved ? max(Int(first.mNumberChannels), 1) : 1
            let frames = Int(first.mDataByteSize) / MemoryLayout<Float>.size / stride
            let samples = data.assumingMemoryBound(to: Float.self)
            bands.withLockUnchecked { b in // runs right here on the audio thread; nothing escapes
                for f in 0..<frames { b.process(samples[f * stride]) }
            }
        }
        guard status == noErr, let procID else { teardown(); throw Failed(step: "io proc", status: status) }
        status = AudioDeviceStart(aggregateID, procID)
        guard status == noErr else { teardown(); throw Failed(step: "start", status: status) }
    }

    deinit { teardown() }

    /// Each band's loudness since the last call, 0…1.
    func takeLevels() -> [Float] { bands.withLock { $0.takeLevels() } }

    private func teardown() {
        if aggregateID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregateID, procID)
                AudioDeviceDestroyIOProcID(aggregateID, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        procID = nil
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    /// Core Audio's objects for the app's processes that use audio: the app and its helpers
    /// (Spotify and browsers play from helper processes).
    private static func processObjects(matching bundleID: String) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr
        else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr
        else { return [] }
        return ids.filter { id in
            var a = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID,
                                               mScope: kAudioObjectPropertyScopeGlobal,
                                               mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var s = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &a, 0, nil, &s, &name) == noErr,
                  let bid = name?.takeRetainedValue() as String? else { return false }
            return bid == bundleID || bid.hasPrefix(bundleID + ".")
        }
    }
}

/// Runs the tap while music plays and hands the waveforms their bar heights about 20 times a
/// second. When there's no tap (switched off, no permission, an older macOS) or it hears only
/// silence, the waveforms bounce on their own as before.
@MainActor
final class MusicLevels {
    static let shared = MusicLevels()

    var enabled = true { didSet { refresh() } }
    private var bundleID: String?
    private var playing = false
    private var tap: AnyObject?
    private var tapBundle: String?
    private var timer: Timer?
    private var retryAt = Date.distantPast
    private var shown = [Float](repeating: WaveformDynamics.minHeight, count: AudioBands.count)
    private var dynamics = WaveformDynamics()
    private var silentTicks = 0
    private let views = NSHashTable<WaveformView>.weakObjects()

    func register(_ view: WaveformView) { views.add(view) }

    func follow(bundleID: String?, playing: Bool) {
        guard bundleID != self.bundleID || playing != self.playing else { return }
        self.bundleID = bundleID
        self.playing = playing
        refresh()
    }

    private var wanted: String? { enabled && playing ? bundleID : nil }

    private func refresh() {
        guard let id = wanted else { return stop() }
        if tapBundle != id { tap = nil; tapBundle = nil; retryAt = .distantPast }
        startTapIfNeeded(id)
        if timer == nil {
            let t = Timer(timeInterval: 1.0 / 20, repeats: true) { _ in MainActor.assumeIsolated { MusicLevels.shared.tick() } }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    private func startTapIfNeeded(_ id: String) {
        guard tap == nil, Date() >= retryAt else { return }
        guard #available(macOS 14.2, *) else { return }
        do {
            tap = try MusicTap(bundleID: id)
            tapBundle = id
            dynamics = WaveformDynamics() // learn the new song's loudness afresh
        } catch {
            retryAt = Date() + 2 // the app may not have opened its audio yet
            NSLog("Another Notch: waveform tap not ready: \(error)")
        }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        tap = nil
        tapBundle = nil
        silentTicks = 0
        publish(nil)
    }

    private func tick() {
        guard let id = wanted else { return stop() }
        startTapIfNeeded(id)
        guard #available(macOS 14.2, *), let tap = tap as? MusicTap else { return publish(nil) }
        let levels = tap.takeLevels()
        silentTicks = levels.allSatisfy { $0 == 0 } ? silentTicks + 1 : 0
        guard silentTicks < 30 else { return publish(nil) } // 1.5 s of nothing: no permission, or a silent gap
        let heights = dynamics.step(levels)
        var moved = false
        for i in shown.indices {
            let k: Float = heights[i] > shown[i] ? 0.8 : 0.4 // snap up on a hit, fall back quickly
            let next = shown[i] + (heights[i] - shown[i]) * k
            if abs(next - shown[i]) > 0.01 { moved = true }
            shown[i] = next
        }
        if moved || following == false { publish(shown) } // still bars cost nothing
    }

    private var following = false

    private func publish(_ levels: [Float]?) {
        following = levels != nil
        for view in views.allObjects { view.show(levels: levels) }
    }
}
