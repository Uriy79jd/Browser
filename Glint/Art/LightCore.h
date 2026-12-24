// Light through glass. Plain arithmetic that runs both in Metal and in the web previews used while drawing it.
//
// It works the way it does on a windowsill. The first pass writes down how every spot of glass bends light.
// The second sends a fine net of light through it, once for each colour, and lets it land where it lands: where the
// net bunches up the wall is bright, and because blue bends further than red, the edges come apart into a rainbow.
// The third pass paints the wall and any glass lying on it.
#ifndef LIGHT_CORE_H
#define LIGHT_CORE_H

float2 hash22(float2 p) {
    float3 a = fract(float3(p.x, p.y, p.x) * float3(0.1031, 0.1030, 0.0973));
    a += dot(a, a.yzx + 33.33);
    return fract((a.xx + a.yz) * a.zy);
}
float soft(float a, float b, float x) { return smoothstep(a, b, x); }
float lum(float3 c) { return dot(c, float3(0.30, 0.59, 0.11)); }

struct Facet { float2 id; float edge; float2 to; };
/// Flat faces between creases.
Facet facet(float2 p, float loose) {
    float2 c = floor(p), f = p - c;
    float best = 9.0, second = 9.0; Facet r; r.id = c; r.to = float2(0.0); r.edge = 0.0;
    for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
        float2 g = float2(float(i), float(j)), o = (hash22(c + g) - 0.5) * loose + 0.5, d = g + o - f;
        float m = dot(d, d);
        if (m < best) { second = best; best = m; r.id = c + g; r.to = d; } else if (m < second) { second = m; }
    }
    r.edge = sqrt(second) - sqrt(best);
    return r;
}

/// The slope of slow swells, each one running a little across the last.
float2 swell(float2 p, float t, float scale, float turn, int n) {
    float2 g = float2(0.0);
    float f = scale, a = 1.0, k = turn;
    for (int i = 0; i < n; i++) {
        float2 d = float2(cos(k), sin(k));
        float s = dot(p, d) * f + t * (0.5 + 0.23 * float(i)) + float(i) * 2.1;
        g += a * cos(s) * d;
        p += d.yx * float2(1.0, -1.0) * sin(s) * 0.35 / f;
        f *= 1.55; a *= 0.74; k += 2.4;
    }
    return g;
}

// MARK: The glass itself

