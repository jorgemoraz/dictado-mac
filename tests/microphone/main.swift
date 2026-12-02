import Foundation
nonisolated(unsafe) var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    if got == want { print("OK  \(name)") } else { failures += 1; print("FALLO \(name)\n  obtenido: \(got)\n  esperado: \(want)") }
}
func mic(_ id: UInt32, _ name: String, bt: Bool = false, usb: Bool = false, builtIn: Bool = false, virtual: Bool = false) -> MicrophoneCandidate {
    MicrophoneCandidate(id: id, uid: "uid-\(id)", name: name, isBluetooth: bt, isUSB: usb, isBuiltIn: builtIn, isVirtual: virtual)
}
let jabra = mic(1, "Jabra Elite 85h", bt: true)
let hyperx = mic(2, "HyperX DuoCast", usb: true)
let builtin = mic(3, "Micrófono del MacBook Pro", builtIn: true)
let zoom = mic(4, "ZoomAudioDevice", virtual: true)
let monitor = mic(5, "LG ULTRAWIDE")

check(MicrophoneChoice.choose([jabra, hyperx, builtin], defaultID: 1, mode: .automatic, preferredUID: nil), hyperx, "Bluetooth por defecto: se usa el USB")
check(MicrophoneChoice.choose([jabra, builtin, zoom], defaultID: 1, mode: .automatic, preferredUID: nil), builtin, "sin USB: el integrado, nunca el virtual")
check(MicrophoneChoice.choose([jabra, monitor], defaultID: 1, mode: .automatic, preferredUID: nil), monitor, "cualquier otro antes que Bluetooth")
check(MicrophoneChoice.choose([jabra, zoom], defaultID: 1, mode: .automatic, preferredUID: nil), nil, "solo Bluetooth: se respeta el del sistema")
check(MicrophoneChoice.choose([jabra, hyperx, builtin], defaultID: 3, mode: .automatic, preferredUID: nil), nil, "si el del sistema no es Bluetooth, no se toca")
check(MicrophoneChoice.choose([jabra, hyperx], defaultID: 1, mode: .system, preferredUID: nil), nil, "modo sistema: no se toca")
check(MicrophoneChoice.choose([jabra, hyperx, builtin], defaultID: 3, mode: .preferred, preferredUID: "uid-2"), hyperx, "preferido conectado")
check(MicrophoneChoice.choose([jabra, builtin], defaultID: 1, mode: .preferred, preferredUID: "uid-2"), builtin, "preferido desconectado: como automático")
check(MicrophoneChoice.choose([jabra, hyperx], defaultID: 2, mode: .preferred, preferredUID: "uid-1"), jabra, "si eliges Bluetooth a propósito, se respeta")

print(failures == 0 ? "TODAS LAS PRUEBAS OK" : "PRUEBAS FALLIDAS: \(failures)")
exit(failures == 0 ? 0 : 1)
