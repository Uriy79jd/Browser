from lib import *
from s_land import mixs, aerial, water, wisps, range_
from s_grow import blades, leafy, land, soil, together

# ---------- ground ----------
def sampler(H, sx, sy, at=(0, 0, 0)):
    """How high the ground is at any spot."""
    n, m = H.shape
    def f(X, Y):
        u = np.clip((np.asarray(X, float) - at[0] + sx / 2) / sx * (m - 1), 0, m - 1.001); v = np.clip((np.asarray(Y, float) - at[1] + sy / 2) / sy * (n - 1), 0, n - 1.001); i, j = v.astype(int), u.astype(int); a, b = v - i, u - j
        return (H[i, j] * (1 - a) + H[i + 1, j] * a) * (1 - b) + (H[i, j + 1] * (1 - a) + H[i + 1, j + 1] * a) * b + at[2]
    return f
def alpine(name, line=(0.9, 2.2), low=(0x24361A, 0x4A5A28), tree=(0.75, 1.5), fog=(60.0, (0.30, 0.42, 0.66), 4.0, 0.62), stone=(0x3B3A3E, 0x6E6A68)):
    """Rock with snow where it can lie and grass where it's low."""
    def b(g):
        N = g('ShaderNodeNewGeometry').outputs['Normal']; up = g.xyz(N)[2]; p = g.pos(); z = g.xyz(p)[2]; n1 = g.noise(1.6, 8, 0.62, p); n2 = g.noise(9, 8, 0.65, p); strata = g.noise(3.0, 6, 0.6, g.scale(p, (0.9, 0.9, 1.6)))
        s = g.mix(g.step(strata, 0.35, 0.65), *stone); s = g.mix(g.step(n2, 0.4, 0.7, 0, 0.6), s, 0x26262B)
        gr = g.mix(g.step(n2, 0.35, 0.65), *low); green = g.mul(g.step(g.add(z, g.mul(n1, 1.2)), tree[1], tree[0]), g.step(g.add(up, g.mul(n2, 0.3)), 0.72, 0.92)); s = g.mix(green, s, gr)
        cover = g.add(up, g.add(g.mul(g.math('SUBTRACT', n1, 0.5), 0.45), g.mul(g.math('SUBTRACT', n2, 0.5), 0.30))); snow = g.mul(g.step(cover, 0.50, 0.62), g.step(g.add(z, g.mul(n1, 1.6)), *line)); c = g.mix(snow, s, 0xEEF3FA)
        r = g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=g.math('SUBTRACT', 0.9, g.mul(snow, 0.35)), Subsurface_Weight=g.mul(snow, 0.15), Subsurface_Scale=0.02, Normal=g.bump(g.add(n2, g.mul(g.noise(40, 6, 0.7, p), 0.25)), 0.38, 0.06)); return aerial(g, r, *fog)
    return material(name, b)
