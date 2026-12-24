// Ink on water, and ink on paper. Plain arithmetic that runs both in Metal and in the web previews used while drawing it.
#ifndef INK_CORE_H
#define INK_CORE_H

// MARK: Marbling
// Each gesture moves the ink in a way that can be undone exactly, so every pixel can walk backwards through
// the recipe and find which drop it came from. Edges stay perfectly sharp at any size.
// q is the place, qx and qy say how far it moves for one pixel across and down, which gives smooth edges.

float2 combWave(float t, float sharp, float gap) {      // a row of teeth: how hard each one pulls, and the slope
    float u = t / gap, k = floor(u + 0.5), d = (u - k) * gap, a = exp(-abs(d) / sharp);
    float b = exp(-(gap - abs(d)) / sharp);
    return float2(a + b, (d > 0.0 ? 1.0 : -1.0) * (b - a) / sharp);
}

/// A drop with a colour of its own carries it packed into one number.
float3 poured(float v) {
    float r = floor(v / 65536.0), g = floor((v - r * 65536.0) / 256.0), b = v - r * 65536.0 - g * 256.0;
    return float3(r, g, b) / 255.0;
}

float4 marble(float2 q, float2 qx, float2 qy, OPS ops, int count, INKS inks, float time, OUT(float) leaf) {
    float3 col = float3(0.0);
    float left = 1.0;
    leaf = 0.0;
    // The water is never quite still.
    float2 w1 = float2(sin(q.y * 4.1 + time * 0.31) + 0.6 * sin(q.y * 7.3 - time * 0.23 + 1.7), sin(q.x * 3.7 - time * 0.27) + 0.6 * sin(q.x * 6.1 + time * 0.19 + 0.6));
    q += w1 * 0.0065;
    for (int i = count - 1; i >= 0; i--) {
        float4 A = OPA(ops, i), B = OPB(ops, i);
        float s = B.w;
        if (A.w < 0.5) {
            float r = A.z * s;
            if (r < 0.0005) continue;
            float2 v = q - A.xy;
            float d = length(v) + 1e-6;
            float2 n = v / d;
            float2 g = float2(dot(n, qx), dot(n, qy));
            float px = length(g) + 1e-6;
            float a = clamp((r - d) / px + 0.5, 0.0, 1.0);
            if (a > 0.0) {
                int k = int(B.x + 0.5);
                float3 ink = B.z > 0.5 ? poured(B.y) : INK(inks, k);
                float edge = exp(-max(r - d, 0.0) / (0.0035 + 1.2 * px));       // ink pools at the rim
                float take = left * a;
                col += take * ink * (1.0 - 0.16 * edge);
                if (k == 5 && B.z < 0.5) leaf += take;
                left -= take;
                if (left < 0.004) break;
            }
            // Undo the push: outside a drop, everything had been nearer its centre.
            float e = max(d * d - r * r, 1e-7), f = sqrt(e);
            float along = min(d / f, 6.0), across = f / d;
            float2 t = float2(-n.y, n.x);
            q = A.xy + n * f;
            qx = n * dot(n, qx) * along + t * dot(t, qx) * across;
            qy = n * dot(n, qy) * along + t * dot(t, qy) * across;
        } else if (A.w < 1.5) {                                                 // stir
            float2 v = (q - A.xy) / A.z;
            float e = exp(-dot(v, v));
            float2 m = B.xy * s;
            float2 g = -2.0 * e * v / A.z;
            q -= m * e;
            qx -= m * dot(g, qx);
            qy -= m * dot(g, qy);
        } else if (A.w < 2.5) {                                                 // comb
            float2 m = B.xy * s;
            float len = length(m) + 1e-6;
            float2 n = float2(-m.y, m.x) / len;
            n *= (n.x + n.y < 0.0 ? -1.0 : 1.0);
            float2 c = combWave(dot(n, q) - A.x, B.z, A.z);
            q -= m * c.x;
            qx -= m * c.y * dot(n, qx);
            qy -= m * c.y * dot(n, qy);
        } else if (A.w < 3.5) {                                                 // wave
            float2 m = B.xy * s;
            float2 n = normalize(float2(-m.y, m.x) + 1e-5);
            float f = 6.2831853 / A.z, p = dot(n, q) * f + A.x;
            q -= m * sin(p);
            qx -= m * cos(p) * f * dot(n, qx);
            qy -= m * cos(p) * f * dot(n, qy);
        } else {                                                                // swirl
            float2 v = q - A.xy;
            float d = length(v) + 1e-6;
            float turn = B.x * s * exp(-abs(d - A.z) / B.z) * A.z / max(d, A.z * 0.35);
            float c = cos(-turn), z = sin(-turn);
            float2 n = v / d;
            float slope = -turn * (d > A.z ? 1.0 : -1.0) / B.z;
            float2 r = float2(c * v.x - z * v.y, z * v.x + c * v.y), rt = float2(-r.y, r.x);
            float2 ax = float2(c * qx.x - z * qx.y, z * qx.x + c * qx.y), ay = float2(c * qy.x - z * qy.y, z * qy.x + c * qy.y);
            q = A.xy + r;
            float dx = dot(n, qx), dy = dot(n, qy);
            qx = ax - rt * slope * dx;
            qy = ay - rt * slope * dy;
        }
    }
    col += left * INK(inks, 0);
    return float4(col, 1.0 - left);
}

