import SwiftUI

@main
struct ClipZoneApp: App {
    @StateObject private var store = ClipZoneStore()
    @StateObject private var permissions = PermissionManager()

    var body: some Scene {
        WindowGroup {
            Group {
                if permissions.hasCompletedOnboarding {
                    ContentView()
                        .environmentObject(store)
                } else {
                    OnboardingPermissionsView(permissions: permissions)
                }
            }
            .preferredColorScheme(.dark)
        }
    }
}
