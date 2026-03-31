import SwiftUI

final class AppModel: ObservableObject {
    static let immersiveSpaceID = "SpatialAudioFocusPOC.ImmersiveSpace"

    @Published var isImmersiveOpen = false
}
