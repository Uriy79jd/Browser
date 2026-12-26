import bpy, math, random, os, sys, time
import numpy as np
from mathutils import Vector, Matrix, Euler
D = bpy.data
TAU = math.tau
WIDE = False
def WIDE_(): return WIDE
def wd(a, b):
    """One number for a tall picture, another for a wide one."""
    return b if WIDE else a

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'
    return s

def srgb(h, a=1.0):
    if isinstance(h, (tuple, list)): return (*h[:3], a)
    c = [((h >> k) & 255) / 255 for k in (16, 8, 0)]
    return (*[x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c], a)

# ---------- node graphs ----------
class G:
    """Builds shader graphs. Sockets are named with underscores; settings start with p_."""
    def __init__(s, tree): s.t = tree; s.nodes = tree.nodes; s.links = tree.links
    def put(s, sock, v):
        if isinstance(v, bpy.types.NodeSocket): s.links.new(v, sock)
        elif isinstance(v, bpy.types.Node): s.links.new(v.outputs[0], sock)
        elif isinstance(v, int) and v > 1 and sock.type == 'RGBA': sock.default_value = srgb(v)
        elif isinstance(v, (tuple, list)) and sock.type == 'RGBA' and len(v) == 3: sock.default_value = (*v, 1)
        elif isinstance(v, (int, float)) and sock.type == 'VECTOR': sock.default_value = (v, v, v)
        else: sock.default_value = v
    def __call__(s, kind, **kw):
        n = s.nodes.new(kind)
        for k, v in kw.items():
            if k.startswith('p_'): setattr(n, k[2:], v)
        for k, v in kw.items():
            if not k.startswith('p_'): s.put(n.inputs[k.replace('_', ' ')], v)
        return n
    def math(s, op, a, b=0.0, c=None, clamp=False):
        n = s.nodes.new('ShaderNodeMath'); n.operation = op; n.use_clamp = clamp
        s.put(n.inputs[0], a); s.put(n.inputs[1], b)
        if c is not None: s.put(n.inputs[2], c)
        return n.outputs[0]
    def add(s, a, b): return s.math('ADD', a, b)
    def mul(s, a, b): return s.math('MULTIPLY', a, b)
    def vmath(s, op, a, b=(0, 0, 0), scale=None):
        n = s.nodes.new('ShaderNodeVectorMath'); n.operation = op; s.put(n.inputs[0], a); s.put(n.inputs[1], b)
        if scale is not None: s.put(n.inputs['Scale'], scale)
        return n.outputs['Value'] if op in ('LENGTH', 'DOT_PRODUCT', 'DISTANCE') else n.outputs[0]
    def mix(s, f, a, b, mode='MIX'):
        n = s.nodes.new('ShaderNodeMix'); n.data_type = 'RGBA'; n.blend_type = mode
        s.put(n.inputs[0], f); s.put(n.inputs[6], a); s.put(n.inputs[7], b); return n.outputs[2]
    def ramp(s, f, stops, mode='LINEAR'):
        n = s.nodes.new('ShaderNodeValToRGB'); e = n.color_ramp; e.interpolation = mode
        while len(e.elements) < len(stops): e.elements.new(0.5)
        for el, (p, c) in zip(e.elements, stops): el.position = p; el.color = srgb(c) if isinstance(c, int) and c > 1 else (c, c, c, 1) if isinstance(c, (int, float)) else (*c[:3], 1)
        s.put(n.inputs[0], f); return n.outputs[0]
    def step(s, x, a, b, lo=0.0, hi=1.0):
        n = s.nodes.new('ShaderNodeMapRange'); n.interpolation_type = 'SMOOTHSTEP'
        for i, v in enumerate((x, a, b, lo, hi)): s.put(n.inputs[i], v)
        return n.outputs[0]
    def noise(s, scale, detail=4, rough=0.55, vec=None, dist=0.0, color=False, kind='FBM', lac=2.0):
        n = s.nodes.new('ShaderNodeTexNoise'); n.noise_type = kind
        n.inputs['Scale'].default_value = scale; n.inputs['Detail'].default_value = detail; n.inputs['Roughness'].default_value = rough; n.inputs['Distortion'].default_value = dist; n.inputs['Lacunarity'].default_value = lac
        if vec is not None: s.put(n.inputs['Vector'], vec)
        return n.outputs['Color' if color else 0]
    def voro(s, scale, feature='F1', vec=None, out='Distance', rand=1.0, smooth=None):
        n = s.nodes.new('ShaderNodeTexVoronoi'); n.feature = feature; n.inputs['Scale'].default_value = scale; n.inputs['Randomness'].default_value = rand
        if smooth is not None and 'Smoothness' in n.inputs: n.inputs['Smoothness'].default_value = smooth
        if vec is not None: s.put(n.inputs['Vector'], vec)
        return n.outputs[out]
    def bump(s, h, strength=0.3, dist=0.05, normal=None):
        n = s('ShaderNodeBump', Strength=strength, Distance=dist, Height=h)
        if normal is not None: s.put(n.inputs['Normal'], normal)
        return n.outputs[0]
    def coord(s, k='Object'): return s('ShaderNodeTexCoord').outputs[k]
    def pos(s): return s('ShaderNodeNewGeometry').outputs['Position']
    def xyz(s, v): return s('ShaderNodeSeparateXYZ', Vector=v).outputs
    def vec(s, x=0.0, y=0.0, z=0.0): return s('ShaderNodeCombineXYZ', X=x, Y=y, Z=z).outputs[0]
    def scale(s, v, k): return s.vmath('MULTIPLY', v, k if isinstance(k, tuple) else (k, k, k))
    def attr(s, name, out='Fac', kind='GEOMETRY'): return s('ShaderNodeAttribute', p_attribute_name=name, p_attribute_type=kind).outputs[out]

