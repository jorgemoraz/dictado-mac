import Foundation
import CoreAudio
import AudioToolbox
import AVFoundation

/// Un micrófono disponible, con lo necesario para elegirlo.
struct MicrophoneCandidate: Equatable, Sendable {
    let id: UInt32
    let uid: String
    let name: String
    let isBluetooth: Bool
    let isUSB: Bool
    let isBuiltIn: Bool
    let isVirtual: Bool
}

enum MicrophoneMode: String, CaseIterable, Sendable {
    /// Usa el del sistema salvo que sea Bluetooth: entonces, USB o integrado.
    case automatic = "automatico"
    /// Exactamente el que tenga macOS seleccionado.
    case system = "sistema"
    /// Uno concreto elegido en la app (si no está conectado, como en automático).
    case preferred = "preferido"
}

/// Regla pura para elegir el micrófono. nil = no tocar el del sistema.
///
/// Los auriculares Bluetooth (AirPods, Jabra…) pasan a modo «manos libres» al abrir su
/// micrófono: el audio se corta un instante, baja la calidad y el dictado se interrumpía.
enum MicrophoneChoice {
    static func choose(_ devices: [MicrophoneCandidate], defaultID: UInt32?,
                       mode: MicrophoneMode, preferredUID: String?) -> MicrophoneCandidate? {
        if mode == .system { return nil }
        if mode == .preferred, let preferredUID,
           let preferred = devices.first(where: { $0.uid == preferredUID }) { return preferred }
        if let current = devices.first(where: { $0.id == defaultID }), !current.isBluetooth { return nil }
        return devices
            .filter { !$0.isBluetooth && !$0.isVirtual }
            .enumerated()
            .min { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }?
            .element
    }

    private static func rank(_ device: MicrophoneCandidate) -> Int {
        device.isUSB ? 0 : device.isBuiltIn ? 1 : 2
    }
}

/// Lectura de los dispositivos de entrada con Core Audio.
enum AudioDevices {
    static func inputs() -> [MicrophoneCandidate] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap(candidate)
    }

    static func defaultInputID() -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr,
              id != 0 else { return nil }
        return id
    }

    /// Hace que este motor grabe de ese micrófono sin cambiar el del sistema.
    @discardableResult
    static func use(_ device: UInt32, in engine: AVAudioEngine) -> Bool {
        guard let unit = engine.inputNode.audioUnit else { return false }
        var id = AudioDeviceID(device)
        return AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                    &id, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr
    }

    private static func candidate(_ id: AudioDeviceID) -> MicrophoneCandidate? {
        guard inputChannels(id) > 0 else { return nil }
        let transport = uint32(id, kAudioDevicePropertyTransportType) ?? 0
        return MicrophoneCandidate(
            id: id,
            uid: string(id, kAudioDevicePropertyDeviceUID) ?? "\(id)",
            name: string(id, kAudioObjectPropertyName) ?? "Micrófono",
            isBluetooth: transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE,
            isUSB: transport == kAudioDeviceTransportTypeUSB,
            isBuiltIn: transport == kAudioDeviceTransportTypeBuiltIn,
            isVirtual: transport == kAudioDeviceTransportTypeVirtual || transport == kAudioDeviceTransportTypeAggregate)
    }

    private static func inputChannels(_ id: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                                 mScope: kAudioObjectPropertyScopeInput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, raw) == noErr else { return 0 }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func uint32(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func string(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, pointer)
        }
        guard status == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}
