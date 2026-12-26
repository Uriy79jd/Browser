from lib import *
from s_land import mixs, aerial, water, wisps, range_

def cloudsea(top=1.0, low=-0.6, scale=0.55, cover=0.50, dens=9.0, seed=0.0, rise=None, gap=0.0, size=(90, 100), at=(0, 47), color=(1, 1, 1), aniso=0.45, step=1.0):
    """Real clouds: a slab of air with billows carved out of it, lit all the way through."""
    def b(g):
        p = g.pos(); x = g.xyz(p); h = g.math('DIVIDE', g.math('SUBTRACT', x[2], low), top - low); q = g.vmath('ADD', p, (seed, seed * 1.7, seed * 0.6)); w = g.noise(scale * 0.8, 2, 0.5, q, color=True); q = g.vmath('ADD', q, g.scale(g.vmath('SUBTRACT', w, (0.5, 0.5, 0.5)), 1.2 / max(scale, 0.2) * 0.35))
        big = g.noise(scale, 3, 0.5, g.scale(q, (1, 1, 0.9))); puff = g.math('SUBTRACT', 1.0, g.voro(scale * 2.6, 'SMOOTH_F1', q, smooth=0.4)); puff2 = g.math('SUBTRACT', 1.0, g.voro(scale * 6.5, 'SMOOTH_F1', q, smooth=0.3)); fine_ = g.noise(scale * 13, 5, 0.65, q)
        f = g.add(g.add(g.mul(big, 1.05), g.mul(puff, 0.34)), g.add(g.mul(puff2, 0.13), g.mul(g.math('SUBTRACT', fine_, 0.5), 0.26))); thr = g.add(1.04 - cover * 0.50, g.mul(g.math('POWER', g.math('MAXIMUM', h, 0.0), 1.35), 0.50)); 
        if rise: thr = rise(g, x, thr)
        d = g.step(g.math('SUBTRACT', f, thr), 0.0, 0.075); d = g.mul(d, g.step(h, 0.0, 0.10)); return {'Volume': g('ShaderNodeVolumePrincipled', Color=color, Density=g.mul(d, dens), Anisotropy=aniso)}
    o = box('hide-cloud', (size[0], size[1], top - low), (at[0], at[1], (top + low) / 2), material('cloud', b)); o.active_material.cycles.volume_step_rate = step; o.active_material.volume_intersection_method = 'FAST' if hasattr(o.active_material, 'volume_intersection_method') else 'FAST'; return o
def valley(depth=0.30, wide=5.0):      # clouds pile up at the sides and lie low in the middle, where Marvin floats
    return lambda g, x, t: g.add(t, g.mul(g.math('SUBTRACT', g.math('EXPONENT', g.mul(g.math('POWER', g.math('DIVIDE', x[0], g.add(wide * 0.25, g.mul(g.math('ABSOLUTE', x[1]), wide * 0.02))), 2.0), -1.0)), 0.45), depth))
OPT = {'spp': 200, 'bounces': 10, 'volume': 10}

def dawn(fine):
    cloudsea(6.5, -3.0, 0.150, 0.66, 2.6, 3.1, valley(0.34, 11)); sky(7, 6, 0.15, dust=2.4, disc=False, extra=lambda g, c: wisps(g, c, 0.45, 2.0, (1, 0.80, 0.58), 3.0)); sun(8, 6, 7.0, (1, 0.72, 0.42), 1.0); camera((0, -2.5, 2.6), (0, 12, 4.9), 27); exposure(0.35); return dict(OPT)
def day(fine):
    cloudsea(7.5, -3.0, 0.145, 0.64, 2.8, 11.3, valley(0.36, 11)); sky(46, 55, 0.13, dust=0.6, disc=False, extra=lambda g, c: wisps(g, c, 0.35, 2.2, (1, 1, 1), 3.4)); sun(46, 55, 6.5, (1, 0.96, 0.90), 0.8); camera((0, -2.5, 2.6), (0, 12, 4.9), 27); exposure(0.0); return dict(OPT)
