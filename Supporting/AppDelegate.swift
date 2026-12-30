import UIKit

/// Locks AUTODROME to landscape only, device-wide, from Step 1 onward.
/// (Remember to also set "Landscape Left" / "Landscape Right" as the
/// only checked orientations in the Xcode target's General tab, and
/// uncheck Portrait — see INSTRUCTIONS.md.)
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return .landscape
    }
}
