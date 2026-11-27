// Renderer.swift: draws thousands of small pictures with the graphics chip (Metal), in step with the screen.
// The pictures of a scene are packed into one sheet (the "atlas"); each flake is one rectangle taken from it.
// Used by: Weather.swift.
import AppKit
import Metal
import QuartzCore

/// One picture on screen. The layout must match `Flake` in the shader below.
struct Instance {
    var center: SIMD2<Float>
    var half: SIMD2<Float>
    var turn: Float
    var alpha: Float
    var shade: Float
    var cell: Float
}

private let shaderSource = """
#include <metal_stdlib>
using namespace metal;
struct Flake { float2 center; float2 half_; float turn; float alpha; float shade; float cell; };
struct Out { float4 position [[position]]; float2 uv; float alpha; float shade; };
vertex Out flakeVertex(uint v [[vertex_id]], uint i [[instance_id]],
                       const device Flake *flakes [[buffer(0)]], constant float2 &view [[buffer(1)]]) {
    const float2 corner[4] = { {-1,-1}, {1,-1}, {-1,1}, {1,1} };
    Flake f = flakes[i];
    float2 p = corner[v] * f.half_;
    float c = cos(f.turn), s = sin(f.turn);
    float2 w = f.center + float2(c * p.x - s * p.y, s * p.x + c * p.y);
    uint cell = uint(f.cell);
    float2 t = corner[v] * 0.5 + 0.5;
    t.y = 1.0 - t.y;
    Out o;
    o.position = float4(w / view * 2.0 - 1.0, 0, 1);
    o.uv = (float2(cell % 8, cell / 8) + t) / float2(8, 4);
    o.alpha = f.alpha;
    o.shade = f.shade;
    return o;
}
fragment float4 flakeFragment(Out in [[stage_in]], texture2d<float> atlas [[texture(0)]]) {
    constexpr sampler s(filter::linear, mip_filter::linear);
    float4 c = atlas.sample(s, in.uv);
    return float4(min(c.rgb * in.shade, c.a), c.a) * in.alpha;
}
"""

/// The shared graphics set-up, made once.
final class Graphics {
    static let shared = Graphics()
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        do {
            let library = try device.makeLibrary(source: shaderSource, options: nil)
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "flakeVertex")
            d.fragmentFunction = library.makeFunction(name: "flakeFragment")
            let c = d.colorAttachments[0]!
            c.pixelFormat = .bgra8Unorm
            c.isBlendingEnabled = true                     // pictures are "premultiplied": colour already times opacity
            c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            pipeline = try device.makeRenderPipelineState(descriptor: d)
        } catch {
            NSLog("Hushfall: graphics set-up failed: \(error)")
            return nil
        }
        self.device = device; self.queue = queue
    }
}

/// The pictures of one scene, side by side in a 8 x 4 sheet of 64-pixel squares.
final class Atlas {
    static let cell = 64
    private(set) var texture: MTLTexture?
    private var index: [String: Int] = [:]
    private var sides: [Float] = []                      // size on screen, in points, of each square

    init(_ names: [String]) {
        var unique: [String] = []
        for n in names where !unique.contains(n) { unique.append(n) }
        unique = Array(unique.prefix(32))
        let w = Atlas.cell * 8, h = Atlas.cell * 4
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        ctx.interpolationQuality = .high
        for (i, name) in unique.enumerated() {
            let img = Art.image(name)
            let big = CGFloat(max(img.width, img.height))
            let k = CGFloat(Atlas.cell - 6) / big          // a clear border, so neighbours do not bleed in
            let size = CGSize(width: CGFloat(img.width) * k, height: CGFloat(img.height) * k)
            let x = CGFloat(i % 8 * Atlas.cell), y = CGFloat(h - (i / 8 + 1) * Atlas.cell)
            ctx.draw(img, in: CGRect(x: x + (CGFloat(Atlas.cell) - size.width) / 2, y: y + (CGFloat(Atlas.cell) - size.height) / 2,
                                     width: size.width, height: size.height))
            index[name] = i
            sides.append(Float(big / 2 * CGFloat(Atlas.cell) / CGFloat(Atlas.cell - 6)))
        }
        guard let g = Graphics.shared, let data = ctx.data else { return }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: true)
        guard let t = g.device.makeTexture(descriptor: d) else { return }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: w * 4)
        // smaller copies for small flakes, otherwise they sparkle and crawl as they move
        if let b = g.queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() {
            e.generateMipmaps(for: t); e.endEncoding(); b.commit()
        }
        texture = t
    }

    func cell(_ name: String) -> Int { index[name] ?? 0 }
    func side(_ cell: Int) -> Float { cell < sides.count ? sides[cell] : 8 }
}

