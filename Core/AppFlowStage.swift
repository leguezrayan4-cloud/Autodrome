import Foundation

/// High-level stages of the player's experience in AUTODROME.
///
/// Only the stages needed for Step 1 exist today. Future steps
/// (lobby, garage, driving, open world) will add cases here without
/// requiring any change to how `RootFlowView` switches between them —
/// that's the whole point of centralizing this in one enum.
enum AppFlowStage: Equatable {
    case launchCinematic
    case postLaunchPlaceholder   // temporary, see PostLaunchPlaceholderView
}
