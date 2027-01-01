import SwiftUI
import UIKit
import ReplayKit

private let neonPurple = Color(red: 0.66, green: 0.33, blue: 0.97)
private let deepBg = Color(red: 0.02, green: 0.01, blue: 0.04)
private let cardBg = Color(red: 0.08, green: 0.06, blue: 0.12)

struct ContentView: View {
    @EnvironmentObject var store: ClipZoneStore
    @State private var tab = 0

    var body: some View {
        ZStack {
            deepBg.ignoresSafeArea()

            TabView(selection: $tab) {
                GamesView()
                    .tabItem { Label("Jogos", systemImage: "gamecontroller.fill") }
                    .tag(0)
                ClipTabView()
                    .tabItem { Label("Clipe", systemImage: "record.circle") }
                    .tag(1)
                EditorView()
                    .tabItem { Label("Editor", systemImage: "scissors") }
                    .tag(2)
                ImageQualityView()
                    .tabItem { Label("Imagem", systemImage: "circle.lefthalf.filled") }
                    .tag(3)
                BoosterView()
                    .tabItem { Label("Booster", systemImage: "bolt.fill") }
                    .tag(4)
                EngineView()
                    .tabItem { Label("Engine", systemImage: "gearshape.fill") }
                    .tag(5)
            }
            .tint(neonPurple)

            // Toast
            if let msg = store.toastMessage {
                VStack {
                    Spacer()
                    Text(msg)
                        .font(.footnote.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(cardBg.opacity(0.96), in: Capsule())
                        .overlay(Capsule().stroke(neonPurple.opacity(0.65), lineWidth: 1))
                        .shadow(color: neonPurple.opacity(0.35), radius: 12)
                        .padding(.bottom, 74)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

struct GamesView: View {
    @EnvironmentObject var store: ClipZoneStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Capa do app
                    Image("CoverBanner")
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 230)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(neonPurple.opacity(0.45), lineWidth: 1))
                        .shadow(color: neonPurple.opacity(0.28), radius: 16, y: 6)

                    // Telemetria rápida
                    HStack(spacing: 8) {
                        statCard("HZ", "\(UIScreen.main.maximumFramesPerSecond)Hz")
                        statCard("FPS", "\(store.activeGame.fps)")
                        statCard("TEMPO", "\(store.activeGame.clipDuration)s")
                        statCard("CODEC", store.codec)
                    }

                    // Lista de jogos
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Perfis por Jogo")
                            .font(.headline.bold())
                            .foregroundColor(.white)

                        ForEach(Array(store.games.enumerated()), id: \.element.id) { idx, game in
                            Button {
                                store.activeGameIndex = idx
                                store.syncToSharedDefaults()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(game.name).font(.subheadline.bold()).foregroundColor(.white)
                                        Text("\(game.resolution) • \(game.fps) FPS • \(game.clipDuration)s • Booster \(game.boosterLevel)")
                                            .font(.caption2)
                                            .foregroundColor(.gray)
                                    }
                                    Spacer()
                                    if idx == store.activeGameIndex {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(neonPurple)
                                    }
                                }
                                .padding(12)
                                .background(
                                    idx == store.activeGameIndex ? neonPurple.opacity(0.16) : cardBg,
                                    in: RoundedRectangle(cornerRadius: 14)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(idx == store.activeGameIndex ? neonPurple : Color.white.opacity(0.07), lineWidth: 1)
                                )
                            }
                        }
                    }
                    .padding(14)
                    .background(cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 18))

                    // Configurações rápidas do perfil ativo
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Perfil Ativo: \(store.activeGame.name)")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)

                        Picker("Resolução", selection: Binding(get: { store.activeGame.resolution }, set: { var g = store.activeGame; g.resolution = $0; store.activeGame = g })) {
                            Text("720p").tag("720p"); Text("1080p").tag("1080p"); Text("1440p").tag("1440p")
                        }
                        .pickerStyle(.segmented)

