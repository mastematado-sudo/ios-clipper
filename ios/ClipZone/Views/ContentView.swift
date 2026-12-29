import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var store: ClipZoneStore
    @State private var tab = 0
    @State private var bubbleOffset = CGSize(width: 130, height: 220)
    @State private var dragStart = CGSize.zero
    @State private var isDragging = false
    @State private var showDrawer = false

    var body: some View {
        ZStack {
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
                BoosterView()
                    .tabItem { Label("Booster", systemImage: "bolt.fill") }
                    .tag(3)
                EngineView()
                    .tabItem { Label("Engine", systemImage: "gearshape.fill") }
                    .tag(4)
            }
            .tint(Color(red: 0.0, green: 0.83, blue: 1.0))

            if store.showFloatingBubble {
                GeometryReader { geo in
                    VStack(spacing: 8) {
                        if showDrawer {
                            HStack(spacing: 10) {
                                Button("● Clipar") {
                                    store.saveInstantClip()
                                    showDrawer = false
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.cyan)
                                Button(store.captureMicAudio ? "Mic ON" : "Mic OFF") {
                                    store.captureMicAudio.toggle()
                                    store.syncToSharedDefaults()
                                }
                                .buttonStyle(.bordered)
                            }
                            .font(.caption.bold())
                            .padding(10)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                        }

                        Button {
                            withAnimation(.spring()) { showDrawer.toggle() }
                        } label: {
                            VStack(spacing: 2) {
                                Circle().fill(Color.red).frame(width: 8, height: 8)
                                Text("\(store.activeGame.clipDuration)s")
                                    .font(.system(size: 11, weight: .black))
                            }
                            .foregroundColor(.black)
                            .frame(width: store.hudSize, height: store.hudSize)
                            .background(
                                LinearGradient(colors: [.cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: Circle()
                            )
                            .shadow(color: .cyan.opacity(0.45), radius: 10)
                            .opacity(store.hudOpacity)
                        }
                    }
                    .position(
                        x: max(40, min(geo.size.width - 40, geo.size.width / 2 + bubbleOffset.width)),
                        y: max(90, min(geo.size.height - 110, geo.size.height / 2 + bubbleOffset.height))
                    )
                    .gesture(
                        DragGesture(minimumDistance: 5)
                            .onChanged { value in
                                if !isDragging { isDragging = true; dragStart = bubbleOffset }
                                bubbleOffset = CGSize(
                                    width: dragStart.width + value.translation.width,
                                    height: dragStart.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                isDragging = false
                                if store.hudSnap {
                                    let edgeX: CGFloat = bubbleOffset.width < 0 ? -(geo.size.width / 2 - 42) : (geo.size.width / 2 - 42)
                                    withAnimation(.spring()) { bubbleOffset.width = edgeX }
                                }
                            }
                    )
                }
            }
        }
    }
}

struct GamesView: View {
    @EnvironmentObject var store: ClipZoneStore

    var body: some View {
        NavigationStack {
            List {
                Section("Perfis Individuais por Jogo") {
                    ForEach(Array(store.games.enumerated()), id: \.element.id) { idx, game in
                        Button {
                            store.activeGameIndex = idx
                            store.syncToSharedDefaults()
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(game.name).bold().foregroundColor(.primary)
                                    Text("\(game.resolution) • \(game.fps) FPS • \(game.clipDuration)s • \(game.boosterLevel)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if idx == store.activeGameIndex {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(.cyan)
                                }
                            }
                        }
                    }
                }

                Section("Perfil Ativo: \(store.activeGame.name)") {
                    Picker("Resolução", selection: Binding(get: { store.activeGame.resolution }, set: { var g = store.activeGame; g.resolution = $0; store.activeGame = g })) {
                        Text("720p").tag("720p"); Text("1080p").tag("1080p"); Text("1440p").tag("1440p")
                    }
                    Picker("FPS", selection: Binding(get: { store.activeGame.fps }, set: { var g = store.activeGame; g.fps = $0; store.activeGame = g })) {
                        Text("30 FPS").tag(30); Text("60 FPS").tag(60); Text("120 FPS").tag(120)
                    }
                    Toggle("Tela Esticada no Export", isOn: Binding(get: { store.activeGame.stretchedExport }, set: { var g = store.activeGame; g.stretchedExport = $0; store.activeGame = g }))
                    Toggle("Incluir Microfone", isOn: Binding(get: { store.activeGame.includeMic }, set: { var g = store.activeGame; g.includeMic = $0; store.activeGame = g }))
                }
            }
            .navigationTitle("ClipZone")
        }
    }
}

