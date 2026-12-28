import SwiftUI
import SceneKit
import UIKit
import AVFoundation
import ImageIO

// MARK: - Graphics Options & Presets

enum AntiAliasingOption: String, CaseIterable, Identifiable, Equatable {
    case off = "Off"
    case msaa2x = "2x MSAA"
    case msaa4x = "4x MSAA"

    var id: String { rawValue }

    var scnMode: SCNAntialiasingMode {
        switch self {
        case .off: return .none
        case .msaa2x: return .multisampling2X
        case .msaa4x: return .multisampling4X
        }
    }
}

enum ColorGradingPreset: String, CaseIterable, Identifiable, Equatable {
    case natural = "Natural"
    case tealOrange = "Cinematic"
    case goldenSunset = "Golden Hour"
    case cyberNeon = "Cyber Neon"

    var id: String { rawValue }
}

enum GraphicsPreset: String, CaseIterable, Identifiable {
    case performance = "Performance"
    case high = "High"
    case ultra = "Ultra Overdrive"

    var id: String { rawValue }
}

struct GraphicsSettings: Equatable {
    var antiAliasing: AntiAliasingOption = .msaa4x
    var bloomEnabled: Bool = true
    var bloomIntensity: Float = 0.72
    var godRaysEnabled: Bool = true
    var pbrTexturesEnabled: Bool = true
    var proceduralNoiseEnabled: Bool = true
    var edgeWearEnabled: Bool = true
    var proceduralInstancingEnabled: Bool = true
    var volumetricLightEnabled: Bool = true
    var colorGrading: ColorGradingPreset = .tealOrange
    var planarReflectionsEnabled: Bool = true
    var causticsEnabled: Bool = true
    var emissiveMapsEnabled: Bool = true
    var boidsEnabled: Bool = true
    var waveShadersEnabled: Bool = true
    var heatHazeEnabled: Bool = true

    static func preset(_ p: GraphicsPreset) -> GraphicsSettings {
        switch p {
        case .performance:
            return GraphicsSettings(
                antiAliasing: .off,
                bloomEnabled: false,
                bloomIntensity: 0.3,
                godRaysEnabled: false,
                pbrTexturesEnabled: true,
                proceduralNoiseEnabled: false,
                edgeWearEnabled: false,
                proceduralInstancingEnabled: false,
                volumetricLightEnabled: false,
                colorGrading: .natural,
                planarReflectionsEnabled: false,
                causticsEnabled: false,
                emissiveMapsEnabled: true,
                boidsEnabled: false,
                waveShadersEnabled: false,
                heatHazeEnabled: false
            )
        case .high:
            return GraphicsSettings(
                antiAliasing: .msaa2x,
                bloomEnabled: true,
                bloomIntensity: 0.58,
                godRaysEnabled: true,
                pbrTexturesEnabled: true,
                proceduralNoiseEnabled: true,
                edgeWearEnabled: true,
                proceduralInstancingEnabled: true,
                volumetricLightEnabled: true,
                colorGrading: .goldenSunset,
                planarReflectionsEnabled: true,
                causticsEnabled: true,
                emissiveMapsEnabled: true,
                boidsEnabled: true,
                waveShadersEnabled: true,
                heatHazeEnabled: true
            )
        case .ultra:
            return GraphicsSettings(
                antiAliasing: .msaa4x,
                bloomEnabled: true,
                bloomIntensity: 0.85,
                godRaysEnabled: true,
                pbrTexturesEnabled: true,
                proceduralNoiseEnabled: true,
                edgeWearEnabled: true,
                proceduralInstancingEnabled: true,
                volumetricLightEnabled: true,
                colorGrading: .tealOrange,
                planarReflectionsEnabled: true,
                causticsEnabled: true,
                emissiveMapsEnabled: true,
                boidsEnabled: true,
                waveShadersEnabled: true,
                heatHazeEnabled: true
            )
        }
    }
}

// MARK: - App & Camera Modes

enum AppScreen: Equatable {
    case loading
    case home
    case playing
}

enum CameraMode: String, CaseIterable {
    case chase = "CHASE"
    case lowAction = "LOW"
    case cockpit = "COCKPIT"

    func next() -> CameraMode {
        switch self {
        case .chase: return .lowAction
        case .lowAction: return .cockpit
        case .cockpit: return .chase
        }
    }
}

// MARK: - Thread-Safe Multi-Touch Input Bridge

final class InputState: @unchecked Sendable {
    private let lock = NSLock()
    private var _left = false
    private var _right = false
    private var _gas = false
    private var _brake = false
    private var _boost = false
    private var _resetRequested = false

    func updateControls(left: Bool, right: Bool, gas: Bool, brake: Bool, boost: Bool) {
        lock.lock()
        _left = left
        _right = right
        _gas = gas
        _brake = brake
        _boost = boost
        lock.unlock()
    }

    func requestReset() {
        lock.lock()
        _resetRequested = true
        lock.unlock()
    }

    func snapshot() -> (left: Bool, right: Bool, gas: Bool, brake: Bool, boost: Bool, reset: Bool) {
        lock.lock()
        let result = (_left, _right, _gas, _brake, _boost, _resetRequested)
        _resetRequested = false
        lock.unlock()
        return result
    }
}

// MARK: - Observable HUD & Loading Telemetry

@MainActor
final class GameSession: ObservableObject {
    @Published var screen: AppScreen = .loading
    @Published var loadingProgress: Double = 0.0
    @Published var loadingStatus: String = "Initializing Graphics Engine..."
    @Published var loadingLogs: [String] = []

    @Published var showGraphicsSheet: Bool = false
    @Published var isPaused: Bool = false
    @Published var audioMuted: Bool = false
    @Published var cameraMode: CameraMode = .chase

    @Published var graphics: GraphicsSettings = .preset(.ultra)

    // Live Riding Telemetry
    @Published var speedKMH: Int = 0
    @Published var gear: Int = 1
    @Published var rpmRatio: Double = 0.12
    @Published var boostEnergy: Double = 1.0
    @Published var isAirborne: Bool = false
    @Published var isDrifting: Bool = false
    @Published var airTimeSeconds: Double = 0.0
    @Published var bikeNormX: Double = 0.5
    @Published var bikeNormZ: Double = 0.5
    @Published var bikeHeadingRad: Double = 0.0
    @Published var fps: Int = 60
    @Published var zoneName: String = "COASTAL HIGHWAY"

    let input = InputState()
    let assetStore = TextureAssetStore()

    func appendLog(_ text: String, progress: Double) {
        loadingStatus = text
        loadingProgress = progress
        loadingLogs.append(text)
        if loadingLogs.count > 6 {
            loadingLogs.removeFirst()
        }
    }
}

// MARK: - Verified Remote PBR Texture URLs & Asset Store

final class TextureAssetStore {
    // Verified CC0 Poly Haven & Three.js public CDN textures
    static let remoteURLs: [(key: String, label: String, url: String)] = [
        ("asphalt_diff", "PBR Asphalt Albedo (Poly Haven)", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_02/asphalt_02_diff_1k.jpg"),
        ("asphalt_nor", "PBR Asphalt Normal Map", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_02/asphalt_02_nor_gl_1k.jpg"),
        ("asphalt_rough", "PBR Asphalt Roughness Map", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_02/asphalt_02_rough_1k.jpg"),
        ("concrete_diff", "PBR Concrete Albedo (Poly Haven)", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/patterned_concrete_wall/patterned_concrete_wall_diff_1k.jpg"),
        ("concrete_nor", "PBR Concrete Normal Map", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/patterned_concrete_wall/patterned_concrete_wall_nor_gl_1k.jpg"),
        ("concrete_rough", "PBR Concrete Roughness Map", "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/patterned_concrete_wall/patterned_concrete_wall_rough_1k.jpg"),
        ("water_nor", "Ocean Water Normal Map (Three.js)", "https://raw.githubusercontent.com/mrdoob/three.js/dev/examples/textures/waternormals.jpg"),
        ("sky_hdr", "Golden Sunset HDRI (Poly Haven)", "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/1k/sunset_jhbcentral_1k.hdr")
    ]

    // Downloaded remote textures (if available)
    var remoteImages: [String: UIImage] = [:]

    // Always-available high-res procedural PBR & emissive textures
    var procAsphaltDiff: UIImage!
    var procAsphaltNor: UIImage!
    var procAsphaltRough: UIImage!
    var procConcreteDiff: UIImage!
    var procWaterNor: UIImage!
    var procSkyHDR: UIImage!
    var buildingFacadeCyan: UIImage!
    var buildingFacadeAmber: UIImage!
    var buildingFacadeMagenta: UIImage!
    var buildingEmissiveCyan: UIImage!
    var buildingEmissiveAmber: UIImage!
    var buildingEmissiveMagenta: UIImage!
    var particleSoftDot: UIImage!
    var colorLUTs: [ColorGradingPreset: UIImage] = [:]

    func asphaltDiffuse(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["asphalt_diff"] : nil) ?? procAsphaltDiff
    }

    func asphaltNormal(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["asphalt_nor"] : nil) ?? procAsphaltNor
    }

    func asphaltRoughness(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["asphalt_rough"] : nil) ?? procAsphaltRough
    }

    func concreteDiffuse(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["concrete_diff"] : nil) ?? procConcreteDiff
    }

    func concreteNormal(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["concrete_nor"] : nil) ?? procAsphaltNor
    }

    func concreteRoughness(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["concrete_rough"] : nil) ?? procAsphaltRough
    }

    func waterNormal(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["water_nor"] : nil) ?? procWaterNor
    }

    func skyEnvironment(useRemote: Bool) -> UIImage {
        (useRemote ? remoteImages["sky_hdr"] : nil) ?? procSkyHDR
    }

    func loadAllAssets(progressHandler: @escaping @MainActor (String, Double) -> Void) async {
        await progressHandler("Synthesizing Procedural PBR Fallbacks & LUTs...", 0.12)
        await Task.detached(priority: .userInitiated) {
            self.buildProceduralBank()
        }.value

        await progressHandler("Connecting to Poly Haven & Three.js Texture CDNs...", 0.28)

        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 6.0
        config.timeoutIntervalForResource = 10.0
        let session = URLSession(configuration: config)

        let total = Double(Self.remoteURLs.count)
        var completed = 0.0

        await withTaskGroup(of: (String, String, UIImage?).self) { group in
            for item in Self.remoteURLs {
                group.addTask {
                    let cachedFile = cacheDir?.appendingPathComponent("motocache_\(item.key).dat")
                    if let cachedFile, let data = try? Data(contentsOf: cachedFile),
                       let img = Self.decodeImage(data: data, isHDR: item.key == "sky_hdr") {
                        return (item.key, "Cached: \(item.label)", img)
                    }

                    guard let url = URL(string: item.url) else {
                        return (item.key, "Fallback: \(item.label)", nil)
                    }

                    do {
                        let (data, response) = try await session.data(from: url)
                        if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                           let img = Self.decodeImage(data: data, isHDR: item.key == "sky_hdr") {
                            if let cachedFile {
                                try? data.write(to: cachedFile)
                            }
                            return (item.key, "Downloaded: \(item.label)", img)
                        }
                    } catch {
                        // Graceful offline fallback
                    }
                    return (item.key, "Procedural Fallback: \(item.label)", nil)
                }
            }

            for await (key, msg, image) in group {
                completed += 1.0
                if let image {
                    self.remoteImages[key] = image
                }
                let p = 0.30 + (completed / total) * 0.52
                await progressHandler(msg, p)
            }
        }
    }

    private static func decodeImage(data: Data, isHDR: Bool) -> UIImage? {
        if !isHDR {
            return UIImage(data: data)
        }
        // Try native ImageIO first, then custom Radiance RGBE .hdr decoder
        if let src = CGImageSourceCreateWithData(data as CFData, nil),
           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            return UIImage(cgImage: cg)
        }
        return decodeRadianceHDR(data: data)
    }

    /// Lightweight pure-Swift Radiance RGBE (.hdr) decoder with Filmic tone-mapping for skybox/IBL
    private static func decodeRadianceHDR(data: Data) -> UIImage? {
        let bytes = [UInt8](data)
        let count = bytes.count
        guard count > 32 else { return nil }

        // Parse header until empty line, then resolution line "-Y H +X W"
        var idx = 0
        var lastByte: UInt8 = 0
        while idx < count {
            let b = bytes[idx]
            idx += 1
            if b == 0x0A && lastByte == 0x0A { break }
            lastByte = b
        }
        guard idx < count else { return nil }

        var resBytes: [UInt8] = []
        while idx < count && bytes[idx] != 0x0A {
            resBytes.append(bytes[idx])
            idx += 1
        }
        idx += 1 // skip newline

        guard let resLine = String(bytes: resBytes, encoding: .ascii) else { return nil }
        let parts = resLine.split(separator: " ")
        guard parts.count == 4, let height = Int(parts[1]), let width = Int(parts[3]),
              width > 0, height > 0, width <= 4096, height <= 2048 else {
            return nil
        }

        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        var scanline = [UInt8](repeating: 0, count: width * 4)

        for y in 0..<height {
            guard idx + 4 <= count else { return nil }
            let b0 = bytes[idx], b1 = bytes[idx + 1], b2 = bytes[idx + 2], b3 = bytes[idx + 3]

            // Check new-style adaptive RLE header: 2, 2, hiWidth, loWidth
            if b0 == 2 && b1 == 2 && ((Int(b2) << 8) | Int(b3)) == width {
                idx += 4
                for ch in 0..<4 {
                    var x = 0
                    while x < width {
                        guard idx < count else { return nil }
                        let code = Int(bytes[idx])
                        idx += 1
                        if code > 128 {
                            let runLen = code - 128
                            guard idx < count, x + runLen <= width else { return nil }
                            let val = bytes[idx]
                            idx += 1
                            for _ in 0..<runLen {
                                scanline[x * 4 + ch] = val
                                x += 1
                            }
                        } else {
                            let runLen = code
                            guard runLen > 0, idx + runLen <= count, x + runLen <= width else { return nil }
                            for _ in 0..<runLen {
                                scanline[x * 4 + ch] = bytes[idx]
                                idx += 1
                                x += 1
                            }
                        }
                    }
                }
            } else {
                // Uncompressed fallback
                let rowBytes = width * 4
                guard idx + rowBytes <= count else { return nil }
                for i in 0..<rowBytes {
                    scanline[i] = bytes[idx + i]
                }
                idx += rowBytes
            }

            // Convert RGBE -> Filmic LDR RGBA8
            let rowBase = y * width * 4
            for x in 0..<width {
                let s = x * 4
                let e = Int(scanline[s + 3])
                var r: Float = 0, g: Float = 0, b: Float = 0
                if e != 0 {
                    let scale = ldexpf(1.0, e - (128 + 8))
                    r = Float(scanline[s]) * scale
                    g = Float(scanline[s + 1]) * scale
                    b = Float(scanline[s + 2]) * scale
                }
                // ACES-like exposure compression
                let exp: Float = 0.75
                let tr = powf(max(0, (r * exp) / (1.0 + r * exp)), 1.0 / 2.2)
                let tg = powf(max(0, (g * exp) / (1.0 + g * exp)), 1.0 / 2.2)
                let tb = powf(max(0, (b * exp) / (1.0 + b * exp)), 1.0 / 2.2)

                let o = rowBase + x * 4
                rgba[o] = UInt8(min(255, max(0, Int(tr * 255.0))))
                rgba[o + 1] = UInt8(min(255, max(0, Int(tg * 255.0))))
                rgba[o + 2] = UInt8(min(255, max(0, Int(tb * 255.0))))
                rgba[o + 3] = 255
            }
        }

        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cgImg = ctx.makeImage() else {
            return nil
        }
        return UIImage(cgImage: cgImg)
    }

    private func buildProceduralBank() {
        procAsphaltDiff = ProceduralArt.asphaltAlbedo()
        procAsphaltNor = ProceduralArt.asphaltNormal()
        procAsphaltRough = ProceduralArt.asphaltRoughness()
        procConcreteDiff = ProceduralArt.concreteAlbedo()
        procWaterNor = ProceduralArt.waterNormal()
        procSkyHDR = ProceduralArt.sunsetEquirectangularSky()

        let cyanPair = ProceduralArt.buildingMaps(glow: UIColor(red: 0.15, green: 0.92, blue: 1.0, alpha: 1))
        buildingFacadeCyan = cyanPair.diffuse
        buildingEmissiveCyan = cyanPair.emissive

        let amberPair = ProceduralArt.buildingMaps(glow: UIColor(red: 1.0, green: 0.68, blue: 0.18, alpha: 1))
        buildingFacadeAmber = amberPair.diffuse
        buildingEmissiveAmber = amberPair.emissive

        let magPair = ProceduralArt.buildingMaps(glow: UIColor(red: 1.0, green: 0.22, blue: 0.68, alpha: 1))
        buildingFacadeMagenta = magPair.diffuse
        buildingEmissiveMagenta = magPair.emissive

        particleSoftDot = ProceduralArt.softParticleDot()

        for preset in ColorGradingPreset.allCases {
            colorLUTs[preset] = ProceduralArt.generateColorLUT(preset: preset)
        }
    }
}

// MARK: - Procedural PBR, Skybox, Particle & Color Grading LUT Generator

