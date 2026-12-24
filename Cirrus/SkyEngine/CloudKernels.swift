/// The cloud recipe again, for the graphics chip. It is compiled from this text when the app runs, so building the
/// app needs no Metal toolchain. `CloudVolume` and `CloudBake` are the same steps for the processor and are where
/// each one is explained; a test holds the two versions together.
enum CloudKernels {
    static let source = noise + volume + light

    private static let noise = """
    #include <metal_stdlib>
    using namespace metal;

    struct Recipe {
        float4 bumps, stretch, shape, skin, room, picture, cells;
        int4 grid, rough;
    };

    inline uint mixed(int3 p, uint seed) {
        uint h = uint(p.x) * 0x8da6b343u ^ uint(p.y) * 0xd8163841u;
        h ^= uint(p.z) * 0xcb1ab31fu ^ seed * 0x9e3779b9u;
        h = (h ^ (h >> 15)) * 0x2c1b3c6du;
        h = (h ^ (h >> 12)) * 0x297a2d39u;
        return h ^ (h >> 15);
    }
    inline float unit(uint h) { return float(h & 0xffffu) * (1.0 / 65535.0); }
    inline float smooth(float lo, float hi, float x) {
        float t = clamp((x - lo) / (hi - lo), 0.0, 1.0);
        return t * t * (3 - 2 * t);
    }
    inline float value(float3 p, uint seed) {
        float3 f0 = floor(p), f = p - f0;
        int3 i = int3(f0);
        float3 u = f * f * f * (f * (f * 6 - 15) + 10);
        float a = mix(unit(mixed(i, seed)), unit(mixed(i + int3(1, 0, 0), seed)), u.x);
        float b = mix(unit(mixed(i + int3(0, 1, 0), seed)), unit(mixed(i + int3(1, 1, 0), seed)), u.x);
        float d = mix(unit(mixed(i + int3(0, 0, 1), seed)), unit(mixed(i + int3(1, 0, 1), seed)), u.x);
        float e = mix(unit(mixed(i + int3(0, 1, 1), seed)), unit(mixed(i + int3(1, 1, 1), seed)), u.x);
        return mix(mix(a, b, u.y), mix(d, e, u.y), u.z);
    }
    inline float drift(float3 p, int octaves, uint seed) {
        float3 q = p;
        float sum = 0, a = 0.5, total = 0;
        for (int o = 0; o < octaves; o++) {
            sum += (value(q, seed + uint(o)) * 2 - 1) * a;
            total += a;
            q = float3(q.y * 1.93 + 3.1, q.z * 1.93 - q.x * 0.31 + 7.7, q.x * 1.93 + 1.3);
            a *= 0.5;
        }
        return sum / total;
    }
    inline float strands(float3 p, int octaves, uint seed) {
        float3 q = p;
        float sum = 0, a = 0.5, total = 0;
        for (int o = 0; o < octaves; o++) {
            sum += (value(q, seed + uint(o)) * 2 - 1) * a;
            total += a;
            q = q * float3(1.45, 2.15, 1.6) + float3(5.3, 2.9, 7.1);
            a *= 0.62;
        }
        return sum / total;
    }
    inline float billow(float3 p, uint seed) {
        float3 f0 = floor(p), f = p - f0;
        int3 i = int3(f0);
        float nearest = 9;
        for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
            uint h = mixed(i + int3(x, y, z), seed);
            float3 jitter = float3(h & 1023u, (h >> 10) & 1023u, (h >> 20) & 1023u) * (1.0 / 1023.0);
            float3 d = float3(x, y, z) + jitter - f;
            nearest = min(nearest, dot(d, d));
        }
        return max(0.0, 1 - nearest);
    }

    """

