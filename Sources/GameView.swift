import SwiftUI
import SceneKit
import UIKit

// MARK: - Shared Game State

final class GameState: ObservableObject {
    @Published var speedKMH: Int = 0
    @Published var isAirborne: Bool = false

    // Direct input flags read by the SceneKit render loop (avoids unnecessary SwiftUI re-renders)
    var steerLeft: Bool = false
    var steerRight: Bool = false
    var throttle: Bool = false
    var brake: Bool = false
    var needsReset: Bool = false
}

// MARK: - Main SwiftUI View & HUD

struct GameView: View {
    @StateObject private var gameState = GameState()

    var body: some View {
        ZStack {
            // 3D SceneKit Viewport
            MotoSceneView(gameState: gameState)
                .ignoresSafeArea()

            // HUD + Multi-Touch Controls Overlay
            VStack {
                topHUD
                Spacer()
                bottomControls
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
        }
        .background(Color.black)
        .persistentSystemOverlays(.hidden)
    }

    private var topHUD: some View {
        HStack(alignment: .top) {
            // Speedometer Cluster
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(gameState.speedKMH)")
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("KM/H")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.cyan)
                }

                // Speed / RPM Bar
                GeometryReader { geo in
                    let ratio = min(CGFloat(gameState.speedKMH) / 260.0, 1.0)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.18))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.cyan, .yellow, .red],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * ratio)
                    }
                }
                .frame(width: 170, height: 8)

                if gameState.isAirborne {
                    Text("AIRBORNE")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.yellow)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.yellow.opacity(0.2), in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )

            Spacer()

            // Reset Bike Button
            Button {
                gameState.needsReset = true
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 1))
            }
        }
    }

    private var bottomControls: some View {
        HStack(alignment: .bottom) {
            // Left / Right Steering
            HStack(spacing: 16) {
                HoldControlButton(
                    icon: "chevron.left",
                    label: "LEFT",
                    accent: .cyan,
                    width: 82,
                    height: 76
                ) { pressed in
                    gameState.steerLeft = pressed
                }

                HoldControlButton(
                    icon: "chevron.right",
                    label: "RIGHT",
                    accent: .cyan,
                    width: 82,
                    height: 76
                ) { pressed in
                    gameState.steerRight = pressed
                }
            }

            Spacer()

            // Brake / Throttle
            HStack(spacing: 16) {
                HoldControlButton(
                    icon: "octagon.fill",
                    label: "BRAKE",
                    accent: .red,
                    width: 78,
                    height: 76
                ) { pressed in
                    gameState.brake = pressed
                }

                HoldControlButton(
                    icon: "flame.fill",
                    label: "GAS",
                    accent: .green,
                    width: 92,
                    height: 92
                ) { pressed in
                    gameState.throttle = pressed
                }
            }
        }
    }
}

// MARK: - Multi-Touch Hold Button

struct HoldControlButton: View {
    let icon: String
    let label: String
    let accent: Color
    let width: CGFloat
    let height: CGFloat
    let onChanged: (Bool) -> Void

    @State private var isPressed = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .bold))
            Text(label)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(isPressed ? .black : .white)
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(isPressed ? accent : Color.black.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isPressed ? accent : Color.white.opacity(0.25), lineWidth: 2)
        )
        .scaleEffect(isPressed ? 0.94 : 1.0)
        .animation(.easeOut(duration: 0.08), value: isPressed)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        isPressed = true
                        onChanged(true)
                    }
                }
                .onEnded { _ in
                    isPressed = false
                    onChanged(false)
                }
        )
    }
}

// MARK: - SceneKit UIViewRepresentable

struct MotoSceneView: UIViewRepresentable {
    let gameState: GameState

    func makeCoordinator() -> MotoGameController {
        MotoGameController(gameState: gameState)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = context.coordinator.scene
        scnView.delegate = context.coordinator
        scnView.isPlaying = true
        scnView.rendersContinuously = true
        scnView.antialiasingMode = .multisampling4X
        scnView.preferredFramesPerSecond = 60
        scnView.allowsCameraControl = false
        scnView.showsStatistics = false
        scnView.backgroundColor = .black
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}
}

// MARK: - Physics & Collision Primitives

private struct BoxCollider {
    let minX: Float
    let maxX: Float
    let minZ: Float
    let maxZ: Float
}

private struct RampZone {
    let centerX: Float
    let centerZ: Float
    let width: Float
    let length: Float
    let height: Float
    let yaw: Float

    /// Returns the ramp surface elevation if (x, z) is on the ramp, or nil if outside.
    func heightAt(x: Float, z: Float) -> (y: Float, slopePitch: Float)? {
        let dx = x - centerX
        let dz = z - centerZ
        let cosY = cos(-yaw)
        let sinY = sin(-yaw)

        // Transform world point into ramp local space
        let lx = dx * cosY + dz * sinY
        let lz = -dx * sinY + dz * cosY

        let halfW = width * 0.5
        let halfL = length * 0.5

        guard abs(lx) <= halfW, abs(lz) <= halfL else { return nil }

        // Local +halfL is bottom (y = 0), local -halfL is top lip (y = height)
        let progress = (-lz + halfL) / length
        let surfaceY = max(0, min(height, progress * height))
        let pitch = atan2(height, length)
        return (surfaceY, pitch)
    }
}

