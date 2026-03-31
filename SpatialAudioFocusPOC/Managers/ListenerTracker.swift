import Foundation
import ARKit
import QuartzCore
import simd

@MainActor
final class ListenerTracker {
    private let session = ARKitSession()
    private let worldTracking = WorldTrackingProvider()

    private(set) var deviceTransform: simd_float4x4 = matrix_identity_float4x4
    private(set) var isRunning = false
    private(set) var lastUpdateSucceeded = false

    func startIfNeeded() async {
        guard !isRunning else { return }
        guard WorldTrackingProvider.isSupported else {
            print("WorldTrackingProvider is not supported on this device.")
            return
        }

        do {
            try await session.run([worldTracking])
            isRunning = true
        } catch {
            print("Failed to start ARKitSession with WorldTrackingProvider: \(error)")
        }
    }

    func update() {
        guard isRunning else {
            lastUpdateSucceeded = false
            return
        }

        guard let deviceAnchor = worldTracking.queryDeviceAnchor(atTimestamp: CACurrentMediaTime()) else {
            lastUpdateSucceeded = false
            return
        }

        deviceTransform = deviceAnchor.originFromAnchorTransform
        lastUpdateSucceeded = true
    }

    var position: SIMD3<Float> {
        let translation = deviceTransform.columns.3
        return SIMD3<Float>(translation.x, translation.y, translation.z)
    }
}
