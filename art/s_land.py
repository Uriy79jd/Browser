from lib import *

def aerial(g, surf, far, color, start=0.0, strength=1.0, most=1.0):
    """Distance turning things the colour of the sky."""
    z = g('ShaderNodeCameraData').outputs['View Distance']; f = g.math('SUBTRACT', 1.0, g.math('EXPONENT', g.math('DIVIDE', g.math('MAXIMUM', g.math('SUBTRACT', z, start), 0.0), -far)))
    return g('ShaderNodeMixShader', Fac=g.mul(f, most)).outputs[0] if False else mixs(g, g.mul(f, most), surf, g('ShaderNodeEmission', Color=color, Strength=strength))
def mixs(g, f, a, b):
    n = g.nodes.new('ShaderNodeMixShader'); g.put(n.inputs[0], f); g.put(n.inputs[1], a); g.put(n.inputs[2], b); return n.outputs[0]
def water(name, size, at, deep=0x0A1A24, rough=0.03, ripple=0.12, scale=6.0, stretch=(1, 2.2, 1), fog=None, clear=None):
    def b(g):
        p = g.scale(g.pos(), stretch); h = g.add(g.noise(scale, 3, 0.5, p), g.mul(g.noise(scale * 4.7, 2, 0.5, p), 0.25)); n = g.bump(h, ripple, 0.05)
        s = g('ShaderNodeBsdfPrincipled', Base_Color=deep, Roughness=rough, IOR=1.333, Specular_IOR_Level=0.5, Normal=n).outputs[0]
        return aerial(g, s, *fog) if fog else s
    o = mesh(name, [(-size, -size, 0), (size, -size, 0), (size, size, 0), (-size, size, 0)], [(0, 1, 2, 3)], material(name, b), tag=1); o.location = at; return o

def range_(n, seed, build, rounds, cell=1.0, rain=0.012, talus=0.95):
    y, x = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, n), indexing='ij'); H = build(x, y) * n; return erode(H, cell, rounds, rain, seed, talus) / n

def peaks(fine):
    n = 1000 if fine else 600; S = 30.0
    def shape(x, y): wx, wy = x + 0.07 * (fbm(x * 4, y * 4, 4, seed=5) - 0.5), y + 0.07 * (fbm(x * 4 + 9, y * 4, 4, seed=6) - 0.5); r = fbm(wx * 4.6 + 0.7, wy * 4.6 + 2.0, 9, 0.50, seed=43, ridge=True); return -0.02 + sstep(0.30, 0.74, y) * (0.03 + 0.31 * r ** 1.15 * (0.75 + 0.55 * np.exp(-((x - 0.56) / 0.17) ** 2)))
    H = range_(n, 3, shape, 150 if fine else 90, rain=0.008, talus=1.25) * S; k = sstep(0.17, 0.33, np.linspace(0, 1, n))[:, None]; H = H * k - 0.7 * (1 - k)
    def rock(g):
        N = g('ShaderNodeNewGeometry').outputs['Normal']; up = g.xyz(N)[2]; p = g.pos(); z = g.xyz(p)[2]
        n1 = g.noise(1.6, 8, 0.62, p); n2 = g.noise(9, 8, 0.65, p); strata = g.noise(3.0, 6, 0.6, g.scale(p, (0.6, 0.6, 5.0)))
        stone = g.mix(g.step(strata, 0.35, 0.65), 0x3B3A3E, 0x6E6A68); stone = g.mix(g.step(n2, 0.4, 0.7, 0, 0.6), stone, 0x26262B)
        low = g.mix(g.step(n2, 0.35, 0.65), 0x18231A, 0x2C3322); stone = g.mix(g.step(g.add(z, g.mul(n1, 1.2)), 0.75, 1.5), low, stone)
        cover = g.add(up, g.add(g.mul(g.math('SUBTRACT', n1, 0.5), 0.45), g.mul(g.math('SUBTRACT', n2, 0.5), 0.30))); line = g.step(g.add(z, g.mul(n1, 1.6)), 0.9, 2.2)
        snow = g.mul(g.step(cover, 0.50, 0.62), line); c = g.mix(snow, stone, 0xEEF3FA)
        s = g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=g.math('SUBTRACT', 0.9, g.mul(snow, 0.35)), Subsurface_Weight=g.mul(snow, 0.15), Subsurface_Scale=0.02, Normal=g.bump(g.add(n2, g.mul(g.noise(40, 6, 0.7, p), 0.35)), 0.55, 0.06))
        return aerial(g, s, 60.0, (0.30, 0.42, 0.66), 4.0, 0.62)
    sheet('land', H, S, S, material('rock', rock), at=(0, 6.5, 0)); water('lake', 60, (0, 0, 0), 0x07161F, 0.02, 0.05, 2.4, (1, 2.6, 1))
    sky(12, 100, 0.17, sun=1.0, dust=0.7, air=1.1, disc=False, extra=lambda g, c: wisps(g, c, 0.55)); sun(13, 100, 5.5, (1, 0.72, 0.46)); camera((0.0, -8.4, 0.5), (0.2, 6, 3.1), 27); exposure(0.55); return {'spp': 160, 'bounces': 5}

