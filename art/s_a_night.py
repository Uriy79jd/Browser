from s_a_kit import *
import s_land

def milkyway(fine):
    n = 900 if fine else 520; S = 60.0
    H = range_(n, 7, lambda x, y: -0.012 + sstep(0.34, 0.80, y) * (0.02 + 0.20 * fbm(x * 5.2 + 3, y * 4.4 + 1, 8, 0.5, seed=71, ridge=True) ** 1.2 * (0.55 + 0.6 * sstep(0.05, 0.5, np.abs(x - 0.52)))), 140 if fine else 80, rain=0.008, talus=1.2) * S; k = sstep(0.20, 0.36, np.linspace(0, 1, n))[:, None]; H = H * k - 0.8 * (1 - k); sheet('land', H, S, S, alpine('rock', (2.2, 4.0), fog=(120.0, (0.010, 0.014, 0.030), 8.0, 0.75)), at=(0, 18, 0)); at = sampler(H, S, S, (0, 18, 0)); water('lake', 90, (0, 0, 0), 0x01040A, 0.015, 0.035, 1.8, (1, 2.6, 1))
    rng = np.random.default_rng(4); T = pines(5, rng, False, pbr('bark', 0x0E0B0A, 0.95), leafy('needle', 0x0B1410, 0x14201A, 0.1, 0.7), None, 4.0, 1.2 if fine else 0.8); y = 7 + 34 * rng.random(9000); x = (rng.random(9000) - 0.5) * (y * 1.9 + 6); z = at(x, y); q = (z > 0.03) & (z < 2.4 + rng.random(9000)); P = np.stack([x, y, z - 0.02], 1)[q]; m = len(P); scatter('trees', T, P, turned(rng, m, 0.02), 0.10 + 0.10 * rng.random(m))
    a = wd(((-2.5, 5.4), (2.7, 5.0), (-3.3, 6.6), (3.6, 6.4)), ((-6.9, 5.4), (6.6, 5.0), (-5.9, 6.6), (7.9, 6.4), (5.4, 7.2))); scatter('near', [link(D.objects.new('n', o.data)) for o in T], np.array([(p[0], p[1], -0.1) for p in a]), turned(rng, len(a), 0.02), 0.75 + 0.5 * rng.random(len(a))); land('bank', 26, 0.10, 3, soil(0x05060A, 0x0C0D12), at=(wd(0, 0), 8.0, -13.0))
    def night(g): c = fade(g, [(0.0, (0.024, 0.021, 0.028)), (0.18, (0.0095, 0.012, 0.024)), (0.45, (0.0026, 0.0042, 0.0115)), (1.0, (0.0010, 0.0018, 0.0060))]); c = milky(g, c, (0.86, 0.10, -0.36), (0.18, 0.93, 0.30), 0.050); return stars(g, c, 0.60)
    plainworld(night, 1.0); sun(24, -120, 0.045, 0xA8BEEA, 2.0); camera((0, -3.0, 0.9), (0, 8, 5.0), 24); exposure(3.25, 'AgX - High Contrast'); return {'spp': 160, 'bounces': 4}

