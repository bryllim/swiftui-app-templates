/// The tracer again, written for the graphics processor.
///
/// It is kept as text and compiled when the app starts, so the project builds without Metal's own compiler. It follows
/// `Tracer` line for line: a test photographs the same stones with both and compares them. Numbers the two share
/// are filled in from the Swift side, so there is one place to change each.
enum Shader {
  static let source = common + light + stone + passes + cast

  private static let common = """
  #include <metal_stdlib>
  using namespace metal;

  constant float refraction = \(Tracer.index), dispersion = \(Tracer.dispersion), relief = \(Tracer.relief), nearness = \(Tracer.nearness), frosted = \(Tracer.frosted), evenness = \(Tracer.evenness);
  constant float skinSpan = \(Skin.span), skinSide = \(Skin.side).0;
  /// True for the picture made at rest, false for the ones made on the move.
  constant bool isFine [[function_constant(0)]];

  struct Shell {
    float4 shift;
    /// First plane, how many, first plane of skin, how many of those.
    int4 range;
    /// The stone's upright, and the square of the belt's least distance from it.
    float4 axis;
    /// First plane of the belt, and how many.
    int4 belt;
  };

  struct Scene {
    /// murk, exposure, glow within, edge width
    float4 look;
    /// Direction of the carried lamp, and its power.
    float4 lamp;
    /// Undoes the stone's turn.
    float4 still[3];
    Shell shells[2];
    /// shells, pixels across, samples in all, first sample of this pass
    int4 counts;
    /// samples in this pass, whether each is shaded for itself, the brightest reflection, spare
    float4 plan;
  };

  struct Room {
    texture2d<float> light [[texture(0)]];
    texture2d<float> soft [[texture(1)]];
    texture3d<float> skin [[texture(2)]];
  };

  constexpr sampler smoothly(coord::normalized, address::clamp_to_edge, filter::linear);
  constexpr sampler repeating(coord::normalized, address::repeat, filter::linear);

  /// One stone, with everything needed to look something up while following a ray through it.
  struct Stone {
    constant Scene& scene;
    constant float4* planes;
    /// polish, and 1 for the crystal's own skin
    constant float2* faces;
    Room room;
  };

  static float2 square(float3 d) {
    float k = 1 / (abs(d.x) + abs(d.y) + abs(d.z));
    float2 p = d.xy * k;
    if (d.z < 0) p = (1 - abs(p.yx)) * select(float2(1), float2(-1), p < 0);
    return p * 0.5 + 0.5;
  }

  static float missing(thread const Stone& s, float3 p) {
    return s.room.skin.sample(repeating, p / skinSpan + 0.5 / skinSide, level(0)).x;
  }

  static float3 onStone(thread const Stone& s, constant Shell& shell, float3 p) {
    float3 q = p - shell.shift.xyz;
    return s.scene.still[0].xyz * q.x + s.scene.still[1].xyz * q.y + s.scene.still[2].xyz * q.z;
  }

  struct Hit { float t; int face; };

  /// Whether a point is so far inside the belt that none of its planes can matter there.
  static bool isWithin(constant Shell& shell, float3 p) {
    float3 q = p - shell.shift.xyz;
    float along = dot(q, shell.axis.xyz);
    return dot(q, q) - along * along < shell.axis.w;
  }

  static void leave(thread const Stone& s, int from, int count, float3 o, float3 d, thread Hit& best) {
    for (int i = from; i < from + count; i++) {
      float4 w = s.planes[i];
      float into = dot(w.xyz, d);
      if (into <= 1e-5) continue;
      float t = (w.w - dot(w.xyz, o)) / into;
      if (t < best.t) { best.t = t; best.face = i; }
    }
  }

  /// Where a ray inside the stone reaches the far wall.
  static Hit leave(thread const Stone& s, constant Shell& shell, float3 o, float3 d) {
    Hit best = { 1e9, shell.range.x };
    leave(s, shell.range.x, shell.range.y, o, d, best);
    if (!isWithin(shell, o + d * best.t)) leave(s, shell.belt.x, shell.belt.y, o, d, best);
    best.t = max(best.t, 0.0);
    return best;
  }

  static void enter(thread const Stone& s, int from, int count, float3 o, float3 d, thread Hit& best, thread float& far) {
    for (int i = from; i < from + count; i++) {
      float4 w = s.planes[i];
      float into = dot(w.xyz, d);
      if (abs(into) < 1e-7) continue;
      float t = (w.w - dot(w.xyz, o)) / into;
      if (into > 0) far = min(far, t);
      else if (t > best.t) { best.t = t; best.face = i; }
    }
  }

  /// Where a ray from the camera meets the outside. A face of -1 means it misses.
  static Hit enter(thread const Stone& s, constant Shell& shell, float3 o, float3 d) {
    Hit best = { -1e9, -1 };
    float far = 1e9;
    enter(s, shell.range.x, shell.range.y, o, d, best, far);
    if (!isWithin(shell, o + d * best.t)) enter(s, shell.belt.x, shell.belt.y, o, d, best, far);
    if (best.t >= far || best.t <= 0) best.face = -1;
    return best;
  }

  """