def material(name, build, disp=False):
    m = D.materials.new(name); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); g = G(t)
    out = t.nodes.new('ShaderNodeOutputMaterial'); r = build(g)
    parts = r if isinstance(r, dict) else {'Surface': r}
    for k, v in parts.items(): g.put(out.inputs[k], v)
    if 'Displacement' in parts: m.displacement_method = 'BOTH' if disp else 'BUMP'
    return m

def pbr(name, color, rough=0.5, **kw):
    """A plain material; color can be a number or a function of the graph."""
    def b(g):
        k = {a: (v(g) if callable(v) else v) for a, v in kw.items()}
        return g('ShaderNodeBsdfPrincipled', Base_Color=color(g) if callable(color) else color, Roughness=rough(g) if callable(rough) else rough, **k)
    return material(name, b)
def glow(name, color, power): return material(name, lambda g: g('ShaderNodeEmission', Color=color(g) if callable(color) else color, Strength=power(g) if callable(power) else power))

# ---------- meshes ----------
def link(o, coll=None): (coll or bpy.context.scene.collection).objects.link(o); return o
def mesh(name, v, f, mat=None, smooth=True, tag=0, coll=None, attrs=None):
    """v: Nx3. f: MxK array of equal sided faces, or a list of such arrays."""
    m = D.meshes.new(name); fs = [np.asarray(x, np.int32) for x in (f if isinstance(f, list) and len(f) and isinstance(f[0], np.ndarray) and f[0].ndim == 2 else [f]) if len(x)]
    v = np.asarray(v, np.float32); m.vertices.add(len(v)); m.vertices.foreach_set('co', v.ravel())
    loops = np.concatenate([x.ravel() for x in fs]); sizes = np.concatenate([np.full(len(x), x.shape[1], np.int32) for x in fs])
    m.loops.add(len(loops)); m.loops.foreach_set('vertex_index', loops)
    m.polygons.add(len(sizes)); m.polygons.foreach_set('loop_start', np.concatenate([[0], np.cumsum(sizes)[:-1]]).astype(np.int32))
    if smooth: m.polygons.foreach_set('use_smooth', np.ones(len(sizes), bool))
    for k, a in (attrs or {}).items():
        a = np.asarray(a, np.float32)
        if a.ndim == 1: m.attributes.new(k, 'FLOAT', 'POINT').data.foreach_set('value', a)
        else: m.attributes.new(k, 'FLOAT_VECTOR', 'POINT').data.foreach_set('vector', a.ravel())
    m.update(calc_edges=True); m.validate()
    o = D.objects.new(name, m); o.pass_index = tag
    if mat: m.materials.append(mat)
    return link(o, coll)

