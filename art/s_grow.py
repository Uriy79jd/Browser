from lib import *
from s_land import mixs, aerial, water, wisps, range_

def blades(n, h, spread, wide, lean, rng, seg=5, curl=0.5):
    """A tuft of grass: thin strips that bend under their own weight."""
    a = rng.random(n) * TAU; r = spread * np.sqrt(rng.random(n)); b = np.stack([r * np.cos(a), r * np.sin(a), np.zeros(n)], 1); d = rng.random(n) * TAU; hh = h * (0.55 + 0.6 * rng.random(n)); ln = lean * (0.3 + rng.random(n)); t = np.linspace(0, 1, seg + 1); tw = d + math.pi / 2 + rng.normal(0, 0.5, n)
    c = b[:, None] + np.stack([np.cos(d)[:, None] * ln[:, None] * hh[:, None] * t ** 2, np.sin(d)[:, None] * ln[:, None] * hh[:, None] * t ** 2, hh[:, None] * (t - curl * ln[:, None] * t ** 3 * 0.5)], -1)
    w = wide * (0.7 + 0.6 * rng.random(n))[:, None] * (1 - t ** 1.6) ** 0.8 + 0.0002; s = np.stack([np.cos(tw), np.sin(tw), np.zeros(n)], 1)[:, None] * w[..., None]
    v = np.stack([c - s, c + s], 2).reshape(-1, 3); i = np.arange(n)[:, None] * 2 * (seg + 1) + np.arange(seg)[None] * 2; i = i.ravel(); return v, np.stack([i, i + 1, i + 3, i + 2], 1)
def leafy(name, c1, c2, trans=0.5, rough=0.45, tip=None):
    def b(g):
        r = g('ShaderNodeObjectInfo').outputs['Random']; isl = g('ShaderNodeNewGeometry').outputs['Random Per Island']; c = g.mix(g.add(g.mul(r, 0.5), g.mul(isl, 0.5)), c1, c2)
        if tip: c = g.mix(g.step(g.xyz(g.coord('Object'))[2], *tip[1:]), c, tip[0])
        return mixs(g, trans, g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=rough, Specular_IOR_Level=0.35), g('ShaderNodeBsdfTranslucent', Color=g.mix(1.0, c, (1.25, 1.35, 0.7), 'MULTIPLY')))
    return material(name, b)
def land(name, size, amp, seed, mat, n=300, at=(0, 0, 0), freq=3.0):
    y, x = np.meshgrid(np.linspace(-size / 2, size / 2, n), np.linspace(-size / 2, size / 2, n), indexing='ij'); f = lambda X, Y: amp * (fbm(X * freq / size + 9, Y * freq / size + 9, 4, seed=seed) - 0.5) * 2
    sheet(name, f(x, y), size, size, mat, at=at); return lambda X, Y: f(np.asarray(X, float) - at[0], np.asarray(Y, float) - at[1]) + at[2]
def soil(c1=0x2A2016, c2=0x4A3A26): return pbr('soil', lambda g: g.mix(g.noise(9, 7, 0.65, g.pos()), c1, c2), 0.95, Normal=lambda g: g.bump(g.noise(26, 7, 0.7, g.pos()), 0.8, 0.05))

