import SwiftUI
import UIKit
import ReplayKit

/// Detecta automaticamente o Bundle Identifier real da extensão `.appex` embutida
/// (funciona mesmo quando AltStore / SideStore / Sideloadly / ESign renomeiam o Bundle ID).
enum BroadcastExtensionHelper {
    static func resolvedExtensionBundleID() -> String? {
        guard let plugInsURL = Bundle.main.builtInPlugInsURL,
              let items = try? FileManager.default.contentsOfDirectory(at: plugInsURL, includingPropertiesForKeys: nil) else {
            return nil
        }
        for url in items where url.pathExtension == "appex" {
            if let bundle = Bundle(url: url),
               let id = bundle.bundleIdentifier,
               !id.isEmpty {
                return id
            }
        }
        return nil
    }
}

/// Container UIView que mantém o botão interno do RPSystemBroadcastPickerView
/// ocupando 100% da área clicável (evita o bug de ficar preso em 60x60 no canto).
final class FullSizeBroadcastPickerContainer: UIView {
    let picker: RPSystemBroadcastPickerView

    override init(frame: CGRect) {
        picker = RPSystemBroadcastPickerView(frame: frame)
        picker.showsMicrophoneButton = true
        picker.preferredExtension = BroadcastExtensionHelper.resolvedExtensionBundleID()
        super.init(frame: frame)
        backgroundColor = .clear
        addSubview(picker)
        configurePickerAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        picker.frame = bounds
        configurePickerAppearance()
    }

    private func configurePickerAppearance() {
        picker.backgroundColor = .clear
        for subview in picker.subviews {
            if let button = subview as? UIButton {
                button.frame = picker.bounds
                button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                button.setImage(nil, for: .normal)
                button.setImage(nil, for: .selected)
                button.setImage(nil, for: .highlighted)
                button.backgroundColor = .clear
                button.tintColor = .clear
                button.imageView?.isHidden = true
            }
        }
    }

    func updatePreferredExtension(_ fallback: String) {
        picker.preferredExtension = BroadcastExtensionHelper.resolvedExtensionBundleID() ?? fallback
    }
}

/// Abre o seletor oficial de Transmissão de Tela do iPhone (grava Free Fire, WhatsApp, qualquer app).
struct BroadcastPickerView: UIViewRepresentable {
    var preferredExtension: String = "com.clipzone.app.BroadcastExtension"

    func makeUIView(context: Context) -> FullSizeBroadcastPickerContainer {
        let container = FullSizeBroadcastPickerContainer(frame: .zero)
        container.updatePreferredExtension(preferredExtension)
        return container
    }

    func updateUIView(_ uiView: FullSizeBroadcastPickerContainer, context: Context) {
        uiView.updatePreferredExtension(preferredExtension)
    }
}