def quads(nu, nv, wrap=False):
    """Faces for a grid of nu rows by nv columns; wrap joins the last column to the first."""
    i = np.arange(nu - 1)[:, None]; j = np.arange(nv if wrap else nv - 1)[None, :]; j2 = (j + 1) % nv
    return np.stack([i * nv + j, i * nv + j2, (i + 1) * nv + j2, (i + 1) * nv + j], -1).reshape(-1, 4)

def sheet(name, H, sx, sy, mat=None, tag=0, at=(0, 0, 0), attrs=None):
    """A surface from an array of heights; row 0 is at -y."""
    n, m = H.shape; y, x = np.meshgrid(np.linspace(-sy / 2, sy / 2, n), np.linspace(-sx / 2, sx / 2, m), indexing='ij')
    v = np.stack([x + at[0], y + at[1], H + at[2]], -1).reshape(-1, 3)
    return mesh(name, v, quads(n, m), mat, tag=tag, attrs={k: a.ravel() for k, a in (attrs or {}).items()})

def tube(path, radii, sides=12, caps=False, rough=None):
    """Vertices and faces for a round pipe along a path."""
    p = np.asarray(path, float); r = np.broadcast_to(np.asarray(radii, float), (len(p),)); t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9
    up = np.array([0, 0, 1.0]) if abs(t[0, 2]) < 0.9 else np.array([1.0, 0, 0]); a = np.cross(t, up); a /= np.linalg.norm(a, axis=1, keepdims=True) + 1e-9; b = np.cross(t, a)
    th = np.linspace(0, TAU, sides, endpoint=False); rr = r[:, None] * (1 + (rough if rough is not None else 0))
    v = p[:, None] + rr[..., None] * (np.cos(th)[None, :, None] * a[:, None] + np.sin(th)[None, :, None] * b[:, None])
    return v.reshape(-1, 3), quads(len(p), sides, True)

def join(parts):
    """Several (verts, faces) into one."""
    vs, fs, n = [], [], 0
    for v, f in parts: vs.append(v); fs.append(np.asarray(f) + n); n += len(v)
    by = {}
    for f in fs: by.setdefault(f.shape[1], []).append(f)
    return np.concatenate(vs), [np.concatenate(x) for x in by.values()]

def lathe(profile, sides=48):
    p = np.asarray(profile, float); th = np.linspace(0, TAU, sides, endpoint=False)
    v = np.stack([p[:, None, 0] * np.cos(th), p[:, None, 0] * np.sin(th), np.broadcast_to(p[:, None, 1], (len(p), sides))], -1)
    return v.reshape(-1, 3), quads(len(p), sides, True)

def box(name, size, at, mat, rot=(0, 0, 0), bevel=0.0, tag=0):
    x, y, z = [s / 2 for s in size]; v = [(a * x, b * y, c * z) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)]
    o = mesh(name, v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], mat, smooth=False, tag=tag); o.location = at; o.rotation_euler = rot
    if bevel: b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 3
    return o