def together(a, more):
    """Several meshes as one, each keeping its material."""
    import time as _t; v, f, mi, mats, n = [], [], [], [], 0
    for k, o in enumerate([a] + more):
        me = o.data; c = np.zeros(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', c); c = c.reshape(-1, 3); v.append(c)
        for p in me.polygons: f.append([q + n for q in p.vertices]); mi.append(k)
        n += len(c); mats.append(me.materials[0]); D.objects.remove(o)
    me = D.meshes.new('one'); me.from_pydata(np.concatenate(v).tolist(), [], f); [me.materials.append(x) for x in mats]; me.polygons.foreach_set('material_index', np.array(mi, np.int32)); me.update(); return link(D.objects.new('one', me))
def meadow(fine):
    rng = np.random.default_rng(3); gm = leafy('grass', 0x46601F, 0x7E8A36, 0.55, 0.5, (0xB9A24E, 0.32, 0.62)); kinds = [mesh(f'tuft{i}', *blades(70, 0.52, 0.16, 0.0032, 0.75, rng), gm, tag=2) for i in range(6)]; H = land('hill', 60, 0.9, 5, soil(0x1E2210, 0x35381A), at=(0, 24, -0.35))
    n = 20000; y = 0.95 + 34 * rng.random(n) ** 1.9; x = (rng.random(n) - 0.5) * (y * 1.05 + 1.5); P = np.stack([x, y, H(x, y)], 1); scatter('grass', kinds, P, np.stack([rng.normal(0, 0.12, n), rng.normal(0, 0.12, n), rng.random(n) * TAU], 1), 0.65 + 0.75 * rng.random(n) + 0.012 * y, tag=2)
    fl = []
    for k, (pc, cc, np_, L, W) in enumerate([(0xF6F3EA, 0xE8B020, 17, 0.026, 0.0062), (0xD94A2B, 0x2A1410, 5, 0.030, 0.021), (0x7E6AD0, 0xF2D060, 8, 0.020, 0.0085), (0xF2C230, 0x9A5A14, 11, 0.020, 0.0075)]):
        ps = []; h = 0.50 + 0.08 * k
        for j in range(np_): a = j / np_ * TAU; t = np.linspace(0, 1, 6); w = W * np.sin(np.pi * (0.12 + 0.86 * t)) ** 0.7; c = np.stack([np.cos(a) * L * t, np.sin(a) * L * t, h + 0.010 * t * (1.6 - t) * (3 if k == 1 else 1)], 1); s = np.array([-math.sin(a), math.cos(a), 0.15]); v = np.stack([c - s * w[:, None], c + s * w[:, None]], 1).reshape(-1, 3); i = np.arange(5) * 2; ps.append((v, np.stack([i, i + 1, i + 3, i + 2], 1)))
        pv, pf = join(ps); a = mesh(f'pet{k}', pv, pf, leafy(f'petal{k}', pc, pc, 0.45, 0.5), tag=2); st = tube([(0, 0, 0), (0.01, 0, h * 0.5), (0, 0, h)], 0.0022, 6); hd = lathe([(0.001, h + 0.009), (0.007, h + 0.006), (0.008, h), (0.001, h - 0.004)], 12); b = mesh(f'stem{k}', *st, leafy(f'stem{k}', 0x4E6B26, 0x5E7A2E, 0.2), tag=2); c = mesh(f'heart{k}', *hd, pbr(f'heart{k}', cc, 0.8), tag=2)
        fl.append(together(a, [b, c]))
    m = 1900; y = 1.0 + 14 * rng.random(m) ** 1.7; x = (rng.random(m) - 0.5) * (y * 1.0 + 0.8); scatter('flowers', fl, np.stack([x, y, H(x, y) + 0.03], 1), np.stack([rng.normal(0, 0.16, m), rng.normal(0, 0.16, m) - 0.12, rng.random(m) * TAU], 1), 0.75 + 0.6 * rng.random(m), rng.choice(4, m, p=[0.45, 0.18, 0.22, 0.15]), tag=2)
    h = 400; yy, xx = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, h), indexing='ij'); sheet('far', (fbm(xx * 6, yy * 3, 7, 0.5, seed=8) * 9 - 2) * sstep(0, 0.4, yy) - 0.8, 150, 60, material('far', lambda g: aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=0x1E2A1C, Roughness=1.0), 60, (0.62, 0.30, 0.30), 10, 0.8)), at=(0, 82, 0))
    sky(3.5, 16, 0.17, dust=2.0, disc=False, extra=lambda g, c: wisps(g, c, 0.6, 2.4, (1.0, 0.52, 0.42), 2.4)); sun(9, 24, 6.0, (1, 0.62, 0.34), 1.0); sun(38, 205, 1.5, (1, 0.84, 0.72), 25); camera((0, -0.35, 0.80), (0, 5, 1.42), 29, 2.8, 2.1); exposure(0.45); return {'spp': 128, 'bounces': 3}

def lavender(fine):
    rng = np.random.default_rng(6); stem, flo = leafy('lstem', 0x55703A, 0x6E8648, 0.3), leafy('lflo', 0x6E4BC4, 0xB08CF0, 0.45, 0.6); bush = []
    for i in range(5):
        S, F = [], []; n = 95; t = np.linspace(0, math.pi, 5); bv, bf = lathe(np.stack([np.sin(t) * 0.0062 + 1e-5, -np.cos(t) * 0.0085], 1), 6)
        for j in range(n):
            a = rng.random() * TAU; ln = 0.62 * math.sqrt(rng.random()); h = 0.44 + 0.12 * rng.random(); top = np.array([math.cos(a) * ln * h, math.sin(a) * ln * h, h * (1 - ln * ln * 0.35)]); p = [top * u + np.array([0, 0, 0.02 * math.sin(u * 3)]) for u in (0, 0.5, 1.0)]; S.append(tube(p, 0.0016, 4)); ax = top / np.linalg.norm(top)
            for u in np.linspace(0.74, 1.06, 8):
                for q in range(4): b = q * math.pi / 2 + u * 40; off = np.array([math.cos(b), math.sin(b), 0]) * 0.0075 * (1.35 - u * 0.55); F.append((bv * (1.35 - 0.45 * u) + top * u + off, bf))
        a = mesh(f'b{i}', *join(F), flo, tag=2); b = mesh(f's{i}', *join(S), stem, tag=2); lv = mesh(f'lv{i}', *blades(120, 0.30, 0.09, 0.0022, 1.0, rng), stem, tag=2)
        for o in (a, b, lv): o.select_set(True)
        bpy.context.view_layer.objects.active = a; bpy.ops.object.join(); a.select_set(False); bush.append(a)
    H = land('field', 90, 0.5, 9, soil(0x4A3524, 0x7A5C40), at=(0, 38, -0.1), freq=2.0); P, S = [], []
    for r in range(-34, 35):
        y = np.arange(0.35, 62, 0.21 if fine else 0.25); y = y + rng.normal(0, 0.04, len(y)); x = r * 1.02 + 0.51 + rng.normal(0, 0.05, len(y)); k = np.abs(x) < y * 0.58 + 1.6; P.append(np.stack([x[k], y[k], H(x[k], y[k])], 1))
    P = np.concatenate(P); n = len(P); scatter('rows', bush, P, np.stack([rng.normal(0, 0.05, n), rng.normal(0, 0.05, n), rng.random(n) * TAU], 1), 0.95 + 0.35 * rng.random(n), tag=2)
    h = 500; yy, xx = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, h), indexing='ij'); sheet('far', (fbm(xx * 5 + 2, yy * 3, 7, 0.5, seed=18, ridge=True) * 16 - 3) * sstep(0, 0.5, yy) - 1.0, 260, 90, material('far', lambda g: aerial(g, g('ShaderNodeBsdfPrincipled', Base_Color=0x2A3426, Roughness=1.0), 90, (0.66, 0.36, 0.46), 20, 0.85)), at=(0, 130, 0))
    sky(5, -48, 0.17, dust=2.2, disc=False, extra=lambda g, c: wisps(g, c, 0.7, 2.2, (1.0, 0.55, 0.55), 2.3)); sun(13, -62, 7.5, (1, 0.70, 0.46), 1.0); camera((0, -0.6, 1.25), (0, 9, 2.35), 29, 8, 3.5); exposure(0.35); return {'spp': 112, 'bounces': 6}

