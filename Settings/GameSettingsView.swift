import SwiftUI

struct GameSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var graphicsQuality = GraphicsQualityPreference.current()

    var body: some View {
        NavigationStack {
            List {
                Section("Graphismes & Performance") {
                    Picker("Qualité du rendu", selection: $graphicsQuality) {
                        ForEach(GraphicsQualityPreference.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .onChange(of: graphicsQuality) { newValue in
                        newValue.save()
                    }
                }

                Section("Ressources du bundle") {
                    HStack {
                        Text("Modèles 3D USDZ détectés")
                        Spacer()
                        Text("\(VehicleResourceAvailability.availableVehicleModelCount) / \(VehicleCatalog.activeVehicles.count)")
                            .foregroundColor(VehicleResourceAvailability.availableVehicleModelCount > 0 ? .green : .orange)
                    }
                    HStack {
                        Text("Fichiers audio WAV détectés")
                        Spacer()
                        Text("\(VehicleResourceAvailability.availableAudioAssetCount) / 6")
                            .foregroundColor(VehicleResourceAvailability.availableAudioAssetCount > 0 ? .green : .orange)
                    }
                    Text("Les ressources externes (Resources/) ont été retirées volontairement pour alléger l'archive. Le jeu fonctionne proprement sans crash.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section("Apparence") {
                    NavigationLink {
                        AppearanceSettingsView()
                    } label: {
                        Label("Icône de l'application", systemImage: "app")
                    }
                }
            }
            .navigationTitle("Paramètres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fermer") {
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct AppearanceSettingsView: View {
    var body: some View {
        List {
            NavigationLink {
                AppIconGalleryView()
            } label: {
                Label("Icône de l'application", systemImage: "app")
            }
        }
        .navigationTitle("Apparence")
        .navigationBarTitleDisplayMode(.inline)
    }
}