def dusk(fine):
    cloudsea(6.5, -3.0, 0.155, 0.66, 2.6, 21.7, valley(0.34, 11)); sky(1.5, -10, 0.24, dust=2.8, ozone=3.0, disc=False, tint=(1.0, 0.80, 1.05), extra=lambda g, c: wisps(g, c, 0.75, 2.2, (1, 0.36, 0.42), 2.2)); sun(4, -10, 5.5, (1, 0.42, 0.34), 1.2); camera((0, -2.5, 2.6), (0, 12, 4.9), 27); exposure(0.45); return dict(OPT)
def ember(fine):
    cloudsea(7.0, -3.0, 0.140, 0.68, 3.2, 31.9, valley(0.32, 11)); sky(1.0, 3, 0.20, dust=4.5, disc=False, tint=(1.0, 0.55, 0.42), extra=lambda g, c: wisps(g, c, 0.85, 1.8, (1, 0.26, 0.07), 2.4)); sun(3.5, 3, 9.0, (1, 0.30, 0.08), 1.5); camera((0, -2.5, 2.6), (0, 12, 4.9), 27); exposure(-0.1); return dict(OPT)
def cotton(fine):
    cloudsea(6.8, -3.0, 0.160, 0.67, 2.6, 41.2, valley(0.34, 11), color=(1.0, 0.93, 0.98)); plainworld(lambda g: g.ramp(g.math('MAXIMUM', g.xyz(g('ShaderNodeTexCoord').outputs['Generated'])[2], 0.0), [(0, (1.0, 0.66, 0.74)), (0.16, (0.90, 0.58, 0.88)), (0.42, (0.56, 0.62, 1.0)), (1, (0.34, 0.50, 0.98))]), 1.0); sun(16, -62, 7.0, (1, 0.58, 0.60), 2.0); camera((0, -2.5, 2.6), (0, 12, 4.9), 27); exposure(0.05); return dict(OPT)
def pearl(fine):
    cloudsea(4.6, -3.0, 0.150, 0.72, 2.2, 51.4, valley(0.22, 11)); plainworld(lambda g: g.ramp(g.math('MAXIMUM', g.xyz(g('ShaderNodeTexCoord').outputs['Generated'])[2], 0.0), [(0, (1.0, 0.97, 0.95)), (0.2, (0.86, 0.90, 1.0)), (1, (0.52, 0.66, 0.94))]), 0.75); sun(24, 55, 7.0, (1, 0.95, 0.88), 3.0); camera((0, -2.5, 2.6), (0, 12, 4.9), 27); exposure(0.3); return dict(OPT)

def ocean(name, at, size, n, amp, wind, seed, mat, chop=0.8, tag=1, small=0.12):
    """Waves from a wind-sea spectrum, summed by FFT and pinched at the crests."""
    k1 = np.fft.fftfreq(n, size / n) * TAU; kx, ky = np.meshgrid(k1, k1); k = np.hypot(kx, ky); k[0, 0] = 1e-6; L = wind * wind / 9.8; P = np.exp(-1 / (k * L) ** 2) / k ** 4 * ((0.9 * ky + 0.44 * kx) / k) ** 2 * np.exp(-(k * small) ** 2); P[0, 0] = 0; rng = np.random.default_rng(seed); h = np.sqrt(P) * (rng.normal(size=k.shape) + 1j * rng.normal(size=k.shape))
    H = np.fft.ifft2(h).real; s = amp / H.std(); H = H * s; dx = np.fft.ifft2(1j * kx / k * h).real * s * chop; dy = np.fft.ifft2(1j * ky / k * h).real * s * chop; g = size / n; J = (1 + np.gradient(dx, g, axis=1)) * (1 + np.gradient(dy, g, axis=0)) - np.gradient(dx, g, axis=0) * np.gradient(dy, g, axis=1)
    y, x = np.meshgrid(np.arange(n) * g - size / 2, np.arange(n) * g - size / 2, indexing='ij'); v = np.stack([x + dx + at[0], y + dy + at[1], H + at[2]], -1).reshape(-1, 3); return mesh(name, v, quads(n, n), mat, tag=tag, attrs={'fold': J.ravel()})
