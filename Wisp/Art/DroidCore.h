// Marvin. A small pearl droid with leaf ears, modelled as distance fields so every part of him can move.
#ifndef DROID_CORE_H
#define DROID_CORE_H

struct Rig { float3 rx, ry, rz; float3 tip, bendA, bendB, elbowL, elbowR, handL, handR, thumbL, thumbR; float breathe, sway; };
struct Hit { float d; float m; };

static inline Hit nearer(Hit a, Hit b) { return a.d < b.d ? a : b; }
static inline float sEll(float3 p, float3 r) { float k = length(p / r), g = length(p / (r * r)); return k * (k - 1.0) / max(g, 0.0001); }
static inline float sBox(float3 p, float3 b, float r) { float3 q = abs(p) - b; return length(max(q, float3(0))) + min(max(q.x, max(q.y, q.z)), 0.0) - r; }
static inline float sCap(float3 p, float3 a, float3 b, float r) { float3 pa = p - a, ba = b - a; return length(pa - ba * saturate(dot(pa, ba) / dot(ba, ba))) - r; }
static inline float sTorus(float3 p, float R, float r) { return length(float2(length(float2(p.x, p.z)) - R, p.y)) - r; }
static inline float sMin(float a, float b, float k) { float h = saturate(0.5 + 0.5 * (b - a) / k); return mix(b, a, h) - k * h * (1.0 - h); }

static inline Rig makeRig(thread const DroidUniforms &u) {
    Rig g;
    float cy = cos(u.yaw), sy = sin(u.yaw), cx = cos(u.pitch), sx = sin(u.pitch), cz = cos(u.roll), sz = sin(u.roll);
    float3 x = float3(cy, 0, -sy), y = float3(sy * sx, cx, cy * sx), z = float3(sy * cx, -sx, cy * cx);
    g.rx = float3(x.x * cz + y.x * sz, x.y * cz + y.y * sz, x.z * cz + y.z * sz);
    g.ry = float3(y.x * cz - x.x * sz, y.y * cz - x.y * sz, y.z * cz - x.z * sz);
    g.rz = z;
    g.tip = float3(u.antX * 0.5, 1.56 - 0.16 * abs(u.antX), u.antY * 0.4);
    // The antenna is one smooth curve from the crown to the light.
    float3 root = float3(0, 1.10, 0), pull = float3(0.02, 1.44, 0);
    g.bendA = root * 0.444 + pull * 0.444 + g.tip * 0.112;
    g.bendB = root * 0.111 + pull * 0.444 + g.tip * 0.445;
    float a = -1.15 + u.armL * 2.65, b = -1.15 + u.armR * 2.65;      // 0 hangs, 1 is straight up
    g.elbowL = float3(-0.56 - 0.04 * cos(a), -0.68 + 0.07 * sin(a), 0.10);
    g.elbowR = float3(0.56 + 0.04 * cos(b), -0.68 + 0.07 * sin(b), 0.10);
    g.handL = g.elbowL + float3(-0.20 * cos(a), 0.27 * sin(a), 0.12);
    g.handR = g.elbowR + float3(0.20 * cos(b), 0.27 * sin(b), 0.12);
    g.thumbL = g.handL + float3(0.10 * abs(sin(a)) + 0.02, 0.09 * cos(a) + 0.03, 0.08);
    g.thumbR = g.handR + float3(-0.10 * abs(sin(b)) - 0.02, 0.09 * cos(b) + 0.03, 0.08);
    g.sway = 0.030 * sin(u.time * 1.3);
    g.breathe = 0.012 * sin(u.time * 1.9);
    return g;
}
static inline float3 toLocal(float3 p, thread const Rig &g) { return float3(dot(p, g.rx), dot(p, g.ry), dot(p, g.rz)); }
static inline float3 toWorld(float3 p, thread const Rig &g) { return g.rx * p.x + g.ry * p.y + g.rz * p.z; }

