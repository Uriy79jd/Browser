// The five ways a page can arrive. Each covers the page as it loads (fill 0 to 1), then clears to show it (clear 0 to 1).
// They return colour already multiplied by its opacity.
#ifndef VEIL_CORE_H
#define VEIL_CORE_H

float3 rainbow(float t) {                                                       // red at 0, violet at 1
    float3 a = (float3(t) - float3(0.17, 0.47, 0.80)) / float3(0.21, 0.215, 0.21);
    float b = (t - 1.02) / 0.16;
    return exp(-a * a) + float3(0.40, 0.0, 0.0) * exp(-b * b);
}
float bell(float x) { return exp(-x * x); }

/// Soft pools of the glass's own colours, slowly turning.
float3 pools(UNI float2 p, float aspect, float seed) {
    float t = U(time) * 0.5 + seed * 40.0;
    float2 a = float2(0.5 + 0.45 * sin(t * 0.31), aspect * (0.30 + 0.22 * cos(t * 0.23))), b = float2(0.5 + 0.5 * cos(t * 0.27 + 2.0), aspect * (0.72 + 0.20 * sin(t * 0.29)));
    float2 c = float2(0.5 + 0.5 * sin(t * 0.19 + 4.0), aspect * (0.50 + 0.35 * cos(t * 0.33 + 1.0))), d = float2(0.5 + 0.4 * cos(t * 0.37 + 5.0), aspect * (0.10 + 0.2 * sin(t * 0.21)));
    float3 col = mix(U(ground), U(tint), 0.35);
    col = mix(col, U(warm), 0.85 * bell(length(p - a) * 1.9));
    col = mix(col, U(cool), 0.90 * bell(length(p - b) * 1.7));
    col = mix(col, U(extra), 0.80 * bell(length(p - c) * 2.1));
    return mix(col, float3(1.0), U(dark) > 0.5 ? 0.0 : 0.55 * bell(length(p - d) * 2.4));
}

/// Light opens like a fan from where you tapped, and parts to let the page through.
float4 veilFan(UNI float2 p, float aspect) {
    float2 o = float2(0.5, aspect * 0.965), v = p - o;
    float r = length(v) + 1e-4, a = atan2(v.x, -v.y), t = U(time);
    float front = U(fill) * 2.75 - r;
    float3 L = float3(1.0);
    for (int i = 0; i < 6; i++) {
        float f = float(i), h = fract(sin((f + 1.0) * 12.9898 + U(seed) * 61.0) * 43758.5453);
        float mid = (f - 2.5) * 0.46 + 0.16 * sin(t * (0.5 + 0.3 * h) + f * 2.0) + (h - 0.5) * 0.3, w = 0.17 + 0.15 * h;
        float u = (a - mid) / w * 0.5 + 0.5, edge = soft(-0.20, 0.25, u) * soft(1.20, 0.75, u);
        float reach = soft(0.0, 0.5, front + 0.25 * h);
        L += edge * reach * (rainbow(u) * 1.05 - 0.20) * (U(dark) > 0.5 ? 1.9 : 1.0) * (0.72 + 0.28 * sin(r * 5.0 - t * 2.4 + f * 1.7));
    }
    L += float3(1.4, 1.35, 1.25) * bell(r * 2.6) + rainbow(1.0 - clamp(front / 0.34, 0.0, 1.0)) * 0.9 * soft(0.0, 0.02, front) * soft(0.36, 0.1, front);
    float3 c = onWall(L, U(ground), U(dark) > 0.5 ? 0.0 : 0.88, U(dark) > 0.5 ? 0.62 : 0.72, U(dark), mix(U(glow3), float3(1.0), 0.55));
    c = mix(c, mix(pools(UNX p, aspect, U(seed)), float3(1.0), U(dark) > 0.5 ? 0.0 : 0.45), 0.34);
    float cover = soft(0.0, 0.05, front);
    float e = U(clear) * U(clear) * (3.0 - 2.0 * U(clear)), hole = e * 3.1 - 0.28 * (1.0 - e) - r - 0.10 * e * sin(a * 4.0 + U(seed) * 20.0);
    float open = soft(-0.05, 0.02, hole), ring = clamp(-hole / 0.46, 0.0, 1.0);
    if (U(clear) > 0.0) c = mix(c, mix(rainbow(ring), float3(1.0), 0.50), soft(1.0, 0.45, ring) * 0.92 * soft(0.04, 0.34, U(clear)));
    float k = cover * (1.0 - open);
    return float4(c * k, k);
}