def seamat(deep, foam=1.0, fog=None, rough=0.06):
    def b(g):
        p = g.pos(); n = g.bump(g.add(g.noise(5.0, 5, 0.6, g.scale(p, (1, 1.6, 1))), g.mul(g.noise(22, 4, 0.6, p), 0.3)), 0.35, 0.05); f = g.mul(g.step(g.add(g.attr('fold'), g.mul(g.math('SUBTRACT', g.noise(9, 6, 0.7, p), 0.5), 0.9)), 0.45, 0.10), foam); s = g('ShaderNodeBsdfPrincipled', Base_Color=deep, Roughness=rough, IOR=1.333, Normal=n); w = g('ShaderNodeBsdfDiffuse', Color=0xE8EEF2, Normal=n); r = mixs(g, f, s, w); return aerial(g, r, *fog) if fog else r
    return material('sea', b)

def storm(fine):
    ocean('sea', (0, 34, 0), 80, 1024 if fine else 640, 0.85, 9, 4, seamat(0x0A1A20, 1.0, (70, (0.13, 0.17, 0.21), 8, 1.0)), 1.0)
    cloudsea(16, 4.0, 0.085, 0.80, 0.85, 5.0, None, size=(150, 130), at=(0, 62), color=(0.90, 0.94, 1.0), aniso=0.3); plainworld(lambda g: g.ramp(g.math('MAXIMUM', g.xyz(g('ShaderNodeTexCoord').outputs['Generated'])[2], 0.0), [(0, (0.46, 0.50, 0.48)), (0.07, (0.24, 0.29, 0.32)), (0.35, (0.07, 0.09, 0.12)), (1, (0.10, 0.13, 0.17))]), 0.8); sun(26, 24, 2.6, (0.86, 0.93, 1.0), 4.0)
    haze(0.004, (0.8, 0.88, 0.95), 0.3, (150, 130, 5), (0, 62, 2.2)); camera((0, -3.5, 1.9), (0, 12, 4.4), 26); exposure(0.75); return dict(OPT, spp=70)
def rain(fine):
    n = 760 if fine else 480; H = range_(n, 9, lambda x, y: -0.02 + sstep(0.26, 0.70, y + 0.10 * np.abs(x - 0.5)) * (0.04 + 0.20 * fbm(x * 4 + 5, y * 4, 7, 0.5, seed=61, ridge=True)), 120, talus=1.1) * 34; k = sstep(0.15, 0.30, np.linspace(0, 1, n))[:, None]; H = H * k - 0.6 * (1 - k); from s_grow import pines, leafy
    def hill(g): p = g.pos(); return aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g.step(g.noise(1.4, 8, 0.65, p), 0.4, 0.65), 0x16301F, 0x3C5A34), Roughness=0.9, Normal=g.bump(g.noise(5, 8, 0.75, p), 1.0, 0.5)), 34.0, (0.34, 0.44, 0.40), 4.0, 1.0)
    sheet('land', H, 34, 34, material('hill', hill), at=(0, 11, 0)); rng = np.random.default_rng(4); fogn = lambda c: material('pine', lambda g: aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g('ShaderNodeObjectInfo').outputs['Random'], c, 0x2F5436), Roughness=0.8), 34.0, (0.34, 0.44, 0.40), 4.0, 1.0)); T = pines(4, rng, False, fogn(0x20180F), fogn(0x12281A), None, 1.0, 0.55); m = 26000 if fine else 15000; i, j = rng.integers(int(n * 0.24), n - 2, m), rng.integers(2, n - 2, m); z = H[i, j]; k = z > 0.06; i, j, z = i[k], j[k], z[k]; c = len(z); s = 34 / (n - 1); scatter('pines', T, np.stack([j * s - 17, i * s - 17 + 11, z - 0.03], 1), np.stack([np.zeros(c), np.zeros(c), rng.random(c) * TAU], 1), 0.45 + 0.65 * rng.random(c), tag=2)
    def drops(g):       # rings where the rain lands
        p = g.pos(); r = None
        for sc, o in ((2.3, 0.0), (3.7, 4.0), (6.0, 9.0)): q = g.vmath('ADD', p, (o, o * 1.3, 0)); d = g.voro(sc, 'F1', q); ph = g.mul(g.xyz(g.voro(sc, 'F1', q, 'Color'))[0], 0.36); w = g.mul(g.math('SINE', g.mul(g.math('SUBTRACT', d, ph), 85.0)), g.math('EXPONENT', g.mul(g.math('POWER', g.mul(g.math('SUBTRACT', d, ph), 17.0), 2.0), -1.0))); r = w if r is None else g.add(r, w)
        n = g.bump(g.add(g.mul(r, 0.5), g.mul(g.noise(3, 4, 0.55, g.scale(p, (1, 2.2, 1))), 1.0)), 0.30, 0.02); return aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=0x0E2420, Roughness=0.03, IOR=1.333, Normal=n), 44.0, (0.34, 0.44, 0.40), 6.0, 1.0)
    mesh('lake', [(-60, -20, 0), (60, -20, 0), (60, 60, 0), (-60, 60, 0)], [(0, 1, 2, 3)], material('lake', drops), tag=1); plainworld(lambda g: g.mix(g.noise(1.6, 6, 0.6, g.scale(g('ShaderNodeTexCoord').outputs['Generated'], (1, 1, 2.6))), (0.24, 0.31, 0.30), (0.52, 0.60, 0.56)), 1.0); cloudsea(3.4, 0.25, 0.42, 0.34, 0.35, 14.0, None, size=(34, 20), at=(0, 15), color=(0.90, 1.0, 0.96), aniso=0.2); sun(50, 20, 0.6, (0.9, 1, 0.95), 20)
    camera((0, -7.0, 0.85), (0, 6, 2.35), 28); exposure(0.4); return dict(OPT, spp=160)