def spruce(rng, h, snow, needles=1.0):
    """A conifer: whorls of branches that droop, twigs along them, needles along those."""
    trunk = tube(np.stack([0.02 * np.sin(np.linspace(0, 3, 14)), np.zeros(14), np.linspace(0, h, 14)], 1), np.linspace(h * 0.016, 0.004, 14), 8); N, W = [], []; z = h * 0.09
    while z < h * 0.985:
        k = z / h; L = (h * 0.24) * (1 - k) ** 0.82 + 0.05; m = int(7 + 4 * rng.random()); a0 = rng.random() * TAU
        for j in range(m):
            a = a0 + j / m * TAU + rng.normal(0, 0.15); l = L * (0.75 + 0.4 * rng.random()); u = np.linspace(0, 1, 9); dr = 0.10 + 0.42 * (1 - k); px = u * l; pz = z + l * (0.22 * k * u - dr * u ** 1.5 + 0.26 * u ** 3 * dr * 2.2); dirx, diry = math.cos(a), math.sin(a); c = np.stack([dirx * px, diry * px, pz], 1); q = max(5, int(l * 120 * needles / math.sqrt(h / 4)))
            for side in (-1, 1):
                t = np.linspace(0.10, 1.0, q) + rng.normal(0, 0.02, q); t = np.clip(t, 0.05, 1); b = np.stack([np.interp(t, u, c[:, i]) for i in range(3)], 1); tl = l * 0.24 * (1.12 - t) ** 0.7 * (0.7 + 0.5 * rng.random(q)) + 0.03; fd = np.array([dirx, diry, 0]) * 0.75 + side * np.array([-diry, dirx, 0]) * 0.72; e = b + fd * tl[:, None] + np.array([0, 0, -1]) * (tl * 0.34)[:, None]; sidev = np.cross(fd, [0, 0, 1.0]); w = tl * 0.055 + 0.0022 * h / 4
                v = np.stack([b - sidev * (w * 0.35)[:, None], b + sidev * (w * 0.35)[:, None], (b + e) / 2 + sidev * w[:, None], e, (b + e) / 2 - sidev * w[:, None]], 1); v[:, 2:, 2] += 0.02 * tl[:, None]; N.append((v.reshape(-1, 3), (np.arange(q)[:, None] * 5 + np.array([[0, 1, 2, 4]])))); N.append((np.zeros((0, 3)), np.zeros((0, 4), int))); N.append((v[:, [4, 2, 3]].reshape(-1, 3), np.arange(q * 3).reshape(-1, 3)))
                if snow: sv = v.copy(); sv[..., 2] += 0.010 + 0.05 * tl[:, None] * (rng.random(q) ** 0.6)[:, None]; W.append((sv.reshape(-1, 3), np.arange(q)[:, None] * 5 + np.array([[0, 1, 2, 4]]))); W.append((sv[:, [4, 2, 3]].reshape(-1, 3), np.arange(q * 3).reshape(-1, 3)))
        z += (0.055 + 0.030 * (1 - k)) * h * (0.30 + 0.25 * rng.random()) * 1.6
    return trunk, join([x for x in N if len(x[0])]), (join(W) if W else None)
def pines(n, rng, snow, bark, needle, white=None, h=4.0, dense=1.0):
    out = []
    for i in range(n):
        t, l, w = spruce(rng, h, snow, dense); a = mesh(f'nd{i}', *l, needle, tag=2); parts = [a, mesh(f'tr{i}', *t, bark, tag=2)] + ([mesh(f'sn{i}', *w, white, tag=2)] if w else [])
        for o in parts: o.select_set(True)
        bpy.context.view_layer.objects.active = a; bpy.ops.object.join(); a.select_set(False); out.append(a)
    return out