struct ClipTabView: View {
    @EnvironmentObject var store: ClipZoneStore
    var body: some View {
        NavigationStack {
            List {
                Section("Modo Clipe Retroativo") {
                    Text("Buffer armado para \(store.activeGame.clipDuration)s em \(store.activeGame.resolution) / \(store.activeGame.fps) FPS.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Button("● Salvar Últimos \(store.activeGame.clipDuration)s") {
                        store.saveInstantClip()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                }
                Section("Áudio") {
                    Toggle("Som Interno do Jogo", isOn: $store.captureGameAudio)
                    Toggle("Microfone (Minha Voz)", isOn: $store.captureMicAudio)
                }
                Section("Clipes Salvos (\(store.clips.count))") {
                    if store.clips.isEmpty {
                        Text("Nenhum clipe ainda.").foregroundColor(.secondary).font(.footnote)
                    } else {
                        ForEach(store.clips) { c in
                            VStack(alignment: .leading) {
                                Text(c.title).bold()
                                Text("\(c.duration)s • \(c.resolution) • \(c.fps)fps • \(c.audioLabel)").font(.caption2).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Modo Clipe")
        }
    }
}

struct EditorView: View {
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
                    Toggle("Aplicar Tela Esticada no Export", isOn: $stretch)
                    TextField("Texto na tela", text: $caption)
                }
                Section {
                    Text("Editor pronto para exportar em \(ratio)\(stretch ? " com Tela Esticada" : "").")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Editor")
        }
    }
}

struct BoosterView: View {
    @EnvironmentObject var store: ClipZoneStore
    var body: some View {
        NavigationStack {
            List {
                Section("Hardware (Real)") {
                    LabeledContent("Taxa da Tela", value: "\(UIScreen.main.maximumFramesPerSecond) Hz")
                    LabeledContent("Modo Pouca Energia", value: ProcessInfo.processInfo.isLowPowerModeEnabled ? "Ativo" : "Desativado")
                }
                Section("Apps Protegidos") {
                    ForEach($store.protectedApps) { $app in
                        Toggle(app.name, isOn: $app.isProtected)
                    }
                }
            }
            .navigationTitle("Game Booster")
        }
    }
}

struct EngineView: View {
    @EnvironmentObject var store: ClipZoneStore
    var body: some View {
        NavigationStack {
            List {
                Section("Ativação iOS (Sem Root / Sem PC)") {
                    Text("1. Ative a extensão ReplayKit do ClipZone para manter o buffer retroativo.")
                        .font(.caption)
                    Text("2. Vincule o atalho 'Salvar Clipe (ClipZone)' ao AssistiveTouch, Toque Atrás ou Botão de Ação.")
                        .font(.caption)
                }
                Section("Painel Flutuante (HUD)") {
                    Toggle("Mostrar Bolha HUD", isOn: $store.showFloatingBubble)
                    Toggle("Grudar nas bordas (Snap)", isOn: $store.hudSnap)
                    Slider(value: $store.hudSize, in: 46...80).tint(.cyan)
                    Slider(value: $store.hudOpacity, in: 0.4...1.0).tint(.cyan)
                }
            }
            .navigationTitle("Engine iOS")
        }
    }
}
