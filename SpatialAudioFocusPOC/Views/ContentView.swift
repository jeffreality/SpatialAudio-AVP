import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appModel: AppModel
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace

    @State private var isBusy = false
    @State private var status = "Move around the room to hear each sphere come into focus."

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Spatial Audio Focus")
                .font(.extraLargeTitle)
                .bold()

            Text("A visionOS proof of concept with three world-locked spheres. Each sphere emits a looping mono sound. As you move, the nearest sphere blooms while the others recede.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                Label("Walk toward a sphere to hear its base and detail layers resolve.", systemImage: "waveform")
                Label("Turn around to find the rear sphere and test front/back localization.", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                Label("Replace the bundled placeholder WAV files with your own loops when you are ready.", systemImage: "music.note")
            }
            .font(.headline)

            HStack(spacing: 12) {
                Button {
                    Task { await toggleImmersiveSpace() }
                } label: {
                    Text(appModel.isImmersiveOpen ? "Close Demo" : "Open Demo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isBusy)

                Button("Reset") {
                    status = "Move around the room to hear each sphere come into focus."
                }
                .buttonStyle(.bordered)
                .disabled(isBusy)
            }

            Text(status)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 4)

            Spacer(minLength: 0)
        }
        .padding(28)
        .frame(minWidth: 480, minHeight: 320)
    }

    private func toggleImmersiveSpace() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        if appModel.isImmersiveOpen {
            await dismissImmersiveSpace()
            await MainActor.run {
                appModel.isImmersiveOpen = false
                status = "Immersive space closed."
            }
            return
        }

        let result = await openImmersiveSpace(id: AppModel.immersiveSpaceID)
        await MainActor.run {
            switch result {
            case .opened:
                appModel.isImmersiveOpen = true
                status = "Immersive space opened. Walk around to test the mix."
            case .userCancelled:
                status = "Opening the immersive space was cancelled."
            case .error:
                status = "The immersive space failed to open. Check logs and signing settings."
            @unknown default:
                status = "The immersive space returned an unexpected result."
            }
        }
    }
}
