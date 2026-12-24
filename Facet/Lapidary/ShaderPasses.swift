extension Shader {
  /// Takes the picture, blurs its glow, and prints it.
  static let passes = """
  struct Corner { float4 position [[position]]; };

  /// One triangle that covers everything.
  vertex Corner whole(uint i [[vertex_id]]) {
    return { float4(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0, 0, 1) };
  }

  struct Exposure { float4 light [[color(0)]]; float4 glow [[color(1)]]; };

  /// Adds some samples of every pixel to the ones already there.
  fragment Exposure trace(Corner in [[stage_in]], constant Scene& scene [[buffer(0)]], constant float4* planes [[buffer(1)]], constant float2* faces [[buffer(2)]], Room maps) {
    Exposure out = { 0, 0 };
    const float reach = \(Shot.reach), unit = 2 * reach / float(scene.counts.y);
    float2 middle = float2(in.position.x * unit - reach, reach - in.position.y * unit);
    if (length(middle) > 1.4142 + unit) return out;
    Stone s = { scene, planes, faces, maps };
    const float3 camera = float3(0, 0, 7.5);
    const int all = scene.counts.z, count = int(scene.plan.x);
    const bool isShared = scene.plan.y < 1;
    // On a slow phone the samples of a pixel that land on the same face share one answer: outlines and edges stay
    // smooth, and only what is seen inside a face is read once.
    float3 answer = 0; int answered = -1;
    float2 corner = floor(in.position.xy);
    for (int k = 0; k < count; k++) {
      int i = scene.counts.w + k;
      float2 spot = all == 1 ? float2(0.5) : float2((float(i) + 0.5) / float(all), fract(float(i) * 0.618034 + 0.31));
      float3 at = float3((corner.x + spot.x) * unit - reach, reach - (corner.y + spot.y) * unit, 0);
      if (dot(at, at) > 2) continue;
      float3 d = normalize(at - camera);
      Seen hit = find(s, camera, d);
      if (hit.face < 0) continue;
      if (!isShared || hit.face != answered) {
        float spread = all > 1 ? (float((i * 5) % all) + 0.5) / float(all) - 0.5 : 0;
        answer = shade(s, hit, camera, d, spread); answered = hit.face;
      }
      out.light += float4(develop(answer), 1);
      out.glow.xyz += min(max(answer - 1.4, 0.0), 9.0);
    }
    return out;
  }

  /// Averages the overexposed light into a small square.
  fragment float4 shrink(Corner in [[stage_in]], texture2d<float> glow [[texture(0)]], constant float2& size [[buffer(0)]]) {
    // size: pixels across the small square, samples taken
    float3 sum = 0;
    for (int y = 0; y < 6; y++) for (int x = 0; x < 6; x++)
      sum += glow.sample(smoothly, (floor(in.position.xy) + (float2(x, y) + 0.5) / 6) / size.x, level(0)).xyz;
    return float4(sum / 36 / size.y, 1);
  }

  /// step: direction in the picture, radius
  fragment float4 soften(Corner in [[stage_in]], texture2d<float> source [[texture(0)]], constant float3& step [[buffer(0)]]) {
    int radius = int(step.z);
    float3 sum = 0; float total = 0;
    for (int k = -radius; k <= radius; k++) {
      int2 at = int2(in.position.xy) + int2(step.xy) * k;
      float w = float(radius + 1 - abs(k));
      total += w;
      if (all(at >= 0) && at.x < int(source.get_width()) && at.y < int(source.get_height())) sum += source.read(uint2(at)).xyz * w;
    }
    return float4(sum / total, 1);
  }

  static float grain(uint2 at) { return float((at.x * 73 + at.y * 151 + at.x * at.y * 7) & 63) / 64 - 0.5; }

  /// samples taken, strength of the glow
  fragment float4 develop(Corner in [[stage_in]], texture2d<float> light [[texture(0)]], texture2d<float> tight [[texture(1)]], texture2d<float> wide [[texture(2)]], constant float2& how [[buffer(0)]]) {
    uint2 at = uint2(in.position.xy);
    float2 size = float2(light.get_width(), light.get_height());
    // A picture shown larger than it was taken is read between its pixels.
    float4 p = light.read(at) / how.x;
    if (how.y > 0) {
      float2 uv = in.position.xy / size;
      float3 g = (tight.sample(smoothly, uv).xyz * 0.10 + wide.sample(smoothly, uv).xyz * 0.20) * how.y;
      p.xyz += g * (1 - p.xyz * 0.8);
      p.w = min(1.0, max(p.w, max3(g.x, g.y, g.z)));
    }
    if (p.w <= 0) return 0;
    p.xyz += grain(at) / 255;
    return float4(clamp(p.xyz, 0.0, p.w), p.w);
  }

  """

  /// The shadow and the caustics, by the same method as `Cast.swift`: rays are counted where they land.
  static let cast = """
  constant int castSide = \(MetalTracer.castSide), castAcross = \(MetalTracer.castAcross);
  constant float castScale = \(Float(MetalTracer.castSide) / (2 * Shot.castReach)), castReach = \(Shot.castReach);
  /// Counters hold whole numbers, so light is counted in small change.
  constant float change = 1024;

  static void land(device atomic_int* sheet, float3 p, float3 d, float3 amount) {
    if (d.z >= -0.12) return;
    float3 q = p + d * ((\(Shot.surface) - p.z) / d.z);
    float2 at = float2(q.x + castReach, castReach - q.y) * castScale - 0.5;
    if (any(at < 0) || any(at >= float(castSide - 1))) return;
    int2 cell = int2(at);
    float2 f = at - float2(cell);
    for (int j = 0; j < 2; j++) for (int i = 0; i < 2; i++) {
      float part = (i ? f.x : 1 - f.x) * (j ? f.y : 1 - f.y);
      int index = ((cell.y + j) * castSide + cell.x + i) * 3;
      for (int c = 0; c < 3; c++) {
        int whole = int(rint(amount[c] * part * change));
        if (whole != 0) atomic_fetch_add_explicit(&sheet[index + c], whole, memory_order_relaxed);
      }
    }
  }

  kernel void throwLight(uint2 at [[thread_position_in_grid]], constant Scene& scene [[buffer(0)]], constant float4* planes [[buffer(1)]], constant float2* faces [[buffer(2)]],
                         device atomic_int* sheet [[buffer(3)]], Room maps) {
    if (at.x >= uint(castAcross) || at.y >= uint(castAcross)) return;
    Stone s = { scene, planes, faces, maps };
    const float3 way = normalize(float3(\(Shot.sun.x), \(Shot.sun.y), \(Shot.sun.z)));
    const float3 right = normalize(cross(way, float3(0, 1, 0))), up = cross(right, way);
    uint mixed = (at.x * 73856093u) ^ (at.y * 19349663u);
    mixed = (mixed ^ (mixed >> 15)) * 0x2C1B3C6Du;
    mixed = (mixed ^ (mixed >> 12)) * 0x297A2D39u;
    mixed ^= mixed >> 15;
    float2 jitter = float2(mixed & 1023, (mixed >> 10) & 1023) / 1024;
    float2 uv = (float2(at) + jitter) / float(castAcross) * 2 - 1;
    float3 start = (right * uv.x + up * uv.y) * \(Shot.sunWidth) - way * 6;
    for (int k = 0; k < scene.counts.x; k++) {
      constant Shell& shell = scene.shells[k];
      Hit hit = enter(s, shell, start, way);
      if (hit.face < 0) continue;
      float3 p = start + way * hit.t, n = planes[hit.face].xyz;
      float cosIn = -dot(way, n);
      land(sheet, p, way, -1);
      if (faces[hit.face].x <= 0.5) return;
      for (int c = 0; c < 3; c++) {
        float index = refraction + dispersion * 1.5 * (float(c - 1) + (float(mixed >> 22) / 1024 - 0.5)) * 0.5;
        float cosT = sqrt(1 - (1 - cosIn * cosIn) / (index * index)), weight = 1;
        float3 tint = 0, from = p, d = way / index + n * (cosIn / index - cosT);
        tint[c] = 0.84;
        for (int bounce = 0; bounce < 7; bounce++) {
          Hit wall = leave(s, shell, from, d);
          from += d * wall.t;
          weight *= exp(-scene.look.x * wall.t);
          float3 m = planes[wall.face].xyz;
          float into = dot(d, m), sine = index * index * (1 - into * into);
          if (faces[wall.face].x <= 0.5) break;
          if (sine < 1) {
            float cosOut = sqrt(1 - sine), kept = mirrored(into, cosOut, index, 1);
            land(sheet, from, d * index + m * (cosOut - index * into), tint * weight * (1 - kept));
            weight *= kept;
          }
          if (weight < 0.04) break;
          d -= m * (2 * into);
        }
      }
      return;
    }
  }

  struct Count { float4 shade [[color(0)]]; float4 shine [[color(1)]]; };

  /// Reads the counters out as light, dark and bright apart. `each` is what a cell gets with no stone in the way.
  fragment Count count(Corner in [[stage_in]], device const int* sheet [[buffer(0)]], constant float& each [[buffer(1)]]) {
    int2 at = int2(in.position.xy);
    int i = (at.y * castSide + at.x) * 3;
    float3 light = float3(sheet[i], sheet[i + 1], sheet[i + 2]) / change / each;
    return { float4(min(light, 0.0), 1), float4(max(light, 0.0), 1) };
  }

  /// A plain running average. step: direction, radius
  fragment float4 average(Corner in [[stage_in]], texture2d<float> source [[texture(0)]], constant float3& step [[buffer(0)]]) {
    int radius = int(step.z);
    float3 sum = 0;
    for (int k = -radius; k <= radius; k++) {
      int2 at = int2(in.position.xy) + int2(step.xy) * k;
      if (all(at >= 0) && all(at < castSide)) sum += source.read(uint2(at)).xyz;
    }
    return float4(sum / float(2 * radius + 1), 1);
  }

  /// Turns the light received into a layer to lay over flat ground. how: ground, 1 for the white room
  fragment float4 surface(Corner in [[stage_in]], texture2d<float> shade [[texture(0)]], texture2d<float> shine [[texture(1)]], constant float2& how [[buffer(0)]]) {
    uint2 at = uint2(in.position.xy);
    float2 from = floor(in.position.xy) / float(castSide) * 2 - 1;
    float hold = 1 - smoothstep(0.62, 0.98, length(from)), ground = how.x;
    float3 e = (shade.read(at).xyz + shine.read(at).xyz) * hold, bright = max(e, 0.0), target;
    if (how.y > 0) target = clamp(ground * (1 + min(e, 0.0) * \(Shot.shadeDepth)) + bright / (bright + 1.5) * 0.34, 0.0, 1.0);
    else target = bright / (bright + 1.9) * 0.42 + ground;
    float3 less = (ground - target) / max(ground, 0.004), more = (target - ground) / max(1 - ground, 0.004);
    float a = clamp(max(max3(less.x, less.y, less.z), max3(more.x, more.y, more.z)), 0.0, 1.0);
    if (a <= 0) return 0;
    return float4(clamp(target - (1 - a) * ground + grain(at) / 255, 0.0, a), a);
  }
  """
}
