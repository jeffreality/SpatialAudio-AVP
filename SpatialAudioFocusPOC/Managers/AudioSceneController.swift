import Foundation
import RealityKit
import UIKit
import simd

@MainActor
final class AudioSceneController {
    let root = Entity()

    private let listenerTracker = ListenerTracker()
    private var runtimeTask: Task<Void, Never>?
    private var didPrepare = false
    private var didPlaceOrbs = false
    private var elapsedTime: Float = 0

    private let sphereMesh = MeshResource.generateSphere(radius: 0.14)
    private let ringMaterial = UnlitMaterial(color: UIColor.white.withAlphaComponent(0.18))

    struct Orb {
        let name: String
        let sphere: ModelEntity
        let ring: ModelEntity
        let baseSource: Entity
        let detailSource: Entity
        let localOffset: SIMD3<Float>
        let phaseOffset: Float

        var worldAnchorPosition: SIMD3<Float> = .zero
        var baseController: AudioPlaybackController?
        var detailController: AudioPlaybackController?
        var smoothedBaseGain: Float = -16
        var smoothedDetailGain: Float = -80
        var smoothedFocus: Float = 0
    }

    private var orbs: [Orb] = []

    func prepareIfNeeded() async {
        guard !didPrepare else { return }
        didPrepare = true

        root.name = "Root"

        let orbSpecs: [(String, SIMD3<Float>, Float)] = [
            ("beacon", SIMD3<Float>(-0.72, 0.05, -1.10), 0.0),
            ("memory", SIMD3<Float>( 0.72, 0.10, -1.10), 1.9),
            ("discovery", SIMD3<Float>( 0.00, 0.08,  1.15), 3.8)
        ]

        for spec in orbSpecs {
            let orb = await makeOrb(named: spec.0, localOffset: spec.1, phaseOffset: spec.2)
            orbs.append(orb)
            root.addChild(orb.sphere)
        }
    }

    func startRuntime() async {
        guard runtimeTask == nil else { return }
        await prepareIfNeeded()
        await listenerTracker.startIfNeeded()

        runtimeTask = Task { [weak self] in
            guard let self else { return }

            let tickNanoseconds: UInt64 = 22_222_222 // ~45 Hz
            while !Task.isCancelled {
                await self.tick(deltaTime: 1.0 / 45.0)
                try? await Task.sleep(nanoseconds: tickNanoseconds)
            }
        }
    }

    func stopRuntime() {
        runtimeTask?.cancel()
        runtimeTask = nil
    }