def boulders(k, rng, mat, seg=44):
    out = []
    for i in range(k):
        t = np.linspace(0, math.pi, seg // 2 + 1); v, f = lathe(np.stack([np.sin(t) + 1e-6, -np.cos(t)], 1), seg); s = rng.integers(0, 999); q = 1 + 0.75 * (fbm(v[:, 0] * 1.1 + v[:, 2] * 0.7 + s, v[:, 1] * 1.1 - v[:, 2] * 0.6, 3, seed=int(s)) - 0.5) + 0.16 * (fbm(v[:, 0] * 5 + v[:, 2] * 3, v[:, 1] * 5 - v[:, 2] * 4 + s, 4, seed=int(s) + 5) - 0.5)
        out.append(mesh(f'bould{i}', v * q[:, None] * np.array([1.15, 0.95, 0.68]), f, mat))
    return out
def tree(name, rng, h, leaf, bark, n=5200, size=0.09, dep=4, spread=0.60, airy=0.055, lift=0.05):
    """A broad tree: a trunk that keeps forking, and leaves around the last twigs."""
    T, tips = [], []
    def br(p, d, l, r, k):
        pts = [np.array(p, float)]; d = np.array(d, float); d /= np.linalg.norm(d)
        for i in range(5): d = d + rng.normal(0, 0.10, 3) + np.array([0, 0, lift]); d /= np.linalg.norm(d); pts.append(pts[-1] + d * l / 5)
        T.append(tube(pts, np.linspace(r, r * 0.62, 6), 10 if k > 2 else 5))
        if k <= 1: tips.extend(pts[2:])
        if k:
            for j in range(3 if k == dep else int(rng.integers(3, 5))): br(pts[-1] if j < 2 else pts[int(rng.integers(3, 5))], d + rng.normal(0, spread, 3), l * (0.62 + 0.18 * rng.random()), r * 0.58, k - 1)
    br((0, 0, -0.03 * h), (0, 0, 1), h / 2.7, h * 0.022, dep); P = np.array(tips)[rng.integers(0, len(tips), n)] + rng.normal(0, airy * h, (n, 3)) * np.array([1, 1, 0.7])
    a = rng.normal(0, 1, (n, 3)); a /= np.linalg.norm(a, axis=1, keepdims=True); b = np.cross(a, rng.normal(0, 1, (n, 3))); b /= np.linalg.norm(b, axis=1, keepdims=True); s = (size * (0.6 + 0.8 * rng.random(n)))[:, None]
    v = np.stack([P - a * s, P + b * s * 0.55, P + a * s, P - b * s * 0.55], 1).reshape(-1, 3); lv = mesh(name, v, np.arange(n * 4).reshape(-1, 4), leaf, tag=2); tr = mesh(name + 't', *join(T), bark, tag=2)
    for o in (lv, tr): o.select_set(True)
    bpy.context.view_layer.objects.active = lv; bpy.ops.object.join(); lv.select_set(False); return lv
def turned(rng, n, tip=0.03): return np.stack([rng.normal(0, tip, n), rng.normal(0, tip, n), rng.random(n) * TAU], 1)
def ferns(rng, k, mat, L0=0.55):
    out = []
    for i in range(k):
        parts = []
        for j in range(11):
            a = j / 11 * TAU + rng.normal(0, 0.2); L = L0 * (0.7 + 0.5 * rng.random()); t = np.linspace(0.05, 1, 26); c = np.stack([np.cos(a) * L * t, np.sin(a) * L * t, L * (0.85 * t - 0.95 * t ** 2.2)], 1); s = np.array([-math.sin(a), math.cos(a), 0]); fw = np.array([math.cos(a), math.sin(a), -0.2]); ll = 0.21 * L0 * np.sin(np.pi * np.clip(t, 0, 0.99) ** 0.7) + 0.004
            for q in (-1, 1): e = c + (s * q + fw * 0.35) * ll[:, None] - np.array([0, 0, 0.25]) * ll[:, None]; w = fw * 0.0095; md = (c + e) / 2; v = np.stack([c - w * 0.6, md - w, e, md + w], 1); parts.append((v.reshape(-1, 3), np.arange(26 * 4).reshape(-1, 4)))
        out.append(mesh(f'fern{i}', *join(parts), mat, tag=2))
    return out

# ---------- sea ----------
def ocean(n, L, wind, angle, high, seed=1, chop=1.0, small=0.12):
    """Waves the way wind makes them: a spectrum, turned into a surface, with the crests pulled sharp. Also says where they break."""
    rng = np.random.default_rng(seed); k = np.fft.fftfreq(n, L / n) * TAU; kx, ky = np.meshgrid(k, k); K = np.hypot(kx, ky); K[0, 0] = 1; Lw = wind * wind / 9.81; c = (kx * math.sin(angle) + ky * math.cos(angle)) / K
    P = np.exp(-1 / (K * Lw) ** 2) / K ** 4 * (np.abs(c) ** 3 + 0.06) * np.exp(-(K * small) ** 2) * np.where(c < 0, 0.2, 1); P[0, 0] = 0; h = (rng.normal(size=(n, n)) + 1j * rng.normal(size=(n, n))) * np.sqrt(P); I = lambda q: np.real(np.fft.ifft2(q)) * n * n
    Z = I(h); s = high / Z.std(); Z = Z * s; Dx, Dy = I(1j * kx / K * h) * s * chop, I(1j * ky / K * h) * s * chop; G = lambda a, ax: (np.roll(a, -1, ax) - np.roll(a, 1, ax)) / (2 * L / n)
    J = (1 + G(Dx, 1)) * (1 + G(Dy, 0)) - G(Dx, 0) * G(Dy, 1); g = (np.arange(n) / n - 0.5) * L; x, y = np.meshgrid(g, g); return x + Dx, y + Dy, Z, J
def sea(n, L, wind, angle, high, mat, tiles=((0, 0),), at=(0, 0, 0), seed=1, chop=1.0, small=0.12):
    X, Y, Z, J = ocean(n, L, wind, angle, high, seed, chop, small); w = lambda a: np.pad(a, ((0, 1), (0, 1)), 'wrap'); X, Y, Z, J = w(X), w(Y), w(Z), w(J); X[:, -1] += L; Y[-1] += L; o = mesh('sea', np.stack([X, Y, Z], -1).reshape(-1, 3), quads(n + 1, n + 1), mat, tag=1, attrs={'fold': J.ravel()}); o.location = at
    for i, j in tiles:
        if (i, j) != (0, 0): q = link(D.objects.new('sea', o.data)); q.pass_index = 1; q.location = (at[0] + i * L, at[1] + j * L, at[2])
    return o
def seawater(deep, lit, high, foam=(0.45, 0.05), fog=None, rough=0.05, fine=14.0, rip=0.30):
    def b(g):
        p = g.pos(); z = g.xyz(p)[2]; J = g.attr('fold'); lace = g.noise(3.2, 7, 0.68, g.vmath('ADD', p, g.scale(g.noise(1.2, 3, 0.5, p, color=True), 0.7))); f = g.mul(g.step(g.add(J, g.mul(lace, 0.9)), foam[0] + 0.45, foam[1] + 0.35), g.step(lace, 0.62, 0.40)); streak = g.mul(g.step(g.noise(2.0, 6, 0.65, g.scale(p, (0.35, 1.6, 1))), 0.60, 0.72), 0.22); f = g.math('MAXIMUM', f, g.mul(streak, g.step(J, 1.1, 0.7)))
        c = g.mix(g.step(z, -high, high * 2.2), deep, lit); nm = g.bump(g.add(g.noise(fine, 5, 0.6, g.scale(p, (1, 1.7, 1))), g.mul(g.noise(fine * 4, 3, 0.6, p), 0.35)), rip, 0.05); s = g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=rough, IOR=1.333, Normal=nm).outputs[0]; s = mixs(g, f, s, g('ShaderNodeBsdfDiffuse', Color=0xDDE6EA)); return aerial(g, s, *fog) if fog else s
    return material('seawater', b)