/// Where a point is on an ear: x across it, y from root to tip.
static inline float2 earPlace(float3 p, float side, float lift) {
    float2 r = turn(float2(p.x * side - 0.66, p.y - 0.80), 1.55 - lift * 1.22);     // 0 droops, 1 stands up
    r.y -= 0.42; r.x += 0.12 * r.y * r.y;
    return r;
}
static inline float earFin(float3 p, float side, float lift) {
    float2 r = earPlace(p, side, lift);
    float w = 0.200 * (1.0 - 0.42 * r.y - 0.30 * r.y * r.y);                        // a full leaf with a soft point
    float z = p.z + 0.02 + 0.55 * r.x * r.x;                                        // cupped forward
    float d = sEll(float3(r.x, r.y, z), float3(max(w, 0.05), 0.44, 0.092)) * 0.74;
    float hollow = smoothstep(1.0, 0.35, length(float2(r.x / 0.125, (r.y + 0.01) / 0.33)));
    return d + (z > 0.0 ? 0.020 * hollow : 0.0) - 0.010;
}
/// Distance to the edge of the face, negative inside.
static inline float faceEdge(float2 f) {
    float2 q = abs(f - float2(0, -0.015)) - float2(0.385, 0.185);
    return length(max(q, float2(0))) + min(max(q.x, q.y), 0.0) - 0.30;
}