def wisps(g, c, amount, scale=2.6, col=(1.0, 0.93, 0.90), power=3.2):
    """High thin cloud, painted onto the sky by direction."""
    d = g('ShaderNodeTexCoord').outputs['Generated']; x = g.xyz(d); z = g.math('MAXIMUM', x[2], 0.03); p = g.vec(g.math('DIVIDE', x[0], g.add(z, 0.12)), g.math('DIVIDE', x[1], g.add(z, 0.12)), 0.0); p = g.scale(p, (0.42, 1.0, 1))
    w = g.noise(scale * 0.5, 3, 0.5, p, color=True); q = g.vmath('ADD', p, g.scale(w, 0.7)); f = g.noise(scale, 9, 0.62, q); m = g.mul(g.step(f, 0.48, 0.78), g.step(z, 0.03, 0.22))
    return g.mix(g.mul(m, amount), c, (col[0] * power, col[1] * power, col[2] * power))

def dunes(fine):
    n = 1500 if fine else 700; y, x = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, n), indexing='ij'); X, Y = x * 9, y * 9
    X, Y = 0.86 * X + 0.50 * Y, -0.50 * X + 0.86 * Y + 6
    wx = X + 0.9 * (fbm(X * 0.5, Y * 0.5, 3, seed=2) - 0.5); wy = Y + 1.1 * (fbm(X * 0.45 + 7, Y * 0.45, 3, seed=4) - 0.5)
    def dune(px, py, L, seed):        # long gentle windward side, steep face, a crest like a knife
        ph = py / L + 1.1 * (vnoise(px * 0.42 / L, py * 0.12 / L, seed) - 0.5) + 0.35 * vnoise(px * 1.1 / L, py * 0.2 / L, seed + 3); f = ph - np.floor(ph); k = 0.70; up = np.where(f < k, (f / k) ** 1.35, (1 - (f - k) / (1 - k)) ** 1.25); a = 0.45 + 0.75 * vnoise(px * 0.35 / L, np.floor(ph) * 3.7, seed + 9); return up * a
    H = 2.0 * dune(wx, wy, 3.1, 21) * (0.7 + 0.075 * y * 9) + 0.34 * dune(wx + 3, wy, 1.25, 33) * 0.6 + 0.5 * fbm(X * 0.22, Y * 0.22, 2, seed=8); H = blur(H, 2)
    def sand(g):
        p = g.pos(); w = g.noise(0.9, 3, 0.5, p, color=True); q = g.vmath('ADD', p, g.scale(w, 0.34)); xy = g.xyz(q)
        r = g.math('SINE', g.add(g.mul(xy[1], 62.0), g.mul(g.noise(1.7, 3, 0.5, p), 16.0))); r2 = g.math('SINE', g.add(g.mul(xy[1], 118.0), g.mul(g.noise(3.0, 3, 0.5, p), 14.0)))
        up = g.xyz(g('ShaderNodeNewGeometry').outputs['Normal'])[2]; flat = g.step(up, 0.80, 0.94); h = g.add(g.mul(g.add(r, g.mul(r2, 0.35)), g.mul(flat, 0.0055)), g.mul(g.noise(420, 3, 0.7, p), 0.0022))
        c = g.mix(g.noise(2.0, 5, 0.6, p), 0xD39A63, 0xE6B883); c = g.mix(g.step(g.noise(260, 2, 0.6, p), 0.55, 0.75, 0, 0.35), c, 0xA86B3C)
        s = g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.86, Specular_IOR_Level=0.25, Sheen_Weight=0.12, Normal=g.bump(h, 1.0, 1.0)); return aerial(g, s, 34.0, (0.95, 0.60, 0.40), 1.5, 0.75)
    sheet('sand', H, 13, 13, material('sand', sand), at=(0, 5.2, 0)); sky(10, 84, 0.20, dust=2.2, disc=False, extra=lambda g, c: wisps(g, c, 0.35, 2.0, (1, 0.8, 0.66))); sun(10, 84, 5.2, (1, 0.66, 0.38), 0.7)
    z = float(H[:int(n * 0.12), int(n * 0.4):int(n * 0.6)].max()); camera((0, -1.0, z + 0.75), (0.05, 6, z + 0.72), 27); exposure(0.1); return {'spp': 128, 'bounces': 5}