# ---------- sky ----------
def direction(g): return g('ShaderNodeTexCoord').outputs['Generated']
def deck(g, light=(0.6, -0.4), scale=1.0, cover=(0.36, 0.60), dark=(0.02, 0.024, 0.035), lit=(0.35, 0.38, 0.45), gap=(0.5, 0.55, 0.62), horizon=(0.4, 0.4, 0.42), rise=(0.0, 0.16), depth=9.0, seed=0.0, flat=0.16):
    """A ceiling of cloud seen from below, lit from one side."""
    d = direction(g); x = g.xyz(d); z = g.math('MAXIMUM', x[2], 0.0); q = g.add(z, flat); p = g.scale(g.vec(g.math('DIVIDE', x[0], q), g.math('DIVIDE', x[1], q), seed), scale); w = g.noise(1.1, 4, 0.55, p, color=True); p = g.vmath('ADD', p, g.scale(w, 0.9))
    f = lambda v: g.add(g.mul(g.noise(0.9, 3, 0.5, v), 0.62), g.mul(g.noise(2.6, 9, 0.60, v), 0.42)); a = f(p); b = f(g.vmath('ADD', p, (light[0] * 0.16, light[1] * 0.16, 0))); r = g.math('MULTIPLY_ADD', g.math('SUBTRACT', a, b), depth, 0.42, True); thick = g.step(a, cover[0], cover[1]); c = g.mix(r, dark, lit); c = g.mix(g.step(a, cover[1] + 0.12, cover[1] - 0.04), c, g.mix(0.5, lit, gap)); c = g.mix(thick, gap, c); t = g.add(0.50, g.mul(g.noise(3.4, 9, 0.64, g.vmath('ADD', p, g.scale(w, 0.4))), 1.0)); c = g.vmath('SCALE', c, scale=t); return g.mix(g.step(z, *rise), horizon, c)
