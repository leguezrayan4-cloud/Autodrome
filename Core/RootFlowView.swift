import SwiftUI

/// Root of the navigation flow: launch cinematic, then the real main
/// menu once the intro reports it has finished.
struct RootFlowView: View {
    @State private var stage: AppFlowStage = .launchCinematic

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch stage {
            case .launchCinematic:
                LaunchScreenView {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        stage = .mainMenu
                    }
                }
                .transition(.opacity)

            case .mainMenu:
                MainMenuView()
                    .transition(.opacity)
            }
        }
    }
}