    private static let volume = """
    /// The skeleton and the slow noises, on the coarse lattice.
    kernel void rough(constant Recipe &c [[buffer(0)]], constant float4 *puffs [[buffer(1)]], device float *skeleton [[buffer(2)]],
                      device float4 *slow [[buffer(3)]], uint3 at [[thread_position_in_grid]]) {
        int3 i = int3(at), m = c.rough.xyz;
        if (any(i >= m)) return;
        float step = c.cells.y;
        float3 p = -c.room.xyz - step / 2 + float3(i) * step;
        float sum = 0;
        for (int k = 0; k < c.rough.w; k++) {
            float d = distance(p, puffs[k].xyz) - puffs[k].w;
            if (d < 0.6) sum += exp(-26 * d);
        }
        int o = (i.z * m.y + i.y) * m.x + i.x;
        uint seed = uint(c.grid.w);
        float3 change = float3(0.35, -0.5, 0.25) * c.stretch.w, q = p * c.stretch.xyz;
        skeleton[o] = sum > 0 ? -log(sum) / 26 : 0.6;
        slow[o] = float4(drift(q * 1.7 + change, 3, seed), drift(q * 1.7 + 9.1 + change, 3, seed + 9), drift(q * 1.7 - 5.3, 2, seed + 17),
                         smooth(-0.45, 0.35, drift(q * 2.9 - 13, 2, seed + 13)));
    }

    template <typename T, typename V>
    inline V lattice(const device T *v, float3 g, int3 n) {
        g = clamp(g, 0.0, float3(n) - 1.001);
        int3 i = int3(g);
        float3 f = g - float3(i);
        int row = n.x, slab = n.x * n.y, o = i.z * slab + i.y * row + i.x;
        V a = mix(V(v[o]), V(v[o + 1]), f.x), b = mix(V(v[o + row]), V(v[o + row + 1]), f.x);
        V d = mix(V(v[o + slab]), V(v[o + slab + 1]), f.x), e = mix(V(v[o + slab + row]), V(v[o + slab + row + 1]), f.x);
        return mix(mix(a, b, f.y), mix(d, e, f.y), f.z);
    }

    inline float body(constant Recipe &c, const device float *skeleton, const device float4 *slow, float3 p) {
        float4 b = c.bumps;
        float base = c.shape.x, baseSoft = c.shape.y, torn = c.room.w, bend = c.skin.z;
        float all = (b.x + b.y + b.z + b.w) * 0.65, reach = all + c.skin.x + bend * 0.7 + 0.05;
        float3 origin = -c.room.xyz - c.cells.y / 2;
        float near = lattice<float, float>(skeleton, (p - origin) / c.cells.y, c.rough.xyz);
        if (near > reach) return 0;
        if (near < -reach && torn == 0 && p.y > base + baseSoft + 0.18 && c.room.z - abs(p.z) > 0.12) return 1;
        uint seed = uint(c.grid.w);
        float3 q = p * c.stretch.xyz, change = float3(0.35, -0.5, 0.25) * c.stretch.w;
        float4 broad = lattice<float4, float4>(slow, (p - origin) / c.cells.y, c.rough.xyz);
        float3 w = broad.xyz;
        float boil = broad.w, d = lattice<float, float>(skeleton, (p + w * bend - origin) / c.cells.y, c.rough.xyz);
        if (d > all + 0.12) return 0;
        float above = smooth(base, base + 0.22, p.y);
        float lively = (0.45 + 0.55 * above) * (0.85 + 0.6 * w.x);
        float3 s = q * c.shape.z + w * 0.36;
        d -= b.x * lively * (billow(s + change, seed + 21) - 0.35);
        if (d < b.y + b.z + b.w && d > -0.25) {
            d -= b.y * lively * (billow(s * 2.17 + 4.7 + change * 1.6, seed + 31) - 0.35);
            if (d < b.z + b.w && d > -0.16 && p.z > -0.34) {
                d -= b.z * lively * (0.5 + 0.6 * boil) * (billow(s * 4.6 + 1.9 + change * 2.4, seed + 41) - 0.35);
                d -= b.w * (0.35 + 0.8 * boil) * (billow(s * 9.7 + 8.3 + change * 3, seed + 51) - 0.35);
            }
        }
        float misty = c.skin.w * smooth(0.05, 0.5, drift(q * 2.6 + 31, 2, seed + 71));
        d -= 0.055 * drift(q * 6.5 + w + change, 4, seed + 101) * lively;
        float edge = mix(c.skin.y, c.skin.x, above) + misty * 0.12;
        float solid = smooth(0, edge, -d);
        if (solid < 1) {
            float shred = drift(q * float3(9, 12, 9) + w * 1.5 + change * 2, 5, seed + 81);
            float skin = (0.30 + misty * 0.8) * min(solid * 6, 1.0);
            float trail = (0.05 + misty) * exp(-max(d, 0.0) / 0.035) * 0.55 * smooth(0.12, 0.55, shred);
            solid = clamp(solid + (shred * skin + trail) * (1 - solid), 0.0, 1.0);
        }
        float low = p.y - base;
        if (low < baseSoft + 0.25) {
            float fray = drift(q * float3(7, 4, 7) + w, 5, seed + 91);
            solid *= smooth(-baseSoft, baseSoft, low + w.y * 0.05 + fray * 0.11);
        }
        if (torn > 0) {
            float3 swept = float3(q.x * 2.2, (q.y + w.y * 0.10 - p.x * p.x * 0.16) * 11, q.z * 3);
            float hair = strands(swept, 6, seed + 61), tuft = smooth(-0.35, 0.35, drift(q * float3(1.6, 1.6, 1) + 3, 2, seed + 67));
            solid *= mix(1.0, pow(smooth(-0.30, 0.62, hair), 1.7) * (0.25 + 1.1 * tuft), torn);
        }
        float cell = c.cells.x;
        return solid * smooth(cell, 0.12, c.room.z - abs(p.z)) * smooth(cell, 0.10, c.room.y - abs(p.y));
    }

    kernel void fill(constant Recipe &c [[buffer(0)]], const device float *skeleton [[buffer(2)]], const device float4 *slow [[buffer(3)]],
                     device half *dim [[buffer(4)]], constant int &first [[buffer(5)]], uint3 at [[thread_position_in_grid]]) {
        int3 i = int3(at) + int3(0, 0, first), n = c.grid.xyz;
        if (any(i >= n)) return;
        float3 p = -c.room.xyz + c.cells.x / 2 + float3(i) * c.cells.x;
        dim[(i.z * n.y + i.y) * n.x + i.x] = half(body(c, skeleton, slow, p) * c.shape.w);
    }

    """