// Materials: 0 head, 1 metal, 2 light, 3 ear, 4 cloth, 5 dark glass, 6 orbiting sparks, 7 petals, 8 body, 9 arms
static inline Hit droidMap(float3 p, thread const Rig &g, thread const DroidUniforms &u) {
    Hit h, k;
    float3 hp = p - float3(0, 0.44, 0);
    float3 hq = float3(hp.x * (1.0 + 0.085 * hp.y), hp.y, hp.z * (1.0 + 0.05 * hp.y));     // fuller cheeks, softer crown
    float head = sBox(hq, float3(0.37, 0.185, 0.23), 0.535);
    if (hp.z > 0.0) head += 0.034 * smoothstep(0.012, -0.050, faceEdge(hp.xy));             // the face sits in a shallow dish
    // His ears grow out of his head, with no seam.
    float ears = min(earFin(p, -1.0, u.earL), earFin(p, 1.0, u.earR));
    h.d = sMin(head * 0.94, ears, 0.115); h.m = ears < head ? 3.0 : 0.0;

    float3 bp = p - float3(0, -0.66, 0);
    float body = sMin(length(bp / float3(1.0, 1.0, 0.94)) - 0.415 - g.breathe, length(bp - float3(0, -0.22, 0)) - 0.335, 0.22);
    body += 0.010 * exp(-(bp.y + 0.235) * (bp.y + 0.235) * 9000.0);                         // a fine groove round his middle
    float3 fl = p - float3(-0.175 + g.sway * 0.6, -1.215, 0.06 + g.sway), fr = p - float3(0.175 + g.sway * 0.6, -1.215, 0.06 - g.sway);
    float feet = min(sEll(fl, float3(0.135, 0.098, 0.165)), sEll(fr, float3(0.135, 0.098, 0.165))) * 0.9;
    k.d = min(body, feet); k.m = 8.0; h = nearer(h, k);

    float left = sMin(sCap(p, float3(-0.37, -0.53, 0.02), g.elbowL, 0.088), sCap(p, g.elbowL, g.handL, 0.080), 0.06);
    float right = sMin(sCap(p, float3(0.37, -0.53, 0.02), g.elbowR, 0.088), sCap(p, g.elbowR, g.handR, 0.080), 0.06);
    left = sMin(left, sMin(length(p - g.handL) - 0.142, length(p - g.thumbL) - 0.056, 0.05), 0.045);
    right = sMin(right, sMin(length(p - g.handR) - 0.142, length(p - g.thumbR) - 0.056, 0.05), 0.045);
    k.d = min(left, right); k.m = 9.0; h = nearer(h, k);

    float metal = sTorus(p - float3(0, -0.285, 0), 0.315, 0.058);
    metal = min(metal, sEll(p - float3(0, 1.142, 0), float3(0.120, 0.055, 0.120)) * 0.9);
    float stalk = min(sCap(p, float3(0, 1.10, 0), g.bendA, 0.030), min(sCap(p, g.bendA, g.bendB, 0.030), sCap(p, g.bendB, g.tip, 0.030)));
    k.d = min(metal, stalk); k.m = 1.0; h = nearer(h, k);

    k.d = length(p - g.tip) - 0.098; k.m = 2.0; h = nearer(h, k);

    if (u.think + u.dizzy > 0.01) for (int i = 0; i < 3; i++) {
        float a = u.time * (3.2 + u.dizzy * 2.0) + i * 2.0944;
        float s = 0.060 * saturate(u.think + u.dizzy) * (1.0 + 0.3 * sin(u.time * 7.0 + i * 2.0));
        k.d = length(p - float3(0.80 * cos(a), 1.40 + 0.06 * sin(a * 2.0), 0.62 * sin(a))) - s; k.m = 6.0; h = nearer(h, k);
    }
    int o = int(u.outfit + 0.5);
    if (o == 1) {                                                     // scarf
        float3 q = p - float3(0, -0.29, 0.02);
        float wrap = sTorus(float3(q.x, q.y + 0.04 * sin(q.x * 3.0), q.z), 0.37, 0.125);
        float3 a = float3(0.26, -0.40, 0.42), b = float3(0.36 + 0.10 * u.antX + 0.03 * sin(u.time * 2.1), -0.92, 0.46 + 0.05 * sin(u.time * 1.7));
        float3 pa = p - a, ba = b - a; float t = saturate(dot(pa, ba) / dot(ba, ba)); float3 c = pa - ba * t;
        float tail = sBox(float3(c.x, c.y, c.z), float3(0.085 + 0.02 * t, 0.02, 0.008), 0.032);
        k.d = min(wrap, tail) * 0.9; k.m = 4.0; h = nearer(h, k);
    } else if (o == 2) {                                              // beanie
        float3 q = hp - float3(0, 0.36, -0.03);
        float dome = max(sBox(hp - float3(0, 0.05, 0), float3(0.44, 0.27, 0.30), 0.50), -(q.y - 0.04));
        float rim = sBox(float3(q.x, q.y, q.z), float3(0.50, 0.03, 0.36), 0.09);
        rim = max(rim, -sBox(hp, float3(0.42, 0.25, 0.28), 0.40));
        k.d = min(dome, sBox(float3(q.x, q.y - 0.03, q.z), float3(0.44, 0.045, 0.30), 0.50 - 0.02) + max(0.0, abs(q.y - 0.03) - 0.09)) * 0.8;
        k.d = min(k.d, rim); k.m = 4.0; h = nearer(h, k);
    } else if (o == 3) {                                              // a flower by the ear
        float3 q = p - float3(0.60, 0.98, 0.50);
        q = float3(dot(q, float3(0.86, -0.36, -0.36)), dot(q, float3(0.10, 0.82, -0.56)), dot(q, float3(0.50, 0.45, 0.74)));
        float a = atan2(q.y, q.x), w = fract(a / 1.25664 + 0.5) - 0.5, len = length(float2(q.x, q.y));
        float2 petal = float2(len * cos(w * 1.25664), len * sin(w * 1.25664));
        k.d = sEll(float3(petal.x - 0.125, petal.y, q.z - 0.10 * len), float3(0.115, 0.082, 0.040)) * 0.8; k.m = 7.0; h = nearer(h, k);
        k.d = length(q - float3(0, 0, 0.02)) - 0.066; k.m = 1.0; h = nearer(h, k);
    }
    if (o == 4 || u.shades > 0.01) {                                  // round glasses, or shades for private tabs
        float drop = (1.0 - (o == 4 ? 1.0 : u.shades)) * 1.2;
        float3 q = float3(abs(hp.x) - 0.335, hp.y + 0.03 - drop, hp.z - 0.800 + 0.10 * abs(hp.x));
        float rim = length(float2(q.x, q.y * 1.04)) - 0.255;
        float ring = length(float2(rim, q.z)) - (u.shades > 0.01 ? 0.030 : 0.024);
        ring = min(ring, sCap(float3(abs(hp.x), hp.y - 0.02 - drop, hp.z), float3(0.0, 0.022, 0.810), float3(0.095, 0, 0.795), 0.024));
        ring = min(ring, sCap(float3(abs(hp.x), hp.y - drop, hp.z), float3(0.575, 0.01, 0.735), float3(0.875, 0.03, 0.16), 0.022));
        k.d = ring; k.m = 1.0; h = nearer(h, k);
        if (u.shades > 0.01) { k.d = max(rim, abs(q.z - 0.05 + 0.75 * dot(q.xy, q.xy)) - 0.012) * 0.8; k.m = 5.0; h = nearer(h, k); }
    }
    return h;
}