/// Lays the ink onto paper: tooth, thirst and the odd thread. `p` is in points.
float3 onPaper(float3 ink, float3 paper, TEX paperTex, float2 p, float tooth) {
    float3 t = TEXEL(paperTex, p / 256.0).rgb;
    float dry = smoothstep(0.60, 1.0, t.b);
    float3 c = mix(ink, mix(ink, paper, 0.38), dry * tooth);
    c *= 1.0 + (t.r - 0.5) * 0.17 * tooth;
    return c;
}

/// Gold leaf: broken into flakes that catch the light as the phone tilts.
float3 gild(float3 base, TEX noise, float2 p, float2 tilt) {
    float3 n = TEXEL(noise, p / 90.0).rgb, m = TEXEL(noise, p / 23.0 + 0.37).rgb;
    float2 face = float2(n.r - 0.5, n.g - 0.5) * 2.2 + float2(m.g - 0.5, m.b - 0.5) * 0.9;
    float glint = pow(max(0.0, 1.0 - length(face - tilt * 1.6) * 0.95), 3.0);
    float sheen = 0.72 + 0.42 * dot(normalize(float2(0.6, -0.8)), face) + 0.25 * (m.r - 0.5);
    return base * sheen + float3(1.0, 0.93, 0.74) * glint * 0.75;
}

// MARK: Loading
// Each of these covers the page as it loads (fill 0 to 1), then clears to show it (clear 0 to 1).
// They return colour already multiplied by its opacity.

float soft(float a, float b, float x) { return smoothstep(a, b, x); }

/// Ink dropped onto dry paper: it creeps out along the fibres, then thins from the middle.
float4 veilBleed(float2 p, float aspect, float fill, float clear, float seed, INKS inks, TEX noise, TEX paperTex, float2 pts) {
    float2 o = float2(0.5, aspect * 0.90);
    float2 v = p - o;
    float d = length(v * float2(1.0, 0.86));
    float a = TEXEL(noise, p * 0.60 + seed).r, b = TEXEL(noise, p * 1.3 + seed * 3.1).g, c = TEXEL(noise, p * 3.4 + seed).b;
    float3 t = TEXEL(paperTex, pts / 256.0).rgb;
    float wander = (a - 0.5) * 0.44 + (b - 0.5) * 0.11 + (c - 0.5) * 0.016 + (t.b - 0.5) * 0.022;
    float far = aspect * 1.08;
    float front = fill * (far + 0.52) - 0.16 - d - wander;
    float wet = soft(-0.004, 0.008, front);
    float halo = soft(-0.16, 0.0, front) * (0.25 + 0.75 * b);                   // damp paper ahead of the ink
    float rim = exp(-max(front, 0.0) * 42.0);
    // One ink, thick where it pooled and thin where it ran, with a second breathing through it.
    float pool = 0.5 + 0.5 * sin(d * 7.0 - a * 7.5 + seed * 6.0);
    float3 ink = mix(INK(inks, 1), INK(inks, 4), soft(0.2, 1.3, a * 0.8 + pool * 0.5) * 0.30);
    float depth = 0.58 + 0.30 * a + 0.16 * pool + 0.10 * (b - 0.5) + 0.14 * (t.b - 0.5);
    float3 col = mix(INK(inks, 0), ink, clamp(depth, 0.0, 1.0));
    col = mix(col, INK(inks, 1) * 0.72, rim * 0.55);
    col = onPaper(col, INK(inks, 0), paperTex, pts, 1.0);
    float3 damp = onPaper(mix(INK(inks, 0), ink, 0.24 * halo), INK(inks, 0), paperTex, pts, 1.0);
    float3 face = mix(damp, col, wet);
    float hole = clear * (far + 0.45) - 0.24 - length((p - float2(0.5, aspect * 0.46)) * float2(1.0, 0.8)) - wander * 0.8;
    float open = soft(-0.006, 0.012, hole);
    float edge = exp(-abs(hole) * 30.0) * (clear > 0.001 ? 1.0 : 0.0);
    face *= 1.0 - 0.35 * edge;
    float alpha = (1.0 - open);
    return float4(face * alpha, alpha);
}