private enum ProceduralArt {
    static func asphaltAlbedo() -> UIImage {
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(white: 0.145, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            var seed: UInt64 = 133742
            func rand() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }

            // Tar patches
            for _ in 0..<24 {
                let r = CGRect(x: rand() * 512, y: rand() * 512, width: 40 + rand() * 90, height: 40 + rand() * 90)
                cg.setFillColor(UIColor(white: 0.10 + rand() * 0.05, alpha: 0.35).cgColor)
                cg.fillEllipse(in: r)
            }

            // Mineral aggregate grit
            for _ in 0..<11000 {
                let x = rand() * 512
                let y = rand() * 512
                let w = 1.0 + rand() * 2.4
                let shade = 0.08 + rand() * 0.17
                cg.setFillColor(UIColor(white: shade, alpha: 0.9).cgColor)
                cg.fill(CGRect(x: x, y: y, width: w, height: w))
            }

            // Fine tar cracks
            cg.setStrokeColor(UIColor(white: 0.06, alpha: 0.7).cgColor)
            cg.setLineWidth(1.5)
            for _ in 0..<6 {
                var px = rand() * 512
                var py = rand() * 512
                cg.move(to: CGPoint(x: px, y: py))
                for _ in 0..<8 {
                    px += (rand() - 0.5) * 48
                    py += (rand() - 0.5) * 48
                    cg.addLine(to: CGPoint(x: px, y: py))
                }
                cg.strokePath()
            }
        }
    }

    static func asphaltNormal() -> UIImage {
        let size = 256
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        var seed: UInt64 = 987654
        for y in 0..<size {
            for x in 0..<size {
                seed = seed &* 6364136223846793005 &+ 1
                let nx = Int((seed >> 40) & 0x3F) - 32
                seed = seed &* 6364136223846793005 &+ 1
                let ny = Int((seed >> 40) & 0x3F) - 32
                let idx = (y * size + x) * 4
                pixels[idx] = UInt8(clamping: 128 + nx)
                pixels[idx + 1] = UInt8(clamping: 128 + ny)
                pixels[idx + 2] = 242
                pixels[idx + 3] = 255
            }
        }
        return makeImage(from: &pixels, width: size, height: size)
    }

    static func asphaltRoughness() -> UIImage {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(white: 0.78, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            var seed: UInt64 = 551122
            func rand() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }
            // Damp glossy patches (lower roughness)
            for _ in 0..<18 {
                let rect = CGRect(x: rand() * 256 - 40, y: rand() * 256 - 40, width: 55 + rand() * 80, height: 40 + rand() * 75)
                cg.setFillColor(UIColor(white: 0.24 + rand() * 0.18, alpha: 0.48).cgColor)
                cg.fillEllipse(in: rect)
            }
        }
    }

    static func concreteAlbedo() -> UIImage {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(white: 0.52, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            var seed: UInt64 = 303030
            func rand() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }
            for _ in 0..<3500 {
                let shade = 0.40 + rand() * 0.24
                cg.setFillColor(UIColor(white: shade, alpha: 0.7).cgColor)
                cg.fill(CGRect(x: rand() * 256, y: rand() * 256, width: 2, height: 2))
            }
            cg.setStrokeColor(UIColor(white: 0.30, alpha: 0.6).cgColor)
            cg.setLineWidth(3)
            cg.stroke(CGRect(x: 0, y: 0, width: 256, height: 128))
            cg.stroke(CGRect(x: 0, y: 128, width: 256, height: 128))
        }
    }

    static func waterNormal() -> UIImage {
        let size = 256
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let fx = Float(x) / Float(size) * Float.pi * 2.0
                let fy = Float(y) / Float(size) * Float.pi * 2.0
                let dx = cosf(fx * 4.0) * sinf(fy * 3.0) * 0.45 + cosf(fx * 9.0 + fy * 5.0) * 0.25
                let dy = sinf(fx * 3.0) * cosf(fy * 5.0) * 0.45 + sinf(fx * 7.0 - fy * 8.0) * 0.25
                let idx = (y * size + x) * 4
                pixels[idx] = UInt8(clamping: Int((dx * 0.5 + 0.5) * 255.0))
                pixels[idx + 1] = UInt8(clamping: Int((dy * 0.5 + 0.5) * 255.0))
                pixels[idx + 2] = 245
                pixels[idx + 3] = 255
            }
        }
        return makeImage(from: &pixels, width: size, height: size)
    }

    static func sunsetEquirectangularSky() -> UIImage {
        let size = CGSize(width: 1024, height: 512)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let colors = [
                UIColor(red: 0.04, green: 0.09, blue: 0.24, alpha: 1).cgColor,
                UIColor(red: 0.14, green: 0.30, blue: 0.58, alpha: 1).cgColor,
                UIColor(red: 0.65, green: 0.36, blue: 0.48, alpha: 1).cgColor,
                UIColor(red: 1.00, green: 0.62, blue: 0.32, alpha: 1).cgColor,
                UIColor(red: 1.00, green: 0.85, blue: 0.58, alpha: 1).cgColor,
                UIColor(red: 0.15, green: 0.16, blue: 0.22, alpha: 1).cgColor,
                UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1).cgColor
            ] as CFArray
            let locs: [CGFloat] = [0.0, 0.28, 0.42, 0.48, 0.51, 0.55, 1.0]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }

            // Glowing Solar Disc & Atmospheric Corona
            let sunCenter = CGPoint(x: size.width * 0.72, y: size.height * 0.45)
            let sunColors = [
                UIColor(red: 1.0, green: 0.98, blue: 0.90, alpha: 1.0).cgColor,
                UIColor(red: 1.0, green: 0.78, blue: 0.42, alpha: 0.65).cgColor,
                UIColor(red: 1.0, green: 0.45, blue: 0.20, alpha: 0.0).cgColor
            ] as CFArray
            if let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: sunColors, locations: [0.0, 0.25, 1.0]) {
                cg.drawRadialGradient(rad, startCenter: sunCenter, startRadius: 6, endCenter: sunCenter, endRadius: 170, options: [])
            }

            // Soft Sunset Cloud Ribbons
            for i in 0..<18 {
                let cx = CGFloat((i * 173) % 980)
                let cy = CGFloat(145 + (i * 29) % 95)
                let w = CGFloat(110 + (i * 37) % 160)
                let h = CGFloat(14 + (i * 11) % 24)
                cg.setFillColor(UIColor(red: 1.0, green: 0.72, blue: 0.56, alpha: 0.18).cgColor)
                cg.fillEllipse(in: CGRect(x: cx, y: cy, width: w, height: h))
            }
        }
    }

    static func buildingMaps(glow: UIColor) -> (diffuse: UIImage, emissive: UIImage) {
        let size = CGSize(width: 256, height: 512)
        let cols = 6, rows = 16
        let padX: CGFloat = 8, padY: CGFloat = 8
        let w = (size.width - padX * CGFloat(cols + 1)) / CGFloat(cols)
        let h = (size.height - padY * CGFloat(rows + 1)) / CGFloat(rows)

        let diffuse = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(red: 0.11, green: 0.13, blue: 0.18, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            // Concrete structural ribs
            cg.setFillColor(UIColor(red: 0.18, green: 0.20, blue: 0.26, alpha: 1).cgColor)
            for r in 0..<rows {
                cg.fill(CGRect(x: 0, y: CGFloat(r) * (h + padY), width: size.width, height: 3))
            }

            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(x: padX + CGFloat(c) * (w + padX), y: padY + CGFloat(r) * (h + padY), width: w, height: h)
                    let lit = ((r * 11 + c * 17 + r * c) % 5) != 0
                    cg.setFillColor((lit ? UIColor(red: 0.24, green: 0.30, blue: 0.42, alpha: 1) : UIColor(white: 0.06, alpha: 1)).cgColor)
                    cg.fill(rect)
                }
            }
        }

        let emissive = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor.black.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            for r in 0..<rows {
                for c in 0..<cols {
                    let hash = (r * 13 + c * 29 + r * c) % 7
                    if hash < 3 {
                        let rect = CGRect(x: padX + CGFloat(c) * (w + padX), y: padY + CGFloat(r) * (h + padY), width: w, height: h)
                        let alpha: CGFloat = hash == 0 ? 0.95 : 0.48
                        cg.setFillColor(glow.withAlphaComponent(alpha).cgColor)
                        cg.fill(rect)
                    }
                }
            }
        }

        return (diffuse, emissive)
    }

    static func softParticleDot() -> UIImage {
        let size = CGSize(width: 64, height: 64)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: 32, y: 32)
            let colors = [
                UIColor.white.cgColor,
                UIColor.white.withAlphaComponent(0.45).cgColor,
                UIColor.white.withAlphaComponent(0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.45, 1.0]) {
                cg.drawRadialGradient(grad, startCenter: center, startRadius: 1, endCenter: center, endRadius: 30, options: [])
            }
        }
    }

    /// Generates a real 256x16 (16x16x16) SceneKit 3D Color Grading LUT strip!
    static func generateColorLUT(preset: ColorGradingPreset) -> UIImage {
        let dim = 16
        let width = dim * dim
        let height = dim
        var pixels = [UInt8](repeating: 255, count: width * height * 4)

        for b in 0..<dim {
            for g in 0..<dim {
                for r in 0..<dim {
                    var rf = Float(r) / Float(dim - 1)
                    var gf = Float(g) / Float(dim - 1)
                    var bf = Float(b) / Float(dim - 1)

                    switch preset {
                    case .natural:
                        break
                    case .tealOrange:
                        // Push shadows toward cool teal, highlights toward warm amber + S-curve contrast
                        let lum = rf * 0.299 + gf * 0.587 + bf * 0.114
                        rf = rf * rf * (3.0 - 2.0 * rf) * 0.35 + rf * 0.65
                        gf = gf * gf * (3.0 - 2.0 * gf) * 0.35 + gf * 0.65
                        bf = bf * bf * (3.0 - 2.0 * bf) * 0.35 + bf * 0.65
                        rf = min(1, max(0, rf + lum * 0.12 - (1 - lum) * 0.06))
                        gf = min(1, max(0, gf + lum * 0.03))
                        bf = min(1, max(0, bf + (1 - lum) * 0.14 - lum * 0.08))
                    case .goldenSunset:
                        rf = min(1, powf(rf, 0.88) * 1.08 + 0.03)
                        gf = min(1, powf(gf, 0.96) * 1.01)
                        bf = min(1, powf(bf, 1.18) * 0.86)
                    case .cyberNeon:
                        let lum = rf * 0.299 + gf * 0.587 + bf * 0.114
                        rf = min(1, max(0, rf * 1.12 + (lum > 0.5 ? 0.08 : -0.02)))
                        gf = min(1, max(0, gf * 0.92 + (1 - lum) * 0.05))
                        bf = min(1, max(0, bf * 1.18 + 0.06))
                    }

                    let x = b * dim + r
                    let y = g
                    let idx = (y * width + x) * 4
                    pixels[idx] = UInt8(clamping: Int(rf * 255.0))
                    pixels[idx + 1] = UInt8(clamping: Int(gf * 255.0))
                    pixels[idx + 2] = UInt8(clamping: Int(bf * 255.0))
                    pixels[idx + 3] = 255
                }
            }
        }
        return makeImage(from: &pixels, width: width, height: height)
    }

    private static func makeImage(from pixels: inout [UInt8], width: Int, height: Int) -> UIImage {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let cg = ctx.makeImage() else {
            return UIImage()
        }
        return UIImage(cgImage: cg)
    }
}

// MARK: - SceneKit Custom Metal/GLSL Shader Library

private enum ShaderLibrary {
    /// Multi-directional ocean wave vertex displacement (SCNPlane in local XY, +Z is World Up)
    static let oceanWaveGeometry: String = """
    #pragma body
    vec3 p = _geometry.position.xyz;
    float t = u_time * 1.75;
    float w1 = sin(p.x * 0.045 + t) * cos(p.y * 0.038 + t * 0.72) * 1.05;
    float w2 = sin((p.x * 0.095 - p.y * 0.082) + t * 1.35) * 0.48;
    float w3 = cos(p.y * 0.16 + t * 2.15) * 0.22;
    _geometry.position.z += (w1 + w2 + w3);
    float dx = cos(p.x * 0.045 + t) * 0.045 * 1.05 + cos((p.x * 0.095 - p.y * 0.082) + t * 1.35) * 0.095 * 0.48;
    float dy = -sin(p.y * 0.038 + t * 0.72) * 0.038 * 1.05 - cos((p.x * 0.095 - p.y * 0.082) + t * 1.35) * 0.082 * 0.48;
    _geometry.normal = normalize(vec3(-dx, -dy, 1.0));
    """

    /// Wind-swaying vertex animation for palm foliage and track flags
    static let windSwayGeometry: String = """
    #pragma body
    float h = max(0.0, _geometry.position.y + 0.4);
    float t = u_time * 2.4;
    float phase = _geometry.position.x * 0.9 + _geometry.position.z * 1.1;
    _geometry.position.x += sin(t + phase) * 0.22 * h;
    _geometry.position.z += cos(t * 0.8 + phase) * 0.14 * h;
    """

    /// Procedural FBM micro-detail weathering & surface roughness noise
    static let proceduralNoiseSurface: String = """
    float pnHash(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }
    float pnNoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        float a = pnHash(i);
        float b = pnHash(i + vec2(1.0, 0.0));
        float c = pnHash(i + vec2(0.0, 1.0));
        float d = pnHash(i + vec2(1.0, 1.0));
        return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    }
    #pragma body
    vec2 uv = _surface.diffuseTexcoord * 14.0;
    float fbm = pnNoise(uv) * 0.65 + pnNoise(uv * 2.8 + vec2(3.1, 1.9)) * 0.35;
    _surface.diffuse.rgb *= mix(0.84, 1.15, fbm);
    _surface.roughness = clamp(_surface.roughness + (fbm - 0.5) * 0.26, 0.08, 0.98);
    """

    /// Metallic Fresnel & scratch edge-wear shader for bike chassis, ramps, and barriers
    static let edgeWearSurface: String = """
    float ewHash(vec2 p) {
        p = fract(p * vec2(234.34, 435.345));
        p += dot(p, p + 34.23);
        return fract(p.x * p.y);
    }
    #pragma body
    float ndv = clamp(dot(normalize(_surface.normal), normalize(_surface.view)), 0.0, 1.0);
    float rim = pow(1.0 - ndv, 2.7);
    float grit = ewHash(floor(_surface.diffuseTexcoord * 42.0));
    float wear = clamp(rim * (0.62 + 0.52 * grit), 0.0, 1.0);
    _surface.diffuse.rgb = mix(_surface.diffuse.rgb, vec3(0.82, 0.85, 0.90), wear * 0.42);
    _surface.metalness = clamp(_surface.metalness + wear * 0.45, 0.0, 1.0);
    _surface.roughness = clamp(_surface.roughness - wear * 0.30, 0.06, 1.0);
    """

    /// Animated dual-layer ocean & seabed caustics
    static let causticsSurface: String = """
    float causticsCell(vec2 uv, float t) {
        vec2 p = uv * 5.2;
        float v1 = sin(p.x * 1.4 + t + sin(p.y * 1.25 - t * 0.82));
        float v2 = sin(p.y * 1.55 - t * 1.08 + cos(p.x * 1.45 + t * 0.68));
        float c = abs(v1 + v2);
        return pow(clamp(1.0 - c * 0.52, 0.0, 1.0), 4.2);
    }
    #pragma body
    vec2 cuv = _surface.diffuseTexcoord * 18.0;
    float c1 = causticsCell(cuv, u_time * 1.35);
    float c2 = causticsCell(cuv * 1.38 + vec2(2.4, 3.1), -u_time * 1.05);
    float glow = clamp((c1 + c2) * 0.72, 0.0, 1.0);
    _surface.emission.rgb += vec3(0.14, 0.76, 0.98) * glow * 0.92;
    """

    /// Soft Fresnel-faded volumetric light cones & sun god-ray shafts
    static let volumetricBeamFragment: String = """
    #pragma body
    float ndv = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    float softEdge = pow(clamp(ndv, 0.0, 1.0), 1.65);
    float vFade = smoothstep(0.0, 0.22, _surface.diffuseTexcoord.y) * (1.0 - smoothstep(0.55, 1.0, _surface.diffuseTexcoord.y));
    float dust = 0.86 + 0.14 * sin(u_time * 1.5 + _surface.diffuseTexcoord.y * 10.0 + _surface.diffuseTexcoord.x * 6.0);
    _output.color.a *= softEdge * vFade * dust;
    """

    /// Exhaust & highway thermal shimmer heat-haze distortion card
    static let heatHazeFragment: String = """
    #pragma body
    vec2 uv = _surface.diffuseTexcoord;
    float w1 = sin(uv.y * 26.0 - u_time * 22.0 + sin(uv.x * 16.0 + u_time * 9.0));
    float w2 = cos(uv.x * 22.0 + u_time * 16.0 - uv.y * 18.0);
    float shimmer = (w1 * 0.5 + w2 * 0.5) * 0.5 + 0.5;
    float dist = clamp(length((uv - vec2(0.5, 0.5)) * 2.0), 0.0, 1.0);
    float mask = pow(1.0 - dist, 1.7) * shimmer;
    _output.color.rgb = mix(vec3(1.0, 0.58, 0.22), vec3(0.82, 0.92, 1.0), uv.y);
    _output.color.a = mask * 0.42;
    """
}

// MARK: - 3D Boids Flocking Simulation

private final class BoidsSystem {
    struct Boid {
        var pos: SIMD3<Float>
        var vel: SIMD3<Float>
        let node: SCNNode
        let leftWing: SCNNode
        let rightWing: SCNNode
        let flapOffset: Float
    }

    let containerNode = SCNNode()
    private var boids: [Boid] = []
    private var timeAccum: Float = 0