def ball(name, r, at, mat, tag=0, seg=48, squash=1.0):
    t = np.linspace(0, math.pi, seg // 2 + 1); v, f = lathe(np.stack([np.sin(t) * r + 1e-6, -np.cos(t) * r * squash], 1), seg); o = mesh(name, v, f, mat, tag=tag); o.location = at; return o

def scatter(name, objs, pts, rot=None, scale=None, pick=None, tag=None):
    """Thousands of copies that cost nothing: one instance per point."""
    coll = D.collections.new(name + '-things')
    for i, o in enumerate(objs):
        for c in list(o.users_collection): c.objects.unlink(o)
        o.name = f'{name}-{i:03d}'; coll.objects.link(o); o.location = (0, 0, 0)
        if tag is not None: o.pass_index = tag
    n = len(pts); at = {'rot': np.zeros((n, 3)) if rot is None else np.asarray(rot), 'size': np.ones((n, 3)) if scale is None else (np.repeat(np.asarray(scale, float)[:, None], 3, 1) if np.ndim(scale) == 1 else np.asarray(scale)), 'pick': np.random.randint(0, len(objs), n) if pick is None else pick}
    m = D.meshes.new(name); m.vertices.add(n); m.vertices.foreach_set('co', np.asarray(pts, np.float32).ravel())
    for k in ('rot', 'size'): m.attributes.new(k, 'FLOAT_VECTOR', 'POINT').data.foreach_set('vector', np.asarray(at[k], np.float32).ravel())
    m.attributes.new('pick', 'INT', 'POINT').data.foreach_set('value', np.asarray(at['pick'], np.int32)); m.update()
    o = link(D.objects.new(name, m)); t = D.node_groups.new(name, 'GeometryNodeTree')
    t.interface.new_socket('Geometry', in_out='INPUT', socket_type='NodeSocketGeometry'); t.interface.new_socket('Geometry', in_out='OUTPUT', socket_type='NodeSocketGeometry')
    N = t.nodes.new; i, u, p, ci = N('NodeGroupInput'), N('NodeGroupOutput'), N('GeometryNodeInstanceOnPoints'), N('GeometryNodeCollectionInfo'); L = t.links.new
    ci.inputs['Collection'].default_value = coll; ci.inputs['Separate Children'].default_value = True; ci.inputs['Reset Children'].default_value = True
    def named(k, kind): a = N('GeometryNodeInputNamedAttribute'); a.data_type = kind; a.inputs['Name'].default_value = k; return a.outputs[0]
    L(i.outputs[0], p.inputs['Points']); L(ci.outputs[0], p.inputs['Instance']); p.inputs['Pick Instance'].default_value = True
    L(named('pick', 'INT'), p.inputs['Instance Index']); L(named('rot', 'FLOAT_VECTOR'), p.inputs['Rotation']); L(named('size', 'FLOAT_VECTOR'), p.inputs['Scale']); L(p.outputs[0], u.inputs[0])
    o.modifiers.new('GN', 'NODES').node_group = t
    return o

# ---------- noise in numpy ----------
def _h(ix, iy, seed): 
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + seed * 1274126177) & 0xffffffff; n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff; return ((n ^ (n >> 16)) & 0xffffff) / 0xffffff
def vnoise(x, y, seed=0):
    ix, iy = np.floor(x), np.floor(y); fx, fy = x - ix, y - iy; u = fx * fx * fx * (fx * (fx * 6 - 15) + 10); v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    a, b, c, d = _h(ix, iy, seed), _h(ix + 1, iy, seed), _h(ix, iy + 1, seed), _h(ix + 1, iy + 1, seed); return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v
def fbm(x, y, oct=6, gain=0.5, lac=2.03, seed=0, ridge=False):
    s = np.zeros(np.broadcast(x, y).shape); a, t = 1.0, 0.0; w = 1.0
    for i in range(oct):
        n = vnoise(x, y, seed + i * 17)
        if ridge: n = (1 - np.abs(2 * n - 1)) ** 2 * w; w = np.clip(n * 1.8, 0, 1)
        s = s + a * n; t += a; a *= gain; x, y = (0.8 * x - 0.6 * y) * lac + 5.3, (0.6 * x + 0.8 * y) * lac + 1.7
    return s / t
