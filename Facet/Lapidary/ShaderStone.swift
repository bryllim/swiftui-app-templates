extension Shader {
  static let stone = """
  /// Distance across a face to its nearest edge, if that is less than `width`, and the face on the other side of it.
  static float edge(thread const Stone& s, constant Shell& shell, float3 p, int face, float width, thread int& other) {
    float3 n = s.planes[face].xyz;
    float gap = 1e9;
    for (int i = shell.range.x; i < shell.belt.x + shell.belt.y; i++) {
      float away = s.planes[i].w - dot(s.planes[i].xyz, p);
      if (away >= width || i == face) continue;
      float c = dot(n, s.planes[i].xyz), across = away / max(0.02, sqrt(max(0.0, 1 - c * c)));
      if (across < gap) { gap = across; other = i; }
    }
    return gap;
  }

  static float3 polished(thread const Stone& s, constant Shell& shell, float3 p, int face, float3 d, float spread) {
    float3 n = s.planes[face].xyz, through = 0;
    float cosIn = -dot(d, n), around = 1 - cosIn * cosIn, kept = 0;
    float3 glare = s.scene.plan.z * (1 - exp(-room(s, p, d + n * (2 * cosIn)) / s.scene.plan.z));
    if (isFine) {
      for (int c = 0; c < 3; c++) {
        float index = refraction + dispersion * (float(c - 1) + spread) * 0.5, cosT = sqrt(1 - around / (index * index));
        kept = mirrored(cosIn, cosT, 1, index);
        through[c] = inside(s, shell, p, d / index + n * (cosIn / index - cosT), index, c) * (1 - kept);
      }
    } else {
      float3 index = refraction + dispersion * (float3(-1, 0, 1) + spread) * 0.5, cosT = sqrt(1 - around / (index * index));
      float3 lean = cosIn / index - cosT;
      kept = mirrored(cosIn, cosT.y, 1, index.y);
      through = together(s, shell, p, d / index.x + n * lean.x, d / index.y + n * lean.y, d / index.z + n * lean.z, index) * (1 - kept);
    }
    float3 out = through + glare * kept;

    // The hair's breadth of bevel along every edge.
    float width = s.scene.look.w;
    int other = face;
    float gap = edge(s, shell, p, face, width, other);
    float bevel = max(0.0, 1 - gap / width);
    if (bevel > 0) {
      float3 across = normalize(n + s.planes[other].xyz);
      float3 caught = room(s, p, reflect(d, across)) * 0.30 + haze(s, across) * 0.22;
      out += (caught - out * 0.35) * bevel * 0.75;
    }
    return out;
  }

  /// Uncut stone: broken glass with a frost on it.
  static float3 rough(thread const Stone& s, constant Shell& shell, float3 p, float3 n, float3 d) {
    if (dot(n, d) > -0.05) n = normalize(n - d * (dot(n, d) + 0.05));
    float cosIn = -dot(d, n), cosT = sqrt(1 - (1 - cosIn * cosIn) / (refraction * refraction));
    float kept = mirrored(cosIn, cosT, 1, refraction);
    float3 back = reflect(d, n), gathered = haze(s, n);
    float3 glint = clamp(room(s, p, back) - 2.9, 0.0, 6.0) * 0.55 + haze(s, back) * 0.9;
    float depth = inside(s, shell, p, d / refraction + n * (cosIn / refraction - cosT), refraction, 1);
    float body = exp(-s.scene.look.x * 1.2);
    float frost = mix(0.66, 0.16, smoothstep(0.10, 0.75, missing(s, onStone(s, shell, p))));
    return glint * kept * 1.35 + gathered * gathered * frost * (0.3 + 0.7 * body) + min(depth, 1.2) * 0.26;
  }

  /// Height above the broken skin at a point.
  static float height(thread const Stone& s, constant Shell& shell, float3 p) {
    float away = -1e9;
    for (int i = shell.range.z; i < shell.range.z + shell.range.w; i++) away = max(away, dot(s.planes[i].xyz, p) - s.planes[i].w);
    return away + relief * missing(s, onStone(s, shell, p));
  }

  struct Seen { float t; int face; int shell; float3 lean; };

  /// Walks on from the flat outline of the crystal to where its broken skin really begins.
  static bool settle(thread const Stone& s, constant Shell& shell, float3 o, float3 d, thread Seen& hit) {
    float gap = height(s, shell, o + d * hit.t);
    if (gap <= 0) return true;
    float t = hit.t, end = leave(s, shell, o + d * (hit.t + 1e-4), d).t + hit.t;
    for (int i = 0; i < (isFine ? 22 : 14); i++) {
      t += max(gap * 0.75, isFine ? 0.003 : 0.006);
      if (t >= end) return false;
      gap = height(s, shell, o + d * t);
      if (gap < 0.0008) break;
    }
    float3 p = o + d * t;
    float best = -1e9;
    for (int i = shell.range.z; i < shell.range.z + shell.range.w; i++) {
      float away = dot(s.planes[i].xyz, p) - s.planes[i].w;
      if (away > best) { best = away; hit.face = i; }
    }
    hit.t = t;
    return true;
  }

  /// Which way the broken skin faces, once it is known that this point will be shaded.
  static float3 leaning(thread const Stone& s, constant Shell& shell, float3 p) {
    float e = skinSpan / skinSide, f = e * 1.5;
    float3 x = float3(e, 0, 0), y = float3(0, e, 0), z = float3(0, 0, e);
    float3 slope = float3(height(s, shell, p + x) - height(s, shell, p - x), height(s, shell, p + y) - height(s, shell, p - y), height(s, shell, p + z) - height(s, shell, p - z));
    float3 q = onStone(s, shell, p) * 5.3;
    float3 fine = float3(missing(s, q + float3(f, 0, 0)) - missing(s, q - float3(f, 0, 0)), missing(s, q + float3(0, f, 0)) - missing(s, q - float3(0, f, 0)),
                         missing(s, q + float3(0, 0, f)) - missing(s, q - float3(0, 0, f)));
    float3 turned = float3(dot(s.scene.still[0].xyz, fine), dot(s.scene.still[1].xyz, fine), dot(s.scene.still[2].xyz, fine));
    return normalize(normalize(slope) + turned * 0.9);
  }

  static Seen find(thread const Stone& s, float3 o, float3 d) {
    Seen best = { 1e9, -1, 0, 0 };
    for (int i = 0; i < s.scene.counts.x; i++) {
      constant Shell& shell = s.scene.shells[i];
      Hit outside = enter(s, shell, o, d);
      if (outside.face < 0 || outside.t >= best.t) continue;
      Seen found = { outside.t, outside.face, i, 0 };
      if (shell.range.w > 0) {
        // A lean of zero means the flat face itself was met.
        float before = found.t;
        if (!settle(s, shell, o, d, found)) continue;
        found.lean = found.t > before ? 1 : 0;
      }
      if (found.t < best.t) best = found;
    }
    return best;
  }

  static float3 shade(thread const Stone& s, Seen hit, float3 o, float3 d, float spread) {
    constant Shell& shell = s.scene.shells[hit.shell];
    float3 p = o + d * hit.t, out = 0;
    float polish = s.faces[hit.face].x;
    if (polish > 0) out = polished(s, shell, p, hit.face, d, spread) * polish;
    if (polish < 1) out += rough(s, shell, p, hit.lean.x > 0 ? leaning(s, shell, p) : s.planes[hit.face].xyz, d) * (1 - polish);
    float grey = dot(out, float3(0.30, 0.52, 0.18));
    return (out + (grey - out) * \(Tracer.greying)) * s.scene.look.y;
  }

  static float3 develop(float3 light) {
    const float knee = \(Film.knee);
    float3 x = clamp(light, 0.0, 7.99);
    float3 linear = select(knee + (1 - knee) * (1 - exp(-(x - knee) / (1 - knee) * 0.75)), x, x < knee);
    float3 shown = pow(max(linear, 1e-6), 1 / 2.2);
    return shown + (shown * shown * (3 - 2 * shown) - shown) * 0.55;
  }

  """
}
