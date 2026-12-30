import SwiftUI

struct DrivingWorldEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedVehicle: CarDefinition?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [.black, Color(red: 0.08, green: 0.02, blue: 0.03)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        Text("Choisis un véhicule")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 22)

                        ForEach(CarDefinition.signatureThree) { definition in
                            Button {
                                selectedVehicle = definition
                            } label: {
                                HStack(spacing: 16) {
                                    Image(systemName: "car.side.fill")
                                        .font(.system(size: 32))
                                        .foregroundStyle(.red)
                                        .frame(width: 54, height: 54)
                                        .background(
                                            .white.opacity(0.06),
                                            in: RoundedRectangle(cornerRadius: 12)
                                        )

                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(definition.displayName)
                                            .font(.headline)
                                            .foregroundStyle(.white)
                                        Text("Modèle disponible")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.55))
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.right")
                                        .foregroundStyle(.white.opacity(0.65))
                                }
                                .padding(16)
                                .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18)
                                        .stroke(.white.opacity(0.12), lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 22)
                            .accessibilityHint("Sélectionne explicitement ce véhicule pour la conduite.")
                        }

                        Text("La position de chaque véhicule est sauvegardée séparément.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.5))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                            .padding(.top, 8)
                    }
                    .padding(.vertical, 28)
                }
            }
            .navigationTitle("Conduite libre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Fermer") {
                        dismiss()
                    }
                }
            }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .fullScreenCover(item: $selectedVehicle) { definition in
                DrivingWorldView(definition: definition)
            }
            .alert("Erreur de conduite", isPresented: hasError) {
                Button("OK", role: .cancel) {
                    errorMessage = nil
                }
            } message: {
                Text(errorMessage ?? "Une erreur inconnue est survenue.")
            }
        }
    }

    private var hasError: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }
}

private struct DrivingWorldView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var controls = DrivingControls()
    @State private var errorMessage: String?

    let definition: CarDefinition

    var body: some View {
        ZStack {
            DrivingWorldSceneView(
                definition: definition,
                controls: controls,
                onError: { errorMessage = $0 }
            )
            .ignoresSafeArea()

            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                    .accessibilityLabel("Quitter la conduite")

                    Spacer()

                    Text(definition.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.5), in: Capsule())
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                Spacer()

                HStack(alignment: .bottom) {
                    HStack(spacing: 12) {
                        HoldControlButton(title: "Gauche", symbol: "arrow.left") { pressed in
                            if pressed {
                                controls.steering = -1
                            } else if controls.steering < 0 {
                                controls.steering = 0
                            }
                        }
                        HoldControlButton(title: "Droite", symbol: "arrow.right") { pressed in
                            if pressed {
                                controls.steering = 1
                            } else if controls.steering > 0 {
                                controls.steering = 0
                            }
                        }
                    }

                    Spacer()

                    HStack(alignment: .bottom, spacing: 12) {
                        HoldControlButton(title: "Frein", symbol: "stop.fill", prominent: false) {
                            controls.brake = $0
                        }
                        HoldControlButton(title: "Accélérer", symbol: "arrow.up", prominent: true) {
                            controls.throttle = $0
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
            }
        }
        .statusBarHidden(true)
        .alert("Sauvegarde ou chargement impossible", isPresented: hasError) {
            Button("OK", role: .cancel) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "Une erreur inconnue est survenue.")
        }
    }

    private var hasError: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }
}

private struct HoldControlButton: View {
    let title: String
    let symbol: String
    var prominent = false
    let onChange: (Bool) -> Void

    @GestureState private var isPressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: prominent ? 24 : 20, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: prominent ? 76 : 64, height: prominent ? 76 : 64)
            .background(
                prominent ? Color.red.opacity(0.86) : Color.black.opacity(0.58),
                in: Circle()
            )
            .overlay {
                Circle().stroke(.white.opacity(0.24), lineWidth: 1)
            }
            .scaleEffect(isPressed ? 0.94 : 1)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isPressed) { _, state, _ in
                        state = true
                    }
                    .onChanged { _ in
                        onChange(true)
                    }
                    .onEnded { _ in
                        onChange(false)
                    }
            )
            .accessibilityLabel(title)
    }
}