/// What he reflects: a soft studio with one big window, tinted by the sky he is in.
static inline float3 droidRoom(float3 r, thread const DroidUniforms &u) {
    float3 up = mix(float3(0.93, 0.95, 1.0), u.skyTop.rgb, 0.22), low = mix(float3(0.62, 0.56, 0.58), u.skyLow.rgb, 0.42);
    float3 c = mix(low, up, smoothstep(-0.35, 0.65, r.y));
    c = mix(c, low * 0.55, smoothstep(0.10, 0.0, abs(r.y + 0.06)) * 0.45);                 // the horizon line, for polish
    float2 w = float2(r.x + 0.46, r.y - 0.60);                                             // the window
    float box = smoothstep(0.035, -0.035, max(abs(w.x) - 0.25, abs(w.y) - 0.17) - 0.04) * step(0.0, r.z);
    float strip = smoothstep(0.05, -0.05, abs(r.x - 0.80) - 0.055) * smoothstep(-0.4, 0.2, r.y) * step(-0.3, r.z);
    return c + float3(1.0, 0.985, 0.96) * (box * 0.95 + strip * 0.45);
}

/// Eyes, mouth and cheeks, painted on the front of the head. Returns premultiplied paint in rgb, coverage in a, and shine.
static inline float4 droidFace(float2 f, thread const DroidUniforms &u, float aa, thread float &shine) {
    float4 paint = float4(0, 0, 0, 0); shine = 0;
    float3 ink = float3(0.095, 0.060, 0.110);
    for (int i = 0; i < 2; i++) {                                     // cheeks go under everything
        float2 c = f - float2((i == 0 ? -1.0 : 1.0) * 0.560, -0.215);
        float a = u.blush * 0.62 * smoothstep(1.0, 0.10, length(c / float2(0.150, 0.098)));
        paint = float4(paint.rgb * (1.0 - a) + float3(1.0, 0.52, 0.47) * a, max(paint.a, a));
    }
    for (int i = 0; i < 2; i++) {
        float s = i == 0 ? -1.0 : 1.0, open = i == 0 ? u.eyeL : u.eyeR;
        float2 e = f - float2(s * 0.330 + u.gaze.x * 0.075, -0.005 + u.gaze.y * 0.055);
        float big = 1.0 + 0.16 * u.wide;
        // Open eye: a tall soft oval that flattens as he blinks.
        float2 r = float2(0.160, 0.212 * max(open, 0.085)) * big;
        float2 eo = float2(e.x, e.y + (1.0 - open) * (0.05 - e.x * e.x * 1.2));
        float k = length(eo / r), g = length(eo / (r * r));
        float d = k * (k - 1.0) / max(g, 0.001);
        // Smiling eye: an arch.
        float2 q = float2(e.x, e.y + 0.05);
        float arch = abs(length(q) - 0.134) - 0.036;
        arch = q.y < 0.0 ? length(float2(abs(q.x) - 0.134, q.y)) - 0.036 : arch;
        // Dizzy eye: a spiral.
        float len = length(e), spiral = abs(fract(len * 11.0 - atan2(e.y, e.x) / 6.28318 - u.time * 1.3) - 0.5) / 11.0 - 0.018;
        spiral = max(spiral, len - 0.155);
        d = mix(d, arch, smoothstep(0.35, 0.65, u.smileEyes));
        d = mix(d, spiral, smoothstep(0.4, 0.6, u.dizzy));
        float a = smoothstep(aa, -aa, d);
        float plain = (1.0 - smoothstep(0.35, 0.65, u.smileEyes)) * (1.0 - smoothstep(0.4, 0.6, u.dizzy)) * smoothstep(0.25, 0.6, open);
        // Depth: a dark top, a warm glow pooling at the bottom, and two lights.
        float rim_ = smoothstep(0.0, -0.045, d), low_ = smoothstep(0.03, -0.19, e.y);
        float3 warm = mix(u.light.rgb * float3(0.62, 0.40, 0.26), u.light.rgb * float3(0.95, 0.70, 0.45), smoothstep(-0.08, -0.17, e.y));
        float3 c = mix(ink, warm, plain * rim_ * low_ * 0.80);
        c = mix(c, ink, plain * 0.75 * smoothstep(0.070, 0.045, length((e - float2(u.gaze.x * 0.015, 0.0)) / float2(1.0, 1.25))));
        float lx = 0.050 - 0.02 * u.gaze.x;
        float dot1 = smoothstep(aa, -aa, length((e - float2(-lx, 0.085 * open)) / float2(1.0, 1.15)) - 0.056 * big);
        float dot2 = smoothstep(aa, -aa, length(e - float2(0.056, -0.070 * open)) - 0.024 * big);
        c = mix(c, float3(1), plain * max(dot1, dot2 * 0.80));
        paint = float4(paint.rgb * (1.0 - a) + c * a, max(paint.a, a));
        shine = max(shine, a * plain);
    }
    float2 m = f - float2(u.gaze.x * 0.05, -0.222 + u.gaze.y * 0.03);
    float w = 0.078 + 0.022 * abs(u.mouth), y = m.y + u.mouth * (0.048 - 6.2 * m.x * m.x);
    float line = max(abs(y) * 0.86, abs(m.x) - w) - 0.017;
    line = length(float2(max(abs(m.x) - w, 0.0), y * 0.80)) - 0.0165;
    float2 mr = float2(0.075 + 0.02 * u.mouth, 0.025 + 0.085 * u.mouthOpen);
    float hole = length((m + float2(0, 0.015)) / mr); hole = (hole - 1.0) * min(mr.x, mr.y);
    float md = mix(line, hole, smoothstep(0.10, 0.30, u.mouthOpen));
    float ma = smoothstep(aa, -aa, md);
    float3 mc = mix(ink, float3(0.93, 0.40, 0.42), smoothstep(0.15, 0.5, u.mouthOpen) * smoothstep(0.0, -0.06, m.y + 0.02));
    paint = float4(paint.rgb * (1.0 - ma) + mc * ma, max(paint.a, ma));
    return paint;
}

