from s_a_kit import *
def koifish(i, n=110, m=40):
    """A koi from above: a blunt head, broad shoulders, a slim wrist before the tail, and fins with rays in them."""
    t = np.linspace(0, 1, n); w = np.interp(t, [0, .012, .035, .08, .15, .25, .35, .50, .65, .78, .88, .94, 1], [0, .30, .50, .69, .86, .97, 1, .93, .74, .50, .31, .24, .25])
    for _ in range(5): w[1:-1] = (w[:-2] + 2 * w[1:-1] + w[2:]) / 4
    w = w * 0.060; hh = w * 1.12 * (1 - 0.72 * np.clip((t - 0.80) / 0.20, 0, 1)); w = w * (1 - 0.45 * np.clip((t - 0.88) / 0.12, 0, 1)); bend = [0.75, -0.65, 0.55, -0.80, 0.35, -0.45][i % 6]; ang = bend * (np.sin(t * 4.2 - 0.6) + 0.56) * t ** 1.2; L = 0.66; x = np.cumsum(np.cos(ang)) / n * L; y = np.cumsum(np.sin(ang)) / n * L; x, y = x - x.mean(), y - y.mean(); N = np.stack([-np.sin(ang), np.cos(ang)], 1); F = np.stack([np.cos(ang), np.sin(ang)], 1); th = np.linspace(0, TAU, m, endpoint=False)
    lat = w[:, None] * np.sin(th); z = hh[:, None] * np.cos(th) * (1 - 0.18 * (np.cos(th) > 0) * np.exp(-(t[:, None] / 0.10) ** 2)); v = np.stack([x[:, None] + N[:, 0:1] * lat, y[:, None] + N[:, 1:2] * lat, z], -1).reshape(-1, 3); U = np.repeat(t, m); V = np.tile(np.where(th > math.pi, th - TAU, th), n); fv, ff, ry, rd, c = [], [], [], [], 0
    def fan(base, a0, spread, ln, tilt, lobes=0.0, rows=16, cols=34):
        nonlocal c
        s = np.linspace(-1, 1, cols); q = np.linspace(0, 1, rows); A = a0 + s * spread; R = ln * (1 - 0.18 * s ** 2 + lobes * (np.abs(s) ** 1.6 - 0.45)); rr = q[:, None] * R[None]; up = np.sin(tilt * (0.35 + 0.65 * q[:, None])) * rr * s[None] * (1 if lobes else 0) + (0 if lobes else -0.22 * rr) + 0.0035 * np.sin(s[None] * 15 + q[:, None] * 5) * q[:, None]; pts = np.stack([base[0] + rr * np.cos(A), base[1] + rr * np.sin(A), base[2] + up], -1).reshape(-1, 3); fv.append(pts); ff.append(quads(rows, cols) + c); ry.append(np.tile(s, rows)); rd.append(np.repeat(q, cols)); c += len(pts)
    at = lambda f: int(f * (n - 1)); back = lambda f: math.atan2(F[at(f), 1], F[at(f), 0])
    fan((x[-1], y[-1], 0.0), back(1.0), 0.55, 0.175, 0.95, 0.55)
    for sd in (-1, 1):
        k = at(0.20); fan((x[k] + N[k, 0] * w[k] * 0.86 * sd, y[k] + N[k, 1] * w[k] * 0.86 * sd, -0.012), back(0.20) + sd * (0.95 + 0.12 * (i % 3)), 0.44, 0.118, 0); k = at(0.52); fan((x[k] + N[k, 0] * w[k] * 0.80 * sd, y[k] + N[k, 1] * w[k] * 0.80 * sd, -0.022), back(0.52) + sd * 0.62, 0.34, 0.068, 0)
    k0, k1 = at(0.34), at(0.70); ks = np.arange(k0, k1); q = np.linspace(0, 1, 8); lean = 0.016 * np.sign(bend); h = 0.030 * np.sin(np.pi * np.linspace(0.12, 0.86, len(ks))) ** 0.6; pts = np.stack([x[ks][None] + N[ks, 0][None] * lean * q[:, None], y[ks][None] + N[ks, 1][None] * lean * q[:, None], hh[ks][None] * 0.96 + h[None] * q[:, None]], -1).reshape(-1, 3); fv.append(pts); ff.append(quads(8, len(ks)) + c); ry.append(np.tile(np.linspace(-1, 1, len(ks)), 8)); rd.append(np.repeat(q, len(ks)) * 0.7); c += len(pts); ey = []
    for sd in (-1, 1): k = at(0.085); a = np.linspace(0, math.pi, 9); bv, bf = lathe(np.stack([np.sin(a) * 0.0062 + 1e-6, -np.cos(a) * 0.0062], 1), 14); ey.append((bv + np.array([x[k] + N[k, 0] * w[k] * 0.84 * sd, y[k] + N[k, 1] * w[k] * 0.84 * sd, hh[k] * 0.42]), bf))
    return (v, quads(n, m, True), U, V), (np.concatenate(fv), np.concatenate(ff), np.concatenate(ry), np.concatenate(rd)), (lambda j: (j[0], j[1][0]))(join(ey))

