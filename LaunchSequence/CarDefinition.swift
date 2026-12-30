import Foundation

/// AUTODROME's three signature vehicles.
///
/// Fixed, hardcoded, and never randomized: the same three cars appear
/// at every launch, in the same order, and the same `id` will be
/// reused later in the garage, dealerships, and anywhere else in the
/// game that needs to refer to "the GT", "the Spyder", etc.
///
/// ⚠️ ON LICENSING — IMPORTANT, PLEASE READ:
/// These are original, fictional designs, not reproductions of real
/// manufacturers' cars. I did not add real branded models (Ferrari,
/// Lamborghini, Porsche, etc.): a real car's shape and name are
/// protected intellectual property, and I'm not able to verify or
/// grant you a license to use a manufacturer's design in a commercial
/// app — that has to come from the manufacturer itself. I also have
/// no internet access in the environment I write code in, so I
/// physically cannot download or vet any third-party 3D asset for
/// you, free or paid.
///
/// What this means in practice:
/// - Today: three distinct, detailed ORIGINAL designs (see
///   `CarFactory`), built from SceneKit primitives — no placeholder
///   look, but no real-world trademark either.
/// - Later, if you want real licensed cars: buy or commission USDZ
///   models yourself (e.g. a marketplace like TurboSquid/CGTrader
///   with a commercial license, or a license from the manufacturer),
///   add the .usdz file to the Xcode project, and change only
///   `CarFactory.makeCar(style:)` to load it — see
///   `Resources/Models_USDZ_TODO/README.md`. Nothing else in the
///   codebase (camera, menu, garage later on) needs to know whether a
///   car is procedural or a loaded model.
struct CarDefinition: Identifiable, Equatable {
    let id: String
    let displayName: String
    let style: CarFactory.Style

    /// The fixed line-up, in display order. Never shuffled.
    static let signatureThree: [CarDefinition] = [
        CarDefinition(id: "vantis-gt", displayName: "Vantis GT", style: .gt),
        CarDefinition(id: "aurora-spyder", displayName: "Aurora Spyder", style: .roadster),
        CarDefinition(id: "brutus-450", displayName: "Brutus 450", style: .coupe)
    ]
}