extension Surface {
    /// The same drawing, into a picture instead of onto the screen. Used by the tests to look at the weather.
    static func picture(_ list: [Instance], atlas: Atlas, size: CGSize) -> CGImage? {
        guard let g = Graphics.shared, let texture = atlas.texture, !list.isEmpty else { return nil }
        let w = Int(size.width), h = Int(size.height)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget]; d.storageMode = .shared
        guard let target = g.device.makeTexture(descriptor: d), let commands = g.queue.makeCommandBuffer(),
              let buffer = list.withUnsafeBytes({ g.device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }) else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target; pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); pass.colorAttachments[0].storeAction = .store
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        var view = SIMD2<Float>(Float(size.width), Float(size.height))
        e.setRenderPipelineState(g.pipeline)
        e.setVertexBuffer(buffer, offset: 0, index: 0)
        e.setVertexBytes(&view, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
        e.setFragmentTexture(texture, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: list.count)
        e.endEncoding(); commands.commit(); commands.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        target.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// One see-through drawing surface covering a screen.
final class Surface {
    let layer = CAMetalLayer()
    private var buffers: [MTLBuffer?] = [nil, nil, nil]
    private let room = DispatchSemaphore(value: 2)          // never queue more pictures than there are surfaces
    private var turn = 0
    private var wasEmpty = true
    static let sharpness: CGFloat = 1.0          // pixels per point: soft flakes need no more, and it saves memory
    private let full: CGSize

    init(size: CGSize) {
        full = CGSize(width: size.width * Surface.sharpness, height: size.height * Surface.sharpness)
        layer.device = Graphics.shared?.device
        layer.pixelFormat = .bgra8Unorm
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.maximumDrawableCount = 2
        layer.contentsScale = Surface.sharpness
        layer.frame = CGRect(origin: .zero, size: size)
        layer.drawableSize = CGSize(width: 1, height: 1)          // no picture memory until there is something to show
        layer.isHidden = true
    }

    func draw(_ list: [Instance], atlas: Atlas) {
        if list.isEmpty && wasEmpty { return }                // nothing to show and nothing to wipe
        guard let g = Graphics.shared, let texture = atlas.texture else { return }
        if list.isEmpty {                                          // give the picture memory back
            layer.isHidden = true; layer.drawableSize = CGSize(width: 1, height: 1); wasEmpty = true
            return
        }
        if layer.drawableSize != full { layer.drawableSize = full }
        layer.isHidden = false
        // if the graphics chip is still busy, skip this picture instead of waiting for it
        guard room.wait(timeout: .now()) == .success else { return }
        guard let drawable = layer.nextDrawable(), let commands = g.queue.makeCommandBuffer() else { room.signal(); return }
        let free = room
        commands.addCompletedHandler { _ in free.signal() }
        turn = (turn + 1) % buffers.count
        let bytes = list.count * MemoryLayout<Instance>.stride
        if (buffers[turn]?.length ?? 0) < bytes { buffers[turn] = g.device.makeBuffer(length: max(bytes * 3 / 2, 4096), options: .storageModeShared) }
        guard let buffer = buffers[turn] else { commands.commit(); return }
        list.withUnsafeBytes { buffer.contents().copyMemory(from: $0.baseAddress!, byteCount: bytes) }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { commands.commit(); return }
        var view = SIMD2<Float>(Float(layer.bounds.width), Float(layer.bounds.height))
        e.setRenderPipelineState(g.pipeline)
        e.setVertexBuffer(buffer, offset: 0, index: 0)
        e.setVertexBytes(&view, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
        e.setFragmentTexture(texture, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: list.count)
        e.endEncoding()
        commands.present(drawable)
        commands.commit()
        wasEmpty = false
    }
}
