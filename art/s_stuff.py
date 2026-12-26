from lib import *
from s_land import mixs, aerial, water, wisps

def table(sx=1.0, sy=2.18, n=1200):
    m = int(n * sx / sy); y, x = np.meshgrid(np.linspace(-sy / 2, sy / 2, n), np.linspace(-sx / 2, sx / 2, m), indexing='ij'); return x, y
def above(tilt=0.0, height=3.0, fill=2.0): camera((0, -tilt * height, height), (0, 0, 0), 36 * height / fill * math.sqrt(1 + tilt * tilt), roll=0)

def drape(seed, along, amp=0.16, fine=True, n=None):
    """Cloth that was let fall: long soft folds that split, pinch and run together."""
    x, y = table(wd(1.25, 3.4), 2.5, n or (wd(1500, 1300) if fine else 700)); a = along; u, v = x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)
    w = 0.42 * (fbm(u * 0.9 + 4, v * 0.8, 3, seed=seed) - 0.5) + 0.12 * (fbm(u * 2.6, v * 2.0 + 3, 3, seed=seed + 1) - 0.5); s = v + w
    def fold(k, sd): p = s * k + 0.9 * (vnoise(u * 0.7, s * k * 0.3, sd) - 0.5); f = vnoise(p, u * 0.55, sd + 5); return 1 - np.sqrt((2 * f - 1) ** 2 + 0.006)
    h = 0.62 * fold(3.2, seed + 20) + 0.30 * fold(6.7, seed + 40) + 0.10 * fold(13, seed + 60); return x, y, blur(h, 3) * amp
def cloth(name, seed, along, cols, amp, sheen, rough, fine, spec=0.5, weave=0.10, metal=0.0, tint=(1, 1, 1), lights=None):
    x, y, h = drape(seed, along, amp, fine)
    def b(g):
        p = g.xyz(g.pos()); f = g.add(g.add(g.mul(p[1], 0.42), 0.5), g.mul(g.math('SUBTRACT', g.noise(1.1, 3, 0.5, g.pos()), 0.5), 0.5)); c = g.ramp(f, cols)
        th = g.add(g.math('SINE', g.mul(p[0], 2600.0)), g.math('SINE', g.mul(p[1], 2600.0)))
        return g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=rough, Specular_IOR_Level=spec, Metallic=metal, Anisotropic=0.35, Sheen_Weight=sheen, Sheen_Roughness=0.35, Sheen_Tint=tint, Normal=g.bump(g.add(th, g.mul(g.noise(900, 2, 0.6), 1.2)), weave, 0.0006))
    sheet(name, h, wd(1.25, 3.4), 2.5, material(name, b)); return h

def blush(fine):
    cloth('satin', 3, 0.62, [(0.05, 0xF2A9B4), (0.4, 0xF3BFC9), (0.7, 0xCFC0E6), (1.0, 0xA9BCEB)], 0.34, 0.25, 0.30, fine, tint=(1, 0.9, 0.95)); plainworld((0.85, 0.86, 0.95), 0.45); area((-1.6, 1.6, 1.7), (0, 0, 0), 1.2, 34, 0xFFF0E8); area((2.0, -1.0, 1.2), (0, 0, 0), 0.8, 9, 0xCFD8FF); above(0.18, 4, 2.02); exposure(0.85, 'AgX - Medium High Contrast'); return {'spp': 96}
def plum(fine):
    cloth('velvet', 8, 0.85, [(0.0, 0x2A1440), (0.5, 0x4C1746), (1.0, 0x6A1E4A)], 0.36, 1.0, 0.75, fine, 0.2, 0.3, tint=(1.0, 0.45, 0.72)); plainworld((0.25, 0.18, 0.32), 0.25); area((-1.8, 1.5, 1.4), (0, 0, 0), 0.8, 46, 0xFFC4B0); area((1.9, -0.6, 0.8), (0, 0, 0), 0.5, 16, 0xA080FF); above(0.18, 4, 2.02); exposure(0.25); return {'spp': 128}