    private static let light = """
    constant int kept = 20;
    struct Ray { float3 from, along; float2 at; };

    inline Ray ray(constant Recipe &c, int2 i) {
        float px = ((i.x + 0.5) / c.picture.x - 0.5) * c.picture.z, py = (0.5 - (i.y + 0.5) / c.picture.y) * c.picture.w;
        float3 along = normalize(float3(px * 0.10, py * 0.10 + 0.13, -1));
        return { float3(px, py, 0) - along * (c.room.z / -along.z), along, float2(px, py) };
    }
    inline float3 cube(constant Recipe &c, float3 p) { return (p + c.room.xyz - c.cells.x / 2) / c.cells.x; }

    /// Follows each ray in and remembers where along it the cloud was met.
    kernel void look(constant Recipe &c [[buffer(0)]], const device half *dim [[buffer(4)]], device half2 *met [[buffer(6)]],
                     device uchar *count [[buffer(7)]], device uchar *out [[buffer(8)]], uint2 at [[thread_position_in_grid]]) {
        int2 i = int2(at), size = int2(c.picture.xy);
        if (any(i >= size)) return;
        int o = i.y * size.x + i.x, n = 0;
        Ray r = ray(c, i);
        float step = c.cells.x * 0.6, through = 1, held = 0, heldAt = 0, far = c.room.z * 2 / -r.along.z;
        float3 start = cube(c, r.from), stride = r.along / c.cells.x;
        for (float t = 0; t < far && through > 0.008; t += step) {
            float3 g = start + stride * t;
            if (g.x < 0 || g.y < 0 || any(g > float3(c.grid.xyz))) continue;
            float d = lattice<half, float>(dim, g, c.grid.xyz);
            if (d <= 0.02) continue;
            float gain = through * (1 - exp(-d * step));
            held += gain;
            heldAt += gain * t;
            through -= gain;
            if (held > 0.055 && n < kept - 1) {
                met[o * kept + n] = half2(held, heldAt / held);
                n++; held = 0; heldAt = 0;
            }
        }
        if (held > 0) { met[o * kept + n] = half2(held, heldAt / held); n++; }
        count[o] = uchar(n);
        out[o] = uchar(clamp(through <= 0.008 ? 1.0 : 1 - through, 0.0, 1.0) * 255 + 0.5);
    }

    struct Slice { int here, there, su, sv, nu, nv, iu, iv; float fu, fv, run; int isFirst; };

    /// One slice of shadow, read from the slice before it on the side of the light.
    kernel void shadow(const device half *dim [[buffer(4)]], device half *shade [[buffer(9)]], constant Slice &s [[buffer(10)]], uint2 at [[thread_position_in_grid]]) {
        int a = at.x, b = at.y;
        if (a >= s.nu || b >= s.nv) return;
        int i = s.here + b * s.sv + a * s.su;
        if (s.isFirst) { shade[i] = 0; return; }
        int b0 = clamp(b + s.iv, 0, s.nv - 1) * s.sv, b1 = clamp(b + s.iv + 1, 0, s.nv - 1) * s.sv;
        int a0 = clamp(a + s.iu, 0, s.nu - 1) * s.su, a1 = clamp(a + s.iu + 1, 0, s.nu - 1) * s.su;
        int4 p = s.there + int4(b0 + a0, b0 + a1, b1 + a0, b1 + a1);
        float4 w = float4((1 - s.fu) * (1 - s.fv), s.fu * (1 - s.fv), (1 - s.fu) * s.fv, s.fu * s.fv);
        float past = dot(float4(shade[p.x], shade[p.y], shade[p.z], shade[p.w]), w);
        float dense = dot(float4(dim[p.x], dim[p.y], dim[p.z], dim[p.w]), w);
        shade[i] = half(past + (dense + dim[i]) * 0.5 * s.run);
    }

    inline uchar pack(float v) { return uchar(clamp(sqrt(max(v, 0.0) / 2) * 255 + 0.5, 0.0, 255.0)); }

    /// `lamp` is the light's direction, `place` where it appears and how strongly it rims thin cloud.
    struct Lamp { float4 lamp, place; int plane; };

    kernel void sun(constant Recipe &c [[buffer(0)]], const device half2 *met [[buffer(6)]], const device uchar *count [[buffer(7)]], device uchar *out [[buffer(8)]],
                    const device half *shade [[buffer(9)]], constant Lamp &l [[buffer(10)]], uint2 at [[thread_position_in_grid]]) {
        int2 i = int2(at), size = int2(c.picture.xy);
        if (any(i >= size)) return;
        int o = i.y * size.x + i.x;
        Ray r = ray(c, i);
        float away = distance(r.at, l.place.xy), flare = l.place.z * (1.4 / (1 + away * away * 7) + 0.35 / (1 + away * away * 1.2));
        float3 start = cube(c, r.from) + l.lamp.xyz * 0.9, stride = r.along / c.cells.x;
        float sum = 0, total = 0;
        for (int k = 0; k < count[o]; k++) {
            float2 m = float2(met[o * kept + k]);
            float d = lattice<half, float>(shade, start + stride * m.y, c.grid.xyz);
            sum += m.x * (0.44 * exp(-d * 0.42) + 0.40 * exp(-d * 0.10) + 0.16 * exp(-d * 0.022) + flare * exp(-d * 0.9));
            total += m.x;
        }
        out[l.plane * size.x * size.y + o] = total > 0 ? pack(sum / total) : 0;
    }

    /// Adds one of the lights that make up a wide patch of sky or ground. The last one also writes the map.
    struct Patch { float part, all; int plane, isFirst, isLast; };

    kernel void soft(constant Recipe &c [[buffer(0)]], const device half2 *met [[buffer(6)]], const device uchar *count [[buffer(7)]], device uchar *out [[buffer(8)]],
                      const device half *shade [[buffer(9)]], constant Patch &l [[buffer(10)]], device float *sums [[buffer(11)]], uint2 at [[thread_position_in_grid]]) {
        int2 i = int2(at), size = int2(c.picture.xy);
        if (any(i >= size)) return;
        int o = i.y * size.x + i.x;
        Ray r = ray(c, i);
        float sum = 0, total = 0;
        for (int k = 0; k < count[o]; k++) {
            float2 m = float2(met[o * kept + k]);
            float d = lattice<half, float>(shade, cube(c, r.from + r.along * m.y), c.grid.xyz);
            sum += m.x * l.part * (0.75 * exp(-d * 0.16) + 0.25 * exp(-d * 0.03));
            total += m.x * l.all;
        }
        float so = (l.isFirst ? 0 : sums[o]) + (total > 0 ? sum / total : 0);
        sums[o] = so;
        if (l.isLast) out[l.plane * size.x * size.y + o] = count[o] > 0 ? pack(so) : 0;
    }

    struct Sparks { float4 at[4]; int count, plane; };

    kernel void glow(constant Recipe &c [[buffer(0)]], const device half *dim [[buffer(4)]], const device half2 *met [[buffer(6)]], const device uchar *count [[buffer(7)]],
                     device uchar *out [[buffer(8)]], constant Sparks &s [[buffer(10)]], uint2 at [[thread_position_in_grid]]) {
        int2 i = int2(at), size = int2(c.picture.xy);
        if (any(i >= size)) return;
        int o = i.y * size.x + i.x;
        Ray r = ray(c, i);
        float sum = 0, total = 0;
        for (int k = 0; k < count[o]; k++) {
            float2 m = float2(met[o * kept + k]);
            float3 p = r.from + r.along * m.y;
            for (int j = 0; j < s.count; j++) {
                float3 path = s.at[j].xyz - p;
                float far = length(path), thick = 0;
                for (int q = 0; q < 14; q++) thick += lattice<half, float>(dim, cube(c, p + path * ((q + 0.5) / 14)), c.grid.xyz);
                sum += m.x * s.at[j].w * exp(-thick * far / 14 * 0.055) / (1 + far * far * 7);
            }
            total += m.x;
        }
        out[s.plane * size.x * size.y + o] = total > 0 ? pack(min(sum / total * 2.2, 2.0)) : 0;
    }
    """
}
