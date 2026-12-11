import AppKit
import Metal
import QuartzCore
import SnowCore

/// Shared GPU state: one device, one pipeline, one command queue for all screens.
final class GPU {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    let frostPipeline: MTLRenderPipelineState
    let sampler: MTLSamplerState

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return nil }
        do {
            let lib = try device.makeLibrary(source: Shaders.source, options: nil)
            let d = MTLRenderPipelineDescriptor()
            d.label = "Snow"
            d.vertexFunction = lib.makeFunction(name: "snow_vertex")
            d.fragmentFunction = lib.makeFunction(name: "snow_fragment")
            let ca = d.colorAttachments[0]!
            ca.pixelFormat = .bgra8Unorm
            ca.isBlendingEnabled = true
            ca.rgbBlendOperation = .add
            ca.alphaBlendOperation = .add
            ca.sourceRGBBlendFactor = .one
            ca.sourceAlphaBlendFactor = .one
            ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
            ca.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            pipeline = try device.makeRenderPipelineState(descriptor: d)

            let fd = MTLRenderPipelineDescriptor()
            fd.label = "Frost"
            fd.vertexFunction = lib.makeFunction(name: "frost_vertex")
            fd.fragmentFunction = lib.makeFunction(name: "frost_fragment")
            let fa = fd.colorAttachments[0]!
            fa.pixelFormat = .bgra8Unorm
            fa.isBlendingEnabled = true
            fa.rgbBlendOperation = .add
            fa.alphaBlendOperation = .add
            fa.sourceRGBBlendFactor = .one
            fa.sourceAlphaBlendFactor = .one
            fa.destinationRGBBlendFactor = .oneMinusSourceAlpha
            fa.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            frostPipeline = try device.makeRenderPipelineState(descriptor: fd)

            let sd = MTLSamplerDescriptor()
            sd.minFilter = .linear
            sd.magFilter = .linear
            sd.sAddressMode = .clampToEdge
            sd.tAddressMode = .clampToEdge
            guard let smp = device.makeSamplerState(descriptor: sd) else { return nil }
            sampler = smp
        } catch {
            NSLog("Hushfall: failed to build Metal pipeline: \(error)")
            return nil
        }
        self.device = device
        self.queue = queue
    }
}

private struct Uniforms {
    var origin: SIMD2<Float>
    var size: SIMD2<Float>
}

/// A transparent, layer-hosting view backed by a CAMetalLayer.
final class MetalOverlayView: NSView {
    let metalLayer = CAMetalLayer()
    /// Called with the click count when the overlay is clicked (it only takes
    /// clicks while it is over a present or frost).
    var onMouseDown: ((Int) -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// Called when the button comes up after a click that started here.
    var onMouseUp: (() -> Void)?
    override func mouseDown(with event: NSEvent) { onMouseDown?(event.clickCount) }
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onMouseUp?() }

    override init(frame: NSRect) {
        super.init(frame: frame)
        metalLayer.isOpaque = false
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.backgroundColor = CGColor.clear
        layer = metalLayer
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateDrawableSize()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateDrawableSize()
    }

    func updateDrawableSize() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(width: max(1, bounds.width * scale),
                                         height: max(1, bounds.height * scale))
    }
}

/// Draws the instance list into one screen's overlay.
final class Renderer {
    private let gpu: GPU
    private var buffers: [MTLBuffer?] = [nil, nil, nil]
    private var frostTextures: [MTLTexture?] = [nil, nil, nil]
    private var index = 0
    private let inFlight = DispatchSemaphore(value: 3)

    init(gpu: GPU) { self.gpu = gpu }

    func draw(_ instances: [Instance], into layer: CAMetalLayer, screen: Rect, frost: FrostLayer? = nil) {
        // Never block the main thread: if the GPU is behind, skip this frame.
        guard inFlight.wait(timeout: .now()) == .success else { return }
        guard let drawable = layer.nextDrawable(),
              let cmd = gpu.queue.makeCommandBuffer() else {
            inFlight.signal()
            return
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else {
            inFlight.signal()
            return
        }

        index = (index + 1) % buffers.count
        var u = Uniforms(origin: SIMD2(screen.x, screen.y), size: SIMD2(screen.w, screen.h))
        if !instances.isEmpty {
            let bytes = instances.count * MemoryLayout<Instance>.stride
            if (buffers[index]?.length ?? 0) < bytes {
                let capacity = max(64 * 1024, bytes * 2)
                buffers[index] = gpu.device.makeBuffer(length: capacity, options: .storageModeShared)
            }
            if let buf = buffers[index] {
                instances.withUnsafeBytes { raw in
                    buf.contents().copyMemory(from: raw.baseAddress!, byteCount: bytes)
                }
                enc.setRenderPipelineState(gpu.pipeline)
                enc.setVertexBuffer(buf, offset: 0, index: 0)
                enc.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
                enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                                   instanceCount: instances.count)
            }
        }
        // Frost sits on the glass, in front of everything else.
        if let frost, let tex = frostTexture(for: frost) {
            enc.setRenderPipelineState(gpu.frostPipeline)
            enc.setFragmentTexture(tex, index: 0)
            enc.setFragmentSamplerState(gpu.sampler, index: 0)
            enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        enc.endEncoding()

        let sem = inFlight
        cmd.addCompletedHandler { _ in sem.signal() }
        cmd.present(drawable)
        cmd.commit()
    }

    /// Upload the ice field into this frame's texture (one per in-flight frame,
    /// so the GPU never reads a texture while it is being rewritten).
    private func frostTexture(for frost: FrostLayer) -> MTLTexture? {
        var tex = frostTextures[index]
        if tex == nil || tex!.width != frost.cols || tex!.height != frost.rows {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: frost.cols,
                                                             height: frost.rows, mipmapped: false)
            d.usage = .shaderRead
            d.storageMode = .shared
            tex = gpu.device.makeTexture(descriptor: d)
            frostTextures[index] = tex
        }
        guard let t = tex else { return nil }
        frost.bytes.withUnsafeBytes { raw in
            t.replace(region: MTLRegionMake2D(0, 0, frost.cols, frost.rows), mipmapLevel: 0,
                      withBytes: raw.baseAddress!, bytesPerRow: frost.cols)
        }
        return t
    }
}