def snowfall(fine):
    rng = np.random.default_rng(8); white = pbr('snow', lambda g: g.mix(g.noise(3, 5, 0.6, g.pos()), 0xE6EDF8, 0xF7FAFF), 0.55, Subsurface_Weight=0.25, Subsurface_Scale=0.04, Subsurface_Radius=(0.5, 0.7, 1.0), Normal=lambda g: g.bump(g.add(g.noise(2.2, 6, 0.55, g.pos()), g.mul(g.noise(90, 4, 0.7, g.pos()), 0.10)), 0.5, 0.12))
    H = land('drifts', 80, 0.9, 12, white, 500, at=(0, 32, -0.5), freq=7.0); T = pines(6, rng, True, pbr('bark', 0x2B211B, 0.95), leafy('needle', 0x16271E, 0x25392A, 0.2, 0.6), white, 4.0, 1.5 if fine else 1.0)
    P = []; 
    while len(P) < 330:
        y = 5.4 + 40 * rng.random() ** 1.25; x = (rng.random() - 0.5) * (y * 1.1 + 3)
        if abs(x + 0.6 * math.sin(y * 0.28)) < 0.62 + y * 0.035: continue
        if all((x - a) ** 2 + (y - b) ** 2 > 0.75 for a, b in P): P.append((x, y))
    P += [(-2.35, 5.2), (2.55, 5.8)]; P = np.array(P); n = len(P); scatter('trees', T, np.stack([P[:, 0], P[:, 1], H(P[:, 0], P[:, 1]) - 0.05], 1), np.stack([rng.normal(0, 0.02, n), rng.normal(0, 0.02, n), rng.random(n) * TAU], 1), 0.62 + 0.75 * rng.random(n), tag=2)
    def dusk(g): d = g.xyz(g('ShaderNodeTexCoord').outputs['Generated'])[2]; c = g.ramp(g.math('MAXIMUM', d, 0), [(0, (0.46, 0.46, 0.66)), (0.12, (0.24, 0.32, 0.60)), (0.4, (0.075, 0.13, 0.34)), (1, (0.02, 0.045, 0.16))]); q = g('ShaderNodeTexCoord').outputs['Generated']; st = g.mul(g.step(g.voro(190, 'F1', q), 0.075, 0.0), g.math('POWER', g.xyz(g.voro(190, 'F1', q, 'Color'))[0], 8.0)); return g.mix(1.0, c, g.vec(st, st, st), 'ADD')
    plainworld(dusk, 1.35); sun(18, -150, 0.75, (0.62, 0.74, 1.0), 3.0); haze(0.030, (0.75, 0.82, 1.0), 0.3, (100, 90, 14), (0, 40, 5), 2.2); b = ball('lamp', 0.055, (0.55, 7.5, 0.62), glow('lamp', 0xFFB860, 90), tag=3); l = D.lights.new('warm', 'POINT'); l.energy = 26; l.color = (1, 0.62, 0.28); l.shadow_soft_size = 0.1; link(D.objects.new('warm', l)).location = (0.55, 7.35, 0.66); box('post', (0.035, 0.035, 0.9), (0.62, 7.55, 0.15), D.materials['bark'])
    fl = [ball('flake', 0.006, (0, 0, 0), white, seg=8)]; m = 2600; y = 0.6 + 12 * rng.random(m); scatter('flakes', fl, np.stack([(rng.random(m) - 0.5) * (y * 0.8 + 0.3), y, rng.random(m) * (y * 0.85 + 0.5) - 0.1], 1), scale=0.5 + rng.random(m)); camera((0, 0, 0.85), (0.05, 8, 2.15), 28, 4.0, 6.0); exposure(0.75); return {'spp': 128, 'bounces': 6}