/// Premultiplied colour for one pixel.
static inline float4 droidRender(float2 pos, thread const DroidUniforms &u) {
    float2 uv = float2(pos.x - 0.5 * u.size.x, 0.5 * u.size.y - pos.y) / (0.5 * min(u.size.x, u.size.y)) * u.zoom;
    float px = 2.0 * u.zoom / min(u.size.x, u.size.y);
    uv.y += 0.12 - u.bob;
    float3 light = u.light.rgb;
    // Light he gives off: a halo behind, a pool below.
    float glow = exp(-dot(uv, uv) * 0.75) * 0.26 * u.halo;
    float2 un = (uv - float2(0, -1.50)) / float2(0.40, 0.075);
    float pool = exp(-dot(un, un)) * 0.42 * u.power;
    float edge = smoothstep(u.zoom, u.zoom * 0.72, length(uv - float2(0, 0.12)));
    float4 back = float4(mix(u.sun.rgb, light, 0.35), 1) * glow * edge;
    back = back + float4(light, 1) * pool * (1.0 - back.a);

    Rig g = makeRig(u);
    float2 sq = float2(1.0 + u.squash * 0.5, 1.0 - u.squash);         // squash and stretch, volume kept
    float2 suv = float2(uv.x / sq.x, (uv.y + 1.25) / sq.y - 1.25);
    float3 ro = float3(suv.x * 0.86, suv.y * 0.86, 6.0), rd = normalize(float3(suv.x * 0.145, suv.y * 0.145, -6.0));
    float b = dot(ro - float3(0, 0.15, 0), rd), c = dot(ro - float3(0, 0.15, 0), ro - float3(0, 0.15, 0)) - 3.45;
    float disc = b * b - c;
    if (disc < 0.0) return back;
    float3 lo = toLocal(ro, g), ld = toLocal(rd, g);
    float z = -b - sqrt(disc), end = -b + sqrt(disc), closest = 1.0; Hit h; h.d = 1.0; h.m = 0.0;
    bool hit = false;
    for (int i = 0; i < 64 && z < end; i++) {
        h = droidMap(lo + ld * z, g, u);
        closest = min(closest, h.d);
        if (h.d < 0.0012) { hit = true; break; }
        z += h.d * 0.90;
    }
    if (!hit) {                                                       // soft edges
        float a = saturate(0.5 - 0.5 * (closest - px * 0.1) / (px * 0.7)) * 0.9;
        float3 rim = mix(u.shell.rgb, u.sun.rgb, 0.45) * 0.96;
        return float4(rim * a + back.rgb * (1.0 - a), a + back.a * (1.0 - a));
    }
    float3 p = lo + ld * z;
    float e = 0.0022;
    float3 ln = normalize(float3(1, -1, -1) * droidMap(p + float3(1, -1, -1) * e, g, u).d + float3(-1, -1, 1) * droidMap(p + float3(-1, -1, 1) * e, g, u).d
                        + float3(-1, 1, -1) * droidMap(p + float3(-1, 1, -1) * e, g, u).d + float3(1, 1, 1) * droidMap(p + float3(1, 1, 1) * e, g, u).d);
    float3 n = normalize(toWorld(ln, g));
    float ao = 1.0;
    for (int i = 1; i <= 4; i++) { float s = 0.060 * i; ao -= (s - droidMap(p + ln * s, g, u).d) * (1.05 / i); }
    ao = saturate(ao);
    float3 key = normalize(float3(-0.50, 0.80, 0.82));
    float shade = 1.0; { float3 lk = toLocal(key, g); float t = 0.05;                        // his own soft shadow, head onto body
        for (int i = 0; i < 9; i++) { float d = droidMap(p + ln * 0.01 + lk * t, g, u).d; shade = min(shade, 7.0 * d / t); t += clamp(d, 0.035, 0.20); if (shade < 0.01 || t > 1.3) break; }
        shade = saturate(shade); shade = shade * shade * (3.0 - 2.0 * shade); }

    float3 base = u.shell.rgb, emit = 0; float gloss = 0.60, metal = 0.0, shine = 0, soft = 1.0;
    int m = int(h.m + 0.5);
    float3 hp = p - float3(0, 0.44, 0);
    float3 lens = 0; float glassy = 0.0;
    if (m == 0) {
        if (hp.z > 0.0) {
            float2 f = hp.xy;
            float seam = faceEdge(f), inside = smoothstep(0.004, -0.030, seam);
            base = mix(base, mix(float3(1.0, 0.982, 0.955), base, 0.18), inside);
            base *= 1.0 - 0.13 * smoothstep(0.045, 0.0, abs(seam + 0.022));                 // shadow in the lip of the dish
            float4 paint = droidFace(f, u, px * 0.75, shine);
            base = base * (1.0 - paint.a) + paint.rgb;
            emit = mix(float3(1.0, 0.94, 0.86), light, 0.22) * (1.0 - paint.a) * (0.03 + 0.09 * u.night) * smoothstep(0.0, -0.25, seam);
            gloss = mix(gloss, 1.15, shine);
            gloss *= 1.0 - 0.55 * paint.a * (1.0 - shine);
        }
    } else if (m == 8) {
        if (p.z > 0.0 && p.y > -1.0) {                                                      // the light in his chest, under a small dome
            float2 c = float2(p.x, p.y + 0.635);
            float d = length(c) - 0.112;
            float ring = smoothstep(0.026, 0.014, abs(d - 0.022));
            float core = smoothstep(px, -px, d);
            base = mix(mix(base, u.trim.rgb, ring), light, core); metal = ring * 0.15;
            float hot = smoothstep(0.0, -0.11, d);
            emit = light * core * (0.18 + 0.42 * u.power * hot) + float3(1.0, 0.97, 0.88) * core * hot * hot * 0.40 * u.power;
            emit += light * 0.16 * u.power * exp(-max(d, 0.0) * 10.0) * (1.0 - core);
            gloss = mix(gloss, 1.2, core);
        }
        base *= 1.0 - 0.20 * exp(-(p.y + 0.895) * (p.y + 0.895) * 9000.0);
        if (p.y < -1.10) base = mix(base, u.trim.rgb, 0.16 * smoothstep(-1.17, -1.24, p.y));
    } else if (m == 9) {
        float cuffL = abs(length(p - g.handL) - 0.165), cuffR = abs(length(p - g.handR) - 0.165);
        float cuff = smoothstep(0.020, 0.012, min(cuffL, cuffR)) * smoothstep(0.19, 0.10, min(length(p - mix(g.handL, g.elbowL, 0.5)), length(p - mix(g.handR, g.elbowR, 0.5))));
        base = mix(base, u.trim.rgb, cuff); metal = cuff * 0.55;
    } else if (m == 1) { base = u.trim.rgb; metal = 0.92; gloss = 0.7; }
    else if (m == 2) { base = light; float f = saturate(dot(n, -rd)); emit = light * (0.35 + 0.55 * u.power) * f + float3(1.0, 0.97, 0.88) * 0.42 * f * f * (0.5 + 0.5 * u.power); gloss = 1.0; soft = 0.5; }
    else if (m == 3) {
        float side = p.x > 0.0 ? 1.0 : -1.0;
        float2 r = earPlace(p, side, p.x > 0.0 ? u.earR : u.earL);
        float in2 = smoothstep(1.0, 0.45, length(float2(r.x / 0.118, (r.y + 0.01) / 0.32))) * step(0.0, ln.z);
        float up = smoothstep(0.34, -0.36, r.y);                                             // brightest at the root
        base = mix(base, mix(u.shell.rgb, light, 0.35 + 0.45 * up), in2);
        emit = light * in2 * (0.05 + 0.26 * u.power * up) + mix(u.sun.rgb, light, 0.5) * 0.07;
    } else if (m == 4) {
        float knit = 0.5 + 0.5 * sin((p.x + p.y) * 62.0) * sin((p.x - p.y) * 62.0);
        base = mix(float3(0.88, 0.29, 0.31), light, 0.12) * (0.88 + 0.12 * knit); gloss = 0.05;
    } else if (m == 5) {                                                                     // shades: dark at the top, the sky's glow at the bottom
        float gy = smoothstep(0.24, -0.24, hp.y + 0.03);
        lens = mix(float3(0.045, 0.035, 0.075), mix(u.skyLow.rgb, light, 0.35) * 0.72, gy * gy * 0.85);
        glassy = 1.0;
    } else if (m == 7) { base = float3(1.0, 0.72, 0.78); gloss = 0.15; }
    else { base = light; emit = light * 0.9 + 0.2; }

    // One big soft key from the upper left, sky all round, and the world's sun behind him.
    float day = 1.0 - 0.10 * u.night;
    float nl = dot(n, key), wrap = saturate(nl * 0.60 + 0.40); wrap *= mix(1.0, 0.42 + 0.58 * shade, soft);
    float3 up = mix(float3(0.86, 0.90, 1.0), u.skyTop.rgb, 0.20), dn = mix(float3(0.80, 0.71, 0.68), u.skyLow.rgb, 0.45);
    float3 amb = mix(dn, up, 0.5 + 0.5 * n.y);
    float occ = 0.30 + 0.70 * ao;
    float3 col = base * (amb * 0.50 * occ + float3(1.0, 0.965, 0.915) * wrap * 0.80 * day * (0.6 + 0.4 * ao));
    col += base * float3(1.0, 0.56, 0.42) * 0.09 * smoothstep(0.55, 0.0, abs(nl + 0.05)) * (1.0 - metal) * ao;     // warmth where light turns to shade
    float3 r = reflect(rd, n);
    float facing = saturate(dot(n, -rd)), fres = pow(1.0 - facing, 4.5);
    float3 room = droidRoom(r, u);
    col = mix(col, base * room * 1.18 * (0.45 + 0.55 * ao), metal);
    float dim = mix(0.42, 1.0, smoothstep(0.10, 0.75, dot(base, float3(0.3, 0.59, 0.11))));      // dark shells hold back the room, or its lights look like panels
    col += room * (0.035 + 0.40 * fres * dim) * gloss * ao * (1.0 - metal * 0.6);
    float3 hv = normalize(key - rd);
    float hl = saturate(dot(n, hv));
    col += (pow(hl, 160.0) * 0.55 + pow(hl, 22.0) * 0.07) * gloss * day * shade;
    float3 sunDir = normalize(float3(0.18, 0.40, -0.90));
    col += mix(u.sun.rgb, u.skyLow.rgb, 0.25) * pow(1.0 - facing, 2.8) * smoothstep(-0.5, 0.7, dot(n, sunDir) + 0.55) * 0.62 * dim * (0.5 + 0.5 * ao);
    col += light * 0.10 * u.power * exp(-length(p - float3(0, -0.60, 0.50)) * 3.4) * ao + light * 0.12 * u.power * exp(-length(p - g.tip) * 3.4);
    col += emit;
    if (glassy > 0.0) {
        float3 gn = normalize(float3((abs(hp.x) - 0.335) * 0.9 * (hp.x > 0.0 ? 1.0 : -1.0), hp.y + 0.03, 0.62));
        float3 gr = reflect(rd, normalize(toWorld(gn, g)));
        float streak = smoothstep(0.022, 0.0, abs(hp.x * 0.8 - hp.y * 0.62 - floor((hp.x * 0.8 - hp.y * 0.62) / 0.53 + 0.62) * 0.53 + 0.02) - 0.030);
        col = lens + droidRoom(gr, u) * (0.07 + 0.55 * pow(1.0 - saturate(dot(toWorld(gn, g), -rd)), 3.0)) + float3(1.0, 0.98, 0.95) * streak * 0.16;
    }
    // Highlights ease toward white instead of clipping, so his shape stays readable in bright skies.
    float3 over = max(col - 0.78, float3(0));
    col = min(col, float3(0.78)) + 0.22 * (1.0 - exp(-over / 0.20));
    return float4(min(col, float3(1)), 1);
}
#endif