def ink(fine):
    cloth('silk', 14, 0.45, [(0.0, 0x05060A), (0.6, 0x090B14), (1.0, 0x0D0F1E)], 0.30, 0.0, 0.26, fine, 0.6, 0.06); plainworld((0.10, 0.12, 0.2), 0.12); area((-1.9, 1.9, 1.2), (0, 0, 0), 0.9, 34, 0xBFCBFF); area((1.9, -1.6, 0.7), (0, 0, 0), 0.5, 9, 0x7F6BE0); above(0.18, 4, 2.02); exposure(0.7); return {'spp': 128}

def marble(fine):
    def b(g):
        p = g.scale(g.pos(), 1.0); w = g.noise(1.5, 6, 0.55, p, color=True); q = g.vmath('ADD', p, g.scale(w, 0.85)); w2 = g.noise(5, 5, 0.55, p, color=True); q2 = g.vmath('ADD', q, g.scale(w2, 0.10))
        def vein(s, wide, off, base=q2): v = g.math('ABSOLUTE', g.math('SUBTRACT', g.noise(s, 4, 0.5, g.vmath('ADD', base, (off, off * 0.7, off * 0.3))), 0.5)); return g.step(v, wide, 0.0)
        cloud = g.noise(1.6, 8, 0.6, q); c = g.mix(g.step(cloud, 0.42, 0.72), 0xF4F2EF, 0xC9C9CC); c = g.mix(g.mul(vein(1.5, 0.075, 0), 0.42), c, 0x9A9BA0); c = g.mix(g.mul(vein(1.5, 0.014, 0), 0.85), c, 0x54565C); c = g.mix(g.mul(vein(4.2, 0.012, 3), 0.30), c, 0x85868B)
        gold = g.mul(vein(0.95, 0.0115, 11), g.step(g.noise(2.2, 3, 0.5, p), 0.44, 0.52)); c = g.mix(gold, c, 0xC58A35)
        return g('ShaderNodeBsdfPrincipled', Base_Color=c, Metallic=gold, Roughness=g.add(0.16, g.mul(gold, 0.16)), Subsurface_Weight=g.math('SUBTRACT', 0.22, g.mul(gold, 0.22)), Subsurface_Scale=0.03, Coat_Weight=0.5, Coat_Roughness=0.05, Normal=g.bump(g.add(g.mul(gold, -1.0), g.mul(g.noise(60, 3, 0.6), 0.02)), 0.35, 0.004))
    mesh('slab', [(-2, -3, 0), (2, -3, 0), (2, 3, 0), (-2, 3, 0)], [(0, 1, 2, 3)], material('marble', b)); plainworld((0.92, 0.95, 1.0), 0.55)
    for k in range(3): area((-1.3 + k * 0.9, 3.4, 2.6), (0, 0.3, 0), 0.62, 26, 0xFFF6EA, 1.7)      # a tall window, reflected in the polish
    camera((0, -1.0, 2.6), (0, 0.06, 0), 47, 5.6); exposure(0.75, 'AgX - Medium High Contrast'); return {'spp': 96}

