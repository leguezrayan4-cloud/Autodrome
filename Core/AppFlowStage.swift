import Foundation

/// High-level stages of the player's experience in AUTODROME.
///
/// Future steps (garage, driving, open world) will add cases here
/// without requiring any change to how `RootFlowView` switches
/// between them — that's the whole point of centralizing this in one
/// enum.
enum AppFlowStage: Equatable {
    case launchCinematic
    case mainMenu
}