def grove(fine):
    rng = np.random.default_rng(10); bk = pbr('bark', lambda g: g.mix(g.step(g.noise(3.0, 8, 0.65, g.scale(g.coord('Object'), (7, 7, 0.9))), 0.35, 0.68), 0x1C1510, 0x6A5644), 0.95, Normal=lambda g: g.bump(g.noise(3.0, 8, 0.7, g.scale(g.coord('Object'), (8, 8, 0.8))), 1.0, 0.09)); moss = lambda g: g.mix(g.noise(7, 6, 0.65, g.pos()), 0x1B2A10, 0x55702A)
    H = land('floor', 60, 0.8, 15, pbr('moss', moss, 0.95, Normal=lambda g: g.bump(g.noise(30, 7, 0.7, g.pos()), 1.0, 0.08)), 400, at=(0, 24, -0.4), freq=6); TR = []
    for i in range(6):
        z = np.linspace(-0.3, 15, 60); r = 0.24 * (1 + 1.1 * np.exp(-np.maximum(z, 0) * 2.6)) * (1 - z * 0.022); p = np.stack([0.18 * np.sin(z * 0.35 + i), 0.14 * np.sin(z * 0.27 + 2 * i), z], 1); th = np.linspace(0, TAU, 40, endpoint=False); f = 0.10 * np.sin(th * 5 + i)[None] * np.exp(-np.maximum(z, 0) * 1.6)[:, None] + 0.05 * np.sin(th * 3 + i * 2 + z[:, None] * 0.5); TR.append(mesh(f'trunk{i}', *tube(p, r, 40, rough=f), bk))
    P = [(-1.55, 3.6), (1.65, 4.6)]
    while len(P) < 95:
        y = 4.5 + 34 * rng.random(); x = (rng.random() - 0.5) * (y * 0.95 + 3)
        if abs(x - 0.1) > 0.55 + 0.02 * y and all((x - a) ** 2 + (y - b) ** 2 > 1.5 for a, b in P): P.append((x, y))
    P = np.array(P); n = len(P); scatter('trunks', TR, np.stack([P[:, 0], P[:, 1], H(P[:, 0], P[:, 1])], 1), np.stack([rng.normal(0, 0.03, n), rng.normal(0, 0.03, n), rng.random(n) * TAU], 1), 0.6 + 0.7 * rng.random(n))
    fm = leafy('fern', 0x2E5A1C, 0x6E9A34, 0.55, 0.45); FE = []
    for i in range(4):       # ferns
        parts = []
        for j in range(11):
            a = j / 11 * TAU + rng.normal(0, 0.2); L = 0.55 * (0.7 + 0.5 * rng.random()); t = np.linspace(0.05, 1, 24); c = np.stack([np.cos(a) * L * t, np.sin(a) * L * t, L * (0.85 * t - 0.95 * t ** 2.2)], 1); s = np.array([-math.sin(a), math.cos(a), 0]); fw = np.array([math.cos(a), math.sin(a), -0.2]); ll = 0.115 * np.sin(np.pi * np.clip(t, 0, 0.99) ** 0.7) + 0.004
            for q in (-1, 1): e = c + (s * q + fw * 0.35) * ll[:, None] - np.array([0, 0, 0.25]) * ll[:, None]; w = fw * 0.0095; md = (c + e) / 2; v = np.stack([c - w * 0.6, md - w, e, md + w], 1); parts.append((v.reshape(-1, 3), np.arange(24 * 4).reshape(-1, 4)))
        FE.append(mesh(f'fern{i}', *join(parts), fm, tag=2))
    n = 2600; y = 0.8 + 30 * rng.random(n) ** 1.6; x = (rng.random(n) - 0.5) * (y * 1.0 + 1.5); k = np.abs(x - 0.25 * np.sin(y * 0.5)) > 0.22; x, y = x[k], y[k]; n = len(x); scatter('ferns', FE, np.stack([x, y, H(x, y)], 1), np.stack([rng.normal(0, 0.1, n), rng.normal(0, 0.1, n), rng.random(n) * TAU], 1), 0.6 + 0.8 * rng.random(n), tag=2)
    TU = [mesh(f'gt{i}', *blades(50, 0.16, 0.12, 0.002, 0.8, rng), fm, tag=2) for i in range(3)]; n = 16000; y = 0.5 + 24 * rng.random(n) ** 1.8; x = (rng.random(n) - 0.5) * (y * 1.0 + 1.2); scatter('under', TU, np.stack([x, y, H(x, y)], 1), np.stack([np.zeros(n), np.zeros(n), rng.random(n) * TAU], 1), 0.6 + rng.random(n), tag=2)
    lf = [mesh('leaf', [(0, 0, 0), (0.05, 0.035, 0.01), (0.13, 0, 0), (0.05, -0.035, 0.01)], [(0, 1, 2, 3)], leafy('canopy', 0x4E7A22, 0x9CC044, 0.65, 0.4), tag=2)]; n = 90000 if fine else 60000; cl = np.stack([(rng.random(420) - 0.5) * 34, 1 + rng.random(420) * 38, 5.6 + 5 * rng.random(420)], 1); c = cl[rng.integers(0, 420, n)] + rng.normal(0, 0.62, (n, 3)) * np.array([1.3, 1.3, 0.55]); scatter('leaves', lf, c, rng.random((n, 3)) * TAU, 0.8 + 0.9 * rng.random(n), tag=2)
    sky(34, 14, 0.10, dust=2, disc=False); sun(36, 13, 16.0, (1, 0.90, 0.66), 0.5); haze(0.020, (0.92, 1.0, 0.84), 0.62, (60, 46, 13), (0, 20, 6)); camera((0, 0, 0.95), (0.05, 8, 2.5), 26, 5.6, 5); exposure(0.05); return {'spp': 160, 'bounces': 5}

def bamboo(fine):
    rng = np.random.default_rng(13)
    def skin(g):
        z = g.xyz(g.coord('Object'))[2]; r = g('ShaderNodeObjectInfo').outputs['Random']; f = g.math('FRACT', g.math('DIVIDE', z, 0.42)); nd = g.math('MINIMUM', f, g.math('SUBTRACT', 1.0, f)); c = g.mix(r, 0x5E8A2C, 0x9AAE4A); c = g.mix(g.step(g.noise(4, 5, 0.6, g.scale(g.coord('Object'), (9, 9, 0.7))), 0.45, 0.7, 0, 0.6), c, 0xB7B26A); c = g.mix(g.step(nd, 0.075, 0.02), c, 0xE2E6CE); c = g.mix(g.step(nd, 0.014, 0.004), c, 0x4A3B20); return g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.32, Coat_Weight=0.25, Coat_Roughness=0.2, Normal=g.bump(g.noise(5, 4, 0.6, g.scale(g.coord('Object'), (60, 60, 1))), 0.12, 0.01))
    sk = material('culm', skin); C_ = []
    for i in range(5):
        z = np.linspace(-0.2, 13, 640); f = (z / 0.42) % 1; nd = np.minimum(f, 1 - f); r = 0.062 * (1 - z * 0.028) * (1 + 0.13 * np.exp(-(nd / 0.022) ** 2) - 0.07 * np.exp(-((f - 0.06) / 0.03) ** 2)); C_.append(mesh(f'culm{i}', *tube(np.stack([0.16 * np.sin(z * 0.22 + i), 0.12 * np.sin(z * 0.19 + 2 * i), z], 1), r, 24), sk))
    P = [(-0.78, 2.3), (0.86, 2.7), (-1.35, 3.4)]
    while len(P) < 260:
        y = 3.2 + 22 * rng.random() ** 1.1; x = (rng.random() - 0.5) * (y * 0.95 + 1.6)
        if abs(x) > 0.34 + 0.015 * y and all((x - a) ** 2 + (y - b) ** 2 > 0.10 for a, b in P): P.append((x, y))
    P = np.array(P); n = len(P); scatter('culms', C_, np.stack([P[:, 0], P[:, 1], np.zeros(n) - 0.1], 1), np.stack([rng.normal(0, 0.035, n), rng.normal(0, 0.035, n), rng.random(n) * TAU], 1), 0.75 + 0.55 * rng.random(n))
    t = np.linspace(0, 1, 8); L = 0.17; w = 0.0125 * np.sin(np.pi * t ** 0.6) ** 0.9 + 0.0003; c = np.stack([L * t, 0 * t, -0.06 * t ** 2], 1); v = np.stack([c + np.stack([0 * t, -w, 0.004 * t], 1), c + np.stack([0 * t, w, 0.004 * t], 1)], 1).reshape(-1, 3); i = np.arange(7) * 2; one = (v, np.stack([i, i + 1, i + 3, i + 2], 1)); lm = leafy('bleaf', 0x5C8C24, 0xA6C44E, 0.6, 0.35); SP = []
    for k in range(5):
        ps = [tube([(0, 0, 0), (0.2, 0, 0.02), (0.42, 0, -0.06)], 0.0025, 4)]
        for j in range(13): R = np.array(Euler((rng.normal(0, 0.6), rng.normal(0.35, 0.4), rng.normal(0, 0.75))).to_matrix()); u = rng.random(); ps.append(((one[0] * (0.7 + 0.6 * rng.random())) @ R.T + np.array([0.42 * u, 0, 0.02 - 0.08 * u * u]), one[1]))
        SP.append(mesh(f'spray{k}', *join(ps), lm, tag=2))
    n = 5200 if fine else 3800; q = rng.integers(0, len(P), n); z = 1.3 + 7 * rng.random(n) ** 0.75; k = ~((np.abs(P[q, 0]) < 0.8) & (P[q, 1] < 5) & (z < 2.6)); q, z = q[k], z[k]; n = len(q); scatter('sprays', SP, np.stack([P[q, 0], P[q, 1], z], 1), np.stack([rng.normal(0, 0.3, n), rng.normal(0, 0.3, n), rng.random(n) * TAU], 1), 0.8 + 0.8 * rng.random(n), tag=2)
    land('litter', 40, 0.12, 3, pbr('litter', lambda g: g.mix(g.voro(26, 'F1', g.pos(), 'Color'), 0x4A4220, 0x8A7A3E), 0.9, Normal=lambda g: g.bump(g.voro(30, 'F1', g.pos()), 0.8, 0.05)), at=(0, 14, 0)); sky(38, 10, 0.17, dust=2, disc=False); sun(40, 8, 9.0, (1, 0.94, 0.74), 0.6); haze(0.050, (0.94, 1.0, 0.86), 0.6, (50, 32, 12), (0, 15, 5.5)); camera((0, 0, 1.25), (0, 6, 2.5), 27, 4.0, 3.2); exposure(0.55); return {'spp': 144, 'bounces': 6}