def paper(fine):
    cols = [0xF6D9B0, 0xF3BE93, 0xE79C7E, 0xC97F72, 0x9DA58E, 0x6F8C83, 0x4C6D6C]; n = 7
    def sheetmat(c, i):
        return pbr(f'card{i}', lambda g: g.mix(g.step(g.noise(1500, 3, 0.7), 0.4, 0.7, 0, 0.06), c, 0xFFFFFF), 0.92, Specular_IOR_Level=0.15, Normal=lambda g: g.bump(g.add(g.noise(240, 5, 0.7), g.mul(g.noise(900, 2, 0.6), 0.6)), 0.28, 0.0016))
    mesh('back', [(-2, -3, 0), (2, -3, 0), (2, 3, 0), (-2, 3, 0)], [(0, 1, 2, 3)], sheetmat(0xFBEBCB, 99)); rng = np.random.default_rng(5)
    for i in range(n):
        cu = D.curves.new(f'l{i}', 'CURVE'); cu.dimensions = '2D'; cu.fill_mode = 'BOTH'; cu.extrude = 0.0045; cu.bevel_depth = 0.0008; cu.bevel_resolution = 2
        def loop(pts): s = cu.splines.new('POLY'); s.points.add(len(pts) - 1); s.points.foreach_set('co', np.concatenate([pts, np.zeros((len(pts), 1)), np.ones((len(pts), 1))], 1).ravel()); s.use_cyclic_u = True
        loop(np.array([(-1.6, -2.4), (1.6, -2.4), (1.6, 2.4), (-1.6, 2.4)], float)); a = np.linspace(0, TAU, 700, endpoint=False); k = i / (n - 1)
        rx, ry = wd(0.20 + 0.27 * k, 0.42 + 0.72 * k), 0.40 + 0.60 * k; w = sum(rng.normal(0, 0.075 / (m ** 0.75)) * np.cos(m * a + rng.random() * TAU) for m in range(1, 8)); loop(np.stack([(rx * (1 + w)) * np.cos(a) + 0.05 * math.sin(i * 1.7), (ry * (1 + w)) * np.sin(a) + 0.13 + 0.05 * math.cos(i * 1.3)], 1))
        o = link(D.objects.new(f'layer{i}', cu)); o.location = (0, 0, 0.040 * (i + 1)); cu.materials.append(sheetmat(cols[i], i))
    plainworld((1, 0.96, 0.92), 0.42); area((-1.5, 1.9, 1.7), (0, 0, 0), 0.35, 40, 0xFFF1DC); above(0.0, 4.6, 2.0); exposure(1.25, 'AgX - Medium High Contrast'); return {'spp': 128}

def contour(fine):
    x, y = table(wd(1.12, 3.3), 2.24, wd(2400, 1700) if fine else 1100); h = fbm(x * 1.5 + 2.1, y * 1.5 + 0.2, 4, 0.42, seed=6); h = blur(h, 4); h = (h - h.min()) / (h.max() - h.min()); L = 13; q = h * L; f = q - np.floor(q); gy, gx = np.gradient(h, y[1, 0] - y[0, 0]); sl = np.hypot(gx, gy) + 1e-3; w = np.clip(sl * L * 0.0016, 0.004, 0.4); lev = np.floor(q) + sstep(1 - w, 1, f); H = lev * 0.026
    def wood(g):
        z = g.xyz(g.pos())[2]; lv = g.math('DIVIDE', z, 0.026 * L); up = g.xyz(g('ShaderNodeNewGeometry').outputs['Normal'])[2]; c = g.ramp(lv, [(0.0, 0x2C5D63), (0.18, 0x4F8C86), (0.24, 0xBFD0A8), (0.40, 0x93AE7C), (0.62, 0xD6C48E), (0.82, 0xC79B66), (1.0, 0xF3E8D2)])
        gr = g.noise(5, 6, 0.6, g.scale(g.pos(), (3.0, 34.0, 3.0))); c = g.mix(g.mul(g.step(gr, 0.42, 0.66), 0.25), c, 0x5A3E22); c = g.mix(g.step(up, 0.8, 0.3), c, 0x6B4526); return g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.62, Specular_IOR_Level=0.35, Normal=g.bump(gr, 0.12, 0.004))
    sheet('relief', H, wd(1.12, 3.3), 2.24, material('wood', wood)); plainworld((0.9, 0.95, 1), 0.38); area((-1.6, 1.5, 1.15), (0, 0, 0), 0.4, 30, 0xFFF0D8); above(0.0, 4.6, 2.0); exposure(0.7, 'AgX - Medium High Contrast'); return {'spp': 96}