  private static let light = """
  /// The room in one direction, seen from a point on the stone.
  static float3 room(thread const Stone& s, float3 p, float3 d) {
    float3 from = d + p * nearness;
    float3 sum = s.room.light.sample(smoothly, square(from), level(0)).xyz;
    if (s.scene.lamp.w > 0) sum += s.scene.lamp.w * exp(-(1 - dot(from, s.scene.lamp.xyz) / length(from)) * 90);
    return sum;
  }

  /// What a rough surface facing this way collects.
  static float3 haze(thread const Stone& s, float3 n) {
    float3 sum = s.room.soft.sample(smoothly, square(n), level(0)).xyz;
    if (s.scene.lamp.w > 0) sum += min(s.scene.lamp.w, 3.0) * 0.10 * max(0.0, dot(n, s.scene.lamp.xyz));
    return sum;
  }

  static float mirrored(float cosIn, float cosOut, float a, float b) {
    float x = (a * cosIn - b * cosOut) / (a * cosIn + b * cosOut), y = (a * cosOut - b * cosIn) / (a * cosOut + b * cosIn);
    return (x * x + y * y) * 0.5;
  }

  /// Everything one colour of light brings back from inside.
  static float inside(thread const Stone& s, constant Shell& shell, float3 p, float3 d, float index, int colour) {
    float weight = 1, sum = 0;
    for (int bounce = 0; bounce < (isFine ? 9 : 5); bounce++) {
      Hit hit = leave(s, shell, p, d);
      p += d * hit.t;
      weight *= exp(-s.scene.look.x * hit.t);
      float3 n = s.planes[hit.face].xyz;
      float polish = s.faces[hit.face].x, cosIn = dot(d, n);
      if (polish < 1) {
        float cloud = s.faces[hit.face].y > 0 ? missing(s, onStone(s, shell, p)) : 0.4, glow = haze(s, n)[colour];
        sum += weight * (1 - polish) * s.scene.look.z * glow * mix(glow, 1.0, evenness) * (0.10 + cloud * cloud * 1.35);
        weight *= mix(frosted, 1.0, polish);
      }
      float sine = index * index * (1 - cosIn * cosIn);
      if (sine < 1) {
        float cosOut = sqrt(1 - sine), kept = mirrored(cosIn, cosOut, index, 1);
        sum += weight * (1 - kept) * polish * room(s, p, d * index + n * (cosOut - index * cosIn))[colour];
        weight *= mix(1.0, kept, polish);
      }
      if (weight < 0.015) break;
      d -= n * (2 * cosIn);
    }
    return sum + weight * 0.10 * haze(s, d)[colour];
  }

  /// All three colours along one path, parting only as they leave.
  static float3 together(thread const Stone& s, constant Shell& shell, float3 p, float3 r, float3 g, float3 b, float3 index) {
    float3 weight = 1, sum = 0;
    for (int bounce = 0; bounce < 5; bounce++) {
      Hit hit = leave(s, shell, p, g);
      p += g * hit.t;
      weight *= exp(-s.scene.look.x * hit.t);
      float3 n = s.planes[hit.face].xyz;
      float polish = s.faces[hit.face].x;
      float3 cosIn = float3(dot(r, n), dot(g, n), dot(b, n));
      if (polish < 1) {
        float cloud = s.faces[hit.face].y > 0 ? missing(s, onStone(s, shell, p)) : 0.4;
        float3 glow = haze(s, n);
        sum += weight * ((1 - polish) * s.scene.look.z * (0.10 + cloud * cloud * 1.35)) * glow * mix(glow, 1.0, evenness);
        weight *= mix(frosted, 1.0, polish);
      }
      float3 sine = index * index * (1 - cosIn * cosIn);
      if (polish > 0 && min3(sine.x, sine.y, sine.z) < 1) {
        float3 cosOut = sqrt(max(1 - sine, 0.0)), lean = cosOut - index * cosIn, along = index * cosIn;
        float3 a = (along - cosOut) / (along + cosOut), c = (index * cosOut - cosIn) / (index * cosOut + cosIn);
        float3 kept = select(min((a * a + c * c) * 0.5, 1.0), float3(1), sine >= 1);
        float3 seen = float3(room(s, p, r * index.x + n * lean.x).x, room(s, p, g * index.y + n * lean.y).y, room(s, p, b * index.z + n * lean.z).z);
        sum += weight * (1 - kept) * polish * seen;
        weight *= mix(float3(1), kept, polish);
      }
      if (max3(weight.x, weight.y, weight.z) < 0.03) break;
      r -= n * (2 * cosIn.x); g -= n * (2 * cosIn.y); b -= n * (2 * cosIn.z);
    }
    return sum + weight * 0.10 * haze(s, g);
  }

  """
}
