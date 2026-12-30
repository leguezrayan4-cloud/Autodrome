import SwiftUI

/// AUTODROME's real main menu — not a provisional screen with a few
/// buttons. Lays out every planned section so future steps only have
/// to replace one tile's destination at a time.
struct MainMenuView: View {
    @State private var pendingSection: MenuSection?
    @State private var isSettingsPresented = false
    @State private var isDrivingPresented = false

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 18)]

    var body: some View {
        ZStack {
            backgroundLayer

            VStack(spacing: 28) {
                header

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(MenuSection.allCases) { section in
                            MenuTile(section: section) {
                                if section == .settings {
                                    isSettingsPresented = true
                                } else if section == .openWorld {
                                    isDrivingPresented = true
                                } else {
                                    pendingSection = section
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.bottom, 24)
                }
            }
            .padding(.top, 40)
        }
        .alert(item: $pendingSection) { section in
            Alert(
                title: Text(section.title),
                message: Text("Bientôt disponible — cette section sera construite à une prochaine étape."),
                dismissButton: .default(Text("OK"))
            )
        }
        .fullScreenCover(isPresented: $isSettingsPresented) {
            GameSettingsView()
        }
        .fullScreenCover(isPresented: $isDrivingPresented) {
            DrivingWorldEntryView()
        }
    }

    private var backgroundLayer: some View {
        LinearGradient(
            colors: [Color.black, Color(red: 0.08, green: 0.02, blue: 0.03)],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("AUTODROME")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .tracking(5)
                .foregroundColor(.white)
            Text("MENU PRINCIPAL")
                .font(.caption)
                .tracking(3)
                .foregroundColor(.white.opacity(0.4))
        }
    }
}