def crest(fine):
    x, y = table(wd(1.12, 3.3), 2.24, wd(2600, 1700) if fine else 1200); R = 0.115; px, py = 2 * R, R * 0.5; best = np.full(x.shape, -1.0); D2 = np.zeros_like(x); own = np.zeros_like(x); row0 = np.floor(y / py)
    for dr in range(-3, 1):          # the lowest row that reaches here lies on top
        r = row0 + dr; ox = np.where(np.mod(r, 2) > 0.5, R, 0.0); cx = np.round((x - ox) / px) * px + ox; cy = r * py; d = np.hypot(x - cx, y - cy); hit = (d < R) & (best < 0); best = np.where(hit, 1.0, best); D2 = np.where(hit, d, D2); own = np.where(hit, _id(cx / R, r), own)
    f = D2 / R; ring = np.zeros_like(f)
    for c, w in ((0.93, 0.055), (0.70, 0.05), (0.47, 0.05), (0.22, 0.10)): ring = np.maximum(ring, np.sqrt(np.maximum(0, 1 - ((f - c) / w) ** 2)))
    H = 0.0125 * ring + 0.030 * sstep(0.0, 1.0, f) + 0.0; gold = (own > 0.90).astype(float)
    def glaze(g):
        k, au = g.attr('ring'), g.attr('gold'); t = g.attr('own'); base = g.mix(t, 0x0D2A66, 0x1C4F93); c = g.mix(g.step(k, 0.35, 0.95), base, 0xBFD6EC); c = g.mix(g.step(g.noise(38, 5, 0.6), 0.45, 0.7, 0, 0.25), c, 0x081B44); c = g.mix(au, c, 0xD9A441)
        cr = g.step(g.voro(46, 'DISTANCE_TO_EDGE'), 0.012, 0.0, 0, 0.35); c = g.mix(g.mul(cr, g.math('SUBTRACT', 1.0, au)), c, 0x07142F); return g('ShaderNodeBsdfPrincipled', Base_Color=c, Metallic=au, Roughness=g.add(0.16, g.mul(au, 0.14)), Coat_Weight=g.math('SUBTRACT', 1.0, au), Coat_Roughness=0.04, Normal=g.bump(g.noise(30, 4, 0.55), 0.05, 0.02))
    sheet('tiles', H, wd(1.12, 3.3), 2.24, material('glaze', glaze), attrs={'ring': ring, 'gold': gold, 'own': own}); plainworld((0.6, 0.72, 1), 0.35); area((-1.5, 2.0, 1.3), (0, 0, 0), 0.8, 26, 0xFFF2DD); area((1.8, -1.2, 1.4), (0, 0, 0), 0.9, 6, 0x9FC0FF); camera((0, -0.7, 4.2), (0, 0, 0), 73); exposure(0.1); return {'spp': 96}
def _id(a, b): return vnoise(np.round(a * 2) * 7.31 + 0.5, np.round(b) * 3.77 + 0.5, 77)