def night(fine):
    n = 900 if fine else 560; H = range_(n, 7, lambda x, y: -0.02 + sstep(0.30, 0.66, y) * (0.04 + 0.26 * fbm(x * 4.2 + 1.3, y * 4.2, 8, 0.48, seed=71, ridge=True) ** 1.2), 200, rain=0.010) * 26; k = sstep(0.15, 0.32, np.linspace(0, 1, n))[:, None]; H = H * k - 0.6 * (1 - k)
    def rock(g): N = g('ShaderNodeNewGeometry').outputs['Normal']; p = g.pos(); a = g.noise(1.8, 8, 0.62, p); c = g.mix(g.step(g.add(g.xyz(N)[2], g.mul(g.math('SUBTRACT', a, 0.5), 0.6)), 0.55, 0.72), 0x1C2126, 0xE6EEF6); return aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.75, Normal=g.bump(g.noise(10, 8, 0.7, p), 0.5, 0.06)), 70, (0.02, 0.06, 0.07), 5, 0.7)
    sheet('land', H, 26, 26, material('rock', rock), at=(0, 5.5, 0)); water('lake', 80, (0, 0, 0), 0x02080E, 0.03, 0.05, 2.2, (1, 2.4, 1))
    def heaven(g):
        d = g('ShaderNodeTexCoord').outputs['Generated']; x = g.xyz(d); z = g.math('MAXIMUM', x[2], 0.0); base = g.ramp(z, [(0, (0.020, 0.052, 0.062)), (0.25, (0.008, 0.020, 0.042)), (1, (0.002, 0.005, 0.016))]); total = base
        for sc, pw, k in ((170, 9.0, 1.6), (330, 6.0, 0.55)): v = g.voro(sc, 'F1', d); cc = g.xyz(g.voro(sc, 'F1', d, 'Color')); s = g.mul(g.mul(g.step(v, 0.10, 0.0), g.math('POWER', cc[0], pw)), k); total = g.mix(1.0, total, g.vec(g.mul(s, g.add(0.75, g.mul(cc[1], 0.5))), s, g.mul(s, g.add(0.9, g.mul(cc[2], 0.5)))), 'ADD')
        az = g.math('DIVIDE', x[0], g.math('MAXIMUM', x[1], 0.05))
        for i, (h0, a1, f1, ph, st, col, top) in enumerate([(0.20, 0.10, 2.6, 0.4, 1.0, (0.16, 1.0, 0.46), (0.40, 0.22, 0.95)), (0.33, 0.12, 2.0, 2.1, 0.75, (0.10, 0.95, 0.60), (0.55, 0.18, 0.80)), (0.52, 0.10, 3.1, 4.4, 0.40, (0.12, 0.80, 0.62), (0.45, 0.2, 0.9))]):
            wob = g.add(g.mul(g.math('SINE', g.add(g.mul(az, f1), ph)), a1), g.mul(g.math('SUBTRACT', g.noise(3.4, 3, 0.5, g.vec(az, ph, 0.0)), 0.5), 0.34)); lo = g.add(h0, wob); up = g.math('DIVIDE', g.math('SUBTRACT', x[2], lo), 0.36); rays = g.noise(1.0, 5, 0.62, g.vec(g.add(g.mul(az, 26.0), g.mul(wob, 40.0)), ph, g.mul(x[2], 0.7))); body = g.mul(g.mul(g.step(up, -0.035, 0.03), g.math('EXPONENT', g.mul(g.math('MAXIMUM', up, 0.0), -3.2))), g.add(0.22, g.mul(g.step(rays, 0.34, 0.74), 1.25))); fade = g.step(g.noise(1.5, 2, 0.5, g.vec(az, g.add(ph, 7.0), 0.0)), 0.30, 0.62); c = g.mix(g.step(up, 0.05, 0.85), col, top); total = g.mix(1.0, total, g.scale_c(c, g.mul(g.mul(body, fade), st * 0.95)), 'ADD')
        return total
    G.scale_c = lambda s, c, k: s.vmath('SCALE', c, scale=k); plainworld(heaven, 1.0); sun(35, -140, 0.10, (0.7, 0.85, 1), 2); camera((0, -7.4, 0.5), (0.1, 6, 3.0), 26); exposure(0.75); return {'spp': 128, 'bounces': 5}