/// How the window bends light at p, and what colour it lets through. `kind` is the sort of glass.
float2 windowGlass(int kind, float2 p, float aspect, float t, float3 tint, float3 warm, float3 cool, float3 extra, OUT(float3) through) {
    through = float3(1.0);
    float2 q = p - float2(0.5, aspect * 0.5);
    if (kind == 0) {                                                            // cut crystal, turned slowly: big flat faces
        Facet f = facet(p * 1.15 + float2(0.33, 0.12), 0.95);
        float2 h = hash22(f.id + 3.0);
        float2 lean = (h - 0.5) * 2.0 + 0.16 * float2(sin(t * 0.21 + h.x * 6.28), cos(t * 0.17 + h.y * 6.28));
        return lean * 0.55 * soft(0.0, 0.34, f.edge) + swell(p, t * 0.4, 3.2, 0.7, 2) * 0.16;
    }
    if (kind == 1) {                                                            // sea glass: worn round, like water held still
        through = mix(float3(1.0), tint, 0.50);
        return swell(p, t * 0.50, 6.2, 0.4, 5) * 0.50;
    }
    if (kind == 2) {                                                            // a church window: colours held in lead
        float2 c = q - float2(0.0, -0.08);
        c = float2(c.x * 0.985 - c.y * 0.17, c.x * 0.17 + c.y * 0.985) * 0.80;  // the sun is low, so it lands askew
        float r = length(c), a = atan2(c.y, c.x) / 6.2831853 + 0.5 + t * 0.0012;
        float ring = r < 0.12 ? 0.0 : r < 0.36 ? 1.0 : r < 0.62 ? 2.0 : r < 0.92 ? 3.0 : 4.0;
        float inner = ring < 0.5 ? 0.0 : ring < 1.5 ? 0.12 : ring < 2.5 ? 0.36 : ring < 3.5 ? 0.62 : 0.92;
        float outer = ring < 0.5 ? 0.12 : ring < 1.5 ? 0.36 : ring < 2.5 ? 0.62 : ring < 3.5 ? 0.92 : 1.40;
        float n = ring < 1.5 ? 8.0 : ring < 3.5 ? 16.0 : 24.0;
        float u = a * n + (ring > 1.5 && ring < 2.5 ? 0.5 : 0.0), k = floor(u), f = fract(u) - 0.5;
        k -= n * floor(k / n);
        float mid = (r - inner) / (outer - inner) - 0.5;
        float across = (0.5 - 0.30 * mid * mid * 2.0 - abs(f)) * 6.2831853 * max(r, 0.05) / n;     // each pane comes to a point
        float edge = ring < 0.5 ? outer - r : min(across, min(r - inner, outer - r) * 0.9);
        if (ring < 0.5) k = 0.0;
        float2 h = hash22(float2(k + 40.0, ring * 7.0));
        float pick = fract((k - 3.0 * floor(k / 3.0)) * 0.333 + ring * 0.21 + 0.10 * h.x);
        float3 ink3 = pick < 0.22 ? tint : pick < 0.45 ? warm : pick < 0.68 ? cool : pick < 0.86 ? extra : float3(1.0, 0.97, 0.90);
        ink3 = mix(ink3, float3(1.0), 0.10 + 0.22 * h.y + 0.10 * sin(c.x * 9.0 + c.y * 5.0 + h.x * 6.0));
        float seen = soft(1.35, 0.35, length(c * float2(1.25, 0.86) - float2(0.05 * sin(t * 0.05), 0.0)));       // where the sun is through it
        float lead = soft(-0.004, 0.020, edge);
        through = mix(float3(0.93), mix(float3(0.62), ink3 * 1.10, lead), 0.25 + 0.75 * seen);
        return swell(p, t * 0.35, 5.0, 1.1, 3) * 0.16;
    }
    if (kind == 3) {                                                            // bottle glass, with bubbles in it
        float2 g = swell(p, t * 0.32, 4.4, 1.9, 4) * 0.40;
        for (int k = 0; k < 2; k++) {
            float s = k == 0 ? 2.3 : 4.6;
            float2 z = p * s + float2(float(k) * 0.37 + 0.13, t * (0.008 + 0.006 * float(k))), c = floor(z);
            for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
                float2 e = c + float2(float(i), float(j)), h = hash22(e + float(k) * 31.0);
                if (h.x > 0.50) continue;
                float2 v = z - (e + 0.5 + (hash22(e + 7.0) - 0.5) * 0.5);
                float r = 0.24 + 0.24 * h.y, d = dot(v, v) / (r * r);
                if (d < 1.0) g += v / r * (1.0 - d) * (1.0 - d) * (k == 0 ? 2.6 : 1.5);       // a bubble spreads light outwards
            }
        }
        through = mix(float3(1.0), tint, 0.46);
        return g;
    }
    if (kind == 4) {                                                            // deep blue, drawn in long folds
        float2 z = float2(p.x * 0.9 + p.y * 0.55, p.y * 0.62 - p.x * 0.5);
        through = mix(float3(1.0), tint, 0.5);
        return swell(z, t * 0.42, 6.4, 0.25, 4) * 0.72;
    }
    if (kind == 5) {                                                            // opal: a skin a few atoms thick
        float2 g = swell(p, t * 0.40, 4.2, 0.9, 4);
        float phase = dot(g, float2(0.35, 0.22)) + p.y * 0.55 + p.x * 0.25 + t * 0.03;
        float3 film = 0.5 + 0.5 * cos(6.2831853 * (phase + float3(0.0, 0.33, 0.67)));
        through = mix(float3(1.0), 0.45 + 0.75 * film, 0.62);
        return g * 0.52;
    }
    if (kind == 6) {                                                            // pressed glass, ribbed like a sunburst
        float2 c = p - float2(0.5, aspect * 1.04);
        float r = length(c) + 1e-4, a = atan2(c.x, -c.y);
        float2 out_ = c / r, side = float2(-out_.y, out_.x);
        float ribs = sin(a * 34.0), steps = sin(r * 13.0 - t * 0.06);
        through = mix(float3(1.0), tint, 0.40);
        return side * ribs * 0.36 * r * (0.72 + 0.28 * steps) + out_ * steps * 0.62 + swell(p, t * 0.4, 3.6, 0.6, 3) * 0.32;
    }
    float2 c = p - float2(0.12, aspect * 0.20);                                 // obsidian: ripples running out from where it was struck
    float r = length(c) + 1e-4;
    float s = r * 13.0 - 2.4 * r * r + 0.5 * sin(atan2(c.y, c.x) * 2.0 + t * 0.08) - t * 0.08;
    through = float3(1.0);
    return c / r * cos(s) * 0.62 * soft(0.0, 0.5, r) + swell(p, t * 0.3, 3.4, 1.4, 3) * 0.34;
}

/// Rings running out from a tap.
float2 rung(float2 p, float4 tap) {
    float2 v = p - tap.xy;
    float r = length(v) + 1e-4, front = tap.z * 0.72, x = r - front;
    float a = exp(-x * x * 90.0) * exp(-tap.z * 1.7) * tap.w;
    return v / r * cos(x * 42.0) * a * 0.9;
}

// MARK: The wall

/// Turns the light that landed into a colour. `L` is 1 where nothing is in the way.
float3 onWall(float3 L, float3 ground, float shade, float vivid, float dark, float3 glow) {
    L = max(L, float3(0.0));
    if (dark > 0.5) {
        float3 x = max(L - 0.80, float3(0.0)) * vivid;
        float m = lum(x);
        x = mix(x, float3(m), 0.22);
        float3 c = ground * (0.62 + 0.38 * min(lum(L), 1.8)) + (1.0 - exp(-x * mix(glow, float3(1.0), min(m * 0.30, 0.75)))) * 0.92;
        return min(c, float3(1.0));
    }
    float top = max(L.r, max(L.g, L.b)) + 1e-3;
    float3 f = mix(float3(1.0), L / top, vivid);                                // colour works on a bright wall by taking the others away
    float m = min(top, 1.0) * 0.6 + min(lum(L), 1.0) * 0.4;
    float3 c = ground * f * (shade + (1.0 - shade) * m);
    float hot = 1.0 - exp(-max(lum(L) - 1.0, 0.0) * 0.85);
    return min(c + (1.0 - c) * hot * 0.85, float3(1.0));
}

