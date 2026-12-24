// What happens to a pane of glass when it's broken, and to a page going out of focus.
#ifndef SHARD_CORE_H
#define SHARD_CORE_H

struct Shard { float2 from; float light, edge, solid, hue; };

/// Which shard owns q, given in cells: 0 at its middle, and how close q is to a crack.
float3 owner(float2 q, float seed) {
    float2 c = floor(q), f = q - c, id = c;
    float best = 9.0, second = 9.0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        float2 g = float2(float(i), float(j)), d = g + (hash22(c + g + seed) - 0.5) * 0.86 + 0.5 - f;
        float m = dot(d, d);
        if (m < best) { second = best; best = m; id = c + g; } else if (m < second) { second = m; }
    }
    return float3(id, sqrt(second) - sqrt(best));
}

/// p is measured from the middle of the pane, in pane widths. It cracks (t up to 0.14), hangs for a moment, then falls.
/// `hit` is where it was struck, `n` is about how many pieces go across.
Shard shatter(float2 p, float2 half_, float2 hit, float n, float t, float seed) {
    Shard r; r.from = p; r.light = 1.0; r.edge = 0.0; r.solid = 0.0; r.hue = 0.0;
    float fall = max(0.0, t - 0.16) / 0.84;
    if (fall <= 0.0) {
        float3 o = owner((p + half_) * n, seed);
        float2 a = abs(p) - half_;
        r.solid = a.x < 0.0 && a.y < 0.0 ? 1.0 : 0.0;
        float reach = soft(0.0, 0.10, t) * 1.6 * (half_.y + 0.5) - length(p - hit);
        r.edge = soft(0.035, 0.0, o.z) * soft(0.0, 0.06, reach);
        r.light = 1.0 + (hash22(o.xy + seed * 3.0).x - 0.5) * 0.22 * soft(0.0, 0.1, reach);
        r.hue = fract(length(p - hit) * 1.3);
        return r;
    }
    int cols = int(n) + 1, rows = int(ceil(half_.y * 2.0 * n)) + 1;
    for (int y = rows; y >= -1; y--) for (int x = -1; x <= cols; x++) {
        float2 id = float2(float(x), float(y)), h = hash22(id + seed * 7.0 + 4.0), g = hash22(id + seed * 13.0 + 21.0);
        float2 at = (id + (hash22(id + seed) - 0.5) * 0.86 + 0.5) / n - half_;
        float2 away = at - hit; float far = length(away) + 1e-3;
        float late = min(far * 0.16, 0.22) + h.x * 0.07, s = max(0.0, fall - late * 0.55) / (1.0 - late * 0.55);
        float2 shift = away / far * (0.10 + 0.26 * h.y) * s * (1.2 - 0.5 * min(far, 1.0)) + float2((g.x - 0.5) * 0.20 * s, s * s * (half_.y * 2.0 + 1.0) * (0.95 + 0.5 * g.y) - 0.10 * s);
        float2 v = p - at - shift;
        if (dot(v, v) > 1.9 / (n * n)) continue;
        float turn = (h.x - 0.5) * 4.4 * s, spin = (g.y - 0.5) * 9.0 * s, c = cos(turn), z = sin(turn);
        v = float2(c * v.x + z * v.y, c * v.y - z * v.x);
        float squash = cos(spin);
        squash = (squash < 0.0 ? -1.0 : 1.0) * max(abs(squash), 0.06);
        v.x /= squash;
        float2 q = v + at;
        if (abs(q.x) > half_.x || abs(q.y) > half_.y) continue;
        float3 o = owner((q + half_) * n, seed);
        if (abs(o.x - id.x) > 0.5 || abs(o.y - id.y) > 0.5) continue;
        r.from = q; r.solid = 1.0 - soft(0.86, 1.0, s);
        r.edge = soft(0.10, 0.0, o.z);
        r.light = 1.0 + (hash22(o.xy + seed * 3.0).x - 0.5) * 0.22 + 0.9 * pow(max(sin(spin + h.y * 3.0), 0.0), 6.0) * soft(0.0, 0.12, s);
        r.hue = fract(h.x + s * 1.3);
        return r;
    }
    return r;
}
#endif
