import SwiftUI

@main
struct ClipZoneApp: App {
    @StateObject private var store = ClipZoneStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