    init(count: Int = 36) {
        let bodyMat = SCNMaterial()
        bodyMat.lightingModel = .physicallyBased
        bodyMat.diffuse.contents = UIColor(white: 0.95, alpha: 1)
        bodyMat.emission.contents = UIColor(red: 0.35, green: 0.85, blue: 1.0, alpha: 1)
        bodyMat.emission.intensity = 0.45

        let bodyGeo = SCNCone(topRadius: 0.04, bottomRadius: 0.16, height: 0.9)
        bodyGeo.materials = [bodyMat]

        let wingGeo = SCNBox(width: 0.72, height: 0.04, length: 0.28, chamferRadius: 0.01)
        wingGeo.materials = [bodyMat]

        for i in 0..<count {
            let root = SCNNode()
            let body = SCNNode(geometry: bodyGeo)
            body.eulerAngles.x = -.pi / 2
            root.addChildNode(body)

            let lw = SCNNode(geometry: wingGeo)
            lw.position = SCNVector3(-0.36, 0, 0)
            root.addChildNode(lw)

            let rw = SCNNode(geometry: wingGeo)
            rw.position = SCNVector3(0.36, 0, 0)
            root.addChildNode(rw)

            let angle = Float(i) * 0.55
            let radius = 40.0 + Float(i % 7) * 24.0
            let pos = SIMD3<Float>(
                cos(angle) * radius + 110.0,
                32.0 + Float(i % 5) * 9.0,
                sin(angle) * radius - 40.0
            )
            let vel = SIMD3<Float>(-sin(angle) * 18.0, 0, cos(angle) * 18.0)

            root.position = SCNVector3(pos.x, pos.y, pos.z)
            containerNode.addChildNode(root)
            boids.append(Boid(pos: pos, vel: vel, node: root, leftWing: lw, rightWing: rw, flapOffset: Float(i) * 0.7))
        }
    }

    func update(dt: Float, focusPoint: SIMD3<Float>, enabled: Bool) {
        containerNode.isHidden = !enabled
        guard enabled else { return }

        timeAccum += dt
        let count = boids.count
        let neighborRadiusSq: Float = 38.0 * 38.0
        let sepRadiusSq: Float = 11.0 * 11.0
        let orbitTarget = SIMD3<Float>(focusPoint.x * 0.65 + 40.0, 48.0, focusPoint.z * 0.65 - 20.0)

        for i in 0..<count {
            var sep = SIMD3<Float>.zero
            var align = SIMD3<Float>.zero
            var coh = SIMD3<Float>.zero
            var neighbors: Float = 0

            let p = boids[i].pos
            for j in 0..<count where i != j {
                let diff = boids[j].pos - p
                let dSq = simd_length_squared(diff)
                if dSq < neighborRadiusSq && dSq > 0.001 {
                    align += boids[j].vel
                    coh += boids[j].pos
                    neighbors += 1
                    if dSq < sepRadiusSq {
                        sep -= diff / max(dSq, 1.0)
                    }
                }
            }

            var accel = SIMD3<Float>.zero
            if neighbors > 0 {
                align = (align / neighbors) - boids[i].vel
                coh = ((coh / neighbors) - p)
                accel += sep * 26.0 + align * 1.1 + coh * 0.25
            }

            // Gentle attraction toward sky area over the rider
            let toTarget = orbitTarget - p
            accel += toTarget * 0.08

            // Keep inside 1km map & clear of ground
            if p.y < 24.0 { accel.y += (24.0 - p.y) * 2.5 }
            if p.y > 95.0 { accel.y -= (p.y - 95.0) * 2.0 }
            if abs(p.x) > 420 { accel.x -= sign(p.x) * 18.0 }
            if abs(p.z) > 420 { accel.z -= sign(p.z) * 18.0 }

            var v = boids[i].vel + accel * dt
            let spd = simd_length(v)
            let clampedSpd = min(32.0, max(14.0, spd))
            if spd > 0.001 {
                v = (v / spd) * clampedSpd
            }

            boids[i].vel = v
            boids[i].pos += v * dt

            let b = boids[i]
            b.node.position = SCNVector3(b.pos.x, b.pos.y, b.pos.z)
            let yaw = atan2(-v.x, -v.z)
            let horiz = max(0.01, sqrt(v.x * v.x + v.z * v.z))
            let pitch = atan2(v.y, horiz)
            b.node.eulerAngles = SCNVector3(pitch, yaw, 0)

            let flap = sin(timeAccum * 9.5 + b.flapOffset) * 0.58
            b.leftWing.eulerAngles.z = flap
            b.rightWing.eulerAngles.z = -flap
        }
    }
}

// MARK: - Procedural V4 Sportbike Engine Audio Synth

private final class EngineAudioSynth {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = NSLock()
    private var targetFreq: Float = 52.0
    private var targetGain: Float = 0.0
    private var currentFreq: Float = 52.0
    private var phase1: Float = 0
    private var phase2: Float = 0
    private var isStarted = false

    func start() {
        guard !isStarted else { return }
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)

            let format = engine.outputNode.inputFormat(forBus: 0)
            let sampleRate = Float(format.sampleRate > 0 ? format.sampleRate : 44100.0)

            let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
                guard let self else { return noErr }
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)

                self.lock.lock()
                let tFreq = self.targetFreq
                let tGain = self.targetGain
                self.lock.unlock()

                for frame in 0..<Int(frameCount) {
                    self.currentFreq += (tFreq - self.currentFreq) * 0.0018
                    let step1 = (self.currentFreq / sampleRate) * Float.pi * 2.0
                    let step2 = (self.currentFreq * 1.505 / sampleRate) * Float.pi * 2.0
                    self.phase1 += step1
                    self.phase2 += step2
                    if self.phase1 > Float.pi * 2.0 { self.phase1 -= Float.pi * 2.0 }
                    if self.phase2 > Float.pi * 2.0 { self.phase2 -= Float.pi * 2.0 }

                    // Aggressive V4 saw/harmonic growl
                    let raw = sinf(self.phase1) * 0.45
                        + sinf(self.phase1 * 2.0) * 0.30
                        + sinf(self.phase2) * 0.18
                        + sinf(self.phase1 * 3.0) * 0.12
                    let shaped = tanhf(raw * 1.9) * tGain

                    for buffer in abl {
                        if let ptr = buffer.mData?.assumingMemoryBound(to: Float.self) {
                            ptr[frame] = shaped
                        }
                    }
                }
                return noErr
            }

            sourceNode = node
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            try engine.start()
            isStarted = true
        } catch {
            // Silently ignore if audio hardware unavailable
        }
    }

    func update(rpmRatio: Float, throttle: Bool, muted: Bool, active: Bool) {
        lock.lock()
        if muted || !active {
            targetGain = 0.0
        } else {
            targetFreq = 46.0 + rpmRatio * 185.0
            targetGain = throttle ? 0.11 : 0.055
        }
        lock.unlock()
    }
}

// MARK: - Zero-Latency UIKit Multi-Touch Controls Overlay

struct MultiTouchControlsView: UIViewRepresentable {
    let inputState: InputState

    func makeUIView(context: Context) -> MultiTouchPadUIView {
        MultiTouchPadUIView(inputState: inputState)
    }

    func updateUIView(_ uiView: MultiTouchPadUIView, context: Context) {}
}

final class MultiTouchPadUIView: UIView {
    private enum PadID: CaseIterable {
        case left, right, brake, gas, boost
    }

    private let inputState: InputState
    private var padViews: [PadID: UIView] = [:]
    private var padIcons: [PadID: UIImageView] = [:]
    private var padLabels: [PadID: UILabel] = [:]
    private var padAccents: [PadID: UIColor] = [:]
    private var activeTouches: [UITouch: PadID] = [:]

    init(inputState: InputState) {
        self.inputState = inputState
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isOpaque = false
        setupPads()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupPads() {
        let specs: [(PadID, String, String, UIColor)] = [
            (.left, "chevron.left", "LEFT", .systemCyan),
            (.right, "chevron.right", "RIGHT", .systemCyan),
            (.brake, "octagon.fill", "BRAKE", .systemRed),
            (.gas, "flame.fill", "GAS", .systemGreen),
            (.boost, "bolt.fill", "NITRO", .systemOrange)
        ]

        for (id, symbol, title, color) in specs {
            let box = UIView()
            box.isUserInteractionEnabled = false
            box.backgroundColor = UIColor.black.withAlphaComponent(0.46)
            box.layer.cornerRadius = 20
            box.layer.borderWidth = 2
            box.layer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor

            let cfg = UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
            let img = UIImageView(image: UIImage(systemName: symbol, withConfiguration: cfg))
            img.tintColor = .white
            img.contentMode = .scaleAspectFit

            let lbl = UILabel()
            lbl.text = title
            lbl.font = UIFont.systemFont(ofSize: 10, weight: .black)
            lbl.textColor = .white
            lbl.textAlignment = .center

            box.addSubview(img)
            box.addSubview(lbl)
            addSubview(box)

            padViews[id] = box
            padIcons[id] = img
            padLabels[id] = lbl
            padAccents[id] = color
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let h = bounds.height
        let safe = safeAreaInsets
        let marginX: CGFloat = max(20, safe.left + 12)
        let marginR: CGFloat = max(20, safe.right + 12)
        let bottomY = h - max(18, safe.bottom + 10)

        let steerW: CGFloat = min(92, w * 0.13)
        let steerH: CGFloat = 78
        let gap: CGFloat = 14

        padViews[.left]?.frame = CGRect(x: marginX, y: bottomY - steerH, width: steerW, height: steerH)
        padViews[.right]?.frame = CGRect(x: marginX + steerW + gap, y: bottomY - steerH, width: steerW, height: steerH)

        let gasW: CGFloat = min(98, w * 0.14)
        let gasH: CGFloat = 94
        let brakeW: CGFloat = min(82, w * 0.12)
        let brakeH: CGFloat = 76
        let boostW: CGFloat = gasW
        let boostH: CGFloat = 52

        padViews[.gas]?.frame = CGRect(x: w - marginR - gasW, y: bottomY - gasH, width: gasW, height: gasH)
        padViews[.brake]?.frame = CGRect(x: w - marginR - gasW - gap - brakeW, y: bottomY - brakeH, width: brakeW, height: brakeH)
        padViews[.boost]?.frame = CGRect(x: w - marginR - boostW, y: bottomY - gasH - 12 - boostH, width: boostW, height: boostH)

        for id in PadID.allCases {
            guard let box = padViews[id], let img = padIcons[id], let lbl = padLabels[id] else { continue }
            let bw = box.bounds.width
            let bh = box.bounds.height
            img.frame = CGRect(x: 0, y: bh * 0.16, width: bw, height: bh * 0.44)
            lbl.frame = CGRect(x: 0, y: bh * 0.64, width: bw, height: bh * 0.24)
        }
    }

    /// Pass through touches that aren't hitting one of our control pads so SwiftUI HUD buttons remain tappable
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        return padAt(point: point) != nil
    }

    private func padAt(point: CGPoint) -> PadID? {
        for id in PadID.allCases {
            if let frame = padViews[id]?.frame.insetBy(dx: -8, dy: -8), frame.contains(point) {
                return id
            }
        }
        return nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let loc = t.location(in: self)
            if let pad = padAt(point: loc) {
                activeTouches[t] = pad
            }
        }
        syncState()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let loc = t.location(in: self)
            // Allow smooth thumb sliding across Left <-> Right or Gas <-> Boost
            if let pad = padAt(point: loc) {
                activeTouches[t] = pad
            } else {
                activeTouches.removeValue(forKey: t)
            }
        }
        syncState()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { activeTouches.removeValue(forKey: t) }
        syncState()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { activeTouches.removeValue(forKey: t) }
        syncState()
    }

    private func syncState() {
        let activeSet = Set(activeTouches.values)
        inputState.updateControls(
            left: activeSet.contains(.left),
            right: activeSet.contains(.right),
            gas: activeSet.contains(.gas),
            brake: activeSet.contains(.brake),
            boost: activeSet.contains(.boost)
        )

        for id in PadID.allCases {
            let pressed = activeSet.contains(id)
            guard let box = padViews[id], let img = padIcons[id], let lbl = padLabels[id], let accent = padAccents[id] else { continue }
            box.backgroundColor = pressed ? accent : UIColor.black.withAlphaComponent(0.46)
            box.layer.borderColor = pressed ? accent.cgColor : UIColor.white.withAlphaComponent(0.28).cgColor
            box.transform = pressed ? CGAffineTransform(scaleX: 0.93, y: 0.93) : .identity
            img.tintColor = pressed ? .black : .white
            lbl.textColor = pressed ? .black : .white
        }
    }
}

// MARK: - World Physics Primitives

private struct WorldBoxCollider {
    let minX: Float
    let maxX: Float
    let minZ: Float
    let maxZ: Float
}

private struct WorldRampZone {
    let centerX: Float
    let centerZ: Float
    let width: Float
    let length: Float
    let height: Float
    let yaw: Float

    func sample(x: Float, z: Float) -> (y: Float, slopePitch: Float)? {
        let dx = x - centerX
        let dz = z - centerZ
        let c = cos(-yaw)
        let s = sin(-yaw)
        let lx = dx * c + dz * s
        let lz = -dx * s + dz * c

        let hw = width * 0.5
        let hl = length * 0.5
        guard abs(lx) <= hw, abs(lz) <= hl else { return nil }

        let progress = (-lz + hl) / length
        let surfaceY = max(0, min(height, progress * height))
        return (surfaceY, atan2(height, length))
    }
}

// MARK: - SceneKit 3D Open-World Engine (1km x 1km)

