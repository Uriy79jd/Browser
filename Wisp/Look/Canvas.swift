import MetalKit
import SwiftUI

/// The graphics that every moving picture in the app shares.
final class Art: @unchecked Sendable {
    static let shared = Art()
    let device: MTLDevice?
    let queue: MTLCommandQueue?
    let plate, veil: MTLRenderPipelineState?

    private init() {
        let gpu = MTLCreateSystemDefaultDevice()
        device = gpu
        queue = gpu?.makeCommandQueue()
        let library = gpu?.makeDefaultLibrary()
        func pipe(_ name: String, _ format: MTLPixelFormat, over: Bool = false) -> MTLRenderPipelineState? {
            guard let gpu, let library else { return nil }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "coverScreen")
            d.fragmentFunction = library.makeFunction(name: name)
            let c = d.colorAttachments[0]!
            c.pixelFormat = format
            if over {      // one theme dissolving into the next
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do { return try gpu.makeRenderPipelineState(descriptor: d) } catch { print("Art: \(name) failed: \(error)"); return nil }
        }
        plate = pipe("platePass", .bgra8Unorm, over: true)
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

/// Marvin's face as a picture, for system menus.
@MainActor
enum Portrait {
    static var face: UIImage {
        let r = ImageRenderer(content: MarvinStill(weight: 1.15).frame(width: 42, height: 42).foregroundStyle(.black).scaleEffect(1.35).frame(width: 30, height: 30))
        r.scale = 3
        return (r.uiImage ?? UIImage(systemName: "face.smiling")!).withRenderingMode(.alwaysTemplate)
    }
}

/// What is behind everything: a drawn theme, or a photo of yours.
struct SkyView: View {
    var world: World
    var paused = false
    var lift: Double = 0
    var dim: Double = 0
    var touch: CGPoint? = nil
    var body: some View {
        ZStack {
            if world.photo { PhotoBackdrop(world: world, paused: paused).id(world.id).transition(.opacity) }
            else {
                GeometryReader { g in WorldPicture(world: world, tall: true, wide: g.size.width > g.size.height * 1.15).frame(width: g.size.width, height: g.size.height).clipped() }        // there at once; the moving one fades in over it
                SkyCanvasView(world: world, paused: paused, lift: lift, dim: dim, touch: touch).transition(.opacity)
            }
        }
    }
}

/// The drawn themes. One turns into another, and they lean toward a finger.
struct SkyCanvasView: UIViewRepresentable {
    var world: World
    var paused = false
    var lift: Double = 0
    var dim: Double = 0
    var touch: CGPoint? = nil          // 0...1
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeUIView(context: Context) -> SkyCanvas { let v = SkyCanvas(clear: true, fps: 30); v.density = 2; v.show(world); return v }
    func updateUIView(_ v: SkyCanvas, context: Context) {
        v.show(world)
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
