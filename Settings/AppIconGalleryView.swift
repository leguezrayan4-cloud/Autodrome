import SwiftUI
import UIKit

private struct AppIconOption: Identifiable {
    let number: Int
    let previewAssetName: String
    let alternateIconName: String?

    var id: Int { number }

    static let all: [AppIconOption] = [
        AppIconOption(number: 1, previewAssetName: "AppIconPreview01", alternateIconName: "AppIcon01"),
        AppIconOption(number: 2, previewAssetName: "AppIconPreview02", alternateIconName: "AppIcon02"),
        AppIconOption(number: 3, previewAssetName: "AppIconPreview03", alternateIconName: "AppIcon03"),
        AppIconOption(number: 4, previewAssetName: "AppIconPreview04", alternateIconName: "AppIcon04"),
        AppIconOption(number: 5, previewAssetName: "AppIconPreview05", alternateIconName: "AppIcon05"),
        AppIconOption(number: 6, previewAssetName: "AppIconPreview06", alternateIconName: "AppIcon06"),
        AppIconOption(number: 7, previewAssetName: "AppIconPreview07", alternateIconName: "AppIcon07"),
        AppIconOption(number: 8, previewAssetName: "AppIconPreview08", alternateIconName: "AppIcon08"),
        AppIconOption(number: 9, previewAssetName: "AppIconPreview09", alternateIconName: nil)
    ]
}

struct AppIconGalleryView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeAlternateIconName = UIApplication.shared.alternateIconName
    @State private var errorMessage: String?
    @State private var isChangingIcon = false

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 18),
        count: 3
    )

    var body: some View {
        GeometryReader { geometry in
            let iconSize = min(104, max(64, (geometry.size.height - 48) / 3.2))

            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(AppIconOption.all) { option in
                    Button {
                        select(option)
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(option.previewAssetName)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: iconSize, height: iconSize)
                                .clipShape(
                                    RoundedRectangle(
                                        cornerRadius: iconSize * 0.22,
                                        style: .continuous
                                    )
                                )

                            if isSelected(option) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.red)
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(Color.black.opacity(0.82)))
                            }
                        }
                        .frame(width: iconSize, height: iconSize)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isChangingIcon)
                    .accessibilityLabel("Icône \(option.number)")
                    .accessibilityAddTraits(isSelected(option) ? .isSelected : [])
                }
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(
            LinearGradient(
                colors: [.black, Color(red: 0.08, green: 0.02, blue: 0.03)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
        .navigationTitle("Icône de l'application")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refreshSelection)
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                refreshSelection()
            }
        }
        .alert("Impossible de changer l'icône", isPresented: hasError) {
            Button("OK", role: .cancel) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "Le système n'a pas appliqué cette icône.")
        }
    }

    private var hasError: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func isSelected(_ option: AppIconOption) -> Bool {
        guard let activeAlternateIconName else {
            return option.alternateIconName == nil
        }
        return option.alternateIconName == activeAlternateIconName
    }

    private func refreshSelection() {
        activeAlternateIconName = UIApplication.shared.alternateIconName
    }

    private func select(_ option: AppIconOption) {
        guard UIApplication.shared.supportsAlternateIcons else {
            errorMessage = "La sélection d'icône n'est pas prise en charge par cet appareil."
            return
        }

        guard activeAlternateIconName != option.alternateIconName else {
            refreshSelection()
            return
        }

        isChangingIcon = true
        UIApplication.shared.setAlternateIconName(option.alternateIconName) { error in
            DispatchQueue.main.async {
                let currentIconName = UIApplication.shared.alternateIconName
                activeAlternateIconName = currentIconName
                isChangingIcon = false

                if let error {
                    errorMessage = error.localizedDescription
                } else if currentIconName != option.alternateIconName {
                    errorMessage = "Le système n'a pas appliqué l'icône demandée."
                }
            }
        }
    }
}
