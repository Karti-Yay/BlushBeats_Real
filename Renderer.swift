import MetalKit

enum Settings {
    static var theme = UserDefaults.standard.integer(forKey: "theme") {
        didSet { UserDefaults.standard.set(theme, forKey: "theme") }
    }
    static var sensitivity = UserDefaults.standard.object(forKey: "sens") as? Float ?? 1 {
        didSet { UserDefaults.standard.set(sensitivity, forKey: "sens") }
    }
}

struct Uniforms { var time, bass, mid, treble, amp, theme: Float; var res: SIMD2<Float> }

final class Renderer: NSObject, MTKViewDelegate {
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let audio: AudioAnalyzer
    private var s = Levels()
    private var time: Float = 0
    private var last = CACurrentMediaTime()
    private var lastSound = CACurrentMediaTime()

    init(device: MTLDevice, audio: AudioAnalyzer) throws {
        // Compiled at launch, so no Xcode Metal compiler is needed.
        let lib = try device.makeLibrary(source: shaderSource, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "vtx")
        d.fragmentFunction = lib.makeFunction(name: "frag")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor: d)
        queue = device.makeCommandQueue()!
        self.audio = audio
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(now - last, 0.1)); last = now
        let raw = audio.levels
        func ease(_ v: inout Float, _ target: Float) {   // fast attack, slow release
            let t = min(1, target * Settings.sensitivity)
            v += (t - v) * (1 - exp(-dt * (t > v ? 25 : 5)))
        }
        ease(&s.bass, raw.bass); ease(&s.mid, raw.mid)
        ease(&s.treble, raw.treble); ease(&s.amp, raw.amp)
        if raw.amp * Settings.sensitivity > 0.1 { lastSound = now }

        let visible = view.window?.occlusionState.contains(.visible) ?? false
        let fps = !visible ? 5 : (now - lastSound > 3 ? 20 : 60)
        if view.preferredFramesPerSecond != fps { view.preferredFramesPerSecond = fps }
        time += dt * (0.5 + s.amp)

        guard visible, let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let cmd = queue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }
        var u = Uniforms(time: time, bass: s.bass, mid: s.mid, treble: s.treble, amp: s.amp,
                         theme: Float(Settings.theme),
                         res: SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height)))
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }
}

private let shaderSource = """
#include <metal_stdlib>
using namespace metal;
struct U { float time, bass, mid, treble, amp, theme; float2 res; };

vertex float4 vtx(uint i [[vertex_id]]) {
    float2 p[3] = { float2(-1,-1), float2(3,-1), float2(-1,3) };
    return float4(p[i], 0, 1);
}
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float heart(float2 p) {
    p.y += 0.3;
    return length(float2(p.x, p.y - sqrt(abs(p.x) + 0.0001))) - 1.0;
}
fragment float4 frag(float4 pos [[position]], constant U &u [[buffer(0)]]) {
    float2 uv = (pos.xy - 0.5 * u.res) / u.res.y;
    uv.y = -uv.y;
    float aspect = u.res.x / u.res.y, t = u.time;
    // Sakura Blush, Cotton Candy, Lavender Midnight
    float3 top[3] = { float3(.99,.80,.88), float3(.64,.82,.98), float3(.09,.05,.22) };
    float3 bot[3] = { float3(.95,.52,.72), float3(.98,.67,.85), float3(.36,.17,.48) };
    float3 hi[3]  = { float3(1,.95,.97),   float3(1,.95,.72),   float3(1,.55,.82) };
    float3 deep[3]= { float3(.87,.24,.55), float3(.72,.50,.95), float3(.65,.55,1) };
    int k = clamp(int(u.theme), 0, 2);
    float3 col = mix(bot[k], top[k], clamp(uv.y + 0.5, 0.0, 1.0));

    // aurora ribbons: mids bend them
    for (int i = 0; i < 4; i++) {
        float f = float(i);
        float y = -0.18 - 0.07 * f + 0.2 * f * step(2.5, f)
          + sin(uv.x * (2.0 + f) + t * (0.6 + 0.2 * f) + f * 2.0) * (0.03 + 0.13 * u.mid);
        float g = exp(-abs(uv.y - y) * (28.0 - 14.0 * u.amp));
        col = mix(col, (i % 2 == 0) ? hi[k] : deep[k], g * 0.55);
    }
    // twinkles: treble
    float2 grid = uv * 12.0, id = floor(grid), c = fract(grid) - 0.5;
    float r = hash(id.x * 13.0 + id.y * 71.0);
    if (r > 0.86) {
        float star = 0.002 / (abs(c.x * c.y) + 0.002) * smoothstep(0.45, 0.0, length(c));
        col += star * pow(0.5 + 0.5 * sin(t * 3.0 + r * 90.0), 6.0) * (0.35 + u.treble);
    }
    // rising mini hearts
    for (int i = 0; i < 14; i++) {
        float f = float(i);
        float y = fract(hash(f + 7.0) + t * (0.02 + 0.03 * hash(f + 3.0))) * 1.2 - 0.6;
        float x = (hash(f) - 0.5) * aspect + sin(t + f) * 0.02;
        float size = 0.009 + 0.013 * hash(f + 5.0);
        float d = heart((uv - float2(x, y)) / size);
        col = mix(col, hi[k], smoothstep(0.15, -0.15, d) * 0.75);
    }
    // big heart: bass pulse, gentle breathing when quiet
    float size = 0.11 * (1.0 + 0.45 * u.bass + 0.025 * sin(t * 3.0));
    float d = heart(uv / size);
    col = mix(col, hi[k], exp(-max(d, 0.0) * 3.0) * (0.25 + 0.6 * u.bass));
    float3 fill = mix(deep[k], hi[k], clamp(uv.y / size * 0.3 + 0.3, 0.0, 1.0));
    col = mix(col, fill, smoothstep(0.03, -0.03, d));
    col = mix(col, hi[k], smoothstep(0.05, 0.0, abs(d - 0.35 - u.bass * 0.5)) * u.bass);
    return float4(col, 1);
}
"""