def blossom(fine):
    rng = np.random.default_rng(16); ps = []; st = []
    for j in range(5):
        a = j / 5 * TAU; t = np.linspace(0, 1, 9); s = np.linspace(-1, 1, 7); w = 0.0105 * np.sin(np.pi * np.clip(t * 0.80 + 0.10, 0, 1)) ** 0.8; r = 0.0195 * t[:, None] * (1 - 0.12 * np.exp(-(s[None] / 0.22) ** 2) * (t[:, None] > 0.9)); z = 0.0075 * np.sin(t[:, None] * 2.3) + 0.0035 * s[None] ** 2 * t[:, None] + 0.0008 * np.sin(s[None] * 6 + j * 2) * t[:, None]; y = s[None] * w[:, None]; x = r; v = np.stack([x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), z], -1).reshape(-1, 3); ps.append((v, quads(9, 7)))
    for j in range(20): a = rng.random() * TAU; l = 0.0095 * (0.6 + 0.5 * rng.random()); o = 0.45 + 0.35 * rng.random(); st.append(tube([(0, 0, 0.001), (math.cos(a) * l * o * 0.6, math.sin(a) * l * o * 0.6, l * 0.6), (math.cos(a) * l * o, math.sin(a) * l * o, l)], [0.00022, 0.0002, 0.0006], 5))
    pm = material('petal', lambda g: mixs(g, 0.42, g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g.step(g.vmath('LENGTH', g.coord('Object')), 0.002, 0.016), 0xE0608C, g.mix(g('ShaderNodeObjectInfo').outputs['Random'], 0xF9D3DF, 0xFDEBF1)), Roughness=0.55, Subsurface_Weight=0.2, Subsurface_Scale=0.004), g('ShaderNodeBsdfTranslucent', Color=0xFAC4D6))); a = mesh('bl', *join(ps), pm, tag=2); b = mesh('sta', *join(st), pbr('stamen', 0xE8B24A, 0.6), tag=2)
    for o in (a, b): o.select_set(True)
    bpy.context.view_layer.objects.active = a; bpy.ops.object.join(); a.select_set(False); bark = pbr('bark', lambda g: g.mix(g.noise(9, 6, 0.6, g.scale(g.pos(), (6, 6, 6))), 0x2E1F1C, 0x6B4E46), 0.8, Normal=lambda g: g.bump(g.noise(60, 6, 0.7, g.pos()), 0.7, 0.004)); tubes, F, Rt = [], [], []
    def branch(p, d, l, r, depth):
        n = 14; pts = [np.array(p, float)]; d = np.array(d, float); d /= np.linalg.norm(d)
        for i in range(n): d = d + rng.normal(0, 0.10, 3) + np.array([0, 0, 0.018]); d /= np.linalg.norm(d); pts.append(pts[-1] + d * l / n)
        tubes.append(tube(pts, np.linspace(r, r * 0.45, n + 1) * (1 + 0.10 * rng.random(n + 1)), 10))
        for i in range(2, n + 1):
            if depth > 0 and rng.random() < (0.5 if depth > 1 else 0.36): s = d * 0.6 + rng.normal(0, 0.65, 3); branch(pts[i], s, l * (0.40 + 0.2 * rng.random()), r * 0.45, depth - 1)
            if r < 0.0075 and rng.random() < 0.62:
                for q in range(int(rng.integers(2, 6))): o = rng.normal(0, 1, 3); o /= np.linalg.norm(o); F.append(pts[i] + o * (0.012 + 0.014 * rng.random())); Rt.append(Vector(o).to_track_quat('Z', 'Y').to_euler())
    S_ = wd(0, 0.30); branch((0.42 + S_, 0.95, 0.42 if S_ else 0.52), (-1, -0.02, -0.18), 0.80 + S_, 0.0115, 2); branch((0.44 + S_, 1.05, wd(0.66, 0.50)), (-0.9, -0.05, 0.10), 0.62 + S_, 0.009, 2); branch((-0.42 - S_, 1.0, -0.40), (0.95, 0.0, 0.10), 0.55 + S_ * 0.8, 0.009, 2); branch((0.40 + S_, 1.3, -0.30), (-0.8, 0.05, -0.1), 0.34 + S_ * 0.5, 0.007, 1); S_ and branch((-0.74, 1.1, 0.34), (0.8, 0.0, 0.05), 0.36, 0.007, 1)
    mesh('wood', *join(tubes), bark, tag=2); F = np.array(F); scatter('flowers', [a], F, np.array([list(e) for e in Rt]) + np.stack([np.zeros(len(F)), np.zeros(len(F)), rng.random(len(F)) * TAU], 1), 0.85 + 0.4 * rng.random(len(F)), tag=2); print('blossoms', len(F))
    bk = [ball('bk', 0.03, (0, 0, 0), material('bk', lambda g: g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g('ShaderNodeObjectInfo').outputs['Random'], 0xF6B8CB, 0xFFF3F6), Roughness=0.6, Subsurface_Weight=0.2, Subsurface_Scale=0.02)), seg=12)]; n = wd(1500, 3600); M_ = wd(26, 62); y = 2.6 + 3.5 * rng.random(n); cl = rng.integers(0, M_, n); cx = (rng.random(M_) - 0.5) * wd(3.0, 7.6); cz = (rng.random(M_) - 0.62) * 4.6; scatter('far', bk, np.stack([cx[cl] + rng.normal(0, 0.26, n), y, cz[cl] + rng.normal(0, 0.22, n)], 1), scale=0.4 + rng.random(n))
    plainworld(lambda g: g.ramp(g.add(g.mul(g.xyz(g('ShaderNodeTexCoord').outputs['Generated'])[2], 0.5), 0.5), [(0.0, (0.55, 0.42, 0.44)), (0.42, (0.86, 0.72, 0.74)), (0.50, (0.80, 0.80, 0.86)), (0.62, (0.46, 0.62, 0.86)), (1, (0.22, 0.42, 0.80))]), 0.85); sun(40, 140, 3.0, (1, 0.93, 0.84), 1.0); area((-1.2, 2.4, 1.2), (0, 1, 0), 0.8, 14, 0xFFF0E4); camera((0, 0, 0), (0, 1, 0.045), 40, 2.0, 0.98); exposure(0.55, 'AgX - Base Contrast'); return {'spp': 128, 'bounces': 8}