def balloons(fine):
    n = 900 if fine else 560
    H = range_(n, 5, lambda x, y: 0.015 + 0.10 * fbm(x * 4 + 1, y * 4, 7, 0.5, seed=31, ridge=True) ** 1.3 * (0.4 + 0.9 * sstep(0.2, 0.9, y)) + 0.02 * fbm(x * 12, y * 12, 5, seed=9), 200 if fine else 120, rain=0.014, talus=0.7) * 40
    def land(g):
        p = g.pos(); n2 = g.noise(3.2, 8, 0.65, p); up = g.xyz(g('ShaderNodeNewGeometry').outputs['Normal'])[2]; c = g.mix(g.step(n2, 0.38, 0.62), 0x2F3A22, 0x6B6238); c = g.mix(g.step(up, 0.90, 0.78), c, 0x8A6E52); c = g.mix(g.step(g.noise(26, 4, 0.7, p), 0.50, 0.60), c, 0x1C2616)
        return aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.95, Normal=g.bump(g.noise(26, 6, 0.7, p), 0.8, 0.15)), 26.0, (1.0, 0.72, 0.56), 3.0, 0.80)
    sheet('land', H, 40, 40, material('land', land), at=(0, 16, -3.2))
    def balloon(i, pal):
        t = np.linspace(0.0, 1, 60); a = t * math.pi * 0.86; r = np.sin(a) ** 0.92 * (1 - 0.10 * t); zz = np.cos(a); r[-1] = max(r[-1], 0.18); k = 24; th = np.linspace(0, TAU, k * 10, endpoint=False); puff = 1 + 0.032 * np.abs(np.sin(th * k / 2)) ** 0.7
        v = np.stack([r[:, None] * np.cos(th) * puff, r[:, None] * np.sin(th) * puff, np.broadcast_to(zz[:, None] * 1.08, (60, len(th)))], -1).reshape(-1, 3)
        def cloth(g):
            q = g.xyz(g.coord('Object')); an = g.math('MULTIPLY', g.add(g.math('DIVIDE', g.math('ARCTAN2', q[1], q[0]), TAU), 0.5), float(k)); cell = g.math('FLOOR', an); seam = g.step(g.math('ABSOLUTE', g.math('SUBTRACT', g.math('FRACT', an), 0.5)), 0.47, 0.495)
            odd = g.math('MODULO', cell, 2.0); band = g.math('GREATER_THAN', g.math('ABSOLUTE', g.math('SUBTRACT', q[2], pal[4])), pal[5]); c = g.mix(g.mul(odd, 1.0), pal[0], pal[1]); c = g.mix(band, pal[2], c); c = g.mix(g.math('GREATER_THAN', q[2], 0.93), c, pal[3]); hs = g.math('FRACT', g.mul(q[2], 9.0)); c = g.mix(g.mul(g.add(seam, g.step(hs, 0.02, 0.0)), 0.35), c, 0x1A1212)
            d = g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.42, Sheen_Weight=0.2, Normal=g.bump(g.noise(7, 4, 0.55, g.coord('Object')), 0.18, 0.05)); return mixs(g, 0.34, d, g('ShaderNodeBsdfTranslucent', Color=c))
        env = mesh(f'env{i}', v, quads(60, k * 10, True), material(f'cloth{i}', cloth)); rope, wick = pbr(f'rope{i}', 0x2A2320, 0.8), pbr(f'wick{i}', lambda g: g.mix(g.step(g.math('SINE', g.mul(g.xyz(g.coord('Object'))[2], 260.0)), -0.2, 0.4), 0x5B3517, 0x9A6636), 0.75)
        parts = [tube([(0.17 * c, 0.17 * s, -0.95), (0.085 * np.sign(c), 0.085 * np.sign(s), -1.30)], 0.0035, 5) for c, s in [(math.cos(q), math.sin(q)) for q in np.arange(4) * math.pi / 2 + math.pi / 4]]; v2, f2 = join(parts); rp = mesh(f'ropes{i}', v2, f2, rope); bk = box(f'basket{i}', (0.18, 0.18, 0.13), (0, 0, -1.37), wick, bevel=0.012)
        for o in (rp, bk): o.parent = env
        return env
    P = [(0xD7392B, 0xF6E9D2, 0xF2B134, 0xD7392B, 0.05, 0.13), (0x1F5E8C, 0xF4EEE0, 0xE8573A, 0x1F5E8C, 0.1, 0.10), (0xF09A2C, 0xD9412E, 0x7B2440, 0xF6D060, -0.1, 0.12), (0x2E8B7D, 0xF7E6C4, 0xEFA23A, 0x2E8B7D, 0.2, 0.08), (0x7A3E8E, 0xF3C7D0, 0xF4EEE0, 0x7A3E8E, 0.0, 0.12)]
    spots = [(-1.55, 6.2, 1.15, 1.0, 0), (1.75, 9.5, 3.4, 1.0, 1), (0.55, 15, 1.0, 1.0, 2), (-3.4, 19, 5.4, 1.0, 3), (3.9, 21, 1.6, 1.0, 4), (-1.2, 27, 2.2, 1.0, 1), (1.6, 33, 6.4, 1.0, 0), (6.4, 34, 4.4, 1.0, 3), (-6.4, 36, 2.4, 1.0, 2)]
    for i, (x, y, z, s, k) in enumerate(spots): b = balloon(i, P[k]); b.location = (x, y, z); b.scale = (s, s, s); b.rotation_euler = (0, 0, i * 1.3)
    sky(7, 38, 0.16, dust=1.6, disc=False, extra=lambda g, c: wisps(g, c, 0.45, 2.2, (1, 0.84, 0.74))); sun(7, 38, 3.6, (1, 0.68, 0.42), 0.6); camera((0, -2.2, 0.9), (0.1, 12, 3.3), 30); exposure(0.35); return {'spp': 128, 'bounces': 6}