def stars(g, base, k=1.0, scale=190, faint=520):
    d = direction(g)
    for s, r, p, m in ((scale, 0.085, 8.0, 1.0), (faint, 0.11, 4.5, 0.32)):
        c = g.xyz(g.voro(s, 'F1', d, 'Color')); v = g.mul(g.step(g.voro(s, 'F1', d), r, r * 0.15), g.math('POWER', c[0], p)); t = g.mix(c[1], (1.0, 0.80, 0.62), (0.68, 0.82, 1.0)); base = g.mix(1.0, base, g.vmath('SCALE', t, scale=g.mul(v, 6.0 * m * k)), 'ADD')
    return base
def milky(g, base, normal, core, k=1.0):
    """Our own galaxy from the side: a band of light, brightest at its heart, with dust in front of it."""
    d = direction(g); n = Vector(normal).normalized(); cc = Vector(core).normalized(); b = g.vmath('DOT_PRODUCT', d, tuple(n)); h = g.vmath('DOT_PRODUCT', d, tuple(cc)); w = g.noise(3.0, 6, 0.6, d); b2 = g.add(b, g.mul(g.math('SUBTRACT', w, 0.5), 0.12)); sq = lambda v, s: g.math('EXPONENT', g.mul(g.math('POWER', g.math('ABSOLUTE', g.math('DIVIDE', v, s)), 2.0), -1.0))
    heart = g.math('POWER', g.math('MAXIMUM', h, 0.0), 5.0); band = g.add(g.mul(sq(b2, 0.20), 0.30), g.mul(sq(b2, 0.085), g.add(0.42, g.mul(heart, 1.5)))); cl = g.noise(6.5, 9, 0.66, d); band = g.mul(band, g.add(0.35, g.mul(g.step(cl, 0.32, 0.72), 1.25)))
    dn = g.noise(5.0, 10, 0.66, g.vmath('ADD', d, g.scale(g.noise(2.6, 4, 0.5, d, color=True), 0.35))); lane = g.mul(sq(g.add(b2, 0.012), 0.075), g.step(dn, 0.44, 0.62)); wisp = g.mul(sq(b2, 0.16), g.step(g.noise(9.0, 9, 0.68, g.vmath('ADD', d, (3, 1, 7))), 0.52, 0.72)); band = g.mul(band, g.math('SUBTRACT', 1.0, g.math('MINIMUM', g.add(g.mul(lane, 0.86), g.mul(wisp, 0.35)), 0.92)))
    c = g.mix(g.math('MINIMUM', g.mul(heart, 1.2), 1.0), (0.42, 0.55, 0.95), (1.0, 0.72, 0.50)); c = g.mix(g.mul(g.step(g.noise(11, 4, 0.6, d), 0.66, 0.78), g.mul(sq(b2, 0.09), 0.7)), c, (1.0, 0.32, 0.46)); base = g.mix(1.0, base, g.vmath('SCALE', c, scale=g.mul(band, k)), 'ADD')
    v = g.xyz(g.voro(900, 'F1', d, 'Color')); dust = g.mul(g.mul(g.step(g.voro(900, 'F1', d), 0.16, 0.02), g.math('POWER', v[0], 2.2)), g.mul(band, 2.4 * k)); return g.mix(1.0, base, g.vmath('SCALE', g.mix(v[1], (1, 0.85, 0.7), (0.75, 0.86, 1)), scale=dust), 'ADD')
def fade(g, stops, k=0.5):
    """A sky that changes with height only."""
    return g.ramp(g.math('POWER', g.math('MAXIMUM', g.xyz(direction(g))[2], 0.0), k), stops)
def halo(g, base, at, col, wide, power=1.0):
    """Light in the air around something bright."""
    a = g.math('ARCCOSINE', g.math('MINIMUM', g.vmath('DOT_PRODUCT', direction(g), tuple(Vector(at).normalized())), 1.0)); return g.mix(1.0, base, g.vmath('SCALE', col, scale=g.mul(g.math('EXPONENT', g.math('DIVIDE', a, -wide)), power)), 'ADD')