def facets(fine):
    s = 0.17; ny, nx = 18, wd(12, 24); rng = np.random.default_rng(4); P = np.zeros((ny, nx, 3))
    for j in range(ny):
        for i in range(nx): P[j, i] = ((i - nx / 2 + 0.5 * (j % 2)) * s, (j - ny / 2) * s * 0.866, rng.random() * 0.085 + 0.055 * ((i + j) % 2))
    tri = []
    for j in range(ny - 1):
        for i in range(nx - 1):
            a, b, c, d = j * nx + i, j * nx + i + 1, (j + 1) * nx + i, (j + 1) * nx + i + 1; tri += [(a, b, c), (b, d, c)] if j % 2 == 0 else [(a, b, d), (a, d, c)]
    def b(g):
        p = g.xyz(g.pos()); f = g.add(g.add(g.mul(p[1], -0.45), 0.5), g.mul(p[0], 0.18)); c = g.ramp(f, [(0.0, 0x2B2A7C), (0.35, 0x5A3FB0), (0.6, 0xA24CB0), (0.82, 0xE8708F), (1.0, 0xF7A983)]); c = g.mix(g.step(g.noise(1400, 4, 0.7), 0.4, 0.7, 0, 0.05), c, 0xFFFFFF)
        return g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.55, Specular_IOR_Level=0.4, Sheen_Weight=0.15, Normal=g.bump(g.add(g.noise(200, 6, 0.7), g.mul(g.noise(14, 3, 0.5), 1.2)), 0.22, 0.002))
    o = mesh('folds', P.reshape(-1, 3), tri, material('card', b), smooth=False); m = o.modifiers.new('b', 'BEVEL'); m.width = 0.0022; m.segments = 3; m.limit_method = 'NONE'
    plainworld((0.75, 0.75, 1), 0.30); area((-1.7, 1.5, 0.95), (0, 0, 0), 0.35, 28, 0xFFEBD9); area((1.8, -1.4, 1.6), (0, 0, 0), 0.6, 6, 0xA8B0FF); above(0.0, 4.6, 2.0); exposure(0.7, 'AgX - Medium High Contrast'); return {'spp': 96}

def lava(fine):
    mb = D.metaballs.new('wax'); mb.resolution = mb.render_resolution = 0.018 if fine else 0.035; mb.threshold = 0.55; o = link(D.objects.new('wax', mb)); rng = np.random.default_rng(9)
    for x, y, z, r in [(-0.05, 0, -1.25, 0.62), (0.30, 0.05, -1.2, 0.5), (-0.34, 0, -1.18, 0.5), (0.12, 0, -0.72, 0.30), (0.17, 0, -0.45, 0.22), (-0.27, 0.05, -0.18, 0.34), (-0.20, 0, 0.06, 0.24), (0.28, 0.02, 0.36, 0.27), (0.25, 0, 0.18, 0.16), (-0.12, 0, 0.74, 0.20), (0.20, 0.05, 1.02, 0.34), (-0.18, 0, 1.12, 0.36), (0.05, 0, -0.02, 0.09), (-0.36, 0.1, 0.52, 0.10), (0.37, 0, -0.30, 0.09)] + wd([], [(-1.15, 0, -1.25, 0.60), (-0.78, 0.05, -1.24, 0.46), (-1.62, 0, -1.2, 0.5), (1.05, 0, -1.25, 0.58), (0.74, 0.04, -1.22, 0.46), (1.55, 0, -1.2, 0.52), (-1.05, 0, -0.62, 0.30), (-0.86, 0.04, 0.30, 0.36), (-1.42, 0, 0.72, 0.28), (-1.38, 0.05, -0.12, 0.20), (-1.0, 0, 1.10, 0.34), (0.92, 0, -0.16, 0.38), (1.42, 0.05, 0.46, 0.27), (0.86, 0, 0.82, 0.24), (1.30, 0, 1.12, 0.36), (1.40, 0, -0.60, 0.22), (0.70, 0.08, -0.52, 0.10), (-0.66, 0.06, 0.92, 0.12)]):
        e = mb.elements.new(); e.co = (x, y, z); e.radius = r * 1.35
    def wax(g):
        z = g.xyz(g.pos())[2]; f = g.add(g.mul(z, 0.42), 0.5); c = g.ramp(f, [(0.0, 0xFFB03A), (0.35, 0xFF5A2A), (0.75, 0xF0304E), (1.0, 0xB81E5C)]); lw = g('ShaderNodeLayerWeight', Blend=0.35).outputs['Facing']; e = g.mul(g.ramp(f, [(0.0, 1.0), (0.4, 0.42), (1.0, 0.12)]), g.add(0.35, g.mul(g.math('SUBTRACT', 1.0, lw), 1.0)))
        return g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.22, IOR=1.2, Subsurface_Weight=1.0, Subsurface_Scale=0.20, Subsurface_Radius=(1.0, 0.35, 0.15), Emission_Color=c, Emission_Strength=g.mul(e, 0.95))
    mb.materials.append(material('wax', wax))
    def back(g): z = g.xyz(g.pos())[2]; x = g.xyz(g.pos())[0]; f = g.add(g.mul(z, 0.40), 0.5); c = g.ramp(f, [(0.0, 0xE0502E), (0.3, 0x8A1E46), (0.7, 0x3C0F46), (1.0, 0x1E0A34)]); return g('ShaderNodeEmission', Color=c, Strength=g.mul(1.15, g.math('SUBTRACT', 1.0, g.mul(g.math('POWER', g.math('ABSOLUTE', g.mul(x, wd(1.55, 0.52))), 2.0), 0.72))))
    mesh('liquid', [(-2, 0.75, -3), (2, 0.75, -3), (2, 0.75, 3), (-2, 0.75, 3)], [(0, 1, 2, 3)], material('back', back))
    v, f = lathe([(0.66, -1.9), (0.66, 1.9)], 128); False and mesh('glass', v, f, material('glass', lambda g: mixs(g, g.mul(g('ShaderNodeFresnel', IOR=1.35).outputs[0], 0.9), g('ShaderNodeBsdfTransparent'), g('ShaderNodeBsdfGlossy', Color=(1, 1, 1), Roughness=0.03))))
    area((0, 0, -2.0), (0, 0, 0), 0.6, 30, 0xFFB060); area((-2.6, -1.0, 1.4), (0, 0, 0), 0.5, 40, 0xFFE6D0, 1.0); area((2.4, -0.6, 1.6), (0, 0, 0), 0.4, 22, 0xA080FF, 0.8); plainworld((0.08, 0.05, 0.12), 0.5); camera((0, -4.2, 0), (0, 0, 0), 73, 2.8, 4.1); exposure(-0.1); return {'spp': 160, 'bounces': 10}