def lanterns(fine):
    t = np.linspace(0, 1, 30); prof = np.stack([0.36 + 0.16 * np.sin(np.minimum(t * 1.25, 1) * math.pi * 0.62), t * 1.25], 1); prof = np.concatenate([prof, [[0.44, 1.30], [0.30, 1.36], [0.001, 1.38]]]); th = np.linspace(0, TAU, 64, endpoint=False)
    def paper(g):
        q = g.coord('Object'); z = g.xyz(q)[2]; f = g.math('DIVIDE', z, 1.3); fib = g.noise(9, 6, 0.65, g.scale(q, (1, 1, 0.5))); ribs = g.step(g.math('ABSOLUTE', g.math('SUBTRACT', g.math('FRACT', g.mul(z, 3.1)), 0.5)), 0.47, 0.5)
        c = g.ramp(f, [(0.0, 0xFFE9A8), (0.22, 0xFFB648), (0.6, 0xF27A1E), (1.0, 0xA63A10)]); p = g.ramp(f, [(0.0, 1.0), (0.25, 0.55), (0.7, 0.20), (1.0, 0.09)]); r = g('ShaderNodeObjectInfo').outputs['Random']
        k = g.mul(g.mul(p, g.add(0.75, g.mul(fib, 0.5))), g.math('SUBTRACT', 1.0, g.mul(ribs, 0.35))); return g('ShaderNodeEmission', Color=c, Strength=g.mul(k, g.add(3.2, g.mul(r, 2.6))))
    m = material('paper', paper); kinds = []
    for i in range(4):
        v, f = lathe(prof, 64); a = np.arctan2(v[:, 1], v[:, 0]); r = 1 + 0.03 * np.sin(a * 4 + i) + 0.018 * np.sin(a * 9 + i * 2 + v[:, 2] * 5); v[:, 0] *= r; v[:, 1] *= r; kinds.append(mesh(f'lan{i}', v, f, m)); 
    rng = np.random.default_rng(12); n = wd(230, 520); y = 9 + 60 * rng.random(n) ** 1.4; x = (rng.random(n) - 0.5) * (y * wd(0.75, 1.85) + 1.5); z = 0.6 + rng.random(n) ** 1.1 * (y * 0.78 + 2.0); keep = ~((np.abs(x / y) < 0.10) & (z / y > 0.25) & (z / y < 0.52) & (y < 20)); keep = keep & ~((x / y > 0.02) & (x / y < 0.76) & (z / y > 0.24) & (z / y < 0.78)) & ~((x / y > -0.68) & (x / y < -0.22) & (z / y > 0.06) & (z / y < 0.60)) if WIDE_() else keep; P = np.stack([x, y, z], 1)[keep]
    P = np.concatenate([P, wd([(-1.55, 6.6, 1.3), (1.75, 8.4, 5.0), (1.5, 9.6, 1.0)], [(-4.6, 6.6, 1.2), (-5.6, 8.4, 4.6), (4.9, 7.4, 1.0), (1.2, 10.5, 1.1)])]); k = len(P); scatter('lanterns', kinds, P, np.stack([rng.normal(0, 0.10, k), rng.normal(0, 0.10, k), rng.random(k) * TAU], 1), 0.62 + 0.2 * rng.random(k), tag=3)
    h = 500; yy, xx = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, h), indexing='ij'); H = (fbm(xx * 5 + 3, yy * 2.5, 7, 0.52, seed=14, ridge=True) * 14 - 2.5) * sstep(0.0, 0.35, yy) - 0.6
    sheet('hills', H, 240, 90, material('hill', lambda g: aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=0x0A0C16, Roughness=1.0), 120.0, (0.10, 0.075, 0.20), 20, 0.75)), at=(0, 118, 0)); water('lake', 150, (0, 60, -0.25), 0x03060F, 0.03, 0.10, 1.6, (1, 2.4, 1))
    def dusk(g):
        d = g('ShaderNodeTexCoord').outputs['Generated']; z = g.xyz(d)[2]; c = g.ramp(g.math('MAXIMUM', z, 0.0), [(0.0, (0.42, 0.16, 0.16)), (0.06, (0.24, 0.10, 0.20)), (0.20, (0.075, 0.055, 0.17)), (0.5, (0.018, 0.024, 0.085)), (1.0, (0.006, 0.009, 0.035))])
        s = g.voro(210, 'F1', d); r = g.voro(210, 'F1', d, 'Color'); st = g.mul(g.step(s, 0.085, 0.0), g.math('POWER', g.xyz(r)[0], 9.0)); return g.mix(1.0, c, g.vec(*(g.mul(st, k) for k in (1.5, 1.7, 2.2))), 'ADD')
    plainworld(dusk, 1.0); area((0, -6, 9), (0, 10, 0), 12, 40, 0x5566AA); camera((0, 0, 1.1), (0, 10, 3.55), 28); exposure(0.0, 'AgX - Medium High Contrast'); return {'spp': 128, 'bounces': 5}