def koi(fine):
    rng = np.random.default_rng(2)
    def deep(g, sh, k=1.9):       # colour drowns with depth
        z = g.xyz(g.pos())[2]; return mixs(g, g.math('SUBTRACT', 1.0, g.math('EXPONENT', g.mul(z, k))), sh, g('ShaderNodeEmission', Color=0x0B3A3C, Strength=0.40))
    def skin(kind):
        def b(g):
            u, v, r = g.attr('u'), g.attr('v'), g('ShaderNodeObjectInfo').outputs['Random']; side = g.math('SINE', v); o = g.vec(g.mul(u, 1.0), g.mul(side, 0.17), g.add(g.mul(r, 60.0), kind * 7.0)); n = g.noise(4.2, 4, 0.52, o); n2 = g.noise(6.5, 4, 0.55, g.vmath('ADD', o, (7, 3, 1))); up = g.math('COSINE', v)
            W, R_, K_, Y_ = 0xF4EDE2, 0xD9360C, 0x17130F, 0xE88A14
            if kind == 0: c = g.mix(g.step(n, 0.470, 0.500), W, g.mix(g.noise(9, 3, 0.5, o), R_, 0xEE5A1E))
            elif kind == 1: c = g.mix(g.step(n, 0.480, 0.505), W, R_); c = g.mix(g.step(n2, 0.555, 0.575), c, K_)
            elif kind == 2: c = g.mix(g.noise(5, 4, 0.55, o), 0xF0A024, 0xD8690C)
            else: c = g.mix(g.step(n2, 0.60, 0.63), 0xEDE6DA, 0x3A3A42)
            pa, pb = g.mul(u, 50.0), g.mul(v, 34.0 / TAU); col = g.math('FLOOR', pa); fx = g.math('FRACT', pa); fy = g.math('SUBTRACT', g.math('FRACT', g.add(pb, g.mul(g.math('MODULO', col, 2.0), 0.5))), 0.5); e = g.add(fx, g.mul(g.mul(fy, fy), 2.2)); body = g.mul(g.step(u, 0.17, 0.24), g.step(u, 0.97, 0.90)); edge = g.mul(g.mul(g.step(e, 0.74, 1.05), g.step(e, 1.50, 1.10)), body)
            c = g.mix(g.mul(edge, 0.34), c, g.mix(0.6, c, 0x4A1E0C)); c = g.mix(g.step(up, 0.1, -0.5, 0, 0.6), c, 0xF2E6D6); return deep(g, g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.24, Coat_Weight=0.6, Coat_Roughness=0.12, Subsurface_Weight=0.12, Subsurface_Scale=0.02, Normal=g.bump(g.mul(e, body), 0.22, 0.002)), 1.25)
        return material(f'skin{kind}', b)
    def fin(g): ray = g.math('POWER', g.math('ABSOLUTE', g.math('SINE', g.mul(g.attr('ray'), 26.0))), 0.6); q = g.attr('rad'); a = g.mul(g.add(0.34, g.mul(ray, 0.42)), g.math('SUBTRACT', 1.0, g.mul(g.math('POWER', q, 2.0), 0.62))); return mixs(g, a, g('ShaderNodeBsdfTransparent'), deep(g, g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g.step(q, 0.05, 0.45), 0xE8A070, 0xF8EEE4), Roughness=0.35), 1.25))
    finm = material('fin', fin); ey = pbr('eye', 0x060606, 0.08); K = []
    for i in range(6):
        (bv, bf, U, V), (fv, ff, ry, rd), (ev, ef) = koifish(i); a = mesh(f'k{i}', bv, bf, skin([0, 1, 2, 0, 3, 0][i]), tag=5, attrs={'u': U, 'v': V}); c = mesh(f'kf{i}', fv, ff, finm, tag=5, attrs={'ray': ry, 'rad': rd}); d = mesh(f'ke{i}', ev, ef, ey, tag=5)
        for o in (a, c, d): o.select_set(True)
        bpy.context.view_layer.objects.active = a; bpy.ops.object.join(); a.select_set(False); K.append(a)
    P = [(-0.40, 0.44, -0.14, -0.9), (0.44, -0.22, -0.12, 2.1), (-0.36, -0.62, -0.20, 0.75), (0.20, 1.00, -0.30, 3.6), (0.54, 0.62, -0.46, 4.6), (-0.10, -0.10, -0.52, 0.2)] + wd([], [(-1.30, 0.62, -0.14, 0.9), (-1.05, -0.30, -0.30, 2.6), (-1.55, -0.70, -0.18, 5.6), (1.22, 0.36, -0.13, 4.2), (1.60, -0.30, -0.32, 1.3), (1.02, -0.80, -0.18, 0.5), (1.66, 0.86, -0.44, 2.7)])
    for i, (x, y, z, a) in enumerate(P): o = K[i] if i < 6 else D.objects.new('k', K[i % 6].data); (link(o) if i >= 6 else None); o.location = (x, y, z); o.rotation_euler = (0, 0, a); o.scale = (0.95 + 0.15 * (i % 3),) * 3; o.pass_index = 5
    st = pbr('stone', lambda g: 0, 0.8) if False else material('stone', lambda g: deep(g, g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g('ShaderNodeObjectInfo').outputs['Random'], 0x15160F, 0x5C5848), Roughness=0.7, Normal=g.bump(g.noise(14, 6, 0.6, g.coord('Object')), 0.5, 0.02)))); S = [ball(f'st{i}', 0.05, (0, 0, 0), st, seg=20, squash=0.6) for i in range(4)]; n = wd(1500, 3900); scatter('stones', S, np.stack([(rng.random(n) - 0.5) * wd(2.2, 5.6), (rng.random(n) - 0.5) * 3.4, -0.74 + 0.04 * rng.random(n)], 1), rng.random((n, 3)) * TAU, np.stack([0.5 + 1.1 * rng.random(n), 0.5 + 0.9 * rng.random(n), 0.6 + 0.4 * rng.random(n)], 1)); mesh('bed', [(-3, -4, -0.78), (3, -4, -0.78), (3, 4, -0.78), (-3, 4, -0.78)], [(0, 1, 2, 3)], st)
    def pad(g):
        q = g.coord('Object'); x = g.xyz(q); a = g.math('ARCTAN2', x[1], x[0]); r = g.vmath('LENGTH', q); v = g.step(g.math('ABSOLUTE', g.math('SINE', g.mul(a, 9.0))), 0.10, 0.02); c = g.mix(g.noise(8, 5, 0.6, q), 0x2F6B2A, 0x6E9A3C); c = g.mix(g.mul(v, 0.55), c, 0xA8C46A); c = g.mix(g.step(r, 0.285, 0.310), c, 0x8A5A34); return g('ShaderNodeBsdfPrincipled', Base_Color=c, Roughness=0.38, Coat_Weight=0.2, Normal=g.bump(g.add(g.mul(v, 1.0), g.mul(g.noise(30, 4, 0.6, q), 0.5)), 0.35, 0.004))
    pm = material('pad', pad); th = np.linspace(0.16, TAU - 0.16, 90); rr = np.linspace(0.0, 1, 14)
    def lily(x, y, s, a): R = 0.23 * s * (1 + 0.02 * np.sin(th * 7 + a)); v = np.stack([rr[:, None] * R * np.cos(th), rr[:, None] * R * np.sin(th), 0.010 + 0.014 * rr[:, None] ** 6 + 0.003 * np.sin(th * 5 + a) * rr[:, None]], -1).reshape(-1, 3); o = mesh('pad', v, quads(14, 90), pm, tag=6); o.location = (x, y, 0); o.rotation_euler = (0, 0, a)
    for x, y, s, a in [(-0.50, 1.04, 1.25, 0.5), (-0.20, 1.20, 0.80, 2.2), (-0.60, 0.80, 0.55, 3.0), (0.50, -0.86, 1.30, 5.0), (0.20, -1.04, 0.90, 2.8), (0.62, -0.56, 0.60, 1.1), (0.58, 0.22, 0.45, 3.9)] + wd([], [(-1.62, 1.00, 1.15, 1.9), (-1.72, 0.66, 0.7, 3.0), (-1.50, -0.98, 1.2, 0.2), (-1.18, -1.10, 0.7, 5.1), (1.40, 1.02, 1.2, 2.3), (1.70, 0.60, 0.75, 0.7), (1.50, -0.90, 1.25, 3.6), (1.76, -0.62, 0.7, 1.2)]): lily(x, y, s, a)
    pet = material('lotus', lambda g: mixs(g, 0.35, g('ShaderNodeBsdfPrincipled', Base_Color=g.mix(g.step(g.vmath('LENGTH', g.coord('Object')), 0.03, 0.12), 0xFBE9EE, 0xF08CB0), Roughness=0.5, Subsurface_Weight=0.2, Subsurface_Scale=0.02), g('ShaderNodeBsdfTranslucent', Color=0xF6A6C4)))
    for (fx, fy, s) in [(-0.40, 1.02, 1.0), (0.42, -0.94, 1.05)] + wd([], [(-1.52, 0.92, 1.0), (1.42, -0.80, 1.0), (1.30, 0.94, 0.8)]):
        ps = []
        for ring, (m, tilt, L) in enumerate([(9, 0.25, 0.13), (8, 0.62, 0.115), (6, 1.0, 0.095), (4, 1.3, 0.07)]):
            for j in range(m): a = (j + ring * 0.5) / m * TAU; t = np.linspace(0, 1, 9); w = L * 0.30 * np.sin(np.pi * np.clip(t * 0.9 + 0.06, 0, 1)) ** 0.8; s2 = np.linspace(-1, 1, 5); el = tilt + 0.35 * t; out = np.cumsum(np.cos(el)) / 9 * L; up = np.cumsum(np.sin(el)) / 9 * L; X = out[:, None] - 0.22 * w[:, None] * 0; Y = s2[None] * w[:, None]; Z = up[:, None] + 0.35 * np.abs(s2[None]) ** 2 * w[:, None]; ps.append((np.stack([X * math.cos(a) - Y * math.sin(a), X * math.sin(a) + Y * math.cos(a), Z + 0 * Y], -1).reshape(-1, 3), quads(9, 5)))
        o = mesh('lotus', *join(ps), pet, tag=6); o.location = (fx, fy, 0.022); o.scale = (s, s, s); ball('core', 0.017 * s, (fx, fy, 0.022 + 0.035 * s), pbr('core', 0xF2B82E, 0.7, Normal=lambda g: g.bump(g.voro(400, 'F1'), 0.8, 0.004)), tag=6)
    def surf(g): p = g.pos(); n = g.bump(g.add(g.noise(3.4, 3, 0.5, p), g.mul(g.noise(11, 3, 0.5, p), 0.22)), 0.16, 0.05); return mixs(g, g.math('MINIMUM', g.mul(g('ShaderNodeFresnel', IOR=1.333, Normal=n).outputs[0], 1.6), 1.0), g('ShaderNodeBsdfRefraction', Color=(0.96, 1, 1), Roughness=0.0, IOR=1.18, Normal=n), g('ShaderNodeBsdfGlossy', Color=(1, 1, 1), Roughness=0.02, Normal=n))
    o = mesh('surface', [(-3, -4, 0), (3, -4, 0), (3, 4, 0), (-3, 4, 0)], [(0, 1, 2, 3)], material('surface', surf), tag=1); o.visible_shadow = False; sky(48, -50, 0.16, disc=False, extra=lambda g, c: wisps(g, c, 0.7, 2.0, (1, 1, 1), 3)); sun(56, -50, 3.6, (1, 0.94, 0.82), 0.30)
    def net(g): p = g.pos(); q = g.vmath('ADD', p, g.scale(g.noise(2.2, 3, 0.5, p, color=True), 0.30)); a = g.voro(3.6, 'SMOOTH_F1', q, smooth=0.30); b = g.voro(3.6, 'SMOOTH_F1', g.vmath('ADD', q, (0.07, 0.05, 0)), smooth=0.30); v = g.add(0.42, g.mul(g.math('POWER', g.math('MINIMUM', g.mul(g.math('MAXIMUM', a, b), 1.55), 1.0), 4.0), 2.3)); return g('ShaderNodeBsdfTransparent', Color=g.vec(v, v, v))
    o = mesh('hide-net', [(-9, -9, 0.6), (9, -9, 0.6), (9, 9, 0.6), (-9, 9, 0.6)], [(0, 1, 2, 3)], material('net', net)); o.visible_camera = o.visible_glossy = o.visible_transmission = o.visible_diffuse = False; camera((0, -0.9, 4.6), (0, 0.0, 0), 73); exposure(0.35); return {'spp': 144, 'bounces': 8}

