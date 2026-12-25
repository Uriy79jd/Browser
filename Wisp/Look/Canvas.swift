import MetalKit
import SwiftUI

/// The graphics that every moving picture in the app shares.
final class Art: @unchecked Sendable {
    static let shared = Art()
    let device: MTLDevice?
    let queue: MTLCommandQueue?
    let cloud, sky, scene, droid, veil: MTLRenderPipelineState?

    private init() {
        let gpu = MTLCreateSystemDefaultDevice()
        device = gpu
        queue = gpu?.makeCommandQueue()
        let library = gpu?.makeDefaultLibrary()
        func pipe(_ name: String, _ format: MTLPixelFormat, blend: Bool = false, over: Bool = false) -> MTLRenderPipelineState? {
            guard let gpu, let library else { return nil }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "coverScreen")
            d.fragmentFunction = library.makeFunction(name: name)
            let c = d.colorAttachments[0]!
            c.pixelFormat = format
            if blend {     // each frame settles softly onto the last
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .blendAlpha; c.sourceAlphaBlendFactor = .blendAlpha
                c.destinationRGBBlendFactor = .oneMinusBlendAlpha; c.destinationAlphaBlendFactor = .oneMinusBlendAlpha
            }
            if over {      // one theme dissolving into the next
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do { return try gpu.makeRenderPipelineState(descriptor: d) } catch { print("Art: \(name) failed: \(error)"); return nil }
        }
        cloud = pipe("cloudPass", .rgba16Float, blend: true)
        sky = pipe("skyPass", .bgra8Unorm, over: true)
        scene = pipe("scenePass", .bgra8Unorm, over: true)
        droid = pipe("droidPass", .bgra8Unorm)
        veil = pipe("veilPass", .bgra8Unorm)
    }
}

/// A Metal view that draws one full-screen shader.
class Canvas3: MTKView, MTKViewDelegate {
    var last = CACurrentMediaTime()
    var density: CGFloat = 2 { didSet { if density != oldValue { resize() } } }

    init(clear: Bool, fps: Int) {
        super.init(frame: CGRect(x: 0, y: 0, width: 10, height: 10), device: Art.shared.device)
        colorPixelFormat = .bgra8Unorm
        preferredFramesPerSecond = fps
        isOpaque = !clear
        layer.isOpaque = !clear
        backgroundColor = .clear
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        autoResizeDrawable = false
        framebufferOnly = true
        isUserInteractionEnabled = false
        delegate = self
        isAccessibilityElement = false
    }
    required init(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); resize() }
    private func resize() {
        let s = CGSize(width: max(1, (bounds.width * density).rounded()), height: max(1, (bounds.height * density).rounded()))
        if drawableSize != s { drawableSize = s }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    /// Half speed when the phone is warm or saving power.
    static var strained: Bool { let p = ProcessInfo.processInfo; return p.isLowPowerModeEnabled || p.thermalState == .serious || p.thermalState == .critical }
    func pace(_ fps: Int) { let n = Self.strained ? max(15, fps / 2) : fps; if preferredFramesPerSecond != n { preferredFramesPerSecond = n } }
    func tick() -> Double { let n = CACurrentMediaTime(), d = min(n - last, 0.1); last = n; return d }
    func draw(in view: MTKView) {}
}

final class SkyCanvas: Canvas3 {
    var world = World.all[0] { didSet { if world != oldValue { from = blend < 1 ? shown : oldValue.colors; blend = 0; settle = 0; density = [0, 5, 6, 7, 8, 12].contains(Int(world.scene)) ? 2 : 1.5 } } }
    var speed: Float = 1, lift: Float = 0, dim: Float = 0
    var touch = SIMD2<Float>(0.5, 0.5), touching = false
    var still = false { didSet { settle = 0 } }
    private var time: Float = 40, glow: Float = 0, liftNow: Float = 0, dimNow: Float = 0, blend: Float = 1, settle = 0, count = 0
    private lazy var shown = world.colors
    private lazy var from = world.colors
    private var clouds: MTLTexture?, cloudy = ""