/// Someone breathes on the pane; it mists over, then the mist goes and the last drops run.
float4 veilBreath(UNI float2 p, float aspect, TEX noise) {
    float n = TEXEL(noise, p * 0.018 + U(seed)).r * 0.6 + TEXEL(noise, p * 0.043 + U(seed) * 2.0).g * 0.4;
    float2 mid = float2(0.5, aspect * 0.56);
    float r = length((p - mid) * float2(1.0, 0.74));
    float front = U(fill) * 1.75 - r - (n - 0.5) * 0.55, mist = soft(0.0, 0.42, front);
    float back = U(clear) * 1.95 - 0.16 - (1.05 - r) - (n - 0.5) * 0.45, gone = soft(-0.02, 0.30, back);
    float3 behind = pools(UNX p, aspect, U(seed));
    float grain = TEXEL(noise, p * 1.55).b;
    float3 fog = mix(behind, U(dark) > 0.5 ? U(tint) : float3(1.0), U(dark) > 0.5 ? 0.16 : 0.46) * (0.965 + 0.05 * grain);
    float a = mist * (1.0 - gone);
    float3 c = fog;
    // Drops: small ones everywhere, larger ones that run.
    for (int k = 0; k < 2; k++) {
        float s = k == 0 ? 34.0 : 9.0;
        float2 z = p * s; float col = floor(z.x);
        float run = k == 0 ? 0.0 : (hash22(float2(col, 3.0)).x * 0.6 + 0.4) * (U(time) * 0.35 + U(clear) * U(clear) * 9.0);
        z.y -= run;
        float2 id = floor(z), h = hash22(id + float(k) * 19.0 + floor(U(seed) * 97.0)), q = z - id - 0.5 - (h - 0.5) * 0.4;
        q.y *= k == 0 ? 1.0 : 0.78;
        float size = (k == 0 ? 0.13 + 0.20 * h.y : 0.16 + 0.17 * h.y) * soft(0.30, 0.75, mist) * (h.x > (k == 0 ? 0.35 : 0.62) ? 1.0 : 0.0);
        float d = length(q) / max(size, 1e-3), in_ = soft(1.06, 0.92, d) * soft(1.0, 0.84, U(clear));
        if (in_ > 0.0) {
            float3 seen = pools(UNX p - q * 0.55, aspect, U(seed));             // the world upside down in it
            seen *= 0.80 + 0.45 * clamp(0.5 - q.y / max(size, 1e-3) * 0.6, 0.0, 1.0);
            seen += 0.9 * bell(length(q / max(size, 1e-3) - float2(-0.34, -0.42)) * 4.2);
            c = mix(c, seen * (1.0 - 0.28 * soft(0.72, 1.0, d)), in_);
            a = max(a, in_ * soft(0.3, 0.75, mist) * 0.88);
        }
    }
    a = min(a, 1.0);
    return float4(min(c, float3(1.0)) * a, a);
}