def clearlights():
    for o in [o for o in bpy.context.scene.objects if o.type in ('LIGHT', 'CAMERA')]: D.objects.remove(o)

# ---------- firs ----------
def fir(rng, h, snow, needles=1.0):
    """A conifer: whorls of branches that droop, twigs along them, needles along those."""
    trunk = tube(np.stack([0.02 * np.sin(np.linspace(0, 3, 14)), np.zeros(14), np.linspace(0, h, 14)], 1), np.linspace(h * 0.016, 0.004, 14), 8); N, W = [], []; z = h * 0.09
    while z < h * 0.985:
        k = z / h; L = (h * 0.24) * (1 - k) ** 0.82 + 0.05; m = int(7 + 4 * rng.random()); a0 = rng.random() * TAU
        for j in range(m):
            a = a0 + j / m * TAU + rng.normal(0, 0.35); l = L * (0.55 + 0.6 * rng.random()); zj = z + rng.normal(0, 0.028) * h * (1 - k * 0.6); u = np.linspace(0, 1, 9); dr = 0.10 + 0.42 * (1 - k); px = u * l; pz = zj + l * ((0.10 + 0.40 * k + rng.normal(0, 0.10)) * u - dr * (0.8 + 0.5 * rng.random()) * u ** 1.5 + 0.30 * u ** 3 * dr * 2.2); dirx, diry = math.cos(a), math.sin(a); c = np.stack([dirx * px, diry * px, pz], 1); q = max(5, int(l * 120 * needles / math.sqrt(h / 4)))
            for side in (-1, 1):
                t = np.linspace(0.10, 1.0, q) + rng.normal(0, 0.02, q); t = np.clip(t, 0.05, 1); b = np.stack([np.interp(t, u, c[:, i]) for i in range(3)], 1); tl = l * 0.24 * (1.12 - t) ** 0.7 * (0.7 + 0.5 * rng.random(q)) + 0.03; fd = np.array([dirx, diry, 0]) * 0.75 + side * np.array([-diry, dirx, 0]) * 0.72; e = b + fd * tl[:, None] + np.array([0, 0, 1]) * (tl * rng.normal(-0.42, 0.42, q))[:, None]; sidev = np.cross(fd, [0, 0, 1.0]); w = tl * 0.075 + 0.0030 * h / 4
                v = np.stack([b - sidev * (w * 0.35)[:, None], b + sidev * (w * 0.35)[:, None], (b + e) / 2 + sidev * w[:, None], e, (b + e) / 2 - sidev * w[:, None]], 1); v[:, 2:, 2] += 0.02 * tl[:, None]; N.append((v.reshape(-1, 3), (np.arange(q)[:, None] * 5 + np.array([[0, 1, 2, 4]])))); N.append((np.zeros((0, 3)), np.zeros((0, 4), int))); N.append((v[:, [4, 2, 3]].reshape(-1, 3), np.arange(q * 3).reshape(-1, 3)))
                if snow: sv = v.copy(); sv[..., 2] += 0.010 + 0.05 * tl[:, None] * (rng.random(q) ** 0.6)[:, None]; W.append((sv.reshape(-1, 3), np.arange(q)[:, None] * 5 + np.array([[0, 1, 2, 4]]))); W.append((sv[:, [4, 2, 3]].reshape(-1, 3), np.arange(q * 3).reshape(-1, 3)))
        z += (0.055 + 0.030 * (1 - k)) * h * (0.30 + 0.25 * rng.random()) * 0.95
    return trunk, join([x for x in N if len(x[0])]), (join(W) if W else None)
def pines(n, rng, snow, bark, needle, white=None, h=4.0, dense=1.0):
    out = []
    for i in range(n):
        t, l, w = fir(rng, h, snow, dense); a = mesh(f'nd{i}', *l, needle, tag=2); parts = [a, mesh(f'tr{i}', *t, bark, tag=2)] + ([mesh(f'sn{i}', *w, white, tag=2)] if w else [])
        for o in parts: o.select_set(True)
        bpy.context.view_layer.objects.active = a; bpy.ops.object.join(); a.select_set(False); out.append(a)
    return out