    private func tick(deltaTime: Float) async {
        elapsedTime += deltaTime
        listenerTracker.update()

        if !didPlaceOrbs {
            let origin = listenerTracker.lastUpdateSucceeded ? listenerTracker.position : SIMD3<Float>(0, 1.5, 0)
            placeOrbs(around: origin)
            didPlaceOrbs = true
        }

        let listener = listenerTracker.lastUpdateSucceeded ? listenerTracker.position : SIMD3<Float>(0, 1.5, 0)

        var targetBaseGains = Array(repeating: Float(-18), count: orbs.count)
        var targetDetailGains = Array(repeating: Float(-80), count: orbs.count)

        var baseFocusValues = Array(repeating: Float(0), count: orbs.count)
        var detailFocusValues = Array(repeating: Float(0), count: orbs.count)

        var maxBaseFocus: Float = 0

        for index in orbs.indices {
            let sourcePosition = orbs[index].detailSource.position(relativeTo: nil)
            let distance = simd_distance(listener, sourcePosition)

            let baseFocus = baseFocus(for: distance)
            let detailFocus = detailFocus(for: distance)

            baseFocusValues[index] = baseFocus
            detailFocusValues[index] = detailFocus
            maxBaseFocus = max(maxBaseFocus, baseFocus)
        }

        for index in orbs.indices {
            let baseFocus = baseFocusValues[index]
            let detailFocus = detailFocusValues[index]
            let dominantGap = maxBaseFocus - baseFocus

            // Base = "I’m in this orb’s neighborhood"
            let baseTarget =
                lerp(-8, -1, baseFocus)
                - (detailFocus * 14)
                - (dominantGap * 2.0)

            // Detail = "I’m basically right up on the orb"
            let detailTarget: Float

            if detailFocus <= 0.001 {
                detailTarget = -80
            } else {
                detailTarget = lerp(-28, 0, powf(detailFocus, 1.35))
            }

            targetBaseGains[index] = min(baseTarget, 0)
            targetDetailGains[index] = min(detailTarget, 0)
        }

        for index in orbs.indices {
            orbs[index].smoothedBaseGain = damp(current: orbs[index].smoothedBaseGain, target: targetBaseGains[index], amount: 0.18)
            orbs[index].smoothedDetailGain = damp(current: orbs[index].smoothedDetailGain, target: targetDetailGains[index], amount: 0.14)
            orbs[index].smoothedFocus = damp(current: orbs[index].smoothedFocus, target: baseFocusValues[index], amount: 0.16)

            orbs[index].baseController?.gain = AudioPlaybackController.Decibel(min(Double(orbs[index].smoothedBaseGain), 0.0))
            orbs[index].detailController?.gain = AudioPlaybackController.Decibel(min(Double(orbs[index].smoothedDetailGain), 0.0))

            updateVisuals(for: index)
        }
    }

    private func placeOrbs(around listenerPosition: SIMD3<Float>) {
        for index in orbs.indices {
            let worldPosition = listenerPosition + orbs[index].localOffset
            orbs[index].worldAnchorPosition = worldPosition
            orbs[index].sphere.position = worldPosition
        }
    }
    
    private func updateVisuals(for index: Int) {
        let focus = orbs[index].smoothedFocus
        let anchor = orbs[index].worldAnchorPosition

        orbs[index].sphere.position = anchor

        // Stronger only when close.
        let nearWeight = focus * focus

        // About 1.4s far away, drifting toward ~1.0s when close,
        // with a little slow variation so it doesn't feel mechanical.
        let basePeriod = lerp(1.4, 1.0, nearWeight)
        let periodDrift = 0.12 * sin((elapsedTime * 0.33) + (orbs[index].phaseOffset * 0.7))
        let period = max(0.75, basePeriod + periodDrift)

        // Cycle from 0...1
        let cycle = ((elapsedTime / period) + (orbs[index].phaseOffset / (.pi * 2.0)))
            .truncatingRemainder(dividingBy: 1.0)

        // Quick swell, slower release.
        let pulse: Float
        if cycle < 0.32 {
            let t = cycle / 0.32
            pulse = 1.0 - pow(1.0 - t, 3.0)   // easeOutCubic
        } else {
            let t = (cycle - 0.32) / 0.68
            pulse = 0.5 + 0.5 * cos(t * .pi)  // smooth return from 1 -> 0
        }

        // Expanded size grows a little as you get closer.
        let expandedScale = lerp(1.0, 1.07, nearWeight)

        // Recommended visible pulse:
        // 0.958 = ~4.2% linear contraction
        // If you want TRUE 5% volume contraction, use 0.983 instead.
        let contractedRatio: Float = lerp(0.982, 0.948, nearWeight)

        let sphereScale = expandedScale * lerp(contractedRatio, 1.0, pulse)
        orbs[index].sphere.scale = SIMD3<Float>(repeating: sphereScale)

        // Keep the ring visually fixed even though it's a child.
        let ringCompensation = 1.0 / max(sphereScale, 0.0001)
        orbs[index].ring.scale = SIMD3<Float>(repeating: ringCompensation)

        var opacity = orbs[index].ring.components[OpacityComponent.self] ?? OpacityComponent(opacity: 0.22)
        opacity.opacity = 0.22
        orbs[index].ring.components.set(opacity)
    }

