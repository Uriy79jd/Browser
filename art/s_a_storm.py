from s_a_kit import *

def storm(fine):
    fog = (80.0, (0.115, 0.130, 0.150), 6.0, 0.90); sea(1600 if fine else 800, 60.0, 12.5, math.radians(24), 1.05, seawater(0x030D14, 0x1E5A62, 1.05, (0.86, 0.40), fog, 0.09, 6.0), [(i, j) for i in range(-3, 4) for j in range(0, 6)], (0, 18, 0), 11, 1.45, 0.07)
    def w(g): c = deck(g, (0.2, 0.9), 0.85, (0.16, 0.34), (0.016, 0.020, 0.028), (0.23, 0.26, 0.30), (0.42, 0.43, 0.42), (0.17, 0.185, 0.205), (0.0, 0.14), 10.0, 4.0); return halo(g, c, (0.25, 1.0, 0.13), (1.0, 0.80, 0.52), 0.13, 0.95)
    plainworld(w, 1.0); sun(9, 12, 0.9, 0xFFDCA8, 9.0); sun(60, 200, 0.35, 0xB8CCE0, 40); camera((0, -9, 2.7), (0.2, 6, 4.6), 30); exposure(0.35); return {'spp': 128, 'bounces': 4}

def bolt(rng, a, b, r, dep=0, out=None):
    out = [] if out is None else out; a, b = np.array(a, float), np.array(b, float); P = [a, b]; amp = np.linalg.norm(b - a) * 0.095
    for _ in range(7):
        Q = [P[0]]
        for p, q in zip(P[:-1], P[1:]): Q += [(p + q) / 2 + rng.normal(0, amp, 3) * np.array([1, 0.4, 0.35]), q]
        P = Q; amp *= 0.53
    n = len(P); out.append(tube(P, np.linspace(r, r * (0.8 if dep == 0 else 0.15), n), 6))
    if dep < 3:
        for _ in range((6, 3, 1)[dep]): i = int(n * (0.10 + 0.75 * rng.random())); L = np.linalg.norm(b - a) * (0.18 + 0.24 * rng.random()); d = (b - a) / np.linalg.norm(b - a) + rng.normal(0, 0.40, 3) * np.array([1, 0.4, 0.4]); bolt(rng, P[i], P[i] + d / np.linalg.norm(d) * L, r * 0.36, dep + 1, out)
    return out
def thunder(fine):
    rng = np.random.default_rng(21); H = land('plain', 160, 1.6, 5, soil(0x14180C, 0x2A2C16), 400, at=(0, 74, -0.9), freq=5.0); gm = leafy('grass', 0x5A5A26, 0xA08C48, 0.45, 0.6, (0xC0A860, 0.3, 0.6)); K = [mesh(f'tuft{i}', *blades(60, 0.55, 0.20, 0.0036, 1.0, rng), gm, tag=2) for i in range(6)]; n = 26000; y = 0.9 + 60 * rng.random(n) ** 2.0; x = (rng.random(n) - 0.5) * (y * wd(1.0, 2.2) + 2); scatter('grass', K, np.stack([x, y, H(x, y)], 1), np.stack([rng.normal(0.0, 0.12, n), rng.normal(0.28, 0.12, n), rng.random(n) * 0.8], 1), 0.6 + 0.6 * rng.random(n) + 0.02 * y, tag=2)
    bark = pbr('bark', 0x14100C, 0.95); lf = leafy('tl', 0x141C0C, 0x26301A, 0.2, 0.6); T = [tree(f'tr{i}', rng, 4.0, lf, bark, 3600, 0.10) for i in range(3)]; P = [(wd(-7.0, -15.0), 42, 1.5), (wd(-5.6, -12.6), 45, 1.2), (wd(9.6, 20.0), 52, 1.6), (wd(8.2, 24.0), 60, 1.4)]; scatter('trees', T, np.array([(a, b, float(H(a, b)) - 0.1) for a, b, _ in P]), turned(rng, len(P), 0.02), [c for *_, c in P], tag=2)
    a, b = (wd(3.0, 12.0), 150, 92), (wd(8.5, 26.0), 150, -1.0); mesh('bolt', *join(bolt(rng, a, b, 0.24)), glow('bolt', 0xE4DCFF, 60), tag=3); a2 = (wd(-34.0, -74.0), 230, 110); mesh('bolt2', *join(bolt(rng, a2, (a2[0] + 9, 210, -1), 0.12)), glow('bolt2', 0xD8CCFF, 14), tag=3); d = (wd(6.0, 20.0), 150, 34)
    def w(g):
        c = deck(g, (0.3, 0.8), 0.80, (0.12, 0.28), (0.007, 0.007, 0.014), (0.105, 0.095, 0.165), (0.075, 0.072, 0.13), (0.15, 0.085, 0.10), (0.0, 0.14), 10.0, 9.0, 0.13); x = g.xyz(direction(g)); rain = g.mul(g.mul(g.step(x[2], 0.26, 0.02), g.step(g.noise(3.0, 4, 0.55, g.vec(g.mul(g.math('DIVIDE', x[0], x[1]), 6.0), g.mul(x[2], 0.8), 0.0)), 0.44, 0.62)), 0.62); c = g.mix(rain, c, (0.030, 0.026, 0.046)); c = halo(g, c, (a[0], a[1], 88), (0.62, 0.50, 1.0), 0.085, 0.95); return halo(g, c, d, (0.55, 0.48, 1.0), 0.15, 0.16)
    plainworld(w, 1.0); sun(28, 8, 0.95, 0xCFC4FF, 6.0); sun(8, -75, 0.30, 0xFFC08A, 8.0); camera((0, -0.4, 1.35), (0, 10, 5.0), 26); exposure(0.85, 'AgX - High Contrast'); return {'spp': 144, 'bounces': 4}