def orbit(fine):
    R = 10.0; t = np.linspace(0, math.pi, 260); v, f = lathe(np.stack([np.sin(t) * R + 1e-5, -np.cos(t) * R], 1), 520)
    def earth(g):
        p = g.scale(g.coord('Object'), 0.1); w = g.noise(2.0, 5, 0.55, p, color=True); q = g.vmath('ADD', p, g.scale(w, 0.35)); h = g.noise(1.75, 12, 0.60, g.vmath('ADD', q, (2.2, 0.4, 5.1))); lnd = g.step(h, 0.525, 0.532); lat = g.math('ABSOLUTE', g.xyz(p)[2]); n2 = g.noise(9, 10, 0.65, q); dry = g.step(g.add(g.mul(n2, 0.6), g.mul(g.noise(2.4, 4, 0.5, p), 0.6)), 0.50, 0.70); c = g.mix(dry, 0x2C4A22, 0xB08A5A); c = g.mix(g.step(h, 0.60, 0.70), c, 0x7A6A5A); c = g.mix(g.step(g.add(lat, g.mul(g.math('SUBTRACT', n2, 0.5), 0.3)), 0.74, 0.82), c, 0xF2F6FA); sea = g.mix(g.step(h, 0.44, 0.53), 0x051A3C, 0x1A6C8C); return g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(lnd, sea, c), Roughness=g.add(0.30, g.mul(lnd, 0.6)), Specular_IOR_Level=0.35, Normal=g.bump(g.mul(g.math('MAXIMUM', g.math('SUBTRACT', h, 0.53), 0.0), 6.0), 0.6, 0.25))
    e = mesh('earth', v, f, material('earth', earth)); e.rotation_euler = (0.7, 0.4, 0.8)
    def cl(g):
        p = g.scale(g.coord('Object'), 0.1); w = g.noise(2.2, 6, 0.6, p, color=True); w2 = g.noise(7, 5, 0.6, p, color=True); q = g.vmath('ADD', g.vmath('ADD', p, g.scale(w, 0.62)), g.scale(w2, 0.06)); a = g.noise(3.4, 12, 0.64, g.scale(q, (1, 1, 1.9))); b = g.noise(1.4, 3, 0.5, p); m = g.mul(g.step(a, 0.47, 0.70), g.step(b, 0.34, 0.60)); return mixs(g, m, g('ShaderNodeBsdfTransparent'), g('ShaderNodeBsdfPrincipled', Base_Color=0xFFFFFF, Roughness=1.0, Specular_IOR_Level=0.0, Normal=g.bump(a, 0.8, 0.16)))
    c = mesh('clouds', v * 1.006, f, material('clouds', cl), tag=4); c.rotation_euler = (0.2, 0.9, 0.3); S = Vector((-0.80, 0.02, 0.60)).normalized()
    def air(g):
        N = g('ShaderNodeNewGeometry').outputs['Normal']; V = g('ShaderNodeNewGeometry').outputs['Incoming']; mu = g.math('ABSOLUTE', g.vmath('DOT_PRODUCT', N, V)); lit = g.step(g.vmath('DOT_PRODUCT', N, tuple(S)), -0.22, 0.42); rim = g.math('POWER', g.math('SUBTRACT', 1.0, mu), 3.2); edge = g.step(mu, 0.0, 0.16); a = g.mul(g.mul(rim, edge), lit); col = g.mix(g.step(mu, 0.02, 0.45), 0xBFE4FF, 0x2F7FF0); return g('ShaderNodeAddShader') if False else addsh(g, g('ShaderNodeBsdfTransparent'), g('ShaderNodeEmission', Color=col, Strength=g.mul(a, 3.0)))
    mesh('air', v * 1.028, f, material('air', air)); sun(math.degrees(math.asin(S.z)), math.degrees(math.atan2(S.x, S.y)), 5.5, (1, 0.98, 0.95), 0.5)
    def stars(g):
        d = g('ShaderNodeTexCoord').outputs['Generated']; t = g.vec(0.0, 0.0, 0.0); band = g.math('EXPONENT', g.mul(g.math('POWER', g.mul(g.vmath('DOT_PRODUCT', d, (0.62, 0.10, -0.78)), 3.2), 2.0), -1.0)); neb = g.noise(3.5, 10, 0.66, d, 0.6); t = g.mix(g.mul(g.mul(band, g.step(neb, 0.40, 0.78)), 1.0), (0, 0, 0), g.mix(g.noise(5, 4, 0.6, d), (0.020, 0.018, 0.034), (0.052, 0.040, 0.034)))
        for sc, pw, k in ((120, 14.0, 5.0), (260, 9.0, 1.5), (520, 5.0, 0.5)): v_ = g.voro(sc, 'F1', d); cc = g.xyz(g.voro(sc, 'F1', d, 'Color')); s = g.mul(g.mul(g.step(v_, 0.11, 0.0), g.math('POWER', cc[0], pw)), g.mul(k, g.add(0.5, band))); t = g.mix(1.0, t, g.vec(g.mul(s, g.add(0.7, g.mul(cc[1], 0.6))), g.mul(s, 0.95), g.mul(s, g.add(0.8, g.mul(cc[2], 0.6)))), 'ADD')
        return t
    plainworld(stars, 1.0); tm, fm = lathe(np.stack([np.sin(np.linspace(0, math.pi, 70)) + 1e-5, -np.cos(np.linspace(0, math.pi, 70))], 1), 128); mo = mesh('moon', tm * 0.52, fm, pbr('moon', lambda g: g.mix(g.step(g.noise(2.6, 6, 0.6, g.coord('Object')), 0.42, 0.62), 0x5C5A58, 0xB9B5AE), 0.95, Specular_IOR_Level=0.0, Normal=lambda g: g.bump(g.add(g.voro(9, 'SMOOTH_F1', g.coord('Object')), g.noise(12, 8, 0.7, g.coord('Object'))), 0.6, 0.05))); mo.location = (2.35, 9.0, 13.6); camera((0, -9.5, 13.2), (0, 0, 12.7), 27); exposure(0.15); return {'spp': 96, 'bounces': 6}
def addsh(g, a, b): n = g.nodes.new('ShaderNodeAddShader'); g.put(n.inputs[0], a); g.put(n.inputs[1], b); return n.outputs[0]