/// Reeded glass, rising a rib at a time.
float4 veilReeded(UNI float2 p, float aspect) {
    float n = 12.0, x = p.x * n, k = floor(x), u = x - k - 0.5, y = p.y / aspect;
    float late = abs(k + 0.5 - n * 0.5) / (n * 0.5), h = hash22(float2(k, U(seed) * 53.0)).x;
    float up = clamp(U(fill) * 1.75 - late * 0.45 - h * 0.22, 0.0, 1.0); up = 1.0 - pow(1.0 - up, 3.0);
    float off = clamp(U(clear) * 1.7 - (1.0 - late) * 0.40 - h * 0.25, 0.0, 1.0); off = off * off * off;
    float top = 1.0 - up * 1.02, bottom = 1.02 - off * 1.08;
    float px = 0.0016;
    float a = soft(top - px, top + px, y) * soft(bottom + px, bottom - px, y);
    if (a <= 0.0) return float4(0.0);
    float lens = sin(u * 3.14159);
    float2 q = p - float2(lens * 0.17, 0.0);
    float3 c = float3(pools(UNX q, aspect, U(seed)).r, pools(UNX q - float2(lens * 0.022, 0.0), aspect, U(seed)).g, pools(UNX q - float2(lens * 0.044, 0.0), aspect, U(seed)).b);
    c *= 1.0 - 0.34 * pow(abs(u) * 2.0, 5.0);
    c += (U(dark) > 0.5 ? 0.22 : 0.34) * bell((u + 0.27) * 9.0) + 0.10 * bell((u - 0.33) * 14.0);
    float lip = bell((y - top) * 90.0) * (1.0 - soft(0.94, 1.0, up)) + bell((bottom - y) * 60.0) * soft(0.0, 0.05, off);
    c = mix(c, mix(rainbow(fract(u + 0.5)), float3(1.0), 0.45), clamp(lip, 0.0, 1.0));
    return float4(min(c, float3(1.0)) * a, a);
}

/// Cut glass: every face catches the light in its turn.
float4 veilCut(UNI float2 p, float aspect, TEX noise) {
    float s = 4.0, t = U(time);
    float2 z = float2(p.x + p.y, p.y - p.x) * s, id = floor(z), v = z - id - 0.5, h = hash22(id + floor(U(seed) * 97.0));
    float2 mid = float2(id.x + 0.5 - (id.y + 0.5), id.x + 0.5 + id.y + 0.5) * 0.5 / s;      // where this diamond sits
    float when = (aspect - mid.y) / aspect * 0.62 + h.x * 0.14;
    float in_ = clamp((U(fill) * 1.12 - when) / 0.26, 0.0, 1.0), grow = 1.0 - pow(1.0 - in_, 3.0);
    float out_ = clamp((U(clear) * 1.16 - length(mid - float2(0.5, aspect * 0.5)) / 1.35 * 0.72 - h.y * 0.12) / 0.26, 0.0, 1.0), go = out_ * out_;
    float size = 0.5 * grow * (1.0 - go) + 0.004 * step(0.999, grow) * step(go, 0.0), m = max(abs(v.x), abs(v.y));
    float a = soft(size + 0.010, size - 0.004, m) * step(0.001, size);
    if (a <= 0.0) return float4(0.0);
    v /= max(size * 2.0, 1e-3);
    float face = abs(v.x) > abs(v.y) ? (v.x > 0.0 ? 0.0 : 2.0) : (v.y > 0.0 ? 1.0 : 3.0);
    float inner = max(abs(v.x), abs(v.y)) < 0.23 ? 1.0 : 0.0;                   // a flat table in the middle
    float ang = face * 1.5708 + 0.785, turn = t * 0.8 + h.x * 6.28 + go * 5.0 + (1.0 - grow) * 4.0;
    float lit = inner > 0.5 ? 0.5 + 0.5 * sin(turn * 0.7) : 0.5 + 0.5 * cos(ang - turn);
    float2 lean = inner > 0.5 ? float2(0.0) : 0.16 * float2(cos(ang), sin(ang));
    float3 c = pools(UNX p + lean, aspect, U(seed));
    float hue = fract(h.y + face * 0.17 + inner * 0.4 + t * 0.05);
    float3 L = 1.0 + (rainbow(hue) * 1.5 - 0.40) * (0.35 + 0.9 * pow(lit, 3.0));
    float3 w = onWall(L, U(ground), U(dark) > 0.5 ? 0.0 : 0.82, U(dark) > 0.5 ? 0.7 : 0.72, U(dark), mix(U(glow3), float3(1.0), 0.6));
    c = mix(c, w, 0.66) * (0.80 + 0.30 * lit);
    float crease = min(abs(abs(v.x) - abs(v.y)) + inner, min(0.5 - max(abs(v.x), abs(v.y)), abs(max(abs(v.x), abs(v.y)) - 0.23)));
    c = mix(c, float3(1.0), (0.55 * soft(0.035, 0.0, crease) + 0.85 * pow(lit, 14.0)) * (U(dark) > 0.5 ? 0.6 : 0.9));
    c = mix(c, float3(1.0), 0.6 * bell((in_ - 0.6) * 4.0) * step(in_, 0.999));
    return float4(min(c, float3(1.0)) * a, a);
}