def sstep(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def blur(a, k):
    for ax in (0, 1):
        for _ in range(k): a = (np.roll(a, 1, ax) + 2 * a + np.roll(a, -1, ax)) / 4
    return a

def erode(H, cell, rounds=250, rain=0.012, seed=1, talus=0.9):
    """Rain cutting valleys into rock, on a grid: water flows down, picks up soil, drops it where it slows."""
    W = np.zeros_like(H); S = np.zeros_like(H); F = [np.zeros_like(H) for _ in range(4)]; dt = 0.05; g = 9.8; rng = np.random.default_rng(seed)
    sh = lambda a, d: (np.roll(a, -1, 1), np.roll(a, 1, 1), np.roll(a, -1, 0), np.roll(a, 1, 0))[d]
    for k in range(rounds):
        W = W + dt * rain * (0.5 + rng.random(H.shape)) * 4; T = H + W; out = []
        for d in range(4): out.append(np.maximum(0, F[d] + dt * g * cell * (T - sh(T, d)) * 0.5))
        tot = sum(out) * dt; K = np.minimum(1, W * cell * cell / (tot + 1e-9)); F = [o * K for o in out]
        inn = sh(F[1], 0) + sh(F[0], 1) + sh(F[3], 2) + sh(F[2], 3); W2 = np.maximum(0, W + dt * (inn - sum(F)) / cell ** 2); mean = (W + W2) / 2 + 1e-3
        u = (sh(F[0], 1) - F[1] + F[0] - sh(F[1], 0)) / 2 / (cell * mean); v = (sh(F[2], 3) - F[3] + F[2] - sh(F[3], 2)) / 2 / (cell * mean); sp = np.minimum(np.hypot(u, v), 12); W = W2
        gx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) / (2 * cell); gy = (np.roll(H, -1, 0) - np.roll(H, 1, 0)) / (2 * cell); sl = np.hypot(gx, gy); sn = np.maximum(0.05, sl / np.sqrt(1 + sl * sl))
        cap = 0.35 * sn * sp * np.minimum(1, W * 8); e = np.where(cap > S, 0.45 * (cap - S), 0.35 * (cap - S)) * dt * 6; e = np.clip(e, -S, 0.35); H = H - e; S = S + e
        yy, xx = np.indices(H.shape); xs = (xx - u * dt / cell) % H.shape[1]; ys = (yy - v * dt / cell) % H.shape[0]; x0, y0 = np.floor(xs).astype(int), np.floor(ys).astype(int); a, b = xs - x0, ys - y0; x0 %= H.shape[1]; y0 %= H.shape[0]; x1, y1 = (x0 + 1) % H.shape[1], (y0 + 1) % H.shape[0]
        S = (S[y0, x0] * (1 - a) + S[y0, x1] * a) * (1 - b) + (S[y1, x0] * (1 - a) + S[y1, x1] * a) * b; W *= 1 - 0.012 * dt * 12
        if k % 3 == 0:        # loose rock slides
            for d in range(4): df = H - sh(H, d) - talus * cell; mv = np.maximum(0, df) * 0.12; H = H - mv; H = H + (np.roll(mv, 1, 1), np.roll(mv, -1, 1), np.roll(mv, 1, 0), np.roll(mv, -1, 0))[d]
    return H + S

# ---------- light and lens ----------
def sky(elev, azim, strength=1.0, sun=1.0, dust=1.0, air=1.0, ozone=1.0, disc=True, size=0.545, alt=0, tint=None, extra=None):
    """The real sky: light scattered by air and dust. azim 0 puts the sun straight ahead (+y); positive goes right."""
    w = D.worlds.new('sky'); bpy.context.scene.world = w; w.use_nodes = True; w.node_tree.nodes.clear(); g = G(w.node_tree)
    s = g('ShaderNodeTexSky', p_sky_type='NISHITA', p_sun_elevation=math.radians(elev), p_sun_rotation=math.radians(azim), p_sun_disc=disc, p_sun_intensity=sun, p_sun_size=math.radians(size), p_dust_density=dust, p_air_density=air, p_ozone_density=ozone, p_altitude=alt)
    d = g('ShaderNodeTexCoord').outputs['Generated']; x = g.xyz(d); g.links.new(g.vec(x[0], x[1], g.math('MAXIMUM', x[2], 0.012)), s.inputs['Vector']); c = s.outputs[0]
    if tint: c = g.mix(1.0, c, tint, 'MULTIPLY')
    if extra: c = extra(g, c)
    g.links.new(g('ShaderNodeBackground', Color=c, Strength=strength).outputs[0], g('ShaderNodeOutputWorld').inputs[0]); return w
def plainworld(build, strength=1.0):
    w = D.worlds.new('w'); bpy.context.scene.world = w; w.use_nodes = True; w.node_tree.nodes.clear(); g = G(w.node_tree)
    g.links.new(g('ShaderNodeBackground', Color=build(g) if callable(build) else build, Strength=strength).outputs[0], g('ShaderNodeOutputWorld').inputs[0]); return w
def sun(elev, azim, power, color=(1, 1, 1), size=0.6):
    l = D.lights.new('sun', 'SUN'); l.energy = power; l.color = color[:3] if isinstance(color, tuple) else srgb(color)[:3]; l.angle = math.radians(size); o = link(D.objects.new('sun', l))
    e, a = math.radians(elev), math.radians(azim); d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e))); o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler(); return o
