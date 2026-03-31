import SwiftUI

@main
struct SpatialAudioFocusPOCApp: App {
    @StateObject private var appModel = AppModel()
    @State private var immersionStyle: ImmersionStyle = .mixed

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appModel)
        }

        ImmersiveSpace(id: AppModel.immersiveSpaceID) {
            ImmersiveView()
                .environmentObject(appModel)
        }
        .immersionStyle(selection: $immersionStyle, in: .mixed)
    }
}