/// Glass straight from the furnace: it pours down white hot, cools to its colour, and drains away.
float4 veilMolten(UNI float2 p, float aspect, TEX noise) {
    float y = p.y / aspect, x = p.x;
    float w1 = 0.5 + 0.5 * sin(x * 7.0 + U(seed) * 50.0 + 0.8 * sin(x * 3.1)), w2 = 0.5 + 0.5 * sin(x * 16.0 + U(seed) * 91.0);
    float runs = pow(w1, 2.0) * 0.26 + pow(w2, 3.0) * 0.11;
    float f = U(fill), front = f * 1.42 - 0.40 + runs * (0.55 + 0.6 * soft(0.0, 0.4, f)) - y;
    float e = pow(U(clear), 1.5), tail = e * 1.42 - 0.40 * step(0.0001, 1.0 - e) + runs * soft(0.0, 0.3, e) - y;
    float a = soft(-0.002, 0.003, front) * (U(clear) <= 0.0 ? 1.0 : soft(0.003, -0.002, tail));
    if (a <= 0.0) return float4(0.0);
    float age = front * 1.9 + max(f - 0.55, 0.0) * 1.1, heat = exp(-max(age, 0.0) * 1.35);
    float swirl = sin(p.y * 6.0 - U(time) * 0.8 + 2.4 * sin(x * 4.0 + U(time) * 0.35 + U(seed) * 9.0) + 1.3 * sin(p.y * 2.3));
    float3 cold = pools(UNX p + float2(0.10 * swirl, 0.0), aspect, U(seed));
    cold = mix(cold, float3(1.0), (U(dark) > 0.5 ? 0.14 : 0.30) * pow(0.5 + 0.5 * swirl, 6.0));
    float3 hot = heat > 0.62 ? mix(float3(1.0, 0.60, 0.16), float3(1.0, 0.95, 0.74), (heat - 0.62) / 0.38) : mix(float3(0.93, 0.27, 0.10), float3(1.0, 0.60, 0.16), max(heat - 0.22, 0.0) / 0.40);
    float3 c = mix(cold, hot * (0.94 + 0.10 * swirl * (1.0 - heat)), soft(0.10, 0.52, heat));
    float rim = exp(-max(front, 0.0) * 34.0), rim2 = U(clear) > 0.0 ? exp(-max(-tail, 0.0) * 34.0) : 0.0;
    c = mix(c, float3(1.0, 0.98, 0.88), rim * 0.65);
    c = mix(c, float3(1.0), rim2 * 0.70);
    c += 0.30 * bell((w1 - 0.80) * 9.0) * soft(0.0, 0.06, front) * (1.0 - heat) * (U(dark) > 0.5 ? 0.35 : 0.7);
    return float4(min(c, float3(1.0)) * a, a);
}
#endif