                        Picker("Duração", selection: Binding(get: { store.activeGame.clipDuration }, set: { var g = store.activeGame; g.clipDuration = $0; store.activeGame = g })) {
                            Text("15s").tag(15); Text("30s").tag(30); Text("45s").tag(45); Text("60s").tag(60)
                        }
                        .pickerStyle(.segmented)

                        Toggle("Tela Esticada no Export", isOn: Binding(get: { store.activeGame.stretchedExport }, set: { var g = store.activeGame; g.stretchedExport = $0; store.activeGame = g }))
                            .tint(neonPurple)
                        Toggle("Incluir Microfone", isOn: Binding(get: { store.activeGame.includeMic }, set: { var g = store.activeGame; g.includeMic = $0; store.activeGame = g }))
                            .tint(neonPurple)
                    }
                    .padding(14)
                    .background(cardBg, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 100)
            }
            .background(deepBg.ignoresSafeArea())
            .navigationTitle("iOS Clipper")
        }
    }

    private func statCard(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.system(size: 9, weight: .bold)).foregroundColor(.gray)
            Text(value).font(.system(size: 13, weight: .black)).foregroundColor(neonPurple)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(cardBg, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}

struct ClipTabView: View {
    @EnvironmentObject var store: ClipZoneStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Button {
                        store.saveInstantClip()
                    } label: {
                        ZStack {
                            Image("ClipPanel")
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                            Text("\(store.activeGame.clipDuration)s")
                                .font(.system(size: 26, weight: .black))
                                .foregroundColor(.white)
                                .shadow(color: neonPurple, radius: 12)
                                .offset(x: 108, y: 12)
                        }
                    }
                    .buttonStyle(.plain)

                    VStack(spacing: 10) {
                        if !store.hasBroadcastExtension {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.red)
                                Text("Este IPA foi instalado sem a extensão ReplayKit (ClipZone-ESign). Para gravar fora do app (no Free Fire), instale o ClipZone-Full.ipa ou assine mantendo PlugIns.")
                                    .font(.caption2.bold())
                                    .foregroundColor(.red)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                        } else {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(store.isBroadcastRunning ? Color.green : Color.orange)
                                    .frame(width: 10, height: 10)
                                Text(store.isBroadcastRunning ? "GRAVANDO FORA DO APP — Pode abrir o Free Fire!" : "GRAVADOR PARADO — Ative abaixo antes de abrir o jogo")
                                    .font(.caption2.bold())
                                    .foregroundColor(store.isBroadcastRunning ? .green : .orange)
                                Spacer()
                            }
                            .padding(10)
                            .background((store.isBroadcastRunning ? Color.green : Color.orange).opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                        }

