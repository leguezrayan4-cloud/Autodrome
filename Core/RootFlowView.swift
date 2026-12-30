import SwiftUI

/// Root of the navigation flow.
///
/// For Step 1 it only ever shows the launch cinematic, then flips to
/// a temporary placeholder once the intro reports it has finished.
/// The placeholder exists purely so the hand-off can be tested end to
/// end; it is NOT the lobby and must be fully replaced when the lobby
/// step is built.
struct RootFlowView: View {
    @State private var stage: AppFlowStage = .launchCinematic

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch stage {
            case .launchCinematic:
                LaunchScreenView {
                    withAnimation(.easeInOut(duration: 0.6)) {
                        stage = .postLaunchPlaceholder
                    }
                }
                .transition(.opacity)

            case .postLaunchPlaceholder:
                PostLaunchPlaceholderView()
                    .transition(.opacity)
            }
        }
    }
}