    private func makeOrb(named name: String, localOffset: SIMD3<Float>, phaseOffset: Float) async -> Orb {
        
        let innerColor: UIColor
        switch name {
        case "beacon":
            innerColor = UIColor(red: 0.34, green: 0.60, blue: 1.00, alpha: 1.0)
        case "discovery":
            innerColor = UIColor(red: 1.00, green: 0.36, blue: 0.32, alpha: 1.0)
        default:
            innerColor = .white
        }

        let innerMaterial = SimpleMaterial(
            color: innerColor,
            roughness: .float(name == "memory" ? 0.42 : 0.16),
            isMetallic: false
        )

        let sphere = ModelEntity(mesh: sphereMesh, materials: [innerMaterial])
        sphere.name = "\(name)_sphere"
        sphere.components.set(OpacityComponent(opacity: 1.0))

        let ring = ModelEntity(mesh: .generateSphere(radius: 0.18), materials: [ringMaterial])
        ring.name = "\(name)_ring"
        ring.components.set(OpacityComponent(opacity: 0.22))
        sphere.addChild(ring)

        let baseSource = Entity()
        baseSource.name = "\(name)_base_source"
        baseSource.components.set(
            SpatialAudioComponent(
                gain: 0,
                directLevel: 1,
                reverbLevel: 0.35,
                directivity: .beam(focus: 0),
                distanceAttenuation: .rolloff(factor: 0.6)
            )
        )
        sphere.addChild(baseSource)

        let detailSource = Entity()
        detailSource.name = "\(name)_detail_source"
        detailSource.components.set(
            SpatialAudioComponent(
                gain: 0,
                directLevel: 1,
                reverbLevel: 0.15,
                directivity: .beam(focus: 0.35),
                distanceAttenuation: .rolloff(factor: 3.0)
            )
        )
        sphere.addChild(detailSource)

        let config = AudioFileResource.Configuration(
            shouldLoop: true,
            shouldRandomizeStartTime: false
        )

        var baseController: AudioPlaybackController?
        var detailController: AudioPlaybackController?

        do {
            let resource = try await AudioFileResource(named: "\(name)_base", configuration: config)
            let controller = baseSource.playAudio(resource)
            controller.gain = AudioPlaybackController.Decibel(-16.0)
            baseController = controller
        } catch {
            print("Unable to load base audio for \(name): \(error)")
        }

        do {
            let resource = try await AudioFileResource(named: "\(name)_detail", configuration: config)
            let controller = detailSource.playAudio(resource)
            controller.gain = AudioPlaybackController.Decibel(-80.0)
            detailController = controller
        } catch {
            print("Unable to load detail audio for \(name): \(error)")
        }

        return Orb(
            name: name,
            sphere: sphere,
            ring: ring,
            baseSource: baseSource,
            detailSource: detailSource,
            localOffset: localOffset,
            phaseOffset: phaseOffset,
            worldAnchorPosition: .zero,
            baseController: baseController,
            detailController: detailController
        )
    }

    private func baseFocus(for distance: Float) -> Float {
        focus(for: distance, near: 0.55, far: 3.0)
    }

    private func detailFocus(for distance: Float) -> Float {
        focus(for: distance, near: 0.08, far: 0.55)
    }

    private func focus(for distance: Float, near: Float, far: Float) -> Float {
        let normalized = clamp((distance - near) / (far - near), min: 0, max: 1)
        let inverted = 1 - normalized
        return inverted * inverted * (3 - 2 * inverted)
    }

    private func damp(current: Float, target: Float, amount: Float) -> Float {
        current + ((target - current) * amount)
    }

    private func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + ((b - a) * t)
    }

    private func clamp(_ value: Float, min minValue: Float, max maxValue: Float) -> Float {
        Swift.max(minValue, Swift.min(maxValue, value))
    }
}