/// Ink on water, pushed aside by one clear drop.
float4 veilMarble(float2 p, float2 px, float aspect, float clear, OPS ops, int count, INKS inks, float time, TEX paperTex, float2 pts) {
    float r = clear * clear * (3.0 - 2.0 * clear) * aspect * 0.80, leaf;
    float2 c = float2(0.5, aspect * 0.5), q = p - c;
    float d = length(q) + 1e-6;
    float a = clamp((d - r) / px.x + 0.5, 0.0, 1.0);
    if (a <= 0.0) return float4(0.0);
    float2 n = q / d, t = float2(-n.y, n.x);
    float e = sqrt(max(d * d - r * r, 1e-7)), along = min(d / e, 6.0), across = e / d;
    float4 k = marble(c + n * e, (n * n.x * along + t * t.x * across) * px.x, (n * n.y * along + t * t.y * across) * px.x, ops, count, inks, time, leaf);
    float3 col = onPaper(k.rgb, INK(inks, 0), paperTex, pts, 1.0) * (1.0 - 0.25 * exp(-(d - r) * 60.0) * (r > 0.001 ? 1.0 : 0.0));
    return float4(col * a, a);
}

/// A wide brush, loaded once: five strokes, alternately left and right, running dry at the end.
float4 veilBrush(float2 p, float aspect, float fill, float clear, float seed, INKS inks, TEX noise, TEX paperTex, float2 pts) {
    float bands = 6.0, y = p.y / aspect * bands + (TEXEL(noise, float2(p.x * 0.3, p.y * 0.4) + seed).r - 0.5) * 0.30 + (p.x - 0.5) * 0.10;
    float3 paper = onPaper(INK(inks, 0), INK(inks, 0), paperTex, pts, 1.0);
    float cover = 0.0, wipe = 0.0; float3 col = paper;
    for (int i = 0; i < 6; i++) {
        float fi = float(i), dir = fract(fi * 0.5) < 0.25 ? 1.0 : -1.0;
        float x = dir > 0.0 ? p.x : 1.0 - p.x;
        float yy = y - fi;
        float slip = TEXEL(noise, float2(0.37 + fi * 0.11, p.y * 3.1 + seed)).b * 0.9 + TEXEL(noise, float2(0.71, p.y * 11.0 + fi * 0.2)).b * 0.7;   // no two hairs start together
        float hair = TEXEL(noise, float2(x * 0.045 + seed + slip, p.y * 2.3 + fi * 0.31)).b, hair2 = TEXEL(noise, float2(x * 0.10 + slip * 1.7, p.y * 9.0 + fi * 0.17)).b;
        float bristle = hair * 0.55 + hair2 * 0.45;
        float lane = soft(-0.16, -0.02, yy + (bristle - 0.5) * 0.16) * (1.0 - soft(1.02, 1.20, yy + (bristle - 0.5) * 0.18));
        float t = clamp(fill * (bands + 0.6) * 0.98 - fi * 0.98, 0.0, 1.45);
        float reach = t * 1.12 - 0.06 + (bristle - 0.5) * 0.22 * (0.4 + t);
        float laid = soft(0.0, 0.02, reach - x) * lane;
        float dry = soft(0.56, 1.0, x * 0.72 + bristle * 0.52) * 0.85;
        float a = laid * (1.0 - dry * soft(0.42, 0.62, bristle));
        float3 ink = INK(inks, 1 + (i - (i / 3) * 3));
        ink *= 0.86 + 0.26 * bristle;
        col = mix(col, onPaper(ink, INK(inks, 0), paperTex, pts, 1.0), a);
        cover = max(cover, a);
        float c = clamp(clear * (bands + 1.0) - fi, 0.0, 1.6);
        wipe = max(wipe, soft(0.0, 0.025, c * 1.15 - 0.05 + (bristle - 0.5) * 0.25 - x) * lane);
    }
    float alpha = 1.0 - wipe;
    if (clear > 0.995) alpha = 0.0;
    return float4(col * alpha, alpha);
}