final class MotoGameEngine: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    private let session: GameSession
    private weak var scnView: SCNView?

    // Bike Rig (Nested cleanly for suspension, pitch, lean, fork steer, and spinning wheels)
    private let bikeRoot = SCNNode()
    private let suspensionNode = SCNNode()
    private let leanNode = SCNNode()
    private let frontForkPivot = SCNNode()
    private let frontWheelSpinNode = SCNNode()
    private let rearWheelSpinNode = SCNNode()
    private let riderTorsoNode = SCNNode()
    private let exhaustFlameLeft = SCNNode()
    private let exhaustFlameRight = SCNNode()
    private let exhaustHeatHazeNode = SCNNode()
    private let rearTireSmokeNode = SCNNode()
    private let collisionSparksNode = SCNNode()
    private let bikeUnderglowLight = SCNLight()
    private var brakeLightMaterial = SCNMaterial()

    // BULLETPROOF Dual-Node Camera Rig (Pivot handles LookAt; Child handles Local Roll/Shake -> NEVER FLIPS UPSIDE DOWN!)
    private let cameraPivotNode = SCNNode()
    private let cameraNode = SCNNode()
    private let sunLightNode = SCNNode()
    private let godRaysRigNode = SCNNode()

    // Dynamic World Groups (for live Graphics Lab toggling)
    private let volumetricConesGroup = SCNNode()
    private let instancedPropsGroup = SCNNode()
    private let heatHazeMirageGroup = SCNNode()
    private let palmFoliageMaterial = SCNMaterial()
    private let oceanWaveMaterial = SCNMaterial()
    private let seabedCausticsMaterial = SCNMaterial()
    private var oceanReflectiveFloorNode: SCNNode?
    private var plazaReflectiveFloorNode: SCNNode?

    private var asphaltMaterials: [SCNMaterial] = []
    private var concreteMaterials: [SCNMaterial] = []
    private var edgeWearMaterials: [SCNMaterial] = []
    private var buildingEmissiveMaterials: [(mat: SCNMaterial, map: UIImage, color: UIColor)] = []
    private var staticEmissiveMaterials: [(mat: SCNMaterial, baseIntensity: CGFloat)] = []

    // Subsystems
    private let boids = BoidsSystem(count: 38)
    private let audio = EngineAudioSynth()
    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let heavyHaptic = UIImpactFeedbackGenerator(style: .heavy)

    // World Data (1km x 1km = -500m to +500m)
    private var colliders: [WorldBoxCollider] = []
    private var ramps: [WorldRampZone] = []
    private let mapHalfSize: Float = 485.0

    // Bike Physics State
    private var position = SIMD3<Float>(0, 0, 120)
    private var velocityY: Float = 0
    private var speed: Float = 0               // m/s
    private var heading: Float = 0             // radians (0 = -Z)
    private var leanAngle: Float = 0
    private var pitchAngle: Float = 0
    private var forkAngle: Float = 0
    private var wheelAngle: Float = 0
    private var isGrounded: Bool = true
    private var driftIntensity: Float = 0
    private var airTime: Float = 0

    // Suspension Spring-Damper
    private var suspOffset: Float = 0
    private var suspVel: Float = 0

    // Gearbox & Boost
    private var currentGear: Int = 1
    private var rpmRatio: Float = 0.14
    private var boostEnergy: Float = 1.0
    private var isBoosting: Bool = false

    // Camera Spring State
    private var camWorldPos = SIMD3<Float>(0, 3.2, 128)
    private var camShake: Float = 0
    private var homeOrbitAngle: Float = 0.6

    // Thread-safe synced flags
    private let stateLock = NSLock()
    private var _screenMode: AppScreen = .loading
    private var _isPaused: Bool = false
    private var _audioMuted: Bool = false
    private var _cameraMode: CameraMode = .chase
    private var _boidsEnabled: Bool = true
    private var _heatHazeEnabled: Bool = true

    // Render Timing
    private var lastFrameTime: TimeInterval = 0
    private var lastHUDTime: TimeInterval = 0
    private var fpsAccumFrames: Int = 0
    private var fpsWindowStart: TimeInterval = 0
    private var measuredFPS: Int = 60
    private var isSceneBuilt: Bool = false

    // Physics Tuning
    private let topNormalSpeed: Float = 76.0   // ~273 KM/H
    private let topBoostSpeed: Float = 96.0    // ~345 KM/H
    private let wheelRadius: Float = 0.34

    init(session: GameSession) {
        self.session = session
        super.init()
    }

    func attach(view: SCNView) {
        self.scnView = view
        view.scene = scene
        view.delegate = self
        view.isPlaying = true
        view.rendersContinuously = true
        view.preferredFramesPerSecond = 60
        view.allowsCameraControl = false
        view.backgroundColor = .black
    }

    func syncRuntimeFlags(screen: AppScreen, paused: Bool, muted: Bool, camera: CameraMode, graphics: GraphicsSettings) {
        stateLock.lock()
        _screenMode = screen
        _isPaused = paused
        _audioMuted = muted
        _cameraMode = camera
        _boidsEnabled = graphics.boidsEnabled
        _heatHazeEnabled = graphics.heatHazeEnabled
        stateLock.unlock()

        if screen == .playing {
            audio.start()
        }
    }

    // MARK: - Asynchronous 1km World Construction

    @MainActor
    func buildWorldAsync() async {
        guard !isSceneBuilt else { return }

        session.appendLog("Configuring HDR Lighting, Sun Shadows & Fog...", progress: 0.85)
        setupLightingAndAtmosphere()
        setupCameraRig()

        session.appendLog("Constructing 1km × 1km Coastal City & Highway...", progress: 0.89)
        buildOneKilometerWorld()
        await Task.yield()

        session.appendLog("Assembling Sportbike, Rider & Particle Systems...", progress: 0.94)
        buildSportbikeAndRider()
        buildGodRays()
        scene.rootNode.addChildNode(boids.containerNode)
        await Task.yield()

        session.appendLog("Compiling Shaders, LUTs & Instanced Props...", progress: 0.98)
        resetBike()
        applyGraphicsSettings(session.graphics)
        isSceneBuilt = true

        session.appendLog("Ready to Launch!", progress: 1.0)
        try? await Task.sleep(nanoseconds: 280_000_000)
        session.screen = .home
    }

    // MARK: - Lighting, Skybox & Fog

    private func setupLightingAndAtmosphere() {
        let store = session.assetStore
        let sky = store.skyEnvironment(useRemote: session.graphics.pbrTexturesEnabled)
        scene.background.contents = sky
        scene.lightingEnvironment.contents = sky
        scene.lightingEnvironment.intensity = 1.25

        // Atmospheric distance horizon haze (hides edges of the 1km world cleanly)
        scene.fogStartDistance = 260
        scene.fogEndDistance = 780
        scene.fogDensityExponent = 1.65
        scene.fogColor = UIColor(red: 0.72, green: 0.56, blue: 0.50, alpha: 1.0)

        // Directional Golden Sun with High-Res Tracking Shadow Map
        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 1850
        sun.color = UIColor(red: 1.0, green: 0.90, blue: 0.76, alpha: 1.0)
        sun.castsShadow = true
        sun.shadowMode = .deferred
        sun.shadowColor = UIColor.black.withAlphaComponent(0.55)
        sun.shadowRadius = 2.4
        sun.shadowSampleCount = 8
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.automaticallyAdjustsShadowProjection = false
        sun.orthographicScale = 64
        sun.zNear = 2
        sun.zFar = 220

        sunLightNode.light = sun
        sunLightNode.eulerAngles = SCNVector3(-Float.pi / 3.4, Float.pi / 4.2, 0)
        scene.rootNode.addChildNode(sunLightNode)

        // Sky Fill Ambient
        let fill = SCNLight()
        fill.type = .ambient
        fill.intensity = 240
        fill.color = UIColor(red: 0.42, green: 0.56, blue: 0.84, alpha: 1.0)
        let fillNode = SCNNode()
        fillNode.light = fill
        scene.rootNode.addChildNode(fillNode)
    }

    private func setupCameraRig() {
        let cam = SCNCamera()
        cam.fieldOfView = 66
        cam.zNear = 0.25
        cam.zFar = 1150
        cam.wantsHDR = true
        cam.wantsExposureAdaptation = true
        cam.exposureOffset = 0.08
        cam.minimumExposure = -1.2
        cam.maximumExposure = 2.4
        cam.bloomIntensity = 0.75
        cam.bloomThreshold = 0.82
        cam.bloomBlurRadius = 6.5

        cameraNode.camera = cam
        cameraPivotNode.addChildNode(cameraNode)
        scene.rootNode.addChildNode(cameraPivotNode)
    }

    // MARK: - Live Graphics Options Application

    @MainActor
    func applyGraphicsSettings(_ g: GraphicsSettings) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.15

        // 1. Anti-Aliasing
        scnView?.antialiasingMode = g.antiAliasing.scnMode

        // 2. Bloom
        if let cam = cameraNode.camera {
            cam.bloomIntensity = g.bloomEnabled ? CGFloat(g.bloomIntensity) : 0.0
            cam.bloomThreshold = 0.78
            cam.bloomBlurRadius = 6.5

            // 10. Color Grading LUT
            if g.colorGrading == .natural {
                cam.colorGrading.contents = nil
                cam.colorGrading.intensity = 0.0
            } else {
                cam.colorGrading.contents = session.assetStore.colorLUTs[g.colorGrading]
                cam.colorGrading.intensity = 0.92
            }
        }

        // 3. God Rays
        godRaysRigNode.isHidden = !g.godRaysEnabled

        // 4. PBR Textures (Remote CDN vs Procedural Fallback)
        let store = session.assetStore
        let sky = store.skyEnvironment(useRemote: g.pbrTexturesEnabled)
        scene.background.contents = sky
        scene.lightingEnvironment.contents = sky

        let aDiff = store.asphaltDiffuse(useRemote: g.pbrTexturesEnabled)
        let aNor = store.asphaltNormal(useRemote: g.pbrTexturesEnabled)
        let aRough = store.asphaltRoughness(useRemote: g.pbrTexturesEnabled)
        for mat in asphaltMaterials {
            mat.diffuse.contents = aDiff
            mat.normal.contents = aNor
            mat.normal.intensity = g.pbrTexturesEnabled ? 0.85 : 0.45
            mat.roughness.contents = aRough
        }

        let cDiff = store.concreteDiffuse(useRemote: g.pbrTexturesEnabled)
        let cNor = store.concreteNormal(useRemote: g.pbrTexturesEnabled)
        let cRough = store.concreteRoughness(useRemote: g.pbrTexturesEnabled)
        for mat in concreteMaterials {
            mat.diffuse.contents = cDiff
            mat.normal.contents = cNor
            mat.roughness.contents = cRough
        }

        oceanWaveMaterial.normal.contents = store.waterNormal(useRemote: g.pbrTexturesEnabled)

        // 5. Procedural Noise Shader Modifier
        for mat in asphaltMaterials + concreteMaterials {
            var mods = mat.shaderModifiers ?? [:]
            if g.proceduralNoiseEnabled {
                mods[.surface] = ShaderLibrary.proceduralNoiseSurface
            } else {
                mods.removeValue(forKey: .surface)
            }
            mat.shaderModifiers = mods.isEmpty ? nil : mods
        }

        // 6. Edge Wear Shader Modifier
        for mat in edgeWearMaterials {
            var mods = mat.shaderModifiers ?? [:]
            if g.edgeWearEnabled {
                mods[.surface] = ShaderLibrary.edgeWearSurface
            } else {
                mods.removeValue(forKey: .surface)
            }
            mat.shaderModifiers = mods.isEmpty ? nil : mods
        }

        // 7. Procedural Instancing Visibility
        instancedPropsGroup.isHidden = !g.proceduralInstancingEnabled

        // 8. Volumetric Lights
        volumetricConesGroup.isHidden = !g.volumetricLightEnabled

        // 9. Planar Reflections & Caustics
        oceanReflectiveFloorNode?.isHidden = !g.planarReflectionsEnabled
        plazaReflectiveFloorNode?.isHidden = !g.planarReflectionsEnabled

        var oceanMods: [SCNShaderModifierEntryPoint: String] = [:]
        if g.waveShadersEnabled {
            oceanMods[.geometry] = ShaderLibrary.oceanWaveGeometry
        }
        if g.causticsEnabled {
            oceanMods[.surface] = ShaderLibrary.causticsSurface
        }
        oceanWaveMaterial.shaderModifiers = oceanMods.isEmpty ? nil : oceanMods

        var seabedMods: [SCNShaderModifierEntryPoint: String] = [:]
        if g.causticsEnabled {
            seabedMods[.surface] = ShaderLibrary.causticsSurface
        }
        seabedCausticsMaterial.shaderModifiers = seabedMods.isEmpty ? nil : seabedMods

        // 11. Emissive Maps
        for item in buildingEmissiveMaterials {
            item.mat.emission.contents = g.emissiveMapsEnabled ? item.map : UIColor.black
            item.mat.emission.intensity = g.emissiveMapsEnabled ? 0.95 : 0.0
        }
        for item in staticEmissiveMaterials {
            item.mat.emission.intensity = g.emissiveMapsEnabled ? item.baseIntensity : 0.0
        }
        bikeUnderglowLight.intensity = g.emissiveMapsEnabled ? 720 : 0

        // 12. Wave Shaders & Vertex Animations (Palms)
        if g.waveShadersEnabled {
            palmFoliageMaterial.shaderModifiers = [.geometry: ShaderLibrary.windSwayGeometry]
        } else {
            palmFoliageMaterial.shaderModifiers = nil
        }

        // 13. Heat Haze
        exhaustHeatHazeNode.isHidden = !g.heatHazeEnabled
        heatHazeMirageGroup.isHidden = !g.heatHazeEnabled

        SCNTransaction.commit()

        syncRuntimeFlags(
            screen: session.screen,
            paused: session.isPaused,
            muted: session.audioMuted,
            camera: session.cameraMode,
            graphics: g
        )
    }

    // MARK: - 1km × 1km Open-World Map Builder

    private func buildOneKilometerWorld() {
        let store = session.assetStore

        // 1. Master 1000m x 1000m Asphalt / Coastal Island Base
        let roadMat = SCNMaterial()
        roadMat.lightingModel = .physicallyBased
        roadMat.diffuse.contents = store.asphaltDiffuse(useRemote: true)
        roadMat.normal.contents = store.asphaltNormal(useRemote: true)
        roadMat.roughness.contents = store.asphaltRoughness(useRemote: true)
        roadMat.metalness.contents = 0.06
        for prop in [roadMat.diffuse, roadMat.normal, roadMat.roughness] {
            prop.wrapS = .repeat
            prop.wrapT = .repeat
            prop.contentsTransform = SCNMatrix4MakeScale(140, 140, 1)
        }
        asphaltMaterials.append(roadMat)

        // Land ground covering X: [-500, 180], Z: [-500, 500] (East side opens to the Ocean Bay!)
        let landPlane = SCNNode(geometry: SCNPlane(width: 720, height: 1020))
        landPlane.geometry?.materials = [roadMat]
        landPlane.position = SCNVector3(-140, 0, 0)
        landPlane.eulerAngles.x = -.pi / 2
        landPlane.castsShadow = false
        scene.rootNode.addChildNode(landPlane)

        // 2. Coastal Bay: Sandy Beach, Caustics Seabed, Vertex-Wave Ocean & Planar Reflection Layer
        buildCoastalBay()

        // 3. Wet Planar-Reflective Downtown Plaza
        buildReflectiveDowntownPlaza()

        // 4. Grand 1km Highway Markings & Emissive Cat-Eye Studs
        buildHighwayMarkings()

        // 5. Downtown Skyscraper Skyline (West & Central-West District)
        buildDowntownDistrict()

        // 6. Stunt Arena & 8 Mega Ramps (North & Center-East)
        buildStuntArenaAndRamps()

        // 7. Rideable Coastal Pier (Extends Over the Vertex-Wave Ocean!)
        buildCoastalPier()

        // 8. Perimeter Mountain Cliffs Framing the 1km World
        buildPerimeterMountains()

        // 9. Procedural Instanced Props (Streetlamps, Volumetric Light Cones, Barriers, Palms, Highway Arches)
        buildInstancedWorldProps()

        // 10. Highway Thermal Mirage Heat Haze Cards
        buildHighwayHeatMirages()
    }

    private func buildCoastalBay() {
        // Beach Strip along X = 218..248
        let sandMat = makePBR(color: UIColor(red: 0.78, green: 0.67, blue: 0.48, alpha: 1), metalness: 0.02, roughness: 0.92)
        let beach = SCNNode(geometry: SCNBox(width: 34, height: 0.4, length: 1020, chamferRadius: 0.1))
        beach.geometry?.materials = [sandMat]
        beach.position = SCNVector3(232, -0.22, 0)
        beach.castsShadow = false
        scene.rootNode.addChildNode(beach)

        // Shallow Seabed with Animated Caustics Shader
        seabedCausticsMaterial.lightingModel = .physicallyBased
        seabedCausticsMaterial.diffuse.contents = UIColor(red: 0.05, green: 0.24, blue: 0.34, alpha: 1)
        seabedCausticsMaterial.roughness.contents = 0.85
        seabedCausticsMaterial.metalness.contents = 0.05

        let seabed = SCNNode(geometry: SCNPlane(width: 420, height: 1120))
        seabed.geometry?.materials = [seabedCausticsMaterial]
        seabed.position = SCNVector3(410, -4.5, 0)
        seabed.eulerAngles.x = -.pi / 2
        scene.rootNode.addChildNode(seabed)

        // Subdivided Ocean Surface with GPU Vertex Wave Shader & Caustics
        let oceanGeo = SCNPlane(width: 460, height: 1160)
        oceanGeo.widthSegmentCount = 56
        oceanGeo.heightSegmentCount = 72

        oceanWaveMaterial.lightingModel = .physicallyBased
        oceanWaveMaterial.diffuse.contents = UIColor(red: 0.04, green: 0.30, blue: 0.46, alpha: 0.82)
        oceanWaveMaterial.normal.contents = session.assetStore.waterNormal(useRemote: true)
        oceanWaveMaterial.normal.wrapS = .repeat
        oceanWaveMaterial.normal.wrapT = .repeat
        oceanWaveMaterial.normal.contentsTransform = SCNMatrix4MakeScale(24, 52, 1)
        oceanWaveMaterial.normal.intensity = 0.75
        oceanWaveMaterial.roughness.contents = 0.10
        oceanWaveMaterial.metalness.contents = 0.35
        oceanWaveMaterial.transparency = 0.82

        let oceanNode = SCNNode(geometry: oceanGeo)
        oceanNode.geometry?.materials = [oceanWaveMaterial]
        oceanNode.position = SCNVector3(425, -0.75, 0)
        oceanNode.eulerAngles.x = -.pi / 2
        oceanNode.castsShadow = false
        scene.rootNode.addChildNode(oceanNode)

        // Planar Reflection Floor Layer over the Coastal Bay
        let reflectFloor = SCNFloor()
        reflectFloor.width = 440
        reflectFloor.length = 1100
        reflectFloor.reflectivity = 0.42
        reflectFloor.reflectionFalloffStart = 2.0
        reflectFloor.reflectionFalloffEnd = 160.0
        reflectFloor.reflectionResolutionScaleFactor = 0.5
        let rfMat = SCNMaterial()
        rfMat.lightingModel = .physicallyBased
        rfMat.diffuse.contents = UIColor(red: 0.04, green: 0.22, blue: 0.36, alpha: 0.32)
        rfMat.roughness.contents = 0.06
        rfMat.metalness.contents = 0.2
        rfMat.transparency = 0.34
        reflectFloor.materials = [rfMat]

        let rfNode = SCNNode(geometry: reflectFloor)
        rfNode.position = SCNVector3(425, -0.45, 0)
        scene.rootNode.addChildNode(rfNode)
        oceanReflectiveFloorNode = rfNode

        // Coastal seawall guardrail preventing riding straight into deep ocean (except at Pier opening!)
        addBarrier(x: 222, z: -260, width: 2.4, length: 420, height: 1.5)
        addBarrier(x: 222, z: 260, width: 2.4, length: 420, height: 1.5)
    }

    private func buildReflectiveDowntownPlaza() {
        let wetFloor = SCNFloor()
        wetFloor.width = 160
        wetFloor.length = 260
        wetFloor.reflectivity = 0.28
        wetFloor.reflectionFalloffStart = 0.5
        wetFloor.reflectionFalloffEnd = 75.0
        wetFloor.reflectionResolutionScaleFactor = 0.5

        let wetMat = SCNMaterial()
        wetMat.lightingModel = .physicallyBased
        wetMat.diffuse.contents = UIColor(white: 0.08, alpha: 0.26)
        wetMat.roughness.contents = 0.08
        wetMat.metalness.contents = 0.15
        wetMat.transparency = 0.26
        wetFloor.materials = [wetMat]

        let node = SCNNode(geometry: wetFloor)
        node.position = SCNVector3(0, 0.025, 10)
        scene.rootNode.addChildNode(node)
        plazaReflectiveFloorNode = node
    }

    private func buildHighwayMarkings() {
        let whiteLine = makePBR(color: UIColor(white: 0.94, alpha: 1), metalness: 0.0, roughness: 0.65)
        let yellowLine = makePBR(color: UIColor(red: 1.0, green: 0.78, blue: 0.12, alpha: 1), metalness: 0.0, roughness: 0.65)
        let studMat = makePBR(color: .cyan, metalness: 0.1, roughness: 0.2)
        studMat.emission.contents = UIColor(red: 0.15, green: 0.92, blue: 1.0, alpha: 1)
        studMat.emission.intensity = 1.4
        staticEmissiveMaterials.append((studMat, 1.4))

        let dashGeo = SCNBox(width: 0.42, height: 0.03, length: 7.5, chamferRadius: 0)
        dashGeo.materials = [yellowLine]
        let studGeo = SCNBox(width: 0.28, height: 0.07, length: 0.28, chamferRadius: 0.03)
        studGeo.materials = [studMat]

        let marksContainer = SCNNode()

        // Main North-South Boulevard (X = 0, Z = -420...420)
        for z in stride(from: -400, through: 400, by: 16) {
            let d = SCNNode(geometry: dashGeo)
            d.position = SCNVector3(0, 0.02, Float(z))
            marksContainer.addChildNode(d)

            let sL = SCNNode(geometry: studGeo)
            sL.position = SCNVector3(-16, 0.03, Float(z))
            marksContainer.addChildNode(sL)

            let sR = SCNNode(geometry: studGeo)
            sR.position = SCNVector3(16, 0.03, Float(z))
            marksContainer.addChildNode(sR)
        }

        // Coastal Promenade Highway (X = 185, Z = -400...400)
        for z in stride(from: -400, through: 400, by: 18) {
            let d = SCNNode(geometry: dashGeo)
            d.position = SCNVector3(185, 0.02, Float(z))
            marksContainer.addChildNode(d)
        }

        // Cross-Town Expressways (Z = -340, Z = 0, Z = 340)
        let horizDash = SCNBox(width: 7.5, height: 0.03, length: 0.42, chamferRadius: 0)
        horizDash.materials = [yellowLine]
        for zRoad: Float in [-340, 0, 340] {
            for x in stride(from: -380, through: 180, by: 18) {
                let d = SCNNode(geometry: horizDash)
                d.position = SCNVector3(Float(x), 0.02, zRoad)
                marksContainer.addChildNode(d)
            }
        }

        // Start/Finish Checkered Strip near spawn (Z = 100)
        let blackTile = makePBR(color: .black, metalness: 0, roughness: 0.8)
        for i in -8...8 {
            let tile = SCNNode(geometry: SCNBox(width: 1.8, height: 0.03, length: 2.2, chamferRadius: 0))
            tile.geometry?.materials = [i % 2 == 0 ? whiteLine : blackTile]
            tile.position = SCNVector3(Float(i) * 1.8, 0.028, 100)
            marksContainer.addChildNode(tile)
        }

        let flatMarks = marksContainer.flattenedClone()
        flatMarks.castsShadow = false
        scene.rootNode.addChildNode(flatMarks)
    }

    private func buildDowntownDistrict() {
        let store = session.assetStore
        let themes: [(diff: UIImage, emit: UIImage, color: UIColor)] = [
            (store.buildingFacadeCyan, store.buildingEmissiveCyan, .cyan),
            (store.buildingFacadeAmber, store.buildingEmissiveAmber, .orange),
            (store.buildingFacadeMagenta, store.buildingEmissiveMagenta, .systemPink)
        ]

        let concreteMat = SCNMaterial()
        concreteMat.lightingModel = .physicallyBased
        concreteMat.diffuse.contents = store.concreteDiffuse(useRemote: true)
        concreteMat.normal.contents = store.concreteNormal(useRemote: true)
        concreteMat.roughness.contents = store.concreteRoughness(useRemote: true)
        concreteMat.metalness.contents = 0.08
        for p in [concreteMat.diffuse, concreteMat.normal, concreteMat.roughness] {
            p.wrapS = .repeat
            p.wrapT = .repeat
            p.contentsTransform = SCNMatrix4MakeScale(4, 4, 1)
        }
        concreteMaterials.append(concreteMat)

        var themeMats: [SCNMaterial] = []
        for t in themes {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            m.diffuse.contents = t.diff
            m.emission.contents = t.emit
            m.emission.intensity = 0.95
            m.roughness.contents = 0.32
            m.metalness.contents = 0.42
            themeMats.append(m)
            buildingEmissiveMaterials.append((m, t.emit, t.color))
        }

        // City Grid Blocks (West Downtown & Midtown Towers across the 1km map)
        let towers: [(x: Float, z: Float, w: Float, h: Float, d: Float, theme: Int)] = [
            // Iconic West Skyline flanking main straight
            (-58, -140, 32, 68, 32, 0),
            (-58, -60, 28, 46, 30, 1),
            (-62, 65, 34, 82, 34, 2),
            (-58, 165, 30, 54, 30, 0),
            (-58, 255, 36, 72, 32, 1),
            // Deep Downtown Grid
            (-145, -240, 38, 92, 38, 2),
            (-145, -135, 34, 62, 36, 0),
            (-145, -55, 36, 108, 36, 1),
            (-145, 70, 32, 74, 32, 0),
            (-145, 175, 40, 88, 38, 2),
            (-145, 265, 34, 58, 34, 1),
            (-240, -210, 44, 118, 42, 0),
            (-240, -90, 38, 76, 38, 2),
            (-240, 90, 42, 96, 40, 1),
            (-240, 215, 36, 66, 36, 0),
            (-335, -150, 46, 84, 44, 1),
            (-335, 110, 44, 78, 44, 2),
            // East-of-Boulevard Mid-Rises (leaving open stunt park & ocean view)
            (62, -165, 30, 52, 30, 1),
            (62, -70, 28, 38, 28, 0),
            (62, 75, 32, 64, 30, 2),
            (62, 185, 30, 48, 30, 0),
            (62, 275, 34, 58, 32, 1),
            // Northern Tech Towers
            (-95, -405, 48, 72, 34, 0),
            (45, -405, 44, 86, 34, 2),
            (130, -405, 36, 56, 32, 1)
        ]

        for b in towers {
            let fMat = themeMats[b.theme]
            let box = SCNBox(width: CGFloat(b.w), height: CGFloat(b.h), length: CGFloat(b.d), chamferRadius: 0.35)
            box.materials = [fMat, fMat, fMat, fMat, concreteMat, concreteMat]

            let node = SCNNode(geometry: box)
            node.position = SCNVector3(b.x, b.h * 0.5, b.z)
            node.castsShadow = true
            scene.rootNode.addChildNode(node)

            // Stepped Crown + Glowing Neon Roof Trim
            let accentColor = themes[b.theme].color
            let trimMat = makePBR(color: accentColor, metalness: 0.1, roughness: 0.2)
            trimMat.emission.contents = accentColor
            trimMat.emission.intensity = 1.45
            staticEmissiveMaterials.append((trimMat, 1.45))

            let crown = SCNNode(geometry: SCNBox(width: CGFloat(b.w * 0.68), height: 4.5, length: CGFloat(b.d * 0.68), chamferRadius: 0.2))
            crown.geometry?.materials = [concreteMat]
            crown.position = SCNVector3(0, b.h * 0.5 + 2.25, 0)
            node.addChildNode(crown)

            let neon = SCNNode(geometry: SCNBox(width: CGFloat(b.w + 0.5), height: 0.65, length: CGFloat(b.d + 0.5), chamferRadius: 0.1))
            neon.geometry?.materials = [trimMat]
            neon.position = SCNVector3(0, b.h * 0.5 - 0.6, 0)
            node.addChildNode(neon)

            colliders.append(WorldBoxCollider(
                minX: b.x - b.w * 0.5,
                maxX: b.x + b.w * 0.5,
                minZ: b.z - b.d * 0.5,
                maxZ: b.z + b.d * 0.5
            ))
        }
    }

    private func buildStuntArenaAndRamps() {
        // 8 Mega Ramps distributed across the 1km world
        let rampConfigs: [(x: Float, z: Float, w: Float, l: Float, h: Float, yaw: Float)] = [
            (0, 35, 11, 20, 4.2, 0),              // Main Boulevard Launch Ramp
            (0, -110, 12, 24, 5.2, 0),            // Mega Downtown Jump
            (0, -255, 12, 22, 4.8, .pi),          // Return Jump
            (130, -180, 14, 24, 5.8, 0),          // Stunt Park Giant Kicker
            (130, 140, 14, 24, 5.5, .pi),         // Coastal Stunt Kicker
            (185, -45, 11, 18, 3.8, 0),           // Ocean Promenade Launch
            (-195, 0, 12, 22, 4.6, .pi / 2),      // Cross-Town Express Jump
            (110, 340, 12, 22, 4.8, -.pi / 2)     // South Loop Ramp
        ]

        let rampSteel = makePBR(color: UIColor(red: 0.16, green: 0.19, blue: 0.25, alpha: 1), metalness: 0.55, roughness: 0.42)
        edgeWearMaterials.append(rampSteel)

        let chevronGlow = makePBR(color: UIColor(red: 1.0, green: 0.72, blue: 0.08, alpha: 1), metalness: 0.2, roughness: 0.3)
        chevronGlow.emission.contents = UIColor(red: 1.0, green: 0.68, blue: 0.04, alpha: 1)
        chevronGlow.emission.intensity = 1.25
        staticEmissiveMaterials.append((chevronGlow, 1.25))

        for r in rampConfigs {
            let path = UIBezierPath()
            path.move(to: CGPoint(x: CGFloat(-r.l * 0.5), y: 0))
            path.addLine(to: CGPoint(x: CGFloat(r.l * 0.5), y: 0))
            path.addLine(to: CGPoint(x: CGFloat(r.l * 0.5), y: CGFloat(r.h)))
            path.close()

            let shape = SCNShape(path: path, extrusionDepth: CGFloat(r.w))
            shape.materials = [rampSteel, rampSteel, chevronGlow]

            let holder = SCNNode()
            holder.position = SCNVector3(r.x, 0, r.z)
            holder.eulerAngles.y = r.yaw

            let mesh = SCNNode(geometry: shape)
            mesh.eulerAngles.y = .pi / 2
            mesh.castsShadow = true
            holder.addChildNode(mesh)
            scene.rootNode.addChildNode(holder)

            ramps.append(WorldRampZone(centerX: r.x, centerZ: r.z, width: r.w, length: r.l, height: r.h, yaw: r.yaw))
        }
    }

    private func buildCoastalPier() {
        // Rideable 110m Pier jutting out over the Vertex-Wave Ocean at Z = 0, X = 220...330!
        let woodMat = makePBR(color: UIColor(red: 0.36, green: 0.26, blue: 0.18, alpha: 1), metalness: 0.04, roughness: 0.85)
        let deck = SCNNode(geometry: SCNBox(width: 112, height: 0.7, length: 20, chamferRadius: 0.08))
        deck.geometry?.materials = [woodMat]
        deck.position = SCNVector3(276, 0.05, 0)
        deck.castsShadow = true
        scene.rootNode.addChildNode(deck)

        // Pier Ramp at the end to launch over the bay
        let pierRampMat = makePBR(color: UIColor(red: 0.92, green: 0.22, blue: 0.18, alpha: 1), metalness: 0.35, roughness: 0.4)
        edgeWearMaterials.append(pierRampMat)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: -8, y: 0))
        path.addLine(to: CGPoint(x: 8, y: 0))
        path.addLine(to: CGPoint(x: 8, y: 4.5))
        path.close()
        let shape = SCNShape(path: path, extrusionDepth: 12)
        shape.materials = [pierRampMat]
        let holder = SCNNode()
        holder.position = SCNVector3(322, 0.35, 0)
        holder.eulerAngles.y = -.pi / 2
        let mesh = SCNNode(geometry: shape)
        mesh.eulerAngles.y = .pi / 2
        holder.addChildNode(mesh)
        scene.rootNode.addChildNode(holder)
        ramps.append(WorldRampZone(centerX: 322, centerZ: 0, width: 12, length: 16, height: 4.8, yaw: -.pi / 2))
    }

    private func buildPerimeterMountains() {
        let cliffMat = makePBR(color: UIColor(red: 0.20, green: 0.19, blue: 0.24, alpha: 1), metalness: 0.04, roughness: 0.92)
        concreteMaterials.append(cliffMat)

        let mountainGroup = SCNNode()
        let peaks: [(x: Float, z: Float, r: Float, h: Float)] = [
            (-470, -440, 120, 130), (-310, -485, 110, 105), (-140, -490, 125, 140),
            (60, -495, 115, 115), (210, -490, 95, 90),
            (-495, -260, 110, 125), (-495, -70, 130, 145), (-495, 140, 115, 120), (-495, 340, 120, 135),
            (-360, 485, 125, 120), (-160, 495, 115, 110), (45, 490, 120, 95), (210, 485, 90, 80)
        ]

        for p in peaks {
            let cone = SCNNode(geometry: SCNCone(topRadius: CGFloat(p.r * 0.14), bottomRadius: CGFloat(p.r), height: CGFloat(p.h)))
            cone.geometry?.materials = [cliffMat]
            cone.position = SCNVector3(p.x, p.h * 0.5 - 2.0, p.z)
            mountainGroup.addChildNode(cone)
        }
        scene.rootNode.addChildNode(mountainGroup.flattenedClone())
    }

    private func buildInstancedWorldProps() {
        // Shared geometry prototypes for Procedural Instancing
        let poleMat = makePBR(color: UIColor(white: 0.24, alpha: 1), metalness: 0.85, roughness: 0.35)
        edgeWearMaterials.append(poleMat)

        let lampBulbMat = makePBR(color: .white, metalness: 0.1, roughness: 0.1)
        lampBulbMat.emission.contents = UIColor(red: 1.0, green: 0.84, blue: 0.55, alpha: 1)
        lampBulbMat.emission.intensity = 2.0
        staticEmissiveMaterials.append((lampBulbMat, 2.0))

        // Volumetric Light Cone Material (Fresnel Additive Shader!)
        let volConeMat = SCNMaterial()
        volConeMat.lightingModel = .constant
        volConeMat.diffuse.contents = UIColor(red: 1.0, green: 0.82, blue: 0.48, alpha: 0.24)
        volConeMat.blendMode = .add
        volConeMat.writesToDepthBuffer = false
        volConeMat.isDoubleSided = true
        volConeMat.shaderModifiers = [.fragment: ShaderLibrary.volumetricBeamFragment]

        let poleGeo = SCNCylinder(radius: 0.16, height: 11.5)
        poleGeo.materials = [poleMat]
        let armGeo = SCNBox(width: 3.0, height: 0.18, length: 0.18, chamferRadius: 0.04)
        armGeo.materials = [poleMat]
        let bulbGeo = SCNBox(width: 1.0, height: 0.14, length: 0.42, chamferRadius: 0.04)
        bulbGeo.materials = [lampBulbMat]
        let volConeGeo = SCNCone(topRadius: 0.4, bottomRadius: 5.5, height: 11.2)
        volConeGeo.materials = [volConeMat]

        let lampBatch = SCNNode()

        // Streetlamps lining the entire Main Boulevard & Coastal Promenade
        for z in stride(from: -380, through: 380, by: 48) {
            for side: Float in [-1, 1] {
                let x: Float = side * 20.5
                let base = SCNNode()
                base.position = SCNVector3(x, 0, Float(z))

                let pole = SCNNode(geometry: poleGeo)
                pole.position = SCNVector3(0, 5.75, 0)
                base.addChildNode(pole)

                let arm = SCNNode(geometry: armGeo)
                arm.position = SCNVector3(-side * 1.4, 11.3, 0)
                base.addChildNode(arm)

                let bulb = SCNNode(geometry: bulbGeo)
                bulb.position = SCNVector3(-side * 2.5, 11.18, 0)
                base.addChildNode(bulb)

                lampBatch.addChildNode(base)

                // Add Volumetric Light Cone under every lamp
                let cone = SCNNode(geometry: volConeGeo)
                cone.position = SCNVector3(x - side * 2.5, 5.6, Float(z))
                cone.castsShadow = false
                volumetricConesGroup.addChildNode(cone)
            }
        }

        // Neon Highway Overhead Arches along Main Straight
        let archMat = makePBR(color: UIColor(red: 0.14, green: 0.16, blue: 0.22, alpha: 1), metalness: 0.72, roughness: 0.35)
        edgeWearMaterials.append(archMat)
        let archNeonMat = makePBR(color: .cyan, metalness: 0.1, roughness: 0.2)
        archNeonMat.emission.contents = UIColor(red: 0.08, green: 0.88, blue: 1.0, alpha: 1)
        archNeonMat.emission.intensity = 1.6
        staticEmissiveMaterials.append((archNeonMat, 1.6))

        for zArch: Float in [-300, -160, 0, 140, 290] {
            let pillarL = SCNNode(geometry: SCNBox(width: 1.2, height: 14, length: 1.2, chamferRadius: 0.1))
            pillarL.geometry?.materials = [archMat]
            pillarL.position = SCNVector3(-22, 7, zArch)
            lampBatch.addChildNode(pillarL)

            let pillarR = SCNNode(geometry: SCNBox(width: 1.2, height: 14, length: 1.2, chamferRadius: 0.1))
            pillarR.geometry?.materials = [archMat]
            pillarR.position = SCNVector3(22, 7, zArch)
            lampBatch.addChildNode(pillarR)

            let crossBeam = SCNNode(geometry: SCNBox(width: 45.2, height: 1.2, length: 1.4, chamferRadius: 0.1))
            crossBeam.geometry?.materials = [archMat]
            crossBeam.position = SCNVector3(0, 13.8, zArch)
            lampBatch.addChildNode(crossBeam)

            let strip = SCNNode(geometry: SCNBox(width: 42, height: 0.28, length: 1.5, chamferRadius: 0.05))
            strip.geometry?.materials = [archNeonMat]
            strip.position = SCNVector3(0, 13.1, zArch)
            lampBatch.addChildNode(strip)
        }

        // Flatten static instanced streetlamps & arches into optimized batched draw calls!
        let flatLamps = lampBatch.flattenedClone()
        flatLamps.castsShadow = false
        instancedPropsGroup.addChildNode(flatLamps)

        // Vertex-Animated Coastal Palm Trees (shared geometry instancing for live wind sway!)
        let trunkMat = makePBR(color: UIColor(red: 0.34, green: 0.24, blue: 0.16, alpha: 1), metalness: 0.02, roughness: 0.9)
        palmFoliageMaterial.lightingModel = .physicallyBased
        palmFoliageMaterial.diffuse.contents = UIColor(red: 0.12, green: 0.44, blue: 0.20, alpha: 1)
        palmFoliageMaterial.roughness.contents = 0.65
        palmFoliageMaterial.metalness.contents = 0.04

        let trunkGeo = SCNCylinder(radius: 0.32, height: 10.5)
        trunkGeo.materials = [trunkMat]
        let frondGeo = SCNBox(width: 5.2, height: 0.16, length: 1.25, chamferRadius: 0.06)
        frondGeo.materials = [palmFoliageMaterial]

        for z in stride(from: -380, through: 380, by: 36) {
            if abs(z) < 22 { continue } // Keep Coastal Pier entrance clear
            let palm = SCNNode()
            palm.position = SCNVector3(208 + Float((z * 7) % 10), 0, Float(z))

            let trunk = SCNNode(geometry: trunkGeo)
            trunk.position = SCNVector3(0, 5.25, 0)
            trunk.eulerAngles.z = -0.10
            palm.addChildNode(trunk)

            for k in 0..<5 {
                let frond = SCNNode(geometry: frondGeo)
                frond.position = SCNVector3(0.5, 10.4, 0)
                frond.eulerAngles = SCNVector3(0.18, Float(k) * (Float.pi * 2.0 / 5.0), 0.24)
                palm.addChildNode(frond)
            }
            instancedPropsGroup.addChildNode(palm)
        }

        scene.rootNode.addChildNode(instancedPropsGroup)
        scene.rootNode.addChildNode(volumetricConesGroup)
    }

    private func buildHighwayHeatMirages() {
        let mirageMat = SCNMaterial()
        mirageMat.lightingModel = .constant
        mirageMat.diffuse.contents = UIColor.white
        mirageMat.blendMode = .add
        mirageMat.writesToDepthBuffer = false
        mirageMat.isDoubleSided = true
        mirageMat.shaderModifiers = [.fragment: ShaderLibrary.heatHazeFragment]

        let planeGeo = SCNPlane(width: 24, height: 4.5)
        planeGeo.materials = [mirageMat]

        for z: Float in [-220, -40, 220] {
            let card = SCNNode(geometry: planeGeo)
            card.position = SCNVector3(0, 1.8, z)
            card.castsShadow = false
            heatHazeMirageGroup.addChildNode(card)
        }
        scene.rootNode.addChildNode(heatHazeMirageGroup)
    }

    private func addBarrier(x: Float, z: Float, width: Float, length: Float, height: Float) {
        let mat = makePBR(color: UIColor(red: 0.78, green: 0.24, blue: 0.14, alpha: 1), metalness: 0.25, roughness: 0.55)
        edgeWearMaterials.append(mat)

        let node = SCNNode(geometry: SCNBox(width: CGFloat(width), height: CGFloat(height), length: CGFloat(length), chamferRadius: 0.12))
        node.geometry?.materials = [mat]
        node.position = SCNVector3(x, height * 0.5, z)
        node.castsShadow = true
        scene.rootNode.addChildNode(node)

        colliders.append(WorldBoxCollider(
            minX: x - width * 0.5,
            maxX: x + width * 0.5,
            minZ: z - length * 0.5,
            maxZ: z + length * 0.5
        ))
    }

    // MARK: - God Rays Volumetric Sun Shafts

    private func buildGodRays() {
        let rayMat = SCNMaterial()
        rayMat.lightingModel = .constant
        rayMat.diffuse.contents = UIColor(red: 1.0, green: 0.78, blue: 0.45, alpha: 0.14)
        rayMat.blendMode = .add
        rayMat.writesToDepthBuffer = false
        rayMat.isDoubleSided = true
        rayMat.shaderModifiers = [.fragment: ShaderLibrary.volumetricBeamFragment]

        let shaftGeo = SCNCone(topRadius: 8, bottomRadius: 34, height: 260)
        shaftGeo.materials = [rayMat]

        let offsets: [(Float, Float)] = [(-140, -160), (-30, -210), (90, -180), (190, -120), (-90, 40)]
        for (ox, oz) in offsets {
            let shaft = SCNNode(geometry: shaftGeo)
            shaft.position = SCNVector3(ox, 110, oz)
            shaft.eulerAngles = SCNVector3(0.32, 0.0, 0.36)
            shaft.castsShadow = false
            godRaysRigNode.addChildNode(shaft)
        }
        scene.rootNode.addChildNode(godRaysRigNode)
    }

    // MARK: - Detailed Procedural Low-Poly Sportbike + Rider + Particles

    private func buildSportbikeAndRider() {
        bikeRoot.addChildNode(suspensionNode)
        suspensionNode.addChildNode(leanNode)
        scene.rootNode.addChildNode(bikeRoot)

        // PBR Materials
        let crimsonPaint = makePBR(color: UIColor(red: 0.90, green: 0.07, blue: 0.14, alpha: 1), metalness: 0.72, roughness: 0.14)
        let carbonMat = makePBR(color: UIColor(white: 0.09, alpha: 1), metalness: 0.28, roughness: 0.38)
        let titaniumMat = makePBR(color: UIColor(white: 0.78, alpha: 1), metalness: 0.94, roughness: 0.18)
        let ohlinsGold = makePBR(color: UIColor(red: 0.90, green: 0.70, blue: 0.18, alpha: 1), metalness: 0.92, roughness: 0.16)
        let whiteAccent = makePBR(color: .white, metalness: 0.25, roughness: 0.20)
        let suitMat = makePBR(color: UIColor(white: 0.12, alpha: 1), metalness: 0.12, roughness: 0.58)
        let visorMat = makePBR(color: UIColor(red: 0.05, green: 0.18, blue: 0.35, alpha: 1), metalness: 0.95, roughness: 0.06)

        edgeWearMaterials.append(contentsOf: [crimsonPaint, carbonMat, titaniumMat])

        let screenMat = makePBR(color: UIColor(red: 0.05, green: 0.09, blue: 0.15, alpha: 0.65), metalness: 0.15, roughness: 0.06)
        screenMat.transparency = 0.65

        let drlMat = makePBR(color: .white, metalness: 0.1, roughness: 0.1)
        drlMat.emission.contents = UIColor(red: 0.92, green: 0.98, blue: 1.0, alpha: 1)
        drlMat.emission.intensity = 2.4
        staticEmissiveMaterials.append((drlMat, 2.4))

        brakeLightMaterial = makePBR(color: UIColor(red: 0.7, green: 0.02, blue: 0.02, alpha: 1), metalness: 0.1, roughness: 0.18)
        brakeLightMaterial.emission.contents = UIColor(red: 1.0, green: 0.05, blue: 0.05, alpha: 1)
        brakeLightMaterial.emission.intensity = 0.6

        // Engine Block & Lower Aero Belly Pan
        let engine = SCNNode(geometry: SCNBox(width: 0.44, height: 0.44, length: 0.96, chamferRadius: 0.05))
        engine.geometry?.materials = [carbonMat]
        engine.position = SCNVector3(0, 0.56, 0.02)
        leanNode.addChildNode(engine)

        let belly = SCNNode(geometry: SCNBox(width: 0.46, height: 0.24, length: 1.18, chamferRadius: 0.06))
        belly.geometry?.materials = [carbonMat]
        belly.position = SCNVector3(0, 0.34, -0.04)
        leanNode.addChildNode(belly)

        // Sculpted Aero Fairings + Winglets
        let fairing = SCNNode(geometry: SCNBox(width: 0.52, height: 0.40, length: 0.88, chamferRadius: 0.09))
        fairing.geometry?.materials = [crimsonPaint]
        fairing.position = SCNVector3(0, 0.69, -0.35)
        fairing.eulerAngles.x = 0.14
        leanNode.addChildNode(fairing)

        for sx: Float in [-1, 1] {
            let winglet = SCNNode(geometry: SCNBox(width: 0.22, height: 0.03, length: 0.26, chamferRadius: 0.01))
            winglet.geometry?.materials = [carbonMat]
            winglet.position = SCNVector3(sx * 0.34, 0.76, -0.66)
            winglet.eulerAngles = SCNVector3(0.18, sx * -0.22, sx * -0.15)
            leanNode.addChildNode(winglet)
        }

        // Sharp Nose Cowl + Racing Stripe + Double-Bubble Windscreen
        let nose = SCNNode(geometry: SCNBox(width: 0.46, height: 0.28, length: 0.58, chamferRadius: 0.07))
        nose.geometry?.materials = [crimsonPaint]
        nose.position = SCNVector3(0, 0.85, -0.80)
        nose.eulerAngles.x = 0.34
        leanNode.addChildNode(nose)

        let stripe = SCNNode(geometry: SCNBox(width: 0.10, height: 0.02, length: 0.54, chamferRadius: 0.01))
        stripe.geometry?.materials = [whiteAccent]
        stripe.position = SCNVector3(0, 0.99, -0.77)
        stripe.eulerAngles.x = 0.34
        leanNode.addChildNode(stripe)

        let screen = SCNNode(geometry: SCNBox(width: 0.38, height: 0.04, length: 0.46, chamferRadius: 0.02))
        screen.geometry?.materials = [screenMat]
        screen.position = SCNVector3(0, 1.09, -0.68)
        screen.eulerAngles.x = 0.62
        leanNode.addChildNode(screen)

        // Sculpted Fuel Tank, Alcantara Seat & Razor Tail
        let tank = SCNNode(geometry: SCNBox(width: 0.48, height: 0.31, length: 0.64, chamferRadius: 0.12))
        tank.geometry?.materials = [crimsonPaint]
        tank.position = SCNVector3(0, 0.91, -0.06)
        tank.eulerAngles.x = -0.10
        leanNode.addChildNode(tank)

        let seat = SCNNode(geometry: SCNBox(width: 0.34, height: 0.11, length: 0.52, chamferRadius: 0.04))
        seat.geometry?.materials = [carbonMat]
        seat.position = SCNVector3(0, 0.82, 0.42)
        seat.eulerAngles.x = 0.08
        leanNode.addChildNode(seat)

        let tail = SCNNode(geometry: SCNBox(width: 0.34, height: 0.18, length: 0.72, chamferRadius: 0.06))
        tail.geometry?.materials = [crimsonPaint]
        tail.position = SCNVector3(0, 0.93, 0.80)
        tail.eulerAngles.x = 0.26
        leanNode.addChildNode(tail)

        // Dual Angular LED Headlights & Tail Brake Bar
        for sx: Float in [-0.13, 0.13] {
            let lamp = SCNNode(geometry: SCNBox(width: 0.14, height: 0.05, length: 0.06, chamferRadius: 0.02))
            lamp.geometry?.materials = [drlMat]
            lamp.position = SCNVector3(sx, 0.83, -1.06)
            lamp.eulerAngles.z = sx > 0 ? 0.16 : -0.16
            leanNode.addChildNode(lamp)
        }

        let tailLight = SCNNode(geometry: SCNBox(width: 0.26, height: 0.055, length: 0.06, chamferRadius: 0.02))
        tailLight.geometry?.materials = [brakeLightMaterial]
        tailLight.position = SCNVector3(0, 1.01, 1.15)
        leanNode.addChildNode(tailLight)

        // Dual Upswept Titanium Exhaust Mufflers
        for sx: Float in [-0.23, 0.23] {
            let can = SCNNode(geometry: SCNCylinder(radius: 0.052, height: 0.62))
            can.geometry?.materials = [titaniumMat]
            can.position = SCNVector3(sx, 0.54, 0.62)
            can.eulerAngles = SCNVector3(1.24, 0, sx > 0 ? -0.08 : 0.08)
            leanNode.addChildNode(can)
        }

        // Rear Swingarm + Monoshock
        for sx: Float in [-0.15, 0.15] {
            let arm = SCNNode(geometry: SCNBox(width: 0.055, height: 0.085, length: 0.70, chamferRadius: 0.015))
            arm.geometry?.materials = [titaniumMat]
            arm.position = SCNVector3(sx, 0.37, 0.52)
            leanNode.addChildNode(arm)
        }

        // Front Inverted Gold Forks & Clip-on Bars
        frontForkPivot.position = SCNVector3(0, 0.95, -0.60)
        leanNode.addChildNode(frontForkPivot)

        for sx: Float in [-0.13, 0.13] {
            let fork = SCNNode(geometry: SCNCylinder(radius: 0.030, height: 0.76))
            fork.geometry?.materials = [ohlinsGold]
            fork.position = SCNVector3(sx, -0.32, -0.15)
            fork.eulerAngles.x = 0.38
            frontForkPivot.addChildNode(fork)
        }

        let bar = SCNNode(geometry: SCNCylinder(radius: 0.019, height: 0.78))
        bar.geometry?.materials = [carbonMat]
        bar.position = SCNVector3(0, 0.04, 0.02)
        bar.eulerAngles.z = .pi / 2
        frontForkPivot.addChildNode(bar)

        // Spinning Front & Rear Spoked Wheels
        frontWheelSpinNode.position = SCNVector3(0, -0.61, -0.28)
        frontWheelSpinNode.addChildNode(makeWheel(radius: wheelRadius, width: 0.14, rimMat: titaniumMat))
        frontForkPivot.addChildNode(frontWheelSpinNode)

        rearWheelSpinNode.position = SCNVector3(0, wheelRadius, 0.80)
        rearWheelSpinNode.addChildNode(makeWheel(radius: wheelRadius, width: 0.21, rimMat: titaniumMat))
        leanNode.addChildNode(rearWheelSpinNode)

        // Stylized Tucked Racing Rider
        riderTorsoNode.position = SCNVector3(0, 0.95, 0.38)
        leanNode.addChildNode(riderTorsoNode)

        let torso = SCNNode(geometry: SCNBox(width: 0.38, height: 0.50, length: 0.24, chamferRadius: 0.08))
        torso.geometry?.materials = [suitMat]
        torso.position = SCNVector3(0, 0.22, -0.12)
        torso.eulerAngles.x = -0.82
        riderTorsoNode.addChildNode(torso)

        let helmet = SCNNode(geometry: SCNSphere(radius: 0.155))
        helmet.geometry?.materials = [crimsonPaint]
        helmet.position = SCNVector3(0, 0.44, -0.38)
        riderTorsoNode.addChildNode(helmet)

        let visor = SCNNode(geometry: SCNBox(width: 0.22, height: 0.10, length: 0.12, chamferRadius: 0.04))
        visor.geometry?.materials = [visorMat]
        visor.position = SCNVector3(0, 0.44, -0.49)
        riderTorsoNode.addChildNode(visor)

        for sx: Float in [-0.21, 0.21] {
            let leg = SCNNode(geometry: SCNCapsule(capRadius: 0.075, height: 0.52))
            leg.geometry?.materials = [suitMat]
            leg.position = SCNVector3(sx, -0.22, -0.02)
            leg.eulerAngles = SCNVector3(0.55, 0, sx > 0 ? -0.15 : 0.15)
            riderTorsoNode.addChildNode(leg)
        }

        // Neon Bike Underglow Point Light
        bikeUnderglowLight.type = .omni
        bikeUnderglowLight.color = UIColor(red: 0.12, green: 0.88, blue: 1.0, alpha: 1)
        bikeUnderglowLight.intensity = 720
        bikeUnderglowLight.attenuationStartDistance = 0.5
        bikeUnderglowLight.attenuationEndDistance = 5.5
        let underNode = SCNNode()
        underNode.light = bikeUnderglowLight
        underNode.position = SCNVector3(0, 0.25, 0.1)
        leanNode.addChildNode(underNode)

        // Particle Systems (Exhaust Flames, Rear Drift Smoke, Collision Sparks)
        let dot = session.assetStore.particleSoftDot!

        let flameL = makeExhaustFlame(image: dot)
        exhaustFlameLeft.position = SCNVector3(-0.23, 0.64, 0.94)
        exhaustFlameLeft.addParticleSystem(flameL)
        leanNode.addChildNode(exhaustFlameLeft)

        let flameR = makeExhaustFlame(image: dot)
        exhaustFlameRight.position = SCNVector3(0.23, 0.64, 0.94)
        exhaustFlameRight.addParticleSystem(flameR)
        leanNode.addChildNode(exhaustFlameRight)

        let smoke = makeTireSmoke(image: dot)
        rearTireSmokeNode.position = SCNVector3(0, 0.08, 0.96)
        rearTireSmokeNode.addParticleSystem(smoke)
        leanNode.addChildNode(rearTireSmokeNode)

        let sparks = makeSparks(image: dot)
        collisionSparksNode.position = SCNVector3(0, 0.45, -0.2)
        collisionSparksNode.addParticleSystem(sparks)
        leanNode.addChildNode(collisionSparksNode)

        // Exhaust Heat Haze Shimmer Plane
        let hazeMat = SCNMaterial()
        hazeMat.lightingModel = .constant
        hazeMat.diffuse.contents = UIColor.white
        hazeMat.blendMode = .add
        hazeMat.writesToDepthBuffer = false
        hazeMat.isDoubleSided = true
        hazeMat.shaderModifiers = [.fragment: ShaderLibrary.heatHazeFragment]

        let hazeCard = SCNNode(geometry: SCNPlane(width: 0.95, height: 1.15))
        hazeCard.geometry?.materials = [hazeMat]
        hazeCard.position = SCNVector3(0, 0.72, 1.38)
        hazeCard.castsShadow = false
        exhaustHeatHazeNode.addChildNode(hazeCard)
        leanNode.addChildNode(exhaustHeatHazeNode)

        bikeRoot.enumerateChildNodes { node, _ in
            if node !== exhaustHeatHazeNode && node.parent !== exhaustHeatHazeNode {
                node.castsShadow = true
            }
        }
    }

    private func makeWheel(radius: Float, width: Float, rimMat: SCNMaterial) -> SCNNode {
        let holder = SCNNode()
        let rubber = makePBR(color: UIColor(white: 0.06, alpha: 1), metalness: 0.02, roughness: 0.88)
        let rotor = makePBR(color: UIColor(white: 0.72, alpha: 1), metalness: 0.95, roughness: 0.25)

        let pipe = CGFloat(width * 0.48)
        let ring = CGFloat(radius) - pipe
        let tire = SCNNode(geometry: SCNTorus(ringRadius: ring, pipeRadius: pipe))
        tire.geometry?.materials = [rubber]
        tire.eulerAngles.z = .pi / 2
        holder.addChildNode(tire)

        let hub = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 0.26), height: CGFloat(width * 0.95)))
        hub.geometry?.materials = [rimMat]
        hub.eulerAngles.z = .pi / 2
        holder.addChildNode(hub)

        for a: Float in [0, .pi / 3, 2 * .pi / 3] {
            let spoke = SCNNode(geometry: SCNBox(width: CGFloat(width * 0.44), height: CGFloat(radius * 1.48), length: 0.04, chamferRadius: 0.01))
            spoke.geometry?.materials = [rimMat]
            spoke.eulerAngles.x = a
            holder.addChildNode(spoke)
        }

        let disc = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 0.58), height: 0.02))
        disc.geometry?.materials = [rotor]
        disc.eulerAngles.z = .pi / 2
        disc.position.x = width * 0.52
        holder.addChildNode(disc)
        return holder
    }

    private func makeExhaustFlame(image: UIImage) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.particleImage = image
        p.birthRate = 0
        p.particleLifeSpan = 0.14
        p.particleSize = 0.16
        p.particleVelocity = 4.2
        p.spreadingAngle = 14
        p.emittingDirection = SCNVector3(0, 0.12, 1)
        p.particleColor = UIColor(red: 0.25, green: 0.72, blue: 1.0, alpha: 0.95)
        p.blendMode = .additive
        p.isLocal = true
        return p
    }

    private func makeTireSmoke(image: UIImage) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.particleImage = image
        p.birthRate = 0
        p.particleLifeSpan = 0.55
        p.particleSize = 0.42
        p.particleVelocity = 1.6
        p.spreadingAngle = 36
        p.emittingDirection = SCNVector3(0, 0.35, 1)
        p.particleColor = UIColor(white: 0.85, alpha: 0.36)
        p.blendMode = .alpha
        p.isLocal = false
        return p
    }

    private func makeSparks(image: UIImage) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.particleImage = image
        p.birthRate = 0
        p.particleLifeSpan = 0.28
        p.particleSize = 0.12
        p.particleVelocity = 9.5
        p.spreadingAngle = 65
        p.emittingDirection = SCNVector3(0, 0.5, 1)
        p.particleColor = UIColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 1.0)
        p.blendMode = .additive
        p.isLocal = false
        return p
    }

    private func makePBR(color: UIColor, metalness: CGFloat, roughness: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = metalness
        m.roughness.contents = roughness
        return m
    }

    // MARK: - Reset Bike

    private func resetBike() {
        position = SIMD3<Float>(0, 0, 120)
        velocityY = 0
        speed = 0
        heading = 0
        leanAngle = 0
        pitchAngle = 0
        forkAngle = 0
        suspOffset = 0
        suspVel = 0
        isGrounded = true
        boostEnergy = 1.0
        airTime = 0
        camWorldPos = SIMD3<Float>(0, 3.0, 127)
        syncBikeNodes()
    }

    // MARK: - Core 60FPS Render Loop

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard isSceneBuilt else { return }

        if lastFrameTime == 0 {
            lastFrameTime = time
            fpsWindowStart = time
            return
        }
        let dt = Float(min(time - lastFrameTime, 0.05))
        lastFrameTime = time

        // FPS Counter
        fpsAccumFrames += 1
        if time - fpsWindowStart >= 0.5 {
            measuredFPS = Int(round(Double(fpsAccumFrames) / (time - fpsWindowStart)))
            fpsAccumFrames = 0
            fpsWindowStart = time
        }

        stateLock.lock()
        let screenMode = _screenMode
        let paused = _isPaused
        let muted = _audioMuted
        let camMode = _cameraMode
        let boidsOn = _boidsEnabled
        let hazeOn = _heatHazeEnabled
        stateLock.unlock()

        // Always update 3D Boids flocking in sky
        boids.update(dt: dt, focusPoint: position, enabled: boidsOn)

        // Home Menu Cinematic Turntable Camera
        if screenMode != .playing {
            homeOrbitAngle += dt * 0.28
            let orbitRadius: Float = 5.8
            let cx = position.x + sin(homeOrbitAngle) * orbitRadius
            let cz = position.z + cos(homeOrbitAngle) * orbitRadius
            let cy = position.y + 1.85 + sin(homeOrbitAngle * 0.6) * 0.35

            cameraPivotNode.position = SCNVector3(cx, cy, cz)
            cameraPivotNode.look(
                at: SCNVector3(position.x, position.y + 0.85, position.z),
                up: SCNVector3(0, 1, 0),
                localFront: SCNVector3(0, 0, -1)
            )
            cameraNode.eulerAngles = SCNVector3(0, 0, 0)
            sunLightNode.position = SCNVector3(position.x + 42, position.y + 68, position.z + 42)
            audio.update(rpmRatio: 0.1, throttle: false, muted: true, active: false)
            return
        }

        if paused {
            audio.update(rpmRatio: 0.1, throttle: false, muted: true, active: false)
            return
        }

        let controls = session.input.snapshot()
        if controls.reset {
            resetBike()
            return
        }

        stepPhysics(dt: dt, controls: controls, hazeOn: hazeOn)
        syncBikeNodes()
        updateCameraRig(dt: dt, mode: camMode)
        audio.update(rpmRatio: rpmRatio, throttle: controls.gas || isBoosting, muted: muted, active: true)

        // Push telemetry to SwiftUI at ~20Hz
        if time - lastHUDTime >= 0.05 {
            lastHUDTime = time
            let kmh = Int(abs(speed) * 3.6)
            let gearVal = currentGear
            let rpmVal = Double(rpmRatio)
            let boostVal = Double(boostEnergy)
            let airborneVal = !isGrounded && position.y > 0.45
            let driftVal = driftIntensity > 0.42
            let airSec = Double(airTime)
            let normX = Double((position.x + 500.0) / 1000.0)
            let normZ = Double((position.z + 500.0) / 1000.0)
            let head = Double(heading)
            let fpsNow = measuredFPS
            let zone = computeZoneName(x: position.x, z: position.z)

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.session.speedKMH = kmh
                self.session.gear = gearVal
                self.session.rpmRatio = rpmVal
                self.session.boostEnergy = boostVal
                self.session.isAirborne = airborneVal
                self.session.isDrifting = driftVal
                self.session.airTimeSeconds = airSec
                self.session.bikeNormX = normX
                self.session.bikeNormZ = normZ
                self.session.bikeHeadingRad = head
                self.session.fps = fpsNow
                self.session.zoneName = zone
            }
        }
    }

    private func stepPhysics(dt: Float, controls: (left: Bool, right: Bool, gas: Bool, brake: Bool, boost: Bool, reset: Bool), hazeOn: Bool) {
        let steerInput: Float = (controls.left ? 1.0 : 0.0) - (controls.right ? 1.0 : 0.0)

        // 1. Nitro Boost Resource
        isBoosting = controls.boost && boostEnergy > 0.04 && (controls.gas || speed > 5.0)
        if isBoosting {
            boostEnergy = max(0, boostEnergy - dt * 0.34)
        } else {
            boostEnergy = min(1.0, boostEnergy + dt * (driftIntensity > 0.4 ? 0.24 : 0.11))
        }

        // 2. Acceleration, Braking & Aero Drag
        let maxSpd = isBoosting ? topBoostSpeed : topNormalSpeed
        if (controls.gas || isBoosting) && isGrounded {
            let torqueCurve = max(0.32, 1.0 - (speed / maxSpd) * 0.62)
            let accel: Float = isBoosting ? 46.0 : 30.0
            speed += accel * torqueCurve * dt
        } else if controls.brake && isGrounded {
            if speed > 0.6 {
                speed = max(0, speed - 56.0 * dt)
            } else {
                speed = max(-9.0, speed - 13.0 * dt)
            }
        } else if isGrounded {
            // Smooth quadratic aerodynamic drag + rolling resistance
            let dragDecel = (4.8 + abs(speed) * 0.045) * dt
            if abs(speed) <= dragDecel {
                speed = 0
            } else {
                speed -= sign(speed) * dragDecel
            }
        }

        if speed > maxSpd {
            speed += (maxSpd - speed) * min(1.0, dt * 3.5)
        }

        // 3. 6-Speed Automatic Gearbox & RPM Simulation
        let speedKMHFloat = abs(speed) * 3.6
        let gearThresholds: [Float] = [0, 58, 102, 148, 198, 250, 360]
        var nextGear = 1
        for g in 1...6 {
            if speedKMHFloat >= gearThresholds[g - 1] {
                nextGear = g
            }
        }
        if nextGear != currentGear {
            currentGear = nextGear
            DispatchQueue.main.async { self.lightHaptic.impactOccurred(intensity: 0.45) }
        }
        let lowG = gearThresholds[currentGear - 1]
        let highG = gearThresholds[currentGear]
        let rawRPM = (speedKMHFloat - lowG) / max(1.0, highG - lowG)
        let targetRPM = min(1.0, max(0.14, 0.24 + rawRPM * 0.76))
        rpmRatio += (targetRPM - rpmRatio) * min(1.0, dt * 11.0)

        // 4. Smooth Counter-Steering Lean Physics + Drift Traction
        let speedFactor = min(abs(speed) / 20.0, 1.0)
        let maxLean: Float = 0.78 // ~44.7 deg
        let targetLean = steerInput * maxLean * speedFactor * (speed >= 0 ? 1.0 : -0.45)
        leanAngle += (targetLean - leanAngle) * min(1.0, dt * 7.8)

        if abs(speed) > 0.35 && isGrounded {
            let dir: Float = speed >= 0 ? 1.0 : -1.0
            let highSpeedStability = 1.0 / (1.0 + abs(speed) * 0.016)
            let turnRate = leanAngle * 2.55 * highSpeedStability * dir
            heading += turnRate * dt
        }

        let targetFork = steerInput * (0.28 - 0.16 * speedFactor)
        forkAngle += (targetFork - forkAngle) * min(1.0, dt * 10.0)

        let targetDrift: Float = (isGrounded && abs(leanAngle) > 0.48 && speed > 28.0) ? min(1.0, (abs(leanAngle) - 0.45) * 2.6) : 0.0
        driftIntensity += (targetDrift - driftIntensity) * min(1.0, dt * 7.0)

        // 5. Horizontal Motion
        let fwdX = -sin(heading)
        let fwdZ = -cos(heading)
        let prevY = position.y
        position.x += fwdX * speed * dt
        position.z += fwdZ * speed * dt

        // 6. Ramps, Pier & Gravity
        var groundY: Float = 0.0
        var targetPitch: Float = 0.0

        // Coastal Pier Deck Elevation Check
        if position.x >= 220 && position.x <= 332 && abs(position.z) <= 10.5 {
            groundY = 0.40
        }

        for ramp in ramps {
            if let hit = ramp.sample(x: position.x, z: position.z), hit.y > groundY {
                groundY = hit.y
                let rFwdX = -sin(ramp.yaw)
                let rFwdZ = -cos(ramp.yaw)
                let align = fwdX * rFwdX + fwdZ * rFwdZ
                targetPitch = hit.slopePitch * align
            }
        }

        let wasGrounded = isGrounded
        if position.y <= groundY + 0.10 && velocityY <= 0 {
            let slopeClimbVel = (groundY - prevY) / max(dt, 0.001)
            position.y = groundY
            velocityY = max(0, slopeClimbVel)
            isGrounded = true
            airTime = 0
        } else {
            isGrounded = false
            airTime += dt
            velocityY += -24.5 * dt
            position.y += velocityY * dt

            if position.y <= groundY {
                // Touchdown! Compress suspension shocks + camera thump + haptic
                let impactSpeed = abs(velocityY)
                suspVel -= min(4.2, impactSpeed * 0.22)
                camShake = max(camShake, min(0.32, impactSpeed * 0.02))
                if !wasGrounded && impactSpeed > 4.5 {
                    DispatchQueue.main.async { self.heavyHaptic.impactOccurred(intensity: min(1.0, CGFloat(impactSpeed / 14.0))) }
                }
                position.y = groundY
                velocityY = 0
                isGrounded = true
                airTime = 0
            } else {
                targetPitch = max(-0.46, min(0.46, velocityY * 0.032))
            }
        }

        // 7. Suspension Spring-Damper (k=65, damping=11) + Throttle Squat / Brake Dive
        let springForce = -65.0 * suspOffset - 11.0 * suspVel
        suspVel += springForce * dt
        suspOffset = max(-0.22, min(0.14, suspOffset + suspVel * dt))

        if isGrounded && groundY < 0.5 {
            if isBoosting && speed > 6 {
                targetPitch += 0.11
            } else if controls.gas && speed > 5 && speed < 44 {
                targetPitch += 0.065
            } else if controls.brake && speed > 5 {
                targetPitch -= 0.095
            }
        }
        pitchAngle += (targetPitch - pitchAngle) * min(1.0, dt * 9.5)

        // 8. Glancing Wall-Slide Collisions + Sparks
        let scraped = resolveCollisions()
        collisionSparksNode.particleSystems?.first?.birthRate = scraped ? 160 : 0
        if scraped {
            camShake = max(camShake, 0.22)
        }

        // 9. Wheel Spin & Dynamic FX (Brake Light, Exhaust Flames, Drift Smoke, Heat Haze)
        wheelAngle -= (speed * dt) / wheelRadius
        brakeLightMaterial.emission.intensity = controls.brake ? 3.2 : 0.55

        let flameRate: CGFloat = isBoosting ? 140 : ((controls.gas && rpmRatio > 0.72) ? 45 : 0)
        let flameColor = isBoosting ? UIColor(red: 0.18, green: 0.72, blue: 1.0, alpha: 0.95) : UIColor(red: 1.0, green: 0.55, blue: 0.12, alpha: 0.85)
        for flameNode in [exhaustFlameLeft, exhaustFlameRight] {
            if let ps = flameNode.particleSystems?.first {
                ps.birthRate = flameRate
                ps.particleColor = flameColor
            }
        }

        rearTireSmokeNode.particleSystems?.first?.birthRate = (driftIntensity > 0.35 || (controls.brake && speed > 22 && isGrounded)) ? 55 : 0

        if hazeOn {
            let scale = 0.75 + rpmRatio * 0.65 + (isBoosting ? 0.55 : 0.0)
            exhaustHeatHazeNode.scale = SCNVector3(scale, scale, 1.0)
        }

        camShake = max(0, camShake - dt * 1.4)
    }

    private func resolveCollisions() -> Bool {
        var hit = false
        let r: Float = 1.15

        // Map Outer Boundaries (keep off deep ocean except pier)
        let maxXLimit: Float = (abs(position.z) <= 10.5 && position.x > 215) ? 330.0 : 220.0
        if position.x < -mapHalfSize {
            position.x = -mapHalfSize
            speed *= 0.82
            hit = true
        } else if position.x > maxXLimit {
            position.x = maxXLimit
            speed *= 0.82
            hit = true
        }

        if position.z < -mapHalfSize {
            position.z = -mapHalfSize
            speed *= 0.82
            hit = true
        } else if position.z > mapHalfSize {
            position.z = mapHalfSize
            speed *= 0.82
            hit = true
        }

        // Glancing AABB Collisions with Buildings & Barriers
        for box in colliders {
            let cx = max(box.minX, min(position.x, box.maxX))
            let cz = max(box.minZ, min(position.z, box.maxZ))
            let dx = position.x - cx
            let dz = position.z - cz
            let distSq = dx * dx + dz * dz

            if distSq < r * r {
                let dist = sqrt(distSq)
                if dist > 0.0001 {
                    let nx = dx / dist
                    let nz = dz / dist
                    let overlap = r - dist
                    position.x += nx * overlap
                    position.z += nz * overlap

                    // Glancing deflection: retain tangential speed along wall!
                    let fwdX = -sin(heading)
                    let fwdZ = -cos(heading)
                    let intoWall = max(0, -(fwdX * nx + fwdZ * nz))
                    speed *= (1.0 - intoWall * 0.42)
                } else {
                    position.z += r
                    speed *= 0.65
                }
                hit = true
            }
        }
        return hit
    }

    private func syncBikeNodes() {
        bikeRoot.position = SCNVector3(position.x, position.y, position.z)
        bikeRoot.eulerAngles = SCNVector3(0, heading, 0)

        suspensionNode.position = SCNVector3(0, suspOffset, 0)
        leanNode.eulerAngles = SCNVector3(pitchAngle, 0, leanAngle)
        frontForkPivot.eulerAngles = SCNVector3(0, forkAngle, 0)

        // Rider hangs slightly further into the corner
        riderTorsoNode.eulerAngles = SCNVector3(0, 0, leanAngle * 0.24)
        riderTorsoNode.position.x = -leanAngle * 0.14

        frontWheelSpinNode.eulerAngles.x = wheelAngle
        rearWheelSpinNode.eulerAngles.x = wheelAngle
    }

    /// Dual-Node Spring Camera Rig: Pivot uses explicit World-Up LookAt, Child applies local Roll/Shake -> NEVER INVERTED!
    private func updateCameraRig(dt: Float, mode: CameraMode) {
        let fwdX = -sin(heading)
        let fwdZ = -cos(heading)
        let speedRatio = min(abs(speed) / topBoostSpeed, 1.0)

        switch mode {
        case .chase, .lowAction:
            let baseDist: Float = (mode == .lowAction) ? 4.2 : 5.6
            let baseHeight: Float = (mode == .lowAction) ? 1.55 : 2.35
            let dist = baseDist + speedRatio * 1.85 + (isBoosting ? 0.65 : 0.0)
            let height = baseHeight + speedRatio * 0.28

            let desired = SIMD3<Float>(
                position.x - fwdX * dist,
                position.y + height,
                position.z - fwdZ * dist
            )
            let smooth = min(1.0, dt * 8.5)
            camWorldPos += (desired - camWorldPos) * smooth
            camWorldPos.y = max(position.y + 0.85, camWorldPos.y)

            cameraPivotNode.position = SCNVector3(camWorldPos.x, camWorldPos.y, camWorldPos.z)
            let lookTarget = SCNVector3(
                position.x + fwdX * 9.0,
                position.y + 1.15,
                position.z + fwdZ * 9.0
            )
            cameraPivotNode.look(at: lookTarget, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))

            // Local Z roll + subtle road/impact shake on the CHILD camera node ONLY!
            let shakeX = (Float.random(in: -1...1) * camShake * 0.08)
            let shakeY = (Float.random(in: -1...1) * camShake * 0.08)
            cameraNode.eulerAngles = SCNVector3(shakeX, shakeY, -leanAngle * 0.15)

        case .cockpit:
            // First-person over-the-windscreen view
            let eyePos = SIMD3<Float>(
                position.x - fwdX * 0.12,
                position.y + 1.38 + suspOffset,
                position.z - fwdZ * 0.12
            )
            camWorldPos = eyePos
            cameraPivotNode.position = SCNVector3(eyePos.x, eyePos.y, eyePos.z)
            let lookTarget = SCNVector3(
                position.x + fwdX * 18.0,
                position.y + 1.25 + pitchAngle * 6.0,
                position.z + fwdZ * 18.0
            )
            cameraPivotNode.look(at: lookTarget, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
            cameraNode.eulerAngles = SCNVector3(0, 0, -leanAngle * 0.52)
        }

        // Dynamic Speed FOV Punch
        if let cam = cameraNode.camera {
            let baseFOV: Double = (mode == .cockpit) ? 74.0 : 64.0
            let targetFOV = CGFloat(baseFOV + Double(speedRatio) * 20.0 + (isBoosting ? 7.0 : 0.0))
            cam.fieldOfView += (targetFOV - cam.fieldOfView) * CGFloat(min(1.0, dt * 6.5))
        }

        // Keep Shadow Map Frustum & God Rays Centered on the Rider
        sunLightNode.position = SCNVector3(position.x + 42, position.y + 72, position.z + 42)
        godRaysRigNode.position = SCNVector3(position.x, 0, position.z)
    }

    private func computeZoneName(x: Float, z: Float) -> String {
        if x > 218 { return "OCEAN BAY PIER" }
        if x > 145 { return "COASTAL PROMENADE" }
        if x < -85 { return "DOWNTOWN SKYLINE" }
        if x > 70 && abs(z) < 220 { return "STUNT MEGA PARK" }
        return "GRAND BOULEVARD"
    }
}