                        ZStack {
                            HStack(spacing: 8) {
                                Image(systemName: store.isBroadcastRunning ? "record.circle.fill" : "dot.radiowaves.left.and.right")
                                Text(store.isBroadcastRunning ? "Gravador Ativo (Toque p/ Parar)" : "Ativar Gravador do iPhone (Grava Tudo)")
                                    .font(.subheadline.bold())
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(
                                LinearGradient(
                                    colors: store.isBroadcastRunning ? [Color.green, Color.teal] : [neonPurple, Color.purple],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                            .allowsHitTesting(false)

                            BroadcastPickerView()
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                        }
                        .frame(height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 14))

                        Text("Toque no botão acima → selecione 'ClipZone Gravador' → Iniciar Transmissão. Ele vai gravar Free Fire, WhatsApp e qualquer app! Depois aperte 2x Aumentar Volume (+) (ou Toque Atrás / AssistiveTouch) para salvar os últimos \(store.activeGame.clipDuration)s direto na Galeria sem abrir este app.")
                            .font(.caption2)
                            .foregroundColor(.gray)

                        Toggle("Som Interno do Jogo", isOn: $store.captureGameAudio).tint(neonPurple)
                        Toggle("Microfone (Minha Voz)", isOn: $store.captureMicAudio).tint(neonPurple)
                        Toggle("2x Volume (+) clipa em segundo plano", isOn: Binding(
                            get: { store.volumeDoubleTapEnabled },
                            set: { store.setVolumeDoubleTap(enabled: $0) }
                        )).tint(neonPurple)
                        Toggle("Aceitar Volume (-) também", isOn: Binding(
                            get: { store.acceptVolumeDownToo },
                            set: { store.setAcceptVolumeDownToo(enabled: $0) }
                        )).tint(neonPurple)

                        if !store.hasBroadcastExtension {
                            Button {
                                store.toggleRealScreenRecording()
                            } label: {
                                Label(
                                    store.isRecordingScreen ? "Parar Teste (Só Dentro do App)" : "Testar Gravador (Só Dentro do App)",
                                    systemImage: store.isRecordingScreen ? "stop.circle.fill" : "video.fill"
                                )
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.bordered)
                            .tint(store.isRecordingScreen ? .red : .gray)
                        }
                    }
                    .padding(14)
                    .background(cardBg, in: RoundedRectangle(cornerRadius: 18))

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Clipes Salvos (\(store.clips.count))")
                            .font(.headline.bold())
                        if store.clips.isEmpty {
                            Text("Nenhum clipe ainda. Ative o gravador e aperte 2x Aumentar Volume (+).")
                                .font(.caption)
                                .foregroundColor(.gray)
                        } else {
                            ForEach(store.clips) { c in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.title).font(.subheadline.bold())
                                    Text("\(c.duration)s • \(c.resolution) • \(c.fps)fps • \(c.audioLabel)")
                                        .font(.caption2)
                                        .foregroundColor(.gray)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                    .padding(14)
                    .background(cardBg, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 100)
            }
            .background(deepBg.ignoresSafeArea())
            .navigationTitle("Modo Clipe")
        }
    }
}

struct EditorView: View {
    @EnvironmentObject var store: ClipZoneStore
    @State private var ratio = "9:16"
    @State private var stretch = false
    @State private var caption = "HIGHLIGHT"

    var body: some View {
        NavigationStack {
            Form {
                Section("Proporção de Exportação") {
                    Picker("Formato", selection: $ratio) {
                        Text("9:16 TikTok").tag("9:16")
                        Text("16:9 YouTube").tag("16:9")
                        Text("1:1 Feed").tag("1:1")
                    }
                    .pickerStyle(.segmented)
                    Toggle("Aplicar Tela Esticada no Export", isOn: $stretch).tint(neonPurple)
                    TextField("Texto na tela", text: $caption)
                }
                Section {
                    Text("Pronto para exportar em \(ratio)\(stretch ? " com Tela Esticada" : "").")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(deepBg.ignoresSafeArea())
            .navigationTitle("Editor")
        }
    }
}

struct ImageQualityView: View {
    @EnvironmentObject var store: ClipZoneStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Image("CapaPreview")
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .saturation(store.saturation)
                        .brightness(store.brightness)
                        .contrast(store.contrast)
                        .hueRotation(.degrees(store.warmth))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(neonPurple.opacity(0.5), lineWidth: 1))

                    HStack(spacing: 6) {
                        presetBtn("Normal", id: "normal", sat: 1.0, bri: 0.0, con: 1.0, warm: 0)
                        presetBtn("Capa Verm.", id: "capa", sat: 1.65, bri: 0.08, con: 1.22, warm: 4)
                        presetBtn("Cinema", id: "cinema", sat: 1.3, bri: 0.02, con: 1.28, warm: -2)
                        presetBtn("Noite", id: "noite", sat: 1.25, bri: 0.16, con: 1.12, warm: 2)
                    }

                    VStack(spacing: 10) {
                        sliderRow("Saturação (Vermelho)", value: $store.saturation, range: 1.0...2.3)
                        sliderRow("Brilho", value: $store.brightness, range: -0.2...0.35)
                        sliderRow("Contraste", value: $store.contrast, range: 0.7...1.7)
                        sliderRow("Matiz Quente", value: $store.warmth, range: -15...15)
                    }
                    .padding(14)
                    .background(cardBg, in: RoundedRectangle(cornerRadius: 18))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Qualidade Máxima Sem Lag").font(.headline.bold())
                        Picker("Codec", selection: $store.codec) {
                            Text("HEVC H.265").tag("HEVC")
                            Text("H.264").tag("H264")
                        }
                        .pickerStyle(.segmented)
                        Picker("Bitrate", selection: $store.bitrateMbps) {
                            Text("8 Mbps").tag(8)
                            Text("12 Mbps").tag(12)
                            Text("18 Mbps").tag(18)
                            Text("24 Mbps").tag(24)
                        }
                        .pickerStyle(.segmented)
                        Toggle("Aceleração por Hardware", isOn: $store.hardwareAccel).tint(neonPurple)
                        Toggle("Buffer Zero-Lag", isOn: $store.zeroLagBuffer).tint(neonPurple)
                    }
                    .padding(14)
                    .background(cardBg, in: RoundedRectangle(cornerRadius: 18))
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 100)
            }
            .background(deepBg.ignoresSafeArea())
            .navigationTitle("Imagem & Qualidade")
        }
    }

    private func presetBtn(_ title: String, id: String, sat: Double, bri: Double, con: Double, warm: Double) -> some View {
        Button(title) {
            store.colorPreset = id
            store.saturation = sat
            store.brightness = bri
            store.contrast = con
            store.warmth = warm
        }
        .font(.caption2.bold())
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(store.colorPreset == id ? neonPurple.opacity(0.28) : cardBg, in: RoundedRectangle(cornerRadius: 10))
        .foregroundColor(store.colorPreset == id ? .white : .gray)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(store.colorPreset == id ? neonPurple : Color.white.opacity(0.08), lineWidth: 1))
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundColor(.gray)
            Slider(value: value, in: range).tint(neonPurple)
        }
    }
}

