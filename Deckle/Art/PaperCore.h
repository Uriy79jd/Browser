// What happens to a sheet of paper: crumpling and shredding.
// Each answers, for a place on screen, which part of the sheet is seen there and how the light falls on it.
#ifndef PAPER_CORE_H
#define PAPER_CORE_H

float2 hash22(float2 p) {
    float3 a = fract(float3(p.x, p.y, p.x) * float3(0.1031, 0.1030, 0.0973));
    a += dot(a, a.yzx + 33.33);
    return fract((a.xx + a.yz) * a.zy);
}
float hash21(float2 p) { return hash22(p).x; }

struct Facet { float2 id; float edge; float2 to; };

/// Flat faces between creases.
Facet facet(float2 p) {
    float2 c = floor(p), f = p - c;
    float best = 9.0, second = 9.0; Facet r; r.id = c; r.to = float2(0.0); r.edge = 0.0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        float2 g = float2(float(i), float(j)), o = hash22(c + g) * 0.8 + 0.1, d = g + o - f;
        float m = dot(d, d);
        if (m < best) { second = best; best = m; r.id = c + g; r.to = d; } else if (m < second) { second = m; }
    }
    r.edge = sqrt(second) - sqrt(best);
    return r;
}

/// p is measured from the middle of the sheet in sheet widths; t goes from flat (0) to a tight ball (1).
/// Returns where to look on the sheet (same units), the light (around 1), and how solid it is.
float4 crumple(float2 p, float2 half_, float t, float seed) {
    float e = t * t * (3.0 - 2.0 * t);
    float ball = 0.23;
    float2 q = p;
    // The outline: a sheet that draws its corners in.
    float2 b = mix(half_, float2(ball), e), a = abs(q) - b;
    float box = length(max(a, 0.0)) + min(max(a.x, a.y), 0.0);
    float circle = length(q) - mix(length(half_), ball, e);
    Facet f1 = facet(q * mix(3.2, 7.5, e) + seed * 17.0), f2 = facet(q * mix(6.0, 13.0, e) + seed * 5.0 + 3.0);
    float2 n1 = hash22(f1.id + seed) - 0.5, n2 = hash22(f2.id + seed * 2.0) - 0.5;
    float bump = (n1.x + n2.x * 0.5) * 0.10 * soft2(0.05, 0.7, t);
    float d = mix(box, circle, soft2(0.25, 0.9, t)) + bump;
    float solid = 1.0 - soft2(-0.004, 0.004, d);
    // Each face shows a slightly different part of the sheet, pulled in from further out.
    float2 grow = half_ / max(b, float2(0.001));
    float2 src = q * mix(float2(1.0), grow * 0.80, e) + (n1 * 0.34 + n2 * 0.13) * e * t + (n1 + n2 * 0.4) * 0.018 * soft2(0.0, 0.3, t);
    src = clamp(src, -half_ * 0.985, half_ * 0.985);
    float amount = soft2(0.0, 0.35, t);
    float facing = dot(normalize(float2(-0.5, -0.8)), n1 * 1.5 + n2 * 0.9);
    float round_ = 1.0 - 0.55 * soft2(0.3, 1.0, length(q - float2(-0.05, -0.07)) / (ball * 1.35)) * e;
    float crease = exp(-f1.edge * 22.0) * 0.20 + exp(-f2.edge * 26.0) * 0.10;
    float light = (1.0 + facing * 0.62 * amount + (crease * (facing > 0.0 ? 1.0 : -1.0)) * amount) * round_;
    return float4(src, light, solid);
}

/// p is in sheet widths from the top left of the scene; slot is where the blades are. The sheet starts resting on them.
float4 shred(float2 p, float aspect, float slot, float t) {
    float travel = t * (aspect + 0.75) + slot - aspect;
    if (p.y < slot) {
        float2 s = float2(p.x, p.y - travel);
        float inside = s.y > 0.0 && s.y < aspect && s.x > 0.0 && s.x < 1.0 ? 1.0 : 0.0;
        return float4(s, 1.0 - 0.25 * soft2(slot - 0.10, slot, p.y), inside);
    }
    float n = 30.0, below = p.y - slot;
    float sway = sin(below * 5.0 + t * 7.0) * 0.012 * below;
    float k = floor((p.x + sway) * n);
    float2 h = hash22(float2(k, 3.7));
    float own = sin(below * (6.0 + 5.0 * h.x) + t * (8.0 + 6.0 * h.y) + h.x * 6.28);
    float x = p.x + sway + own * 0.012 * soft2(0.0, 0.5, below);
    float kk = floor(x * n), u = x * n - kk;
    float2 hh = hash22(float2(kk, 3.7));
    float drop = max(0.0, t - 0.52 - 0.14 * hh.x) / 0.40;
    float fall = drop * drop * 2.4 * (0.6 + 0.8 * hh.y);
    float2 s = float2((kk + u) / n, p.y - travel - fall);
    float inside = s.y > 0.0 && s.y < aspect && s.x > 0.0 && s.x < 1.0 && kk >= 0.0 && kk < n ? 1.0 : 0.0;
    float thin = 0.05 + 0.20 * soft2(0.0, 0.7, below) * (0.5 + 0.5 * own);     // strips turn edge-on as they fall
    float gap = soft2(thin - 0.04, thin + 0.02, u) * (1.0 - soft2(1.0 - thin - 0.02, 1.0 - thin + 0.04, u));
    float light = 1.0 + own * 0.20 * soft2(0.0, 0.3, below) - 0.22 * (1.0 - soft2(0.0, 0.08, below)) - 0.16 * abs(u - 0.5) * 2.0;
    return float4(s, light, inside * gap);
}
#endif