/// A sheet folded into pleats that lifts away.
float4 veilFold(float2 p, float aspect, float fill, float clear, float seed, INKS inks, TEX noise, TEX paperTex, float2 pts) {
    float n = 7.0, y = p.y / aspect;
    float e = clear * clear * (3.0 - 2.0 * clear);
    float height = 1.0 - e * 1.04;                                              // how much of the screen the pleats still cover
    if (y > height) {
        float s = (1.0 - soft(0.0, 0.05, y - height)) * 0.34 * soft(0.0, 0.08, e) * (1.0 - e);
        return float4(0.0, 0.0, 0.0, s);
    }
    float u = y / max(height, 0.001) * n, k = floor(u), f = u - k;
    float up = fract(k * 0.5) < 0.25 ? 1.0 : -1.0;
    float fold = 0.10 + 0.75 * e;
    float light = up > 0.0 ? 1.0 - 0.20 * fold * (0.3 + f) : 1.0 - 0.62 * fold * (1.0 - 0.45 * f);
    float crease = exp(-min(f, 1.0 - f) * 46.0) * (0.10 + 0.22 * fold);
    float2 at = float2(pts.x, (k + f) / n * aspect * pts.x / max(p.x, 0.001));
    float3 paper = INK(inks, 0);
    float w = TEXEL(noise, float2(p.x * 0.5, u * 0.12) + seed).r;
    float across = fill * 1.25 - 0.12, line = abs(f - 0.5 - (w - 0.5) * 0.10);
    float lane = clamp(fill * n * 1.08 - k, 0.0, 1.0);
    float ink = (1.0 - soft(0.10, 0.13, line + (TEXEL(noise, float2(p.x * 1.1, u)).b - 0.5) * 0.05)) * soft(0.0, 0.03, lane * 1.1 - (up > 0.0 ? p.x : 1.0 - p.x) - 0.04);
    int c = 1 + int(k) - (int(k) / 4) * 4;
    float3 col = onPaper(mix(paper, INK(inks, c), ink), paper, paperTex, at, 1.0) * light * (1.0 - crease);
    return float4(col, 1.0);
}

/// Two plates of printer's dots, not quite lined up.
float4 veilPress(float2 p, float aspect, float fill, float clear, float seed, INKS inks, TEX noise, TEX paperTex, float2 pts) {
    float3 paper = onPaper(INK(inks, 0), INK(inks, 0), paperTex, pts, 1.0);
    float a = TEXEL(noise, p * 0.38 + seed).r, b = TEXEL(noise, p * 0.5 + seed + 0.4).r;
    float sweep = fill * (aspect + 0.9) - (aspect - p.y) - p.x * 0.35;
    float gap = 0.030, c1 = cos(0.42), s1 = sin(0.42), c2 = cos(1.18), s2 = sin(1.18);
    float2 g1 = float2(c1 * p.x - s1 * p.y, s1 * p.x + c1 * p.y) / gap, g2 = float2(c2 * p.x - s2 * p.y, s2 * p.x + c2 * p.y) / gap + 0.21;
    float d1 = length(fract(g1) - 0.5), d2 = length(fract(g2) - 0.5);
    float r1 = 0.74 * soft(-0.05, 0.75, sweep) * (0.55 + 0.75 * a), r2 = 0.56 * soft(0.10, 1.0, sweep) * (0.15 + 0.95 * b);
    float px = 0.05;
    float k1 = 1.0 - soft(r1 - px, r1 + px, d1), k2 = 1.0 - soft(r2 - px, r2 + px, d2);
    float3 col = paper * mix(float3(1.0), INK(inks, 1), k1) ;
    col *= mix(float3(1.0), INK(inks, 3), k2);
    float open = clear * (aspect + 1.3) - 0.35 - length((p - float2(0.5, aspect * 0.5)) * float2(1.0, 0.9));
    float2 g3 = p / (gap * 1.5);
    g3.x += fract(floor(g3.y) * 0.5) < 0.25 ? 0.0 : 0.5;
    float r3 = 0.86 * soft(-0.10, 0.42, open), d3 = length(fract(g3) - 0.5);
    float hole = 1.0 - soft(r3 - px, r3 + px, d3);
    float alpha = 1.0 - hole;
    return float4(col * alpha, alpha);
}
#endif