def tide(fine):
    n = wd(2200, 1700) if fine else 1100; x, y = table(wd(1.6, 3.6), 3.0, n); bend = 0.10 * (fbm(x * 1.6 + 3, y * 0.5, 4, seed=4) - 0.5) * 2 + 0.05 * np.sin(x * 4.1 + 0.6) - 0.20 * x; e = y + 0.02 - bend          # above zero is water
    lace = 0.05 * (fbm(x * 5.5, y * 3 + 2, 5, 0.55, seed=12) - 0.5) * 2 + 0.03 * np.abs(np.sin(x * 9 + 3 * vnoise(x * 3, y * 0 + 1, 5))); d = e + lace * sstep(0.7, 0.0, np.abs(e)); bed = -0.10 * np.maximum(0, e) + 0.012 * np.minimum(0, e) * -1
    bed = bed + 0.0022 * np.sin((e + 0.05 * fbm(x * 4, y * 4, 3, seed=2)) * 85 + 5 * fbm(x * 2.5, y * 2.5, 3, seed=9)) * sstep(-0.35, -0.7, e); H = 0.004 + 0.030 * sstep(0.0, 0.03, d) * 0.4 + 0.045 * sstep(0.35, 0.62, d) * (0.6 + 0.6 * fbm(x * 3, y * 7, 4, seed=8)) + 0.020 * sstep(0.1, 0.8, d) * (fbm(x * 8, y * 13, 5, seed=3, ridge=True)) - 0.05 * sstep(0.004, -0.012, d)
    H = np.where(d > -0.02, np.maximum(H, bed + 0.0015 * sstep(-0.02, 0.0, d)), bed - 0.02)
    def sand(g):
        p = g.pos(); s = g.attr('d'); wet = g.step(g.add(s, g.mul(g.math('SUBTRACT', g.noise(3, 4, 0.5, p), 0.5), 0.10)), -0.30, -0.12); c = g.mix(g.noise(3, 5, 0.6, p), 0xDCC29A, 0xEBD8B6); c = g.mix(g.step(g.noise(520, 2, 0.7, p), 0.5, 0.72, 0, 0.5), c, 0x9C7C54); c = g.mix(g.step(g.noise(900, 2, 0.7, p), 0.62, 0.7, 0, 0.6), c, 0xFFFFFF); c = g.mix(wet, c, g.mix(1.0, c, (0.42, 0.36, 0.30), 'MULTIPLY'))
        return g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=g.math('SUBTRACT', 0.92, g.mul(wet, 0.72)), Normal=g.bump(g.add(g.noise(700, 3, 0.7, p), g.mul(g.noise(60, 4, 0.6, p), 0.9)), g.math('SUBTRACT', 0.42, g.mul(wet, 0.34)), 0.003))
    sheet('sand', bed, wd(1.6, 3.6), 3.0, material('sand', sand), attrs={'d': d})
    def sea(g):
        p = g.pos(); s = g.attr('d'); w = g.noise(6, 4, 0.55, p, color=True); q = g.vmath('ADD', p, g.scale(w, 0.10))
        cells = g.voro(15, 'SMOOTH_F1', q, smooth=0.35); cells2 = g.voro(38, 'SMOOTH_F1', q, smooth=0.3); web = g.add(g.mul(cells, 0.62), g.mul(cells2, 0.42)); fine_ = g.noise(130, 4, 0.7, p)
        def band(a, b, c0, c1): return g.mul(g.step(s, a, b), g.step(s, c0, c1))
        thick = g.add(band(-0.006, 0.002, 0.030, 0.012), g.mul(band(0.40, 0.46, 0.60, 0.50), 0.95)); thin = g.add(g.mul(band(0.0, 0.01, 0.36, 0.05), 1.0), g.mul(band(0.34, 0.5, 1.15, 0.6), 0.95))
        f = g.math('MAXIMUM', g.step(g.add(thick, g.mul(fine_, 0.35)), 0.45, 0.72), g.step(g.add(g.mul(web, thin), g.mul(g.math('SUBTRACT', fine_, 0.5), 0.10)), 0.34, 0.47)); f = g.mul(f, g.step(s, -0.006, 0.0))
        deep = g.ramp(g.math('DIVIDE', s, 1.3), [(0.0, 0xD8E6D8), (0.10, 0x9ED9CF), (0.35, 0x3FB4BC), (0.7, 0x1587A6), (1.0, 0x0C5F8A)]); op = g.math('MINIMUM', g.add(0.10, g.mul(s, 1.05)), 0.93); caust = g.step(g.voro(9, 'SMOOTH_F1', g.vmath('ADD', p, g.scale(g.noise(4, 3, 0.5, p, color=True), 0.25)), smooth=0.2), 0.42, 0.62); deep = g.mix(g.mul(caust, 0.35), deep, 0xBFF2EA)
        nn = g.bump(g.add(g.noise(18, 4, 0.55, q), g.mul(g.noise(60, 3, 0.5, q), 0.4)), 0.35, 0.02); body = mixs(g, op, g('ShaderNodeBsdfTransparent', Color=(0.86, 0.95, 0.94)), g('ShaderNodeBsdfDiffuse', Color=deep, Normal=nn)); shine = mixs(g, g('ShaderNodeFresnel', IOR=1.333, Normal=nn), body, g('ShaderNodeBsdfGlossy', Color=(1, 1, 1), Roughness=0.08, Normal=nn))
        white = g('ShaderNodeBsdfPrincipled', Base_Color=0xF7FBFB, Roughness=0.7, Subsurface_Weight=0.3, Subsurface_Scale=0.01, Normal=g.bump(g.add(fine_, g.mul(web, 0.8)), 0.7, 0.012)); return mixs(g, g.step(s, -0.008, -0.004), g('ShaderNodeBsdfTransparent'), mixs(g, f, shine, white))
    sheet('sea', H, wd(1.6, 3.6), 3.0, material('sea', sea), tag=1, attrs={'d': d}); sky(42, -58, 0.13, disc=False); sun(42, -58, 3.6, (1, 0.93, 0.82), 0.6); above(0.0, 5, 2.1); exposure(0.0); return {'spp': 128, 'bounces': 8}