struct BoosterView: View {
    @EnvironmentObject var store: ClipZoneStore

    var body: some View {
        NavigationStack {
            List {
                Section("Hardware Real do iPhone") {
                    LabeledContent("Taxa da Tela", value: "\(UIScreen.main.maximumFramesPerSecond) Hz")
                    LabeledContent("Modo Pouca Energia", value: ProcessInfo.processInfo.isLowPowerModeEnabled ? "Ativo" : "Desativado")
                }
                Section("Apps Protegidos") {
                    ForEach($store.protectedApps) { $app in
                        Toggle(app.name, isOn: $app.isProtected).tint(neonPurple)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(deepBg.ignoresSafeArea())
            .navigationTitle("Booster")
        }
    }
}

struct EngineView: View {
    @EnvironmentObject var store: ClipZoneStore

    var body: some View {
        NavigationStack {
            List {
                Section("Atalho no Botão de Volume") {
                    Toggle("Apertar 2x Aumentar Volume (+) para Clipar", isOn: Binding(
                        get: { store.volumeDoubleTapEnabled },
                        set: { store.setVolumeDoubleTap(enabled: $0) }
                    ))
                    .tint(neonPurple)

                    Toggle("Aceitar também Diminuir Volume (-) 2x", isOn: Binding(
                        get: { store.acceptVolumeDownToo },
                        set: { store.setAcceptVolumeDownToo(enabled: $0) }
                    ))
                    .tint(neonPurple)

                    Text("Funciona dentro do app e em segundo plano no Free Fire. Se jogar com o volume no 100%, ative a opção de Diminuir Volume (-) ou deixe 1 ponto abaixo do máximo.")
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
                Section("Atalho Extra (100% Garantido Fora do App)") {
                    Text("Se o iOS suspender o app em jogos muito pesados, você ainda pode clipar sem sair do Free Fire usando Ajustes → Acessibilidade → Toque → Toque Atrás (ou AssistiveTouch) → Atalho \"Salvar Clipe (ClipZone)\".")
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
            }
            .scrollContentBackground(.hidden)
            .background(deepBg.ignoresSafeArea())
            .navigationTitle("Engine iOS")
        }
    }
}