    override func draw(in view: MTKView) {
        let dt = Float(tick()), art = Art.shared
        pace(world.scene == 1 ? 20 : 30)
        if still { settle += 1; if settle > 50, glow < 0.01 { return } }
        guard drawableSize.width > 8, let buffer = art.queue?.makeCommandBuffer() else { return }
        blend = min(1, blend + dt / 1.6)
        let e = blend * blend * (3 - 2 * blend), dissolve = blend < 1 && (from.scene != 0 || world.scene != 0)
        shown = blend < 1 && !dissolve ? .mix(from, world.colors, e) : world.colors
        time += still ? 0 : dt * (0.35 + 0.65 * speed)
        glow += ((touching ? 1 : 0) - glow) * min(1, dt * 5)
        liftNow += (lift - liftNow) * min(1, dt * 2.2)
        dimNow += (dim - dimNow) * min(1, dt * 4)
        count += 1
        var u = SkyUniforms()
        u.world = shown; u.time = time; u.speed = 1; u.lift = liftNow; u.dim = dimNow; u.fade = 1
        u.tilt = SIMD2(sin(time * 0.05) * 0.5, cos(time * 0.037) * 0.3)
        u.touch = touch; u.touchGlow = glow

        if world.scene == 0 { drawClouds(u, fresh: cloudy != "yes" || (dissolve && blend < 0.05), into: buffer); cloudy = "yes" } else if !dissolve { cloudy = "" }
        guard let out = currentRenderPassDescriptor, let drawable = currentDrawable, let enc = buffer.makeRenderCommandEncoder(descriptor: out) else { buffer.commit(); return }
        u.size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height))
        if dissolve { u.world = from; paint(u, enc); u.world = world.colors; u.fade = e }
        paint(u, enc)
        enc.endEncoding()
        buffer.present(drawable); buffer.commit()
    }
    private func paint(_ given: SkyUniforms, _ enc: MTLRenderCommandEncoder) {
        var u = given
        guard let pipe = u.world.scene == 0 ? Art.shared.sky : Art.shared.scene else { return }
        if u.world.scene == 0 { guard let clouds else { return }; enc.setFragmentTexture(clouds, index: 0) }
        enc.setRenderPipelineState(pipe)
        enc.setFragmentBytes(&u, length: MemoryLayout<SkyUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
    /// Clouds are soft, so they are drawn at under one pixel per point and refined over several frames.
    private func drawClouds(_ u: SkyUniforms, fresh start: Bool, into buffer: MTLCommandBuffer) {
        guard let device, let cloud = Art.shared.cloud else { return }
        let w = max(8, Int(bounds.width * 0.85)), h = max(8, Int(bounds.height * 0.85))
        var fresh = start
        if clouds?.width != w || clouds?.height != h {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            clouds = device.makeTexture(descriptor: d); fresh = true
        }
        guard let clouds else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = clouds
        pass.colorAttachments[0].loadAction = fresh ? .clear : .load
        pass.colorAttachments[0].storeAction = .store
        guard let enc = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var j = Float(count % 32) * 0.61803, c = u
        c.size = SIMD2(Float(w), Float(h))
        enc.setRenderPipelineState(cloud)
        enc.setBlendColor(red: 1, green: 1, blue: 1, alpha: fresh ? 1 : blend < 1 || glow > 0.02 ? 0.35 : 0.14)
        enc.setFragmentBytes(&c, length: MemoryLayout<SkyUniforms>.stride, index: 0)
        enc.setFragmentBytes(&j, length: 4, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }
}

/// Still pictures of Marvin as he looks today: his face for buttons and lists, and all of him for the card of a new tab.
@MainActor
enum Portrait {
    private static var kept: [String: UIImage] = [:]
    static var face: UIImage { picture("face", 144) { $0.portrait() } }
    static func figure(hiding: Bool) -> UIImage { picture(hiding ? "hiding" : "figure", 480) { $0.figure(hiding: hiding) } }

    private static func picture(_ kind: String, _ n: Int, _ pose: (Marvin) -> DroidUniforms) -> UIImage {
        let s = Style.shared, key = "\(kind)-\(s.shell)-\(s.outfit.rawValue)-\(s.glow)-\(s.world.id)"
        if let i = kept[key] { return i }
        guard let device = Art.shared.device, let pipe = Art.shared.droid, let buffer = Art.shared.queue?.makeCommandBuffer() else { return UIImage() }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: n, height: n, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d) else { return UIImage() }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let enc = buffer.makeRenderCommandEncoder(descriptor: pass) else { return UIImage() }
        var u = pose(Marvin())
        u.size = SIMD2(Float(n), Float(n))
        enc.setRenderPipelineState(pipe)
        enc.setFragmentBytes(&u, length: MemoryLayout<DroidUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding(); buffer.commit(); buffer.waitUntilCompleted()
        var px = [UInt8](repeating: 0, count: n * n * 4)
        t.getBytes(&px, bytesPerRow: n * 4, from: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0)
        guard let p = CGDataProvider(data: Data(px) as CFData), let c = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return UIImage() }
        let i = UIImage(cgImage: c, scale: 3, orientation: .up)
        kept[key] = i
        return i
    }
}

/// The sky behind everything. It turns from one world into another, and leans toward a finger.
struct SkyView: UIViewRepresentable {
    var world: World
    var paused = false
    var lift: Double = 0
    var dim: Double = 0
    var touch: CGPoint? = nil          // 0...1
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeUIView(context: Context) -> SkyCanvas { let v = SkyCanvas(clear: false, fps: 30); v.world = world; return v }
    func updateUIView(_ v: SkyCanvas, context: Context) {
        v.world = world
        v.lift = Float(lift); v.dim = Float(dim)
        v.speed = Float(Style.shared.motion)
        let still = reduce || Style.shared.motion < 0.05
        if v.still != still { v.still = still }
        v.touching = touch != nil
        if let touch { v.touch = SIMD2(Float(touch.x), Float(touch.y)) }
        if v.isPaused != paused { v.isPaused = paused; v.last = CACurrentMediaTime() }
    }
}

final class VeilCanvas: Canvas3 {
    var world = World.all[0], style = VeilStyle.clouds, tint: UInt32 = 0xFFC861
    var progress: Double = 0, opening = false, loops = false
    var opened: (() -> Void)?
    private var shown = 0.0, reveal = 0.0, time = 0.0
    private let seed = Float.random(in: 0.1...0.9)

    override func draw(in view: MTKView) {
        let dt = tick()
        time += dt
        if loops {      // a small demonstration for the settings
            let p = (time + Double(seed) * 3).truncatingRemainder(dividingBy: 5.2)
            shown = min(1, p / 2.8); reveal = max(0, min(1, (p - 3.1) / 1.2))
        } else {
            shown += (max(progress, min(0.35, time * 0.10)) - shown) * min(1, dt * (opening ? 14 : 4.5))
            if opening { reveal = min(1, reveal + dt / 0.95) }
        }
        guard drawableSize.width > 8, let pipe = Art.shared.veil, let buffer = Art.shared.queue?.makeCommandBuffer(),
              let out = currentRenderPassDescriptor, let drawable = currentDrawable, let enc = buffer.makeRenderCommandEncoder(descriptor: out) else { return }
        var u = VeilUniforms(), s = Int32(style.rawValue)
        u.world = world.colors; u.tint = rgb(tint)
        u.size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height))
        u.time = Float(time) + seed * 20; u.progress = Float(shown); u.reveal = Float(reveal); u.seed = seed; u.scale = 1
        enc.setRenderPipelineState(pipe)
        enc.setFragmentBytes(&u, length: MemoryLayout<VeilUniforms>.stride, index: 0)
        enc.setFragmentBytes(&s, length: 4, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        buffer.present(drawable); buffer.commit()
        if reveal >= 1, let done = opened { opened = nil; DispatchQueue.main.async(execute: done) }
    }
}

