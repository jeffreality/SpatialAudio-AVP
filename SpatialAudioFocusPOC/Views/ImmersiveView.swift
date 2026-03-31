import SwiftUI
import RealityKit

struct ImmersiveView: View {
    @EnvironmentObject private var appModel: AppModel
    @State private var controller = AudioSceneController()

    var body: some View {
        RealityView { content in
            content.add(controller.root)
            await controller.prepareIfNeeded()
        }
        .task {
            await controller.startRuntime()
        }
        .onDisappear {
            controller.stopRuntime()
            appModel.isImmersiveOpen = false
        }
    }
}
