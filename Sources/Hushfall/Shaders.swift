// Metal source compiled at runtime, so the package builds with plain `swift build`
// (SwiftPM cannot compile .metal files into a default library on its own).
// Shape kinds match `Prim` in SnowCore/Types.swift.
enum Shaders {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Instance {
        float2 center;
        float2 size;
        float4 color;
        float  kind;
        float  rot;
        float2 extra;
    };

    struct Uniforms {
        float2 origin;   // this screen's top-left, global points
        float2 size;     // this screen's size, points
    };

    struct VOut {
        float4 pos [[position]];
        float2 local;    // position inside the shape, points, unrotated
        float2 size;
        float4 color;
        float  kind;
        float2 extra;
    };

    vertex VOut snow_vertex(uint vid [[vertex_id]],
                            uint iid [[instance_id]],
                            const device Instance* inst [[buffer(0)]],
                            constant Uniforms& u [[buffer(1)]]) {
        const float2 corners[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
        Instance I = inst[iid];
        // One point of slack around every shape so edges can be antialiased.
        float2 local = corners[vid] * (I.size * 0.5 + 1.0);
        float s = sin(I.rot), co = cos(I.rot);
        float2 r = float2(local.x * co - local.y * s, local.x * s + local.y * co);
        float2 ndc = (I.center + r - u.origin) / u.size * 2.0 - 1.0;
        ndc.y = -ndc.y;   // global y grows downward

        VOut o;
        o.pos = float4(ndc, 0, 1);
        o.local = local;
        o.size = I.size;
        o.color = I.color;
        o.kind = I.kind;
        o.extra = I.extra;
        return o;
    }

    // Smooth ramp from 0 at a to 1 at b (either order).
    static float ramp(float a, float b, float x) {
        float t = clamp((x - a) / (b - a), 0.0, 1.0);
        return t * t * (3.0 - 2.0 * t);
    }

    // Coverage of a signed distance in points, antialiased to about one pixel.
    static float cover(float d) {
        float w = max(fwidth(d), 1e-4);
        return clamp(0.5 - d / w, 0.0, 1.0);
    }

    // Five-point star (Inigo Quilez), point up for y-up input.
    static float sdStar5(float2 p, float r, float rf) {
        const float2 k1 = float2(0.809016994375, -0.587785252292);
        const float2 k2 = float2(-k1.x, k1.y);
        p.x = abs(p.x);
        p -= 2.0 * max(dot(k1, p), 0.0) * k1;
        p -= 2.0 * max(dot(k2, p), 0.0) * k2;
        p.x = abs(p.x);
        p.y -= r;
        float2 ba = rf * float2(-k1.y, k1.x) - float2(0, 1);
        float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
        return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
    }

    fragment float4 snow_fragment(VOut in [[stage_in]]) {
        float2 h = max(in.size * 0.5, float2(1e-3));
        float2 p = in.local;
        float2 uv = p / h;
        float3 rgb = in.color.rgb;
        float a;
        int kind = int(in.kind + 0.5);

        if (kind == 0) {
            // Soft flake: bright core, feathered edge.
            a = ramp(1.0, 0.25, length(uv));
            a = a * a;
        } else if (kind == 1) {
            // Drift column. Shade by absolute depth below the crust so
            // neighbouring columns of different heights blend seamlessly.
            if (abs(uv.x) > 1.0 || uv.y > 1.0) discard_fragment();
            float depth = (uv.y * 0.5 + 0.5) * in.extra.x;   // 0 at the crust
            float t = clamp(depth / 22.0, 0.0, 1.0);
            rgb = mix(float3(1.0), float3(0.80, 0.86, 0.96), t * 0.75);
            rgb = mix(rgb, float3(1.0), ramp(1.6, 0.4, depth) * 0.6);   // sunlit rim
            a = in.color.a * ramp(0.0, 0.7, depth);                      // antialiased crust
            return float4(rgb * a, a);
        } else if (kind == 2) {
            // Water drop: elongated, glassy, highlight off-centre.
            a = ramp(1.0, 0.6, length(uv)) * 0.7;
            float hl = ramp(0.45, 0.0, length(uv - float2(-0.3, -0.35)));
            rgb = mix(rgb, float3(1.0), hl);
            a = max(a, hl * 0.9);
        } else if (kind == 3) {
            // Clump: firmer edge than a flake.
            a = ramp(1.0, 0.7, length(uv));
        } else if (kind == 4) {
            // Rounded rectangle, lit from above.
            float r = min(in.extra.x, min(h.x, h.y));
            float2 q = abs(p) - h + r;
            float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
            a = cover(d);
            float v = clamp(uv.y * 0.5 + 0.5, 0.0, 1.0);
            rgb *= 1.0 + in.extra.y * (0.18 - 0.45 * v);
        } else if (kind == 5) {
            // Solid disc or ellipse, with an optional glossy highlight.
            float R = min(h.x, h.y);
            a = cover((length(p / h) - 1.0) * R);
            float g = in.extra.y;
            rgb *= 1.0 - 0.35 * g * ramp(-R, R, p.y);
            float hl = ramp(R * 0.55, 0.0, length(p + float2(R * 0.35, R * 0.35)));
            rgb = mix(rgb, float3(1.0), hl * g);
        } else if (kind == 6) {
            // Glow: purely additive light (alpha 0 with premultiplied blending).
            float g = max(0.0, 1.0 - length(uv));
            g = g * g * g;
            return float4(rgb * g * in.color.a, 0.0);
        } else if (kind == 7) {
            // Tree tier: a triangle pointing up with a scalloped hem and
            // snow lying along its sloping edges.
            float L = sqrt(4.0 * h.y * h.y + h.x * h.x);
            float edge = (abs(p.x) * 2.0 * h.y - (p.y + h.y) * h.x) / L;   // >0 outside
            float hem = p.y - (h.y - 2.5 * (0.5 + 0.5 * cos(p.x * 0.5)));
            a = cover(max(edge, hem));
            float t = clamp((p.y + h.y) / (2.0 * h.y), 0.0, 1.0);          // 0 at the tip
            float needles = 0.07 * sin(p.x * 1.9 + p.y * 0.7) * sin(p.y * 2.3 - p.x * 0.4);
            rgb *= (0.78 + 0.35 * (1.0 - t) + needles) * (1.0 - 0.18 * ramp(-h.x, h.x, p.x));
            float snow = in.extra.y;
            if (snow > 0.02) {
                float thick = snow * 7.0 * (1.0 - 0.45 * t);
                float lump = 1.0 + 0.35 * sin(p.y * 0.9 + p.x * 0.3);
                float on = 1.0 - ramp(thick * lump - 1.2, thick * lump, -edge);
                rgb = mix(rgb, float3(0.96, 0.98, 1.0), on);
            }
        } else if (kind == 8) {
            // Glass bulb: tinted shell, hot filament core, specular glint.
            float2 q = p / h;
            a = cover((length(q) - 1.0) * min(h.x, h.y));
            float b = in.extra.x;
            rgb = in.color.rgb * (0.28 + 0.72 * b);
            rgb = mix(rgb, float3(1.0), ramp(0.9, 0.0, length(q - float2(0.0, 0.15))) * b * 0.7);
            rgb = mix(rgb, float3(1.0), ramp(0.35, 0.0, length(q - float2(-0.35, -0.4))) * 0.6);
        } else if (kind == 9) {
            // Star.
            float b = in.extra.x;
            a = cover(sdStar5(float2(p.x, -p.y), h.x, 0.45));
            rgb = mix(rgb * (0.75 + 0.25 * b), float3(1.0, 0.98, 0.85), ramp(h.x * 0.6, 0.0, length(p)) * 0.7 * b);
        } else if (kind == 10) {
            // Plain triangle, apex up.
            float L = sqrt(4.0 * h.y * h.y + h.x * h.x);
            float edge = (abs(p.x) * 2.0 * h.y - (p.y + h.y) * h.x) / L;
            a = cover(max(edge, p.y - h.y));
            rgb *= 1.0 - 0.15 * ramp(-h.x, h.x, p.x);
        } else if (kind == 12) {
            // Trapezoid: bottom width = size.x, top width = size.x * extra.x,
            // top edge shifted sideways by extra.y points (for slanted sides).
            // Lit from above like the rectangles.
            float t = clamp((p.y + h.y) / (2.0 * h.y), 0.0, 1.0);      // 0 top .. 1 bottom
            float halfW = h.x * mix(in.extra.x, 1.0, t);
            float off = in.extra.y * (1.0 - t);
            float d = max(abs(p.x - off) - halfW, abs(p.y) - h.y);
            a = cover(d);
            rgb *= 1.0 + 0.22 * (0.18 - 0.45 * t);
        } else {
            // Flame tongue: round at the base, a flickering point at the top,
            // white-hot in the core and red at the edges. Mostly emissive.
            float t = clamp(uv.y * 0.5 + 0.5, 0.0, 1.0);          // 0 tip .. 1 base
            float prof = sqrt(t) * (1.0 - 0.55 * t * t * t);        // half-width profile
            float d = abs(uv.x) - prof;
            float body = ramp(0.12, -0.12, d) * ramp(0.0, 0.25, t);
            float core = ramp(0.65, 0.0, abs(uv.x) / max(prof, 0.05)) * ramp(0.25, 0.85, t);
            float3 edgeCol = float3(0.95, 0.22, 0.05);
            float3 midCol = float3(1.0, 0.62, 0.12);
            float3 coreCol = float3(1.0, 0.95, 0.70);
            rgb = mix(mix(edgeCol, midCol, ramp(0.0, 0.6, t)), coreCol, core);
            a = body * in.color.a;
            return float4(rgb * a, a * 0.55);   // part additive, so it glows
        }
        a *= in.color.a;
        return float4(rgb * a, a);   // premultiplied alpha
    }
    
    // MARK: Frost — a full-screen pass that turns the ice field into frost on glass.

    struct FrostOut {
        float4 pos [[position]];
        float2 uv;
    };

    vertex FrostOut frost_vertex(uint vid [[vertex_id]]) {
        const float2 corners[4] = { float2(0, 0), float2(1, 0), float2(0, 1), float2(1, 1) };
        FrostOut o;
        float2 c = corners[vid];
        o.pos = float4(c.x * 2.0 - 1.0, 1.0 - c.y * 2.0, 0, 1);
        o.uv = c;
        return o;
    }

    static float hash21(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    static float vnoise(float2 p) {
        float2 i = floor(p), f = fract(p);
        float2 u = f * f * (3.0 - 2.0 * f);
        float a = hash21(i), b = hash21(i + float2(1, 0)), c = hash21(i + float2(0, 1)), d = hash21(i + float2(1, 1));
        return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    }

    static float fbm(float2 p) {
        float s = 0.0, amp = 0.5;
        for (int i = 0; i < 5; i++) { s += amp * vnoise(p); p = p * 2.03 + 17.1; amp *= 0.5; }
        return s;
    }

    fragment float4 frost_fragment(FrostOut in [[stage_in]],
                                   texture2d<float> field [[texture(0)]],
                                   sampler smp [[sampler(0)]],
                                   constant Uniforms& u [[buffer(1)]]) {
        // A thin, clear film of ice: even all over, a touch thicker towards
        // the screen edges, with only a whisper of grain.
        float ice = field.sample(smp, in.uv).r;
        float2 P = in.uv * u.size;                       // points on this screen
        float n = fbm(P * 0.012);
        float grain = fbm(P * 0.45 + 5.3) - 0.5;          // very fine, very faint
        // Soft feathered front, barely wavy.
        float cov = ramp(0.15, 0.6, ice + (n - 0.5) * 0.10);
        // Distance to the nearest screen edge, in points.
        float2 e2 = min(P, u.size - P);
        float edge = 1.0 - ramp(0.0, 220.0, min(e2.x, e2.y));
        // Scraped edges leave a faint lip of shaved ice.
        float lip = clamp(fwidth(ice) * 30.0, 0.0, 1.0) * ramp(0.1, 0.5, ice);
        float3 col = mix(float3(0.86, 0.92, 0.98), float3(1.0), clamp(0.25 * edge + lip, 0.0, 1.0));
        // A slow, wide sheen, like light across glass.
        float sheen = 0.02 * sin((P.x + P.y) * 0.004 + n * 2.0);
        float a = cov * clamp(0.17 + 0.09 * edge + 0.025 * grain + 0.015 * (n - 0.5) + sheen, 0.0, 0.32);
        a = max(a, lip * 0.22);
        return float4(col * a, a);
    }
    """
}