/// The page curtain: fills as the page loads, then opens onto it.
struct VeilView: UIViewRepresentable {
    var world: World
    var style: VeilStyle
    var tint: UInt32
    var progress: Double = 0
    var opening = false
    var loops = false
    var opened: () -> Void = {}

    func makeUIView(context: Context) -> VeilCanvas {
        let v = VeilCanvas(clear: true, fps: loops ? 30 : 60)
        v.density = loops ? 1.5 : style == .clouds ? 1.25 : 2
        v.loops = loops
        v.opened = opened
        return v
    }
    func updateUIView(_ v: VeilCanvas, context: Context) {
        v.world = world; v.style = style; v.tint = tint; v.progress = progress; v.opening = opening
    }
}

final class MarvinCanvas: Canvas3 {
    var brain: Marvin?
    var still = false
    override func draw(in view: MTKView) {
        let dt = tick()
        guard drawableSize.width > 8, let brain, let pipe = Art.shared.droid, let buffer = Art.shared.queue?.makeCommandBuffer(),
              let out = currentRenderPassDescriptor, let drawable = currentDrawable, let enc = buffer.makeRenderCommandEncoder(descriptor: out) else { return }
        var u = brain.frame(dt, still: still)
        pace(brain.busy ? 60 : 30)
        u.size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height))
        enc.setRenderPipelineState(pipe)
        enc.setFragmentBytes(&u, length: MemoryLayout<DroidUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        buffer.present(drawable); buffer.commit()
    }
}

struct MarvinView: UIViewRepresentable {
    var brain: Marvin
    var density: CGFloat = 3
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeUIView(context: Context) -> MarvinCanvas { let v = MarvinCanvas(clear: true, fps: 60); v.brain = brain; return v }
    func updateUIView(_ v: MarvinCanvas, context: Context) {
        v.density = density; v.still = reduce
        if v.isPaused != paused { v.isPaused = paused; v.last = CACurrentMediaTime() }
    }
}