// MARK: - SceneKit UIViewRepresentable Wrapper

struct MotoViewport: UIViewRepresentable {
    let engine: MotoGameEngine

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        engine.attach(view: view)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}
}

// MARK: - Root GameView (Loading, Home Menu, Graphics Lab & Playing HUD)

struct GameView: View {
    @StateObject private var session: GameSession
    @State private var engine: MotoGameEngine

    init() {
        let s = GameSession()
        _session = StateObject(wrappedValue: s)
        _engine = State(initialValue: MotoGameEngine(session: s))
    }

    var body: some View {
        ZStack {
            // Live 3D SceneKit World (runs behind Home Menu & Gameplay)
            MotoViewport(engine: engine)
                .ignoresSafeArea()

            // Screen Router
            switch session.screen {
            case .loading:
                loadingScreenView
                    .transition(.opacity)
            case .home:
                homeMenuView
                    .transition(.opacity)
            case .playing:
                inGameHUDView
                    .transition(.opacity)
            }

            // Graphics Lab Modal Overlay
            if session.showGraphicsSheet {
                graphicsOptionsOverlay
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                    .zIndex(50)
            }
        }
        .background(Color.black)
        .persistentSystemOverlays(.hidden)
        .task {
            await session.assetStore.loadAllAssets { msg, prog in
                session.appendLog(msg, progress: prog)
            }
            await engine.buildWorldAsync()
        }
        .onChange(of: session.graphics) { newSettings in
            engine.applyGraphicsSettings(newSettings)
        }
        .onChange(of: session.screen) { _ in syncFlags() }
        .onChange(of: session.isPaused) { _ in syncFlags() }
        .onChange(of: session.audioMuted) { _ in syncFlags() }
        .onChange(of: session.cameraMode) { _ in syncFlags() }
    }