def glass(fine):
    x, y = table(wd(1.12, 3.3), 2.24, wd(2400, 1700) if fine else 1150); rng = np.random.default_rng(21); gs = 0.175; F1 = np.full(x.shape, 9.0); F2 = F1.copy(); I = np.zeros(x.shape, int); wx = x + 0.012 * (fbm(x * 9, y * 9, 2, seed=1) - 0.5); pts = [((i + 0.5 + rng.uniform(-0.40, 0.40)) * gs, (j + 0.5 + rng.uniform(-0.40, 0.40)) * gs) for i in range(-wd(5, 11), wd(5, 11)) for j in range(-9, 9)]
    for k, (a, b) in enumerate(pts): d = np.hypot(wx - a, y - b); m = d < F1; F2 = np.where(m, F1, np.minimum(F2, d)); I = np.where(m, k, I); F1 = np.where(m, d, F1)
    edge = (F2 - F1) / 2; pal = np.array([srgb(c)[:3] for c in (0xC8202E, 0x1B4FB8, 0x0E8F78, 0xE8A21C, 0x6A2BA8, 0x1F9BD1, 0xD8562A, 0x2E8F3A, 0xB51F6E)]); cid = rng.integers(0, len(pal), len(pts)); tone = 0.55 + 0.8 * rng.random(len(pts)); col = pal[cid[I]] * tone[I][..., None]; L = 0.0105; came = np.sqrt(np.maximum(0, 1 - (edge / L) ** 2)); H = 0.011 * came + 0.0012 * fbm(x * 26 + I * 3.1, y * 26, 4, seed=5) * (edge > L)
    def pane(g):
        lead = g.step(g.attr('edge'), L * 1.02, L * 0.94); c = g.attr('col', 'Vector'); p = g.pos(); xy = g.xyz(p); gl = g.noise(7, 6, 0.6, g.scale(p, (1, 0.35, 1)), 1.5); bub = g.step(g.voro(95, 'F1'), 0.10, 0.04); sunny = g.math('EXPONENT', g.mul(g.vmath('LENGTH', g.vmath('SUBTRACT', p, (0.10, 0.40, 0.0))), -1.9))
        outside = g.add(g.mul(sunny, 3.4), g.add(0.22, g.mul(g.step(g.noise(2.3, 4, 0.55, p), 0.38, 0.68), 0.85))); k = g.mul(outside, g.add(g.add(0.25, g.mul(g.step(gl, 0.25, 0.75), 1.5)), g.mul(bub, 0.8))); gls = mixs(g, 0.12, g('ShaderNodeEmission', Color=c, Strength=k), g('ShaderNodeBsdfGlossy', Color=(1, 1, 1), Roughness=0.08, Normal=g.bump(gl, 0.6, 0.02)))
        metal = g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g.noise(40, 5, 0.6), 0x1D1E21, 0x54565B), Metallic=0.85, Roughness=0.42, Normal=g.bump(g.noise(110, 4, 0.6), 0.25, 0.004)); return mixs(g, lead, gls, metal)
    sheet('window', H, wd(1.12, 3.3), 2.24, material('pane', pane), tag=3, attrs={'edge': edge, 'col': col.reshape(-1, 3)} if False else {'edge': edge}); m = D.objects['window'].data; m.attributes.new('col', 'FLOAT_VECTOR', 'POINT').data.foreach_set('vector', col.astype(np.float32).ravel())
    plainworld((0.5, 0.55, 0.7), 0.25); area((-1.4, 1.2, 1.2), (0, 0, 0), 0.4, 9, 0xFFE9CC); above(0.0, 4.6, 2.0); exposure(0.0); return {'spp': 96}