// MARK: - Procedural PBR Texture Factory

private enum ProceduralTextures {
    static func asphalt() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(white: 0.14, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            // Deterministic aggregate grain
            var seed: UInt64 = 42069
            func rand() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }

            for _ in 0..<7500 {
                let x = rand() * size.width
                let y = rand() * size.height
                let shade = 0.09 + rand() * 0.13
                let speck = 1.0 + rand() * 2.2
                cg.setFillColor(UIColor(white: shade, alpha: 0.85).cgColor)
                cg.fill(CGRect(x: x, y: y, width: speck, height: speck))
            }

            // Subtle expansion joint grid
            cg.setStrokeColor(UIColor(white: 0.08, alpha: 0.5).cgColor)
            cg.setLineWidth(2)
            cg.stroke(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        }
    }

    static func skyEnvironment() -> UIImage {
        let size = CGSize(width: 512, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor(red: 0.05, green: 0.12, blue: 0.28, alpha: 1).cgColor, // Zenith
                UIColor(red: 0.18, green: 0.42, blue: 0.72, alpha: 1).cgColor, // Mid-sky
                UIColor(red: 0.98, green: 0.68, blue: 0.44, alpha: 1).cgColor, // Golden horizon
                UIColor(red: 0.16, green: 0.15, blue: 0.18, alpha: 1).cgColor  // Ground bounce
            ] as CFArray
            let locations: [CGFloat] = [0.0, 0.42, 0.52, 1.0]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locations) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
        }
    }

    static func buildingFacade(base: UIColor, windowGlow: UIColor) -> UIImage {
        let size = CGSize(width: 256, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(base.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            let cols = 6
            let rows = 14
            let padX: CGFloat = 10
            let padY: CGFloat = 10
            let w = (size.width - padX * CGFloat(cols + 1)) / CGFloat(cols)
            let h = (size.height - padY * CGFloat(rows + 1)) / CGFloat(rows)

            for r in 0..<rows {
                for c in 0..<cols {
                    let isLit = ((r * 7 + c * 13) % 5) != 0
                    let rect = CGRect(
                        x: padX + CGFloat(c) * (w + padX),
                        y: padY + CGFloat(r) * (h + padY),
                        width: w,
                        height: h
                    )
                    cg.setFillColor((isLit ? windowGlow : UIColor(white: 0.08, alpha: 1)).cgColor)
                    cg.fill(rect)
                }
            }
        }
    }
}

// MARK: - Core Game Engine & Scene Builder