def area(at, to, size, power, color=(1, 1, 1), sy=None):
    l = D.lights.new('area', 'AREA'); l.energy = power; l.color = color[:3] if isinstance(color, tuple) else srgb(color)[:3]; l.size = size
    if sy: l.shape = 'RECTANGLE'; l.size_y = sy
    o = link(D.objects.new('area', l)); o.location = at; o.rotation_euler = (Vector(at) - Vector(to)).to_track_quat('Z', 'Y').to_euler(); return o
def camera(at, to, lens=28, fstop=None, focus=None, shift=0.0, roll=0.0):
    """Lens in mm on a 36 mm tall frame, held upright."""
    c = D.cameras.new('cam'); c.sensor_fit = 'VERTICAL'; c.sensor_height = 36; c.lens = lens; c.shift_y = shift; c.clip_end = 100000; c.clip_start = 0.001
    o = link(D.objects.new('cam', c)); o.location = at; q = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y'); o.rotation_euler = (q @ Euler((0, 0, math.radians(roll))).to_quaternion()).to_euler()
    if fstop: c.dof.use_dof = True; c.dof.aperture_fstop = fstop; c.dof.focus_distance = focus if focus else (Vector(to) - Vector(at)).length
    bpy.context.scene.camera = o; return o
def haze(density, color=(1, 1, 1), aniso=0.5, size=(200, 200, 60), at=(0, 0, 0), falloff=None, build=None):
    """Air you can see."""
    def b(g):
        d = density
        if falloff: d = g.mul(density, g.math('EXPONENT', g.mul(g.xyz(g.pos())[2], -1.0 / falloff)))
        if build: d = build(g, d)
        return {'Volume': g('ShaderNodeVolumePrincipled', Color=color, Density=d, Anisotropy=aniso)}
    return box('haze', size, at, material('haze', b))
def exposure(ev=0.0, look='AgX - Medium High Contrast', gamma=1.0):
    v = bpy.context.scene.view_settings; v.view_transform = 'AgX'; v.look = look; v.exposure = ev; v.gamma = gamma

def shoot(path, w, h, spp, bounces=8, masks=True, volume=1):
    s = bpy.context.scene; r = s.render; c = s.cycles; r.resolution_x, r.resolution_y, r.resolution_percentage = w, h, 100
    c.samples = spp; c.use_adaptive_sampling = True; c.adaptive_threshold = 0.015; c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'; c.denoising_input_passes = 'RGB_ALBEDO_NORMAL'
    c.max_bounces = bounces; c.diffuse_bounces = min(4, bounces); c.glossy_bounces = min(6, bounces); c.transmission_bounces = bounces + 4; c.transparent_max_bounces = 24; c.volume_bounces = volume; c.sample_clamp_indirect = 8; c.caustics_reflective = False; c.blur_glossy = 0.5
    c.volume_step_rate = 1; c.volume_max_steps = 256; r.use_persistent_data = False; r.film_transparent = False
    r.image_settings.file_format = 'PNG'; r.image_settings.color_mode = 'RGB'; r.filepath = path + '.png'
    t = time.time(); bpy.ops.render.render(write_still=True); print('RENDERED', path, round(time.time() - t), 's')
    if not masks: return
    # what is where: red says which kind of thing (1 water, 2 sways, 3 glows, 4 clouds, 5 fish, 6 floats), blue how near, and the sky is left out
    def b(g):
        i = g('ShaderNodeObjectInfo').outputs['Object Index']; z = g('ShaderNodeCameraData').outputs['View Z Depth']; k = s.get('near', 4.0)
        return g('ShaderNodeEmission', Color=g('ShaderNodeCombineColor', Red=g.mul(i, 0.1), Green=0.0, Blue=g.math('DIVIDE', k, g.add(z, k))).outputs[0], Strength=1.0)
    for o in list(s.objects):
        if o.name.startswith(('haze', 'hide')): o.hide_render = True
    bpy.context.view_layer.material_override = material('mask', b); r.film_transparent = True; r.image_settings.color_mode = 'RGBA'; s.view_settings.view_transform = 'Raw'; s.view_settings.look = 'None'; s.view_settings.exposure = 0
    if s.camera.data.dof.use_dof: s.camera.data.dof.use_dof = False
    c.samples = 12; c.use_denoising = False; c.max_bounces = 0; r.resolution_x, r.resolution_y = w // 2, h // 2; r.filepath = path + '-mask.png'; bpy.ops.render.render(write_still=True)
