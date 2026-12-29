import SwiftUI
import ReplayKit

/// Abre o seletor oficial de Transmissão de Tela do iPhone (igual aos clipadores de iOS).
struct BroadcastPickerView: UIViewRepresentable {
    var preferredExtension: String = "com.clipzone.app.BroadcastExtension"

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        picker.preferredExtension = preferredExtension
        picker.showsMicrophoneButton = true
        for subview in picker.subviews {
            if let button = subview as? UIButton {
                button.setImage(nil, for: .normal)
                button.setImage(nil, for: .selected)
                button.backgroundColor = .clear
            }
        }
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = preferredExtension
    }
}
