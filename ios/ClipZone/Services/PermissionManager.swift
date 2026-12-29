import Foundation
import Photos
import AVFoundation
import UserNotifications

final class PermissionManager: ObservableObject {
    @Published var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: "iosclipper_onboarding_done") }
    }
    @Published var photosGranted = false
    @Published var micGranted = false
    @Published var notificationsGranted = false

    init() {
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "iosclipper_onboarding_done")
        refreshStatus()
    }

    func refreshStatus() {
        let pStatus = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        photosGranted = (pStatus == .authorized || pStatus == .limited)
        micGranted = (AVAudioSession.sharedInstance().recordPermission == .granted)
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.notificationsGranted = (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
            }
        }
    }

    func requestAll(completion: @escaping () -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] pStatus in
            DispatchQueue.main.async {
                self?.photosGranted = (pStatus == .authorized || pStatus == .limited)
            }
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async {
                    self?.micGranted = granted
                }
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { nGranted, _ in
                    DispatchQueue.main.async {
                        self?.notificationsGranted = nGranted
                        completion()
                    }
                }
            }
        }
    }
}