    private func syncFlags() {
        engine.syncRuntimeFlags(
            screen: session.screen,
            paused: session.isPaused,
            muted: session.audioMuted,
            camera: session.cameraMode,
            graphics: session.graphics
        )
    }

    // MARK: - 1. Loading Screen

    private var loadingScreenView: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.05, blue: 0.10), Color(red: 0.12, green: 0.04, blue: 0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()

                VStack(spacing: 8) {
                    Text("APEX VELOCITY")
                        .font(.system(size: 42, weight: .black, design: .rounded))
                        .italic()
                        .foregroundStyle(
                            LinearGradient(colors: [.white, .cyan], startPoint: .leading, endPoint: .trailing)
                        )
                    Text("1KM COASTAL OPEN-WORLD • METAL PBR ENGINE")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .tracking(2.5)
                        .foregroundStyle(.orange)
                }

                // Animated Progress Bar
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(session.loadingStatus)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
                        Spacer()
                        Text("\(Int(session.loadingProgress * 100))%")
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundStyle(.cyan)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Capsule()
                                .fill(LinearGradient(colors: [.cyan, .orange, .red], startPoint: .leading, endPoint: .trailing))
                                .frame(width: geo.size.width * max(0.03, session.loadingProgress))
                                .animation(.easeOut(duration: 0.25), value: session.loadingProgress)
                        }
                    }
                    .frame(height: 10)
                }
                .frame(maxWidth: 460)
                .padding(18)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.12), lineWidth: 1))

                // Boot Log Console
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(session.loadingLogs, id: \.self) { line in
                        Text("▸ \(line)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: 460, alignment: .leading)
                .padding(.horizontal, 8)

                Spacer()
            }
            .padding(28)
        }
    }

    // MARK: - 2. Live 3D Home Menu

    private var homeMenuView: some View {
        ZStack {
            // Subtle bottom/left vignette so menu pops over live 3D garage orbit
            LinearGradient(
                colors: [Color.black.opacity(0.75), Color.clear, Color.black.opacity(0.55)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .ignoresSafeArea()

            HStack {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("APEX VELOCITY")
                            .font(.system(size: 46, weight: .black, design: .rounded))
                            .italic()
                            .foregroundStyle(.white)
                            .shadow(color: .cyan.opacity(0.5), radius: 12)

                        Text("1KM × 1KM SANDBOX • 345 KM/H SUPERBIKE")
                            .font(.system(size: 12, weight: .heavy, design: .monospaced))
                            .foregroundStyle(.cyan)
                    }

                    Spacer()

                    // Primary Menu Buttons
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                session.isPaused = false
                                session.screen = .playing
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "flag.checkered.2.crossed")
                                    .font(.system(size: 20, weight: .black))
                                Text("RIDE FREE ROAM")
                                    .font(.system(size: 18, weight: .black, design: .rounded))
                            }
                            .foregroundStyle(.black)
                            .frame(width: 260, height: 56)
                            .background(
                                LinearGradient(colors: [.cyan, .green], startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                            .shadow(color: .cyan.opacity(0.45), radius: 14, y: 4)
                        }

                        Button {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                session.showGraphicsSheet = true
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 18, weight: .bold))
                                Text("GRAPHICS LAB (14 FX)")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(.white)
                            .frame(width: 260, height: 48)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.25), lineWidth: 1))
                        }
                    }

                    // Quick Quality Preset Strip
                    HStack(spacing: 8) {
                        ForEach(GraphicsPreset.allCases) { p in
                            Button {
                                session.graphics = .preset(p)
                            } label: {
                                Text(p.rawValue.uppercased())
                                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.black.opacity(0.55), in: Capsule())
                                    .overlay(Capsule().stroke(Color.cyan.opacity(0.45), lineWidth: 1))
                            }
                        }
                    }
                }
                .padding(.vertical, 28)
                .padding(.leading, 32)

                Spacer()

                // Right-side Live Spec Card
                VStack(alignment: .trailing, spacing: 8) {
                    Text("\(session.fps) FPS")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text("LIVE ENGINE ACTIVE")
                            .font(.system(size: 10, weight: .heavy, design: .monospaced))
                            .foregroundStyle(.orange)
                        Text("PBR • HDRI • LUT • BOIDS • GERSTNER WAVES")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(12)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(.vertical, 24)
                .padding(.trailing, 28)
            }
        }
    }

    // MARK: - 3. In-Game Racing HUD + Multi-Touch Controls

    private var inGameHUDView: some View {
        ZStack {
            // Pure UIKit Multi-Touch Layer (Gas, Brake, Boost, Left, Right work 100% independently!)
            if !session.isPaused && !session.showGraphicsSheet {
                MultiTouchControlsView(inputState: session.input)
                    .ignoresSafeArea()
            }

            // Top HUD Overlay
            VStack {
                HStack(alignment: .top) {
                    // Speedometer, Gear, RPM & Nitro Cluster
                    speedClusterHUD

                    Spacer()

                    // Zone & Status Banners
                    VStack(spacing: 6) {
                        Text(session.zoneName)
                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                            .tracking(1.5)
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())

                        if session.isAirborne {
                            Text(String(format: "AIRTIME %.1fs", session.airTimeSeconds))
                                .font(.system(size: 13, weight: .black, design: .rounded))
                                .foregroundStyle(.yellow)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                                .background(Color.yellow.opacity(0.22), in: Capsule())
                        } else if session.isDrifting {
                            Text("DRIFTING • NITRO +")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                                .background(Color.orange.opacity(0.22), in: Capsule())
                        }
                    }

                    Spacer()

                    // Right HUD: Live 1km Minimap + Utility Buttons
                    HStack(alignment: .top, spacing: 10) {
                        minimapHUD

                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                hudIconButton(icon: "video.fill", label: session.cameraMode.rawValue) {
                                    session.cameraMode = session.cameraMode.next()
                                }
                                hudIconButton(icon: session.audioMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", label: nil) {
                                    session.audioMuted.toggle()
                                }
                            }
                            HStack(spacing: 8) {
                                hudIconButton(icon: "arrow.counterclockwise", label: nil) {
                                    session.input.requestReset()
                                }
                                hudIconButton(icon: "slider.horizontal.3", label: nil) {
                                    withAnimation {
                                        session.isPaused = true
                                        session.showGraphicsSheet = true
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)

                Spacer()
            }
        }
    }

    private var speedClusterHUD: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(session.speedKMH)")
                    .font(.system(size: 46, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)

                VStack(alignment: .leading, spacing: 1) {
                    Text("KM/H")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.cyan)
                    Text("G\(session.gear)")
                        .font(.system(size: 15, weight: .black, design: .monospaced))
                        .foregroundStyle(.orange)
                }

                Spacer().frame(width: 8)

                Text("\(session.fps) FPS")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.green.opacity(0.9))
            }

            // RPM Shift Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule()
                        .fill(LinearGradient(colors: [.cyan, .green, .yellow, .red], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * CGFloat(session.rpmRatio))
                }
            }
            .frame(width: 176, height: 7)

            // Nitro Boost Bar
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.orange)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(LinearGradient(colors: [.orange, .cyan], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * CGFloat(session.boostEnergy))
                    }
                }
                .frame(width: 154, height: 5)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private var minimapHUD: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.58))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.22), lineWidth: 1))

            // Ocean East Bay tint
            HStack(spacing: 0) {
                Spacer()
                Rectangle()
                    .fill(Color.cyan.opacity(0.26))
                    .frame(width: 24)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Main Boulevard Crosshair
            Path { p in
                p.move(to: CGPoint(x: 42, y: 6))
                p.addLine(to: CGPoint(x: 42, y: 78))
                p.move(to: CGPoint(x: 6, y: 42))
                p.addLine(to: CGPoint(x: 74, y: 42))
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 2)

            // Bike Position Arrow
            Image(systemName: "location.north.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.orange)
                .rotationEffect(.radians(-session.bikeHeadingRad))
                .position(
                    x: max(8, min(76, session.bikeNormX * 84)),
                    y: max(8, min(76, session.bikeNormZ * 84))
                )
        }
        .frame(width: 84, height: 84)
    }

    private func hudIconButton(icon: String, label: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                if let label {
                    Text(label)
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, label == nil ? 0 : 10)
            .frame(minWidth: 38, minHeight: 38)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.22), lineWidth: 1))
        }
    }

    // MARK: - 4. Full Graphics Options Lab (All 14 Visual Systems!)

    private var graphicsOptionsOverlay: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture { closeGraphics() }

            HStack {
                Spacer()

                VStack(alignment: .leading, spacing: 12) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("GRAPHICS LAB")
                                .font(.system(size: 22, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text("LIVE METAL & SCENEKIT PIPELINE")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.cyan)
                        }
                        Spacer()
                        if session.screen == .playing {
                            Button("HOME") {
                                closeGraphics()
                                withAnimation { session.screen = .home }
                            }
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.orange.opacity(0.18), in: Capsule())
                        }
                        Button {
                            closeGraphics()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }

                    // Quick Presets
                    HStack(spacing: 8) {
                        ForEach(GraphicsPreset.allCases) { p in
                            Button {
                                session.graphics = .preset(p)
                            } label: {
                                Text(p.rawValue)
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }

                    Divider().background(Color.white.opacity(0.2))

                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 10) {
                            // Anti-Aliasing Picker
                            HStack {
                                Text("Anti-Aliasing")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Picker("AA", selection: $session.graphics.antiAliasing) {
                                    ForEach(AntiAliasingOption.allCases) { opt in
                                        Text(opt.rawValue).tag(opt)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 210)
                            }

                            // Color Grading LUT Picker
                            HStack {
                                Text("Color Grading LUT")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Picker("LUT", selection: $session.graphics.colorGrading) {
                                    ForEach(ColorGradingPreset.allCases) { lut in
                                        Text(lut.rawValue).tag(lut)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(.cyan)
                            }

                            // Bloom Toggle + Slider
                            Toggle(isOn: $session.graphics.bloomEnabled) {
                                Text("HDR Bloom").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                            }
                            .tint(.cyan)

                            if session.graphics.bloomEnabled {
                                HStack {
                                    Text("Bloom Intensity")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.75))
                                    Slider(value: $session.graphics.bloomIntensity, in: 0.1...1.5)
                                        .tint(.orange)
                                }
                            }

                            graphicsToggle("God Rays (Sun Shafts)", binding: $session.graphics.godRaysEnabled)
                            graphicsToggle("Remote PBR Textures (Poly Haven)", binding: $session.graphics.pbrTexturesEnabled)
                            graphicsToggle("Procedural Surface Noise Shader", binding: $session.graphics.proceduralNoiseEnabled)
                            graphicsToggle("Metallic Edge Wear Shader", binding: $session.graphics.edgeWearEnabled)
                            graphicsToggle("Procedural Instancing (City Props)", binding: $session.graphics.proceduralInstancingEnabled)
                            graphicsToggle("Volumetric Streetlight Cones", binding: $session.graphics.volumetricLightEnabled)
                            graphicsToggle("Planar Reflections (Bay & Plaza)", binding: $session.graphics.planarReflectionsEnabled)
                            graphicsToggle("Ocean & Seabed Caustics", binding: $session.graphics.causticsEnabled)
                            graphicsToggle("Emissive Maps & Underglow", binding: $session.graphics.emissiveMapsEnabled)
                            graphicsToggle("3D Flocking Boids Simulation", binding: $session.graphics.boidsEnabled)
                            graphicsToggle("Wave Shaders & Vertex Sway", binding: $session.graphics.waveShadersEnabled)
                            graphicsToggle("Exhaust & Mirage Heat Haze", binding: $session.graphics.heatHazeEnabled)
                        }
                        .padding(.bottom, 12)
                    }
                }
                .padding(20)
                .frame(width: 400)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.22), lineWidth: 1))
                .padding(16)
            }
        }
    }

    private func graphicsToggle(_ title: String, binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
        }
        .tint(.cyan)
    }

    private func closeGraphics() {
        withAnimation(.easeOut(duration: 0.2)) {
            session.showGraphicsSheet = false
            session.isPaused = false
        }
    }
}