def moonsea(fine):
    fog = (140.0, (0.012, 0.020, 0.042), 10.0, 0.9); sea(1500 if fine else 750, 42.0, 7.0, math.radians(16), 0.15, seawater(0x01060C, 0x04121C, 0.13, (0.02, -0.25), fog, 0.05, 3.4, 0.62), [(i, j) for i in range(-3, 4) for j in range(0, 8)], (0, 14, 0), 3, 0.95, 0.05)
    e, a = math.radians(17), math.radians(5); d = np.array([math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)])
    def face(g): p = g.coord('Object'); m = g.noise(0.052, 5, 0.6, p); cr = g.voro(0.16, 'SMOOTH_F1', p, smooth=0.6); c = g.mix(g.step(m, 0.42, 0.62), (1.0, 0.96, 0.88), (0.50, 0.50, 0.50)); c = g.mix(g.step(cr, 0.30, 0.10, 0, 0.35), c, (1.15, 1.12, 1.05)); return c
    ball('moon', 24, tuple(d * 1000), glow('moon', face, 3.4), seg=96)
    def night(g):
        c = fade(g, [(0.0, (0.060, 0.085, 0.140)), (0.22, (0.026, 0.044, 0.090)), (0.55, (0.008, 0.017, 0.045)), (1.0, (0.003, 0.007, 0.022))]); c = stars(g, c, 0.16); x = g.xyz(direction(g)); z = g.math('MAXIMUM', x[2], 0.0); q = g.add(z, 0.12); p = g.vec(g.math('DIVIDE', x[0], q), g.math('DIVIDE', x[1], q), 2.0); p = g.scale(p, (0.55, 1.2, 1)); f = g.noise(1.3, 10, 0.62, g.vmath('ADD', p, g.scale(g.noise(0.9, 4, 0.5, p, color=True), 0.9)))
        near = g.math('EXPONENT', g.math('DIVIDE', g.math('ARCCOSINE', g.math('MINIMUM', g.vmath('DOT_PRODUCT', direction(g), tuple(d)), 1.0)), -0.16)); cl = g.mix(near, (0.020, 0.030, 0.056), (1.15, 1.10, 1.0)); c = g.mix(g.mul(g.step(f, 0.46, 0.74), 0.72), c, cl); return halo(g, halo(g, c, d, (0.62, 0.74, 1.0), 0.055, 0.42), d, (0.40, 0.55, 0.95), 0.28, 0.07)
    plainworld(night, 1.0); sun(17, 5, 0.85, 0xDCE6FF, 3.0); camera((0, -7, 2.3), (0, 10, 4.7), 26); exposure(0.95, 'AgX - High Contrast'); return {'spp': 520, 'bounces': 4}

def trails(fine):
    s_land.dunes(fine); cam = [o for o in bpy.context.scene.objects if o.type == 'CAMERA'][0]; at = tuple(cam.location); clearlights(); pole = Vector((0.10, 0.80, 0.52)).normalized(); u = pole.cross(Vector((0, 0, 1))).normalized(); v = pole.cross(u)
    def night(g):
        d = direction(g); c = fade(g, [(0.0, (0.16, 0.085, 0.060)), (0.16, (0.050, 0.040, 0.062)), (0.42, (0.011, 0.018, 0.046)), (1.0, (0.004, 0.007, 0.022))]); r = g.math('ARCCOSINE', g.math('MINIMUM', g.vmath('DOT_PRODUCT', d, tuple(pole)), 1.0)); th = g.add(g.math('DIVIDE', g.math('ARCTAN2', g.vmath('DOT_PRODUCT', d, tuple(v)), g.vmath('DOT_PRODUCT', d, tuple(u))), TAU), 0.5)
        for N, seg, ln, pw, k in ((300.0, 3.0, 0.34, 9.0, 0.9), (560.0, 4.0, 0.40, 9.0, 0.45), (150.0, 2.0, 0.24, 16.0, 1.5)):        # rings of light, each a star going round while the shutter was open
            q = g.mul(r, N); ring = g.math('FLOOR', q); f = g.math('SUBTRACT', g.math('FRACT', q), 0.5); w = g.nodes.new('ShaderNodeTexWhiteNoise'); w.noise_dimensions = '1D'; g.put(w.inputs['W'], g.add(ring, N)); h = g.xyz(w.outputs['Color']); t = g.mul(g.math('FRACT', g.add(th, h[1])), seg); cell = g.math('FLOOR', t); w2 = g.nodes.new('ShaderNodeTexWhiteNoise'); w2.noise_dimensions = '2D'; g.put(w2.inputs['Vector'], g.vec(ring, cell, N)); h2 = g.xyz(w2.outputs['Color'])
            fr = g.math('FRACT', t); arc = g.mul(g.step(fr, 0.02, 0.035), g.step(fr, ln + 0.02, ln)); line = g.math('EXPONENT', g.mul(g.mul(f, f), -60.0)); s = g.mul(g.mul(g.mul(line, arc), g.math('POWER', h2[0], pw)), k); c = g.mix(1.0, c, g.vmath('SCALE', g.mix(h2[1], (1.0, 0.74, 0.52), (0.62, 0.78, 1.0)), scale=g.mul(s, 0.95)), 'ADD')
        return c
    for m in D.materials:
        if m.name == 'sand':
            for q in m.node_tree.nodes:
                if q.type == 'EMISSION': q.inputs['Color'].default_value = (0.030, 0.036, 0.066, 1)
    plainworld(night, 1.0); sun(19, 82, 0.62, 0x86AEFF, 0.7); camera(at, (0.05, 6, at[2] + 2.0), 25); exposure(1.35, 'AgX - High Contrast'); return {'spp': 144, 'bounces': 4}