def maple(fine):
    rng = np.random.default_rng(18); tips = [(-90 + 0, 0.20), (-52, 0.62), (-20, 0.34), (0 + 8, 0.92), (24, 0.42), (42, 0.86), (66, 0.46), (90, 1.12), (114, 0.46), (138, 0.86), (156, 0.42), (172, 0.92), (200, 0.34), (232, 0.62)]; A = [math.radians(a) for a, _ in tips]; R = [r for _, r in tips]; out = []
    for i in range(len(A)):
        a0, r0 = A[i], R[i]; a1, r1 = (A[(i + 1) % len(A)] + (TAU if i == len(A) - 1 else 0)), R[(i + 1) % len(A)]
        for u in np.linspace(0, 1, 12, endpoint=False): r = r0 + (r1 - r0) * u; r = r * (1 - 0.10 * math.sin(math.pi * u)); r += 0.035 * abs(math.sin(u * 3 * math.pi)) * min(r0, r1); a = a0 + (a1 - a0) * u; out.append((math.cos(a) * r, math.sin(a) * r))
    O = np.array(out) * 0.036; K = 6; LV = []
    def vein(g):
        q = g.xyz(g.coord('Object')); an = g.math('ARCTAN2', q[1], q[0]); rr = g.vmath('LENGTH', g.coord('Object')); l = None
        for a in (8, 42, 90, 138, 172): d = g.mul(rr, g.math('SINE', g.math('ABSOLUTE', g.math('SUBTRACT', an, math.radians(a))))); d = g.step(d, 0.0008, 0.0002); l = d if l is None else g.math('MAXIMUM', l, d)
        return l
    def lm(g):
        r = g('ShaderNodeObjectInfo').outputs['Random']; c = g.ramp(r, [(0.0, 0xB3200E), (0.3, 0xDE4A12), (0.6, 0xF0821C), (0.85, 0xF5B42C), (1.0, 0xC8C03A)]); c = g.mix(g.step(g.noise(70, 5, 0.6, g.coord('Object')), 0.48, 0.72, 0, 0.55), c, 0x9E3A10); v = vein(g); c2 = g.mix(g.mul(v, 0.7), c, 0x6E2408); return mixs(g, 0.58, g('ShaderNodeBsdfPrincipled', Base_Color=c2, Roughness=0.42, Normal=g.bump(g.add(g.mul(v, -1.0), g.mul(g.noise(120, 4, 0.6, g.coord('Object')), 0.3)), 0.4, 0.001)), g('ShaderNodeBsdfTranslucent', Color=g.mix(1.0, c2, (1.4, 1.2, 0.8), 'MULTIPLY')))
    mt = material('leaf', lm)
    for k in range(4):
        rings = [O * f for f in np.linspace(0.02, 1, K)]; v = np.concatenate([np.stack([r[:, 0], r[:, 1], 0.010 * np.sin(r[:, 0] * 60 + k) * np.hypot(r[:, 0], r[:, 1]) * 14 + (0.12 + 0.12 * k) * np.hypot(r[:, 0], r[:, 1]) ** 2 * 26 * (-1) ** k * 0.4], 1) for r in rings]); s = mesh(f'mp{k}', v, quads(K, len(O), True), mt, tag=2); p = mesh(f'pt{k}', *tube([(0, 0, 0), (0.002, -0.022, 0.002), (0, -0.046, -0.004)], 0.0005, 5), pbr(f'pt{k}', 0x8A2A14, 0.6), tag=2)
        for o in (s, p): o.select_set(True)
        bpy.context.view_layer.objects.active = s; bpy.ops.object.join(); s.select_set(False); LV.append(s)
    bark = pbr('bark', lambda g: g.mix(g.noise(60, 6, 0.6, g.pos()), 0x1E1511, 0x54423A), 0.9, Normal=lambda g: g.bump(g.noise(90, 6, 0.7, g.pos()), 0.8, 0.003)); tb, P, E = [], [], []
    def branch(p, d, l, r, dep):
        n = 12; pts = [np.array(p, float)]; d = np.array(d, float); d /= np.linalg.norm(d)
        for i in range(n): d = d + rng.normal(0, 0.09, 3) + np.array([0, 0, -0.022]); d /= np.linalg.norm(d); pts.append(pts[-1] + d * l / n)
        tb.append(tube(pts, np.linspace(r, r * 0.4, n + 1), 8))
        for i in range(2, n + 1):
            if dep and rng.random() < 0.5: branch(pts[i], d + rng.normal(0, 0.6, 3), l * 0.42, r * 0.5, dep - 1)
            if r < 0.006 and rng.random() < 0.8:
                for q in range(int(rng.integers(1, 4))): P.append(pts[i] + rng.normal(0, 0.016, 3) - np.array([0, 0, 0.03])); E.append((math.pi / 2 + rng.normal(0.1, 0.55), rng.normal(0, 0.5), math.pi + rng.normal(0, 0.9)))
    S_ = wd(0, 0.28); branch((0.40 + S_, 0.95, wd(0.62, 0.50)), (-1, 0.0, wd(-0.12, 0.0)), 0.95 + S_, 0.010, 2); branch((-0.42 - S_, 1.1, 0.56), (0.9, 0.0, -0.05), 0.5 + S_, 0.007, 2); branch((0.45 + S_, 1.2, -0.22), (-0.9, 0, -0.18), 0.5 + S_ * 0.6, 0.007, 2); branch((-0.45 - S_, 0.9, -0.42), (0.9, 0.05, 0.0), 0.42 + S_ * 0.6, 0.007, 2); mesh('wood', *join(tb), bark, tag=2)
    n = wd(40, 86); P += list(np.stack([(rng.random(n) - 0.5) * wd(0.9, 2.0), 0.7 + 1.1 * rng.random(n), (rng.random(n) - 0.5) * 1.6], 1)); E += [tuple(x) for x in rng.random((n, 3)) * TAU]; n = len(P); scatter('leaves', LV, np.array(P), np.array(E), 0.8 + 0.5 * rng.random(n), tag=2); print('leaves', n)
    bk = [ball('bk', 0.05, (0, 0, 0), material('bk', lambda g: g('ShaderNodeEmission', Color=g.ramp(g('ShaderNodeObjectInfo').outputs['Random'], [(0, 0xB04A14), (0.4, 0xE8902A), (0.75, 0xF7C95A), (1, 0xFFF0C0)]), Strength=g.add(0.35, g.mul(g.math('POWER', g('ShaderNodeObjectInfo').outputs['Random'], 9.0), 2.4)))), seg=10)]; n = wd(1100, 2600); y = 4.0 + 7 * rng.random(n); scatter('far', bk, np.stack([(rng.random(n) - 0.5) * y * wd(0.75, 1.9), y, (rng.random(n) - 0.42) * y * 1.3], 1), scale=0.7 + 2.6 * rng.random(n) ** 1.6)
    plainworld(lambda g: g.ramp(g.add(g.mul(g.xyz(g('ShaderNodeTexCoord').outputs['Generated'])[2], 0.5), 0.5), [(0.0, 0x3E1B0C), (0.40, 0x8A4A1C), (0.6, 0xD98A34), (0.8, 0xF2C478), (1, 0xFCE8BC)]), 0.9); area((0.5, 2.6, 1.6), (0, 1, 0), 0.9, 60, 0xFFD79A); area((-0.8, -0.4, 0.6), (0, 1, 0), 0.8, 5, 0xFFE8D0); camera((0, 0, 0), (0, 1, 0), 40, 1.1, 1.0); exposure(0.1); return {'spp': 128, 'bounces': 8}