final class MotoGameController: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    private let gameState: GameState

    // Bike Nodes
    private let bikeRoot = SCNNode()
    private let leanNode = SCNNode()
    private let frontForkPivot = SCNNode()
    private let frontWheelSpinNode = SCNNode()
    private let rearWheelSpinNode = SCNNode()
    private var brakeLightMaterial = SCNMaterial()

    // Camera & Dynamic Sun
    private let cameraNode = SCNNode()
    private let sunLightNode = SCNNode()

    // World Colliders & Ramps
    private var colliders: [BoxCollider] = []
    private var ramps: [RampZone] = []

    // Bike Physics State
    private var position = SIMD3<Float>(0, 0, 55)
    private var verticalVelocity: Float = 0
    private var speed: Float = 0               // meters per second
    private var heading: Float = 0             // radians (0 = -Z)
    private var leanAngle: Float = 0           // radians
    private var pitchAngle: Float = 0          // radians
    private var steerVisualAngle: Float = 0
    private var wheelRotation: Float = 0
    private var isGrounded: Bool = true

    // Timing
    private var lastUpdateTime: TimeInterval = 0
    private var lastHUDUpdateTime: TimeInterval = 0

    // Tuning Constants
    private let maxForwardSpeed: Float = 72.0  // ~259 KM/H
    private let maxReverseSpeed: Float = -8.0
    private let acceleration: Float = 28.0
    private let brakeForce: Float = 48.0
    private let drag: Float = 6.5
    private let gravity: Float = -24.0
    private let maxLeanAngle: Float = 0.74     // ~42 degrees
    private let wheelRadius: Float = 0.34
    private let bikeCollisionRadius: Float = 1.05
    private let mapHalfExtent: Float = 116.0

    init(gameState: GameState) {
        self.gameState = gameState
        super.init()
        setupEnvironmentAndLighting()
        buildWorld()
        buildSportbike()
        setupCamera()
        resetBike()
    }

    // MARK: - HDR Lighting & Skybox

    private func setupEnvironmentAndLighting() {
        let skyTex = ProceduralTextures.skyEnvironment()
        scene.background.contents = skyTex
        scene.lightingEnvironment.contents = skyTex
        scene.lightingEnvironment.intensity = 1.15

        // Directional Sun with Real-Time Shadows
        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 1750
        sun.color = UIColor(red: 1.0, green: 0.94, blue: 0.85, alpha: 1.0)
        sun.castsShadow = true
        sun.shadowMode = .deferred
        sun.shadowColor = UIColor.black.withAlphaComponent(0.55)
        sun.shadowRadius = 2.5
        sun.shadowSampleCount = 8
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.automaticallyAdjustsShadowProjection = false
        sun.orthographicScale = 58
        sun.zNear = 1
        sun.zFar = 180

        sunLightNode.light = sun
        sunLightNode.eulerAngles = SCNVector3(-Float.pi / 3.2, Float.pi / 4.5, 0)
        scene.rootNode.addChildNode(sunLightNode)

        // Subtle Cool Fill Light
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 220
        ambient.color = UIColor(red: 0.55, green: 0.72, blue: 1.0, alpha: 1.0)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
    }

    // MARK: - Procedural Camera (HDR + Bloom)

    private func setupCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 64
        camera.zNear = 0.2
        camera.zFar = 500
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = true
        camera.exposureOffset = 0.1
        camera.bloomIntensity = 0.45
        camera.bloomThreshold = 0.85
        camera.bloomBlurRadius = 6.0

        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 3.0, 62)
        scene.rootNode.addChildNode(cameraNode)
    }

    // MARK: - Procedural Low-Poly Sportbike

    private func buildSportbike() {
        bikeRoot.addChildNode(leanNode)
        scene.rootNode.addChildNode(bikeRoot)

        // PBR Materials
        let redPaint = pbrMaterial(color: UIColor(red: 0.88, green: 0.08, blue: 0.14, alpha: 1), metalness: 0.65, roughness: 0.18)
        let darkCarbon = pbrMaterial(color: UIColor(white: 0.10, alpha: 1), metalness: 0.25, roughness: 0.42)
        let alloyMetal = pbrMaterial(color: UIColor(white: 0.78, alpha: 1), metalness: 0.92, roughness: 0.22)
        let goldFork = pbrMaterial(color: UIColor(red: 0.86, green: 0.68, blue: 0.22, alpha: 1), metalness: 0.90, roughness: 0.20)
        let whiteStripe = pbrMaterial(color: .white, metalness: 0.2, roughness: 0.25)

        let windscreenMat = pbrMaterial(color: UIColor(red: 0.05, green: 0.08, blue: 0.14, alpha: 0.72), metalness: 0.1, roughness: 0.08)
        windscreenMat.transparency = 0.72

        let headlightMat = pbrMaterial(color: .white, metalness: 0.1, roughness: 0.1)
        headlightMat.emission.contents = UIColor(red: 0.9, green: 0.97, blue: 1.0, alpha: 1)

        brakeLightMaterial = pbrMaterial(color: UIColor(red: 0.6, green: 0.0, blue: 0.0, alpha: 1), metalness: 0.1, roughness: 0.2)
        brakeLightMaterial.emission.contents = UIColor(red: 0.55, green: 0.02, blue: 0.02, alpha: 1)

        // Core Chassis / Engine Block
        let engine = SCNNode(geometry: SCNBox(width: 0.42, height: 0.44, length: 0.95, chamferRadius: 0.04))
        engine.geometry?.materials = [darkCarbon]
        engine.position = SCNVector3(0, 0.56, 0.02)
        leanNode.addChildNode(engine)

        // Lower Belly Pan (Aerodynamic)
        let belly = SCNNode(geometry: SCNBox(width: 0.44, height: 0.24, length: 1.15, chamferRadius: 0.06))
        belly.geometry?.materials = [darkCarbon]
        belly.position = SCNVector3(0, 0.34, -0.04)
        leanNode.addChildNode(belly)

        // Sculpted Side Fairings
        let fairing = SCNNode(geometry: SCNBox(width: 0.50, height: 0.38, length: 0.85, chamferRadius: 0.08))
        fairing.geometry?.materials = [redPaint]
        fairing.position = SCNVector3(0, 0.68, -0.34)
        fairing.eulerAngles.x = 0.14
        leanNode.addChildNode(fairing)

        // Aggressive Nose Cowl
        let nose = SCNNode(geometry: SCNBox(width: 0.44, height: 0.28, length: 0.56, chamferRadius: 0.07))
        nose.geometry?.materials = [redPaint]
        nose.position = SCNVector3(0, 0.84, -0.78)
        nose.eulerAngles.x = 0.34
        leanNode.addChildNode(nose)

        // Racing Stripe on Nose
        let stripe = SCNNode(geometry: SCNBox(width: 0.10, height: 0.02, length: 0.52, chamferRadius: 0.01))
        stripe.geometry?.materials = [whiteStripe]
        stripe.position = SCNVector3(0, 0.98, -0.75)
        stripe.eulerAngles.x = 0.34
        leanNode.addChildNode(stripe)

        // Windscreen
        let screen = SCNNode(geometry: SCNBox(width: 0.36, height: 0.04, length: 0.44, chamferRadius: 0.02))
        screen.geometry?.materials = [windscreenMat]
        screen.position = SCNVector3(0, 1.07, -0.68)
        screen.eulerAngles.x = 0.62
        leanNode.addChildNode(screen)

        // Sculpted Fuel Tank
        let tank = SCNNode(geometry: SCNBox(width: 0.46, height: 0.30, length: 0.62, chamferRadius: 0.11))
        tank.geometry?.materials = [redPaint]
        tank.position = SCNVector3(0, 0.90, -0.06)
        tank.eulerAngles.x = -0.10
        leanNode.addChildNode(tank)

        // Rider Seat
        let seat = SCNNode(geometry: SCNBox(width: 0.34, height: 0.12, length: 0.52, chamferRadius: 0.04))
        seat.geometry?.materials = [darkCarbon]
        seat.position = SCNVector3(0, 0.82, 0.42)
        seat.eulerAngles.x = 0.08
        leanNode.addChildNode(seat)

        // Sharp Tail Cowl
        let tail = SCNNode(geometry: SCNBox(width: 0.34, height: 0.18, length: 0.68, chamferRadius: 0.06))
        tail.geometry?.materials = [redPaint]
        tail.position = SCNVector3(0, 0.92, 0.78)
        tail.eulerAngles.x = 0.24
        leanNode.addChildNode(tail)

        // Dual LED Headlights
        for xOffset: Float in [-0.12, 0.12] {
            let lamp = SCNNode(geometry: SCNBox(width: 0.12, height: 0.06, length: 0.06, chamferRadius: 0.02))
            lamp.geometry?.materials = [headlightMat]
            lamp.position = SCNVector3(xOffset, 0.82, -1.03)
            leanNode.addChildNode(lamp)
        }

        // LED Taillight / Brake Light
        let tailLight = SCNNode(geometry: SCNBox(width: 0.22, height: 0.06, length: 0.06, chamferRadius: 0.02))
        tailLight.geometry?.materials = [brakeLightMaterial]
        tailLight.position = SCNVector3(0, 0.99, 1.11)
        leanNode.addChildNode(tailLight)

        // Upswept Sport Exhaust
        let exhaust = SCNNode(geometry: SCNCylinder(radius: 0.055, height: 0.62))
        exhaust.geometry?.materials = [alloyMetal]
        exhaust.position = SCNVector3(0.24, 0.52, 0.58)
        exhaust.eulerAngles = SCNVector3(1.25, 0, -0.08)
        leanNode.addChildNode(exhaust)

        // Rear Swingarm
        for xOffset: Float in [-0.15, 0.15] {
            let arm = SCNNode(geometry: SCNBox(width: 0.05, height: 0.08, length: 0.68, chamferRadius: 0.01))
            arm.geometry?.materials = [alloyMetal]
            arm.position = SCNVector3(xOffset, 0.37, 0.52)
            leanNode.addChildNode(arm)
        }

        // Front Fork Assembly (Steers Slightly)
        frontForkPivot.position = SCNVector3(0, 0.94, -0.60)
        leanNode.addChildNode(frontForkPivot)

        for xOffset: Float in [-0.13, 0.13] {
            let fork = SCNNode(geometry: SCNCylinder(radius: 0.028, height: 0.74))
            fork.geometry?.materials = [goldFork]
            fork.position = SCNVector3(xOffset, -0.32, -0.15)
            fork.eulerAngles.x = 0.38
            frontForkPivot.addChildNode(fork)
        }

        // Clip-on Handlebars
        let bar = SCNNode(geometry: SCNCylinder(radius: 0.018, height: 0.74))
        bar.geometry?.materials = [darkCarbon]
        bar.position = SCNVector3(0, 0.04, 0.02)
        bar.eulerAngles.z = .pi / 2
        frontForkPivot.addChildNode(bar)

        // Front & Rear Spinning Wheels
        frontWheelSpinNode.position = SCNVector3(0, -0.60, -0.28)
        frontWheelSpinNode.addChildNode(makeWheel(radius: wheelRadius, width: 0.13, rimMat: alloyMetal))
        frontForkPivot.addChildNode(frontWheelSpinNode)

        rearWheelSpinNode.position = SCNVector3(0, wheelRadius, 0.80)
        rearWheelSpinNode.addChildNode(makeWheel(radius: wheelRadius, width: 0.19, rimMat: alloyMetal))
        leanNode.addChildNode(rearWheelSpinNode)

        // Enable shadow casting across the bike
        bikeRoot.enumerateChildNodes { node, _ in
            node.castsShadow = true
        }
    }

    private func makeWheel(radius: Float, width: Float, rimMat: SCNMaterial) -> SCNNode {
        let wheelContainer = SCNNode()

        let rubberMat = pbrMaterial(color: UIColor(white: 0.07, alpha: 1), metalness: 0.02, roughness: 0.88)
        let rotorMat = pbrMaterial(color: UIColor(white: 0.65, alpha: 1), metalness: 0.95, roughness: 0.3)

        // Tire (Torus rotated so axle aligns with X)
        let tubeRadius = CGFloat(width * 0.48)
        let ringRadius = CGFloat(radius) - tubeRadius
        let tire = SCNNode(geometry: SCNTorus(ringRadius: ringRadius, pipeRadius: tubeRadius))
        tire.geometry?.materials = [rubberMat]
        tire.eulerAngles.z = .pi / 2
        wheelContainer.addChildNode(tire)

        // Metallic Hub
        let hub = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 0.25), height: CGFloat(width * 0.95)))
        hub.geometry?.materials = [rimMat]
        hub.eulerAngles.z = .pi / 2
        wheelContainer.addChildNode(hub)

        // Crossed Spokes (makes wheel spin clearly visible)
        for angle: Float in [0, .pi / 3, 2 * .pi / 3] {
            let spoke = SCNNode(geometry: SCNBox(width: CGFloat(width * 0.45), height: CGFloat(radius * 1.45), length: 0.04, chamferRadius: 0.01))
            spoke.geometry?.materials = [rimMat]
            spoke.eulerAngles.x = angle
            wheelContainer.addChildNode(spoke)
        }

        // Brake Rotor
        let rotor = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 0.56), height: 0.02))
        rotor.geometry?.materials = [rotorMat]
        rotor.eulerAngles.z = .pi / 2
        rotor.position.x = width * 0.52
        wheelContainer.addChildNode(rotor)

        return wheelContainer
    }

    // MARK: - Procedural World (Track, Ramps, Barriers, Buildings)

    private func buildWorld() {
        // 1. Asphalt Ground Plane
        let asphaltMat = SCNMaterial()
        asphaltMat.lightingModel = .physicallyBased
        asphaltMat.diffuse.contents = ProceduralTextures.asphalt()
        asphaltMat.diffuse.wrapS = .repeat
        asphaltMat.diffuse.wrapT = .repeat
        asphaltMat.diffuse.contentsTransform = SCNMatrix4MakeScale(44, 44, 1)
        asphaltMat.roughness.contents = 0.82
        asphaltMat.metalness.contents = 0.05

        let ground = SCNNode(geometry: SCNPlane(width: 240, height: 240))
        ground.geometry?.materials = [asphaltMat]
        ground.eulerAngles.x = -.pi / 2
        ground.castsShadow = false
        scene.rootNode.addChildNode(ground)

        // 2. Painted Track Lines / Street Circuit Markings
        addTrackMarkings()

        // 3. Perimeter Red/White Barriers
        addPerimeterBarriers()

        // 4. Inner Chicane / Track Curbs
        addBarrier(x: -24, z: 10, width: 2.2, length: 28, height: 1.2)
        addBarrier(x: 24, z: -18, width: 2.2, length: 28, height: 1.2)
        addBarrier(x: 0, z: -62, width: 34, length: 2.2, height: 1.2)

        // 5. Stunt Ramps (Visual + Physics)
        addRamp(x: 0, z: 15, width: 9, length: 14, height: 2.8, yaw: 0)
        addRamp(x: -48, z: -10, width: 10, length: 16, height: 3.4, yaw: 0)
        addRamp(x: 52, z: 25, width: 9, length: 14, height: 3.0, yaw: .pi)
        addRamp(x: 10, z: -85, width: 10, length: 15, height: 3.2, yaw: .pi / 2)

        // 6. Low-Poly City / Trackside Buildings
        let buildingSpecs: [(x: Float, z: Float, w: Float, h: Float, d: Float, glow: UIColor)] = [
            (-82, -75, 22, 34, 22, .cyan),
            (-82, -30, 18, 22, 26, .orange),
            (-85, 35, 20, 28, 24, .yellow),
            (-78, 82, 24, 18, 20, .cyan),
            (84, -78, 22, 38, 22, .systemPink),
            (86, -24, 20, 26, 26, .cyan),
            (82, 40, 22, 30, 22, .orange),
            (78, 84, 24, 20, 20, .yellow),
            (-26, -96, 28, 24, 16, .cyan),
            (32, -98, 24, 32, 16, .systemPink),
            (-36, 94, 22, 16, 16, .orange),
            (36, 94, 26, 20, 16, .cyan)
        ]

        for b in buildingSpecs {
            addBuilding(x: b.x, z: b.z, width: b.w, height: b.h, depth: b.d, glow: b.glow)
        }
    }

    private func addTrackMarkings() {
        let lineMat = pbrMaterial(color: UIColor(white: 0.92, alpha: 1), metalness: 0.0, roughness: 0.7)
        let yellowMat = pbrMaterial(color: UIColor(red: 0.98, green: 0.78, blue: 0.12, alpha: 1), metalness: 0.0, roughness: 0.7)

        // Main Straightaway Dashed Centerline
        for z in stride(from: -50, through: 70, by: 10) {
            let dash = SCNNode(geometry: SCNBox(width: 0.35, height: 0.02, length: 4.5, chamferRadius: 0))
            dash.geometry?.materials = [yellowMat]
            dash.position = SCNVector3(0, 0.01, Float(z))
            dash.castsShadow = false
            scene.rootNode.addChildNode(dash)
        }

        // Start/Finish Checkered Line
        for i in -5...5 {
            let tile = SCNNode(geometry: SCNBox(width: 1.4, height: 0.02, length: 1.4, chamferRadius: 0))
            tile.geometry?.materials = [i % 2 == 0 ? lineMat : pbrMaterial(color: .black, metalness: 0, roughness: 0.8)]
            tile.position = SCNVector3(Float(i) * 1.4, 0.015, 48)
            tile.castsShadow = false
            scene.rootNode.addChildNode(tile)
        }

        // Outer Circuit Lane Borders
        let borderPositions: [(x: Float, z: Float, w: Float, l: Float)] = [
            (-58, 0, 0.4, 140),
            (58, 0, 0.4, 140),
            (0, -70, 116, 0.4),
            (0, 70, 116, 0.4)
        ]
        for bp in borderPositions {
            let line = SCNNode(geometry: SCNBox(width: CGFloat(bp.w), height: 0.02, length: CGFloat(bp.l), chamferRadius: 0))
            line.geometry?.materials = [lineMat]
            line.position = SCNVector3(bp.x, 0.01, bp.z)
            line.castsShadow = false
            scene.rootNode.addChildNode(line)
        }
    }

    private func addPerimeterBarriers() {
        let redMat = pbrMaterial(color: UIColor(red: 0.85, green: 0.12, blue: 0.12, alpha: 1), metalness: 0.1, roughness: 0.55)
        let whiteMat = pbrMaterial(color: UIColor(white: 0.92, alpha: 1), metalness: 0.1, roughness: 0.55)
        let segLen: Float = 12.0
        let edge: Float = 118.0

        for idx in -9...9 {
            let offset = Float(idx) * segLen
            let mat = abs(idx) % 2 == 0 ? redMat : whiteMat

            // North & South Walls
            for zPos: Float in [-edge, edge] {
                let wall = SCNNode(geometry: SCNBox(width: CGFloat(segLen), height: 1.8, length: 1.6, chamferRadius: 0.08))
                wall.geometry?.materials = [mat]
                wall.position = SCNVector3(offset, 0.9, zPos)
                wall.castsShadow = true
                scene.rootNode.addChildNode(wall)
            }

            // East & West Walls
            for xPos: Float in [-edge, edge] {
                let wall = SCNNode(geometry: SCNBox(width: 1.6, height: 1.8, length: CGFloat(segLen), chamferRadius: 0.08))
                wall.geometry?.materials = [mat]
                wall.position = SCNVector3(xPos, 0.9, offset)
                wall.castsShadow = true
                scene.rootNode.addChildNode(wall)
            }
        }
    }

    private func addBarrier(x: Float, z: Float, width: Float, length: Float, height: Float) {
        let mat = pbrMaterial(color: UIColor(red: 0.92, green: 0.36, blue: 0.08, alpha: 1), metalness: 0.15, roughness: 0.5)
        let node = SCNNode(geometry: SCNBox(width: CGFloat(width), height: CGFloat(height), length: CGFloat(length), chamferRadius: 0.1))
        node.geometry?.materials = [mat]
        node.position = SCNVector3(x, height * 0.5, z)
        node.castsShadow = true
        scene.rootNode.addChildNode(node)

        colliders.append(BoxCollider(
            minX: x - width * 0.5,
            maxX: x + width * 0.5,
            minZ: z - length * 0.5,
            maxZ: z + length * 0.5
        ))
    }

    private func addRamp(x: Float, z: Float, width: Float, length: Float, height: Float, yaw: Float) {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: CGFloat(-length * 0.5), y: 0))
        path.addLine(to: CGPoint(x: CGFloat(length * 0.5), y: 0))
        path.addLine(to: CGPoint(x: CGFloat(length * 0.5), y: CGFloat(height)))
        path.close()

        let shape = SCNShape(path: path, extrusionDepth: CGFloat(width))
        let rampMat = pbrMaterial(color: UIColor(red: 0.18, green: 0.22, blue: 0.28, alpha: 1), metalness: 0.35, roughness: 0.55)
        let lipMat = pbrMaterial(color: UIColor(red: 1.0, green: 0.72, blue: 0.05, alpha: 1), metalness: 0.2, roughness: 0.4)
        lipMat.emission.contents = UIColor(red: 0.25, green: 0.16, blue: 0.0, alpha: 1)
        shape.materials = [rampMat, rampMat, lipMat]

        let holder = SCNNode()
        holder.position = SCNVector3(x, 0, z)
        holder.eulerAngles.y = yaw

        let mesh = SCNNode(geometry: shape)
        // Rotate +90 deg around Y so local +X (high lip) aligns with -Z
        mesh.eulerAngles.y = .pi / 2
        mesh.castsShadow = true
        holder.addChildNode(mesh)
        scene.rootNode.addChildNode(holder)

        ramps.append(RampZone(centerX: x, centerZ: z, width: width, length: length, height: height, yaw: yaw))
    }

    private func addBuilding(x: Float, z: Float, width: Float, height: Float, depth: Float, glow: UIColor) {
        let facadeMat = SCNMaterial()
        facadeMat.lightingModel = .physicallyBased
        facadeMat.diffuse.contents = ProceduralTextures.buildingFacade(
            base: UIColor(red: 0.14, green: 0.16, blue: 0.22, alpha: 1),
            windowGlow: glow.withAlphaComponent(0.85)
        )
        facadeMat.emission.contents = facadeMat.diffuse.contents
        facadeMat.emission.intensity = 0.28
        facadeMat.roughness.contents = 0.55
        facadeMat.metalness.contents = 0.3

        let roofMat = pbrMaterial(color: UIColor(white: 0.12, alpha: 1), metalness: 0.2, roughness: 0.7)

        let box = SCNBox(width: CGFloat(width), height: CGFloat(height), length: CGFloat(depth), chamferRadius: 0.2)
        box.materials = [facadeMat, facadeMat, facadeMat, facadeMat, roofMat, roofMat]

        let node = SCNNode(geometry: box)
        node.position = SCNVector3(x, height * 0.5, z)
        node.castsShadow = true
        scene.rootNode.addChildNode(node)

        // Glowing Roof Accent Strip
        let trimMat = pbrMaterial(color: glow, metalness: 0.1, roughness: 0.2)
        trimMat.emission.contents = glow
        trimMat.emission.intensity = 1.1
        let trim = SCNNode(geometry: SCNBox(width: CGFloat(width + 0.3), height: 0.45, length: CGFloat(depth + 0.3), chamferRadius: 0.05))
        trim.geometry?.materials = [trimMat]
        trim.position = SCNVector3(0, height * 0.5 - 0.35, 0)
        node.addChildNode(trim)

        colliders.append(BoxCollider(
            minX: x - width * 0.5,
            maxX: x + width * 0.5,
            minZ: z - depth * 0.5,
            maxZ: z + depth * 0.5
        ))
    }

    private func pbrMaterial(color: UIColor, metalness: CGFloat, roughness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = metalness
        m.roughness.contents = roughness
        return m
    }

    // MARK: - Reset

    private func resetBike() {
        position = SIMD3<Float>(0, 0, 55)
        verticalVelocity = 0
        speed = 0
        heading = 0
        leanAngle = 0
        pitchAngle = 0
        steerVisualAngle = 0
        isGrounded = true
        syncBikeTransforms()
    }

    // MARK: - Game Loop (SCNSceneRendererDelegate)

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastUpdateTime == 0 {
            lastUpdateTime = time
            return
        }
        let dt = Float(min(time - lastUpdateTime, 0.05))
        lastUpdateTime = time

        if gameState.needsReset {
            gameState.needsReset = false
            resetBike()
            return
        }

        stepPhysics(dt: dt)
        syncBikeTransforms()
        updateCameraAndSun(dt: dt)

        // Throttle SwiftUI HUD updates to ~20Hz for butter-smooth frame pacing
        if time - lastHUDUpdateTime >= 0.05 {
            lastHUDUpdateTime = time
            let kmh = Int(abs(speed) * 3.6)
            let airborne = !isGrounded && position.y > 0.35
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.gameState.speedKMH != kmh {
                    self.gameState.speedKMH = kmh
                }
                if self.gameState.isAirborne != airborne {
                    self.gameState.isAirborne = airborne
                }
            }
        }
    }

    private func stepPhysics(dt: Float) {
        let throttle = gameState.throttle
        let brake = gameState.brake
        let steerInput: Float = (gameState.steerLeft ? 1.0 : 0.0) - (gameState.steerRight ? 1.0 : 0.0)

        // 1. Longitudinal Speed (Throttle / Brake / Aerodynamic Drag)
        if throttle && isGrounded {
            // Taper torque slightly near top speed for realistic pull
            let speedFactor = max(0.35, 1.0 - (speed / maxForwardSpeed) * 0.65)
            speed += acceleration * speedFactor * dt
        } else if brake && isGrounded {
            if speed > 0.5 {
                speed = max(0, speed - brakeForce * dt)
            } else {
                speed = max(maxReverseSpeed, speed - 12.0 * dt)
            }
        } else if isGrounded {
            let decay = drag * dt
            if abs(speed) <= decay {
                speed = 0
            } else {
                speed -= sign(speed) * decay
            }
        }

        speed = min(maxForwardSpeed, max(maxReverseSpeed, speed))

        // Dynamic Brake Light Glow
        brakeLightMaterial.emission.intensity = brake ? 2.4 : 0.45

        // 2. Steering & Lean Angle Physics
        let speedRatio = min(abs(speed) / 22.0, 1.0)
        let targetLean = steerInput * maxLeanAngle * speedRatio * (speed >= 0 ? 1.0 : -0.4)
        leanAngle += (targetLean - leanAngle) * min(1.0, dt * 8.5)

        // Turn rate scales with lean angle and speed (higher speed = wider radius)
        if abs(speed) > 0.3 && isGrounded {
            let directionSign: Float = speed >= 0 ? 1.0 : -1.0
            let highSpeedDamp = 1.0 / (1.0 + abs(speed) * 0.018)
            let turnRate = leanAngle * 2.65 * highSpeedDamp * directionSign
            heading += turnRate * dt
        }

        let targetForkSteer = steerInput * (0.28 - 0.16 * speedRatio)
        steerVisualAngle += (targetForkSteer - steerVisualAngle) * min(1.0, dt * 10.0)

        // 3. Horizontal Movement
        let forwardX = -sin(heading)
        let forwardZ = -cos(heading)
        let prevY = position.y

        position.x += forwardX * speed * dt
        position.z += forwardZ * speed * dt

        // 4. Ramp Elevation & Jump Gravity
        var groundY: Float = 0.0
        var targetPitch: Float = 0.0

        for ramp in ramps {
            if let hit = ramp.heightAt(x: position.x, z: position.z) {
                if hit.y > groundY {
                    groundY = hit.y
                    // Align pitch with ramp slope if riding roughly up/down it
                    let rampForwardX = -sin(ramp.yaw)
                    let rampForwardZ = -cos(ramp.yaw)
                    let alignment = forwardX * rampForwardX + forwardZ * rampForwardZ
                    targetPitch = hit.slopePitch * alignment
                }
            }
        }

        if position.y <= groundY + 0.08 && verticalVelocity <= 0 {
            let slopeRise = (groundY - prevY) / max(dt, 0.001)
            position.y = groundY
            verticalVelocity = max(0, slopeRise)
            isGrounded = true
        } else {
            isGrounded = false
            verticalVelocity += gravity * dt
            position.y += verticalVelocity * dt

            if position.y <= groundY {
                position.y = groundY
                verticalVelocity = 0
                isGrounded = true
            } else {
                // Mid-air nose pitch follows vertical velocity
                targetPitch = max(-0.42, min(0.42, verticalVelocity * 0.035))
            }
        }

        // Subtle acceleration wheelie / braking nose-dive when flat
        if isGrounded && groundY < 0.05 {
            if throttle && speed > 4 && speed < 38 {
                targetPitch += 0.06
            } else if brake && speed > 4 {
                targetPitch -= 0.08
            }
        }
        pitchAngle += (targetPitch - pitchAngle) * min(1.0, dt * 10.0)

        // 5. Collisions (Map Bounds + Buildings/Barriers)
        resolveCollisions()

        // 6. Spin Wheels Proportionally to Ground Distance
        wheelRotation -= (speed * dt) / wheelRadius
    }

    private func resolveCollisions() {
        // Perimeter Bounds
        if position.x < -mapHalfExtent {
            position.x = -mapHalfExtent
            speed *= 0.65
        } else if position.x > mapHalfExtent {
            position.x = mapHalfExtent
            speed *= 0.65
        }

        if position.z < -mapHalfExtent {
            position.z = -mapHalfExtent
            speed *= 0.65
        } else if position.z > mapHalfExtent {
            position.z = mapHalfExtent
            speed *= 0.65
        }

        // Building & Barrier AABBs
        let r = bikeCollisionRadius
        for box in colliders {
            let closestX = max(box.minX, min(position.x, box.maxX))
            let closestZ = max(box.minZ, min(position.z, box.maxZ))
            let dx = position.x - closestX
            let dz = position.z - closestZ
            let distSq = dx * dx + dz * dz

            if distSq < r * r {
                let dist = sqrt(distSq)
                if dist > 0.0001 {
                    let overlap = r - dist
                    position.x += (dx / dist) * overlap
                    position.z += (dz / dist) * overlap
                } else {
                    position.z += r
                }
                speed *= 0.55
            }
        }
    }

    private func syncBikeTransforms() {
        bikeRoot.position = SCNVector3(position.x, position.y, position.z)
        bikeRoot.eulerAngles = SCNVector3(0, heading, 0)

        leanNode.eulerAngles = SCNVector3(pitchAngle, 0, leanAngle)
        frontForkPivot.eulerAngles = SCNVector3(0, steerVisualAngle, 0)

        frontWheelSpinNode.eulerAngles.x = wheelRotation
        rearWheelSpinNode.eulerAngles.x = wheelRotation
    }

    private func updateCameraAndSun(dt: Float) {
        let forwardX = -sin(heading)
        let forwardZ = -cos(heading)

        // Chase camera pulls slightly back at high speed
        let speedRatio = min(abs(speed) / maxForwardSpeed, 1.0)
        let camDist: Float = 5.4 + speedRatio * 1.9
        let camHeight: Float = 2.35 + speedRatio * 0.35

        let targetCamPos = SCNVector3(
            position.x - forwardX * camDist,
            position.y + camHeight,
            position.z - forwardZ * camDist
        )

        let smooth = min(1.0, dt * 9.0)
        cameraNode.position = SCNVector3(
            cameraNode.position.x + (targetCamPos.x - cameraNode.position.x) * smooth,
            cameraNode.position.y + (targetCamPos.y - cameraNode.position.y) * smooth,
            cameraNode.position.z + (targetCamPos.z - cameraNode.position.z) * smooth
        )

        let lookTarget = SCNVector3(
            position.x + forwardX * 6.5,
            position.y + 1.15,
            position.z + forwardZ * 6.5
        )
        cameraNode.look(at: lookTarget)
        cameraNode.eulerAngles.z = leanAngle * 0.18

        // Dynamic FOV for blistering speed sensation
        let targetFOV = CGFloat(64.0 + Double(speedRatio) * 18.0)
        if let cam = cameraNode.camera {
            cam.fieldOfView += (targetFOV - cam.fieldOfView) * CGFloat(min(1.0, dt * 6.0))
        }

        // Keep directional shadow frustum centered on the bike for razor-sharp shadows everywhere
        sunLightNode.position = SCNVector3(position.x + 28, position.y + 48, position.z + 28)
    }
}