// MARK: The three passes

/// 1. How the glass at p bends light, and what colour it lets through.
float2 glassPass(UNI float2 p, float aspect, OUT(float3) through) {
    float2 g = windowGlass(U(kind), p, aspect, U(time), U(tint), U(warm), U(cool), U(extra), through);
    for (int i = 0; i < U(taps); i++) g += rung(p, U(rings)[i]);
    return g;
}

/// 2a. Where light of one colour lands after going through the glass at p.
float2 lands(float2 p, float2 bend, float power, float spread, float further) { return p + bend * power * (1.0 + spread * further); }
/// How much the net has been stretched there: below 1 it's bunched up, and past 0 it has folded over itself.
/// The four numbers are how the bend changes across and down.
float stretch(float4 slope, float power, float spread, float further) {
    float4 k = slope * power * (1.0 + spread * further);
    return (1.0 + k.x) * (1.0 + k.w) - k.y * k.z;
}
float brightness(float stretched) { return 1.0 / (abs(stretched) + 0.075); }

/// 2b. A soft shape of light. `v` is measured from its middle.
float beamShape(float2 v, float2 size, float corner, float edge, float kind) {
    float r = min(corner, min(size.x, size.y));
    float2 a = abs(v) - size + r;
    float d = length(max(a, float2(0.0))) + min(max(a.x, a.y), 0.0) - r;
    float fade = kind > 1.5 ? exp(-v.y * v.y / (size.y * size.y) * 2.2) : 1.0;
    return (1.0 - soft(-edge, edge, d)) * fade;
}

/// The light at one place on the wall, softened a little so the net's threads don't show.
float3 landed(TEX light, float2 at, float aspect) {
    float2 e = float2(0.0018, 0.0018 / aspect);
    return TEXEL0(light, at).rgb * 0.28 + (TEXEL0(light, at + e).rgb + TEXEL0(light, at - e).rgb + TEXEL0(light, at + float2(e.x, -e.y)).rgb + TEXEL0(light, at + float2(-e.x, e.y)).rgb) * 0.18;
}

/// 3. The wall, and the glass letters lying on it.
float3 wallPass(UNI float2 p, float aspect, TEX light, TEX words) {
    float2 at = float2(p.x, p.y / aspect);
    float3 c = onWall(landed(light, at, aspect), U(ground), U(shade), U(vivid), U(dark), U(glow3)) * U(day);
    if (U(letters) <= 0.0) return c;
    float2 v = (p - U(words).xy) / U(words).zw;
    if (v.x <= 0.0 || v.x >= 1.0 || v.y <= 0.0 || v.y >= 1.0) return c;
    float4 g = TEXEL0(words, v);
    float a = g.w * U(letters);
    if (a <= 0.002) return c;
    // `n` is how the surface leans here, `z` how thick it is.
    float2 n = g.xy, s = float2(1.0, 1.0 / aspect);
    float z = g.z, rim = soft(0.55, 0.05, z), body = soft(0.0, 1.0, z);
    // Look through it: each colour from a slightly different place.
    float3 L = float3(TEXEL0(light, at - n * s * 0.040).r, TEXEL0(light, at - n * s * 0.052).g, TEXEL0(light, at - n * s * 0.064).b);
    float3 k = onWall(L, U(ground), U(shade), U(vivid), U(dark), U(glow3));
    float2 up = normalize(-U(sun) + float2(0.0, -1e-3));
    float face = dot(n, -up);                                                   // towards the sun, or away from it
    float line = soft(0.62, 0.30, abs(z - 0.42)) ;                              // a fine bright line just inside the edge
    float lit = pow(clamp(face * 0.62, 0.0, 1.0), 1.6) * line, back = pow(clamp(-face * 0.62, 0.0, 1.0), 1.6);
    if (U(dark) > 0.5) {
        k = k * 1.1 + U(tint) * (0.17 + 0.24 * body);
        k *= 1.0 - 0.35 * rim * (1.0 - clamp(face, 0.0, 1.0));
        k = mix(k, float3(1.0), min(lit * 0.80 + back * line * 0.34, 0.92));
    } else {
        k *= mix(float3(1.0), U(ink), 0.56 + 0.30 * rim);                       // deepest where the edge turns away
        k *= 1.0 - 0.16 * clamp(-face, 0.0, 1.0);
        k = mix(k, float3(1.0), min(lit * 0.88 + pow(back, 2.0) * line * 0.60, 0.95));
        k += 0.03 * body;
    }
    return mix(c, min(k, float3(1.0)) * U(day), a);
}
#endif
