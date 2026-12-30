import SwiftUI

@main
struct AutodromeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            RootFlowView()
                .statusBarHidden(true)
                .preferredColorScheme(.dark)
        }
    }
}
