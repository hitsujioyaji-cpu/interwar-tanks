"""Turns a full-detail tank model into a game-ready one. Reads the source, never writes to it.

  blender -b --factory-startup --python convert_tank.py -- tanks/ft17.json <output folder> [--texture 4096] [--no-wear] [--original]

--texture N   texture size. --no-wear    ignore the model's own _WEAR data. Models without it get shading but no worn edges.
--original    also save the full-detail model as <name>_original.glb, to compare with.

Spaces: "source" = Blender's view of the source file: x left, y towards the tail, z up. This is also the space the paint is worked out in.
"game" = turned to face +Y in Blender, which is -Z (forward) in Godot; origin on the ground, middle of the tracks.
"""
import bpy, bmesh, json, math, sys, time
import numpy as np
from pathlib import Path
from mathutils import Matrix, Vector
from mathutils.kdtree import KDTree
T0 = time.time(); say = lambda *a: print(f'[{time.time() - T0:6.1f}s]', *a, flush=True)
arg = sys.argv[sys.argv.index('--') + 1:]; here = Path(__file__).resolve().parent
cfg_path = Path(arg[0]) if Path(arg[0]).exists() else here / arg[0]
C = json.loads(cfg_path.read_text()); OUT = Path(arg[1]); OUT.mkdir(parents=True, exist_ok=True); NAME = C['name']
SIZE = int(arg[arg.index('--texture') + 1]) if '--texture' in arg else C['texture']
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
SC = bpy.context.scene

# ---------- small mesh helpers. A mesh is a dict: v (n,3), f (m,3), n corner normals (m,3,3), w wear per vertex (n,4), z zone per face
def grab(o, zone):
    m = o.data; m.calc_loop_triangles(); nv, nt = len(m.vertices), len(m.loop_triangles)
    v = np.empty(nv * 3, 'f4'); m.vertices.foreach_get('co', v); f = np.empty(nt * 3, 'i4'); m.loop_triangles.foreach_get('vertices', f)
    n = np.empty(nt * 9, 'f4'); m.loop_triangles.foreach_get('split_normals', n); M = np.array(o.matrix_world, 'f4'); v = v.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
    a = m.attributes.get('_WEAR'); w = None
    if a is not None and '--no-wear' not in arg: w = np.empty(nv * 4, 'f4'); a.data.foreach_get(WEAR_KEY if a.data_type == 'BYTE_COLOR' else 'color', w); w = w.reshape(-1, 4)
    return dict(v=v, f=f.reshape(-1, 3), n=n.reshape(-1, 3, 3) @ M[:3, :3].T, w=w, z=np.full(nt, zone, 'i4'))
def pick(m, mask):
    f = m['f'][mask]; u, i = np.unique(f, return_inverse=True); return dict(v=m['v'][u], f=i.reshape(-1, 3), n=m['n'][mask], w=None if m['w'] is None else m['w'][u], z=m['z'][mask])
def join(ms):
    o = np.cumsum([0] + [len(m['v']) for m in ms]); return dict(v=np.concatenate([m['v'] for m in ms]), f=np.concatenate([m['f'] + k for m, k in zip(ms, o)]), n=np.concatenate([m['n'] for m in ms]), w=None if any(m['w'] is None for m in ms) else np.concatenate([m['w'] for m in ms]), z=np.concatenate([m['z'] for m in ms]))
def loose(m):
    _, w = np.unique(m['v'].round(5), axis=0, return_inverse=True); g = w.ravel()[m['f']]; lab = np.arange(g.max() + 1)
    while True:
        new = lab.copy(); np.minimum.at(new, g.ravel(), np.repeat(lab[g].min(1), 3)); new = new[new]
        if (new == lab).all(): break
        lab = new
    c = lab[g[:, 0]]; return [pick(m, c == k) for k in np.unique(c)]
box = lambda m: (m['v'].min(0), m['v'].max(0)); mid = lambda m: sum(box(m)) / 2
def move(m, R=None, t=(0, 0, 0)):
    R = np.eye(3) if R is None else np.array(R, float); return {**m, 'v': (m['v'] @ R.T + np.array(t)).astype('f4'), 'n': (m['n'] @ R.T).astype('f4')}
ZONE_SLOTS = [bpy.data.materials.new(f'zone_{i:02d}') for i in range(max(C['zones'].values()) + 1)] # the zone is kept as the material number: without real materials, joining objects loses it
def make(name, m, weld=False):
    me = bpy.data.meshes.new(name); me.from_pydata(m['v'].tolist(), [], m['f'].tolist())
    for z in ZONE_SLOTS: me.materials.append(z)
    me.polygons.foreach_set('material_index', m['z']); me.polygons.foreach_set('use_smooth', np.ones(len(m['f']), bool))
    if m['w'] is not None:
        for key, cols in (('wear', [0, 1, 2]), ('open', [3, 3, 3])):
            a = me.attributes.new(key, 'FLOAT_COLOR', 'POINT'); c = np.ones((len(m['v']), 4), 'f4'); c[:, :3] = m['w'][:, cols]; a.data.foreach_set('color', c.ravel())
    if not weld: me.normals_split_custom_set(m['n'].reshape(-1, 3).tolist())
    o = bpy.data.objects.new(name, me); SC.collection.objects.link(o)
    if weld: o = applied(o, 'WELD', merge_threshold=2e-5)
    return o
def applied(o, kind, **k):
    mod = o.modifiers.new('m', kind)
    for a, b in k.items(): setattr(mod, a, b)
    dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg); o.modifiers.clear(); old = o.data; o.data = me; bpy.data.meshes.remove(old); return o
def heal(o):
    """Merges flat areas back into plain faces. Closes the hairline cracks left where a long edge was split on one side only: they stop the reduction."""
    for _ in range(2):
        bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(.5), use_dissolve_boundaries=True, verts=bm.verts[:], edges=bm.edges[:], delimit=set()); bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.verts.index_update()
        v = [x.co[:] for x in bm.verts]; f = {}
        for x in bm.faces: k = [y.index for y in x.verts]; f.setdefault(tuple(sorted(k)), (k, x.material_index))
        bm.free(); me = o.data; me.clear_geometry(); me.from_pydata(v, [], [a for a, _ in f.values()]); me.polygons.foreach_set('material_index', [z for _, z in f.values()]); me.polygons.foreach_set('use_smooth', [True] * len(f))
    return o
def drop_hidden(o, m):
    """Deletes faces that no light reaches: buried ends of bolts, plates behind plates."""
    if m['w'] is None: return 0
    kd = KDTree(len(m['v']))
    for i, p in enumerate(m['v']): kd.insert(p, i)
    kd.balance(); w = m['w'][:, 3]; bm = bmesh.new(); bm.from_mesh(o.data); bad = []
    for x in bm.faces:
        c = x.calc_center_median(); q = [c] + [c.lerp(y.co, .8) for y in x.verts]
        if all(max(w[i] for _, i, _ in kd.find_n(a, 3)) <= .004 for a in q): bad.append(x)
    n = len(bad); bmesh.ops.delete(bm, geom=bad, context='FACES'); bm.to_mesh(o.data); bm.free(); return n
tris = lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons)
def reduce(o, n, keep_low=0.):
    """keep_low: leave points within this height (m) of the lowest one alone, for the ridge on a track link."""
    k = tris(o); more = {}
    if n >= k: return o
    if keep_low:
        z = [x.co.z for x in o.data.vertices]; g = o.vertex_groups.new(name='free'); g.add([i for i, a in enumerate(z) if a >= min(z) + keep_low], 1., 'REPLACE'); more = dict(vertex_group='free', vertex_group_factor=1.)
    applied(o, 'DECIMATE', decimate_type='COLLAPSE', ratio=n / k, use_collapse_triangulate=True, **more); o.vertex_groups.clear(); return o
def skin(o, src, size):
    """One closed skin around all pieces: the only thing that survives a very strong reduction. Zones come from the nearest original face."""
    o.data.validate(); applied(o, 'REMESH', mode='VOXEL', voxel_size=size, use_smooth_shade=True); m = HIGH[src]; c = m['v'][m['f']].mean(1); kd = KDTree(len(c))
    for i, q in enumerate(c): kd.insert(q, i)
    kd.balance(); o.data.materials.clear()
    for z in ZONE_SLOTS: o.data.materials.append(z)
    return o, kd, m['z']
def only(*obs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[-1]

# ---------- read. Blender stores _WEAR as a colour, so find out which reading gives the file's own numbers back
import struct
raw = open(C['source'], 'rb').read(); n = struct.unpack('<I', raw[12:16])[0]; J = json.loads(raw[20:20 + n]); bin0 = 28 + n
def first_wear():
    p = J['meshes'][0]['primitives'][0]['attributes']
    if '_WEAR' not in p: return None
    a = J['accessors'][p['_WEAR']]; b = J['bufferViews'][a['bufferView']]
    return J['meshes'][0]['name'], np.frombuffer(raw, 'u1', a['count'] * 4, bin0 + b.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, 4) / 255. if a['componentType'] == 5121 else None
bpy.ops.import_scene.gltf(filepath=C['source']); fw = first_wear(); WEAR_KEY = 'color'
if fw and fw[1] is not None:
    a = bpy.data.objects[fw[0]].data.attributes['_WEAR']; err = {}
    for key in ('color', 'color_srgb'):
        x = np.empty(len(a.data) * 4, 'f4'); a.data.foreach_get(key, x); err[key] = float(abs(np.sort(x.reshape(-1, 4)[:, 0]) - np.sort(fw[1][:, 0])).mean()) if len(a.data) == len(fw[1]) else 9.
    WEAR_KEY = min(err, key=err.get); say('wear data read as', WEAR_KEY, err)
    if err[WEAR_KEY] > .003: sys.exit('the _WEAR data did not survive the import')
SRC = {o.name: grab(o, C['zones'][o.name.split('__')[0]]) for o in bpy.data.objects if o.type == 'MESH' and o.name.split('__')[0] in C['zones']}
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
if C.get('drop_inner_walls'): # the inner side of the armour (blue wear value 0.5) is never seen from outside
    for k, m in SRC.items():
        if m['w'] is not None:
            b = m['w'][m['f']][:, :, 2]; q = ((b > .3) & (b < .75)).all(1)
            if q.any() and not q.all(): SRC[k] = pick(m, ~q); say('left out', int(q.sum()), 'inner wall triangles of', k)
total = sum(len(m['f']) for m in SRC.values()); say('read', len(SRC), 'meshes', total, 'triangles')
has_wear = all(m['w'] is not None for m in SRC.values())
zone_of = lambda names: join([m for k, m in SRC.items() if k.split('__')[0] in names])
HIGH = {p: zone_of(z) for p, z in C['parts'].items()}
for mv in C.get('move_pieces', []):
    ps = loose(HIGH[mv['from']]); d = [np.linalg.norm(mid(p) - mv['at']) for p in ps]; i = int(np.argmin(d)); say('move', mv['what'], len(ps[i]['f']), 'triangles,', round(d[i] * 1000, 1), 'mm from the given point')
    if d[i] > .02: sys.exit('piece not found: ' + mv['what'])
    HIGH[mv['to']] = join([HIGH[mv['to']], ps.pop(i)]); HIGH[mv['from']] = join(ps)

# ---------- tracks: pose of every link from its surface, then the two pins that neighbouring links share
def pose(m):  # area-weighted centre and long axis in the side view (y, z): does not depend on how the link is cut into triangles
    p = m['v'][m['f']][:, :, 1:].astype(float); q = m['v'][m['f']].astype(float); a = np.linalg.norm(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]), axis=1); a /= a.sum(); c = (a[:, None] * p.mean(1)).sum(0)
    s = np.concatenate([p, p.mean(1, keepdims=True) * 1], 1) - c; w = np.array([1, 1, 1, 9]) / 12; K = np.einsum('i,j,ijk,ijl->kl', a, w, s, s); e, V = np.linalg.eigh(K); return c, V[:, 1]
links = loose(zone_of([C['tracks']])); TR = {}
for side, sg in (('L', 1), ('R', -1)):
    L = [m for m in links if mid(m)[0] * sg > 0]; P = [pose(m) for m in L]; c = np.array([p[0] for p in P]); ang = np.arctan2(*(c - c.mean(0)).T[::-1])
    # walk to the nearest unused neighbour, starting on the ground and going towards the tail
    k0 = int(np.argmin(c[:, 1] + abs(c[:, 0] - c[:, 0].mean()) * .05)); order = [k0]; left = set(range(len(L))) - {k0}; prev = np.array([1., 0])
    while left: i = order[-1]; j = min(left, key=lambda j: np.linalg.norm(c[j] - c[i]) - .02 * ((c[j] - c[i]) @ prev)); prev = (c[j] - c[i]) / np.linalg.norm(c[j] - c[i]); order.append(j); left.remove(j)
    c = c[order]; d = np.array([P[i][1] for i in order]); t = np.roll(c, -1, 0) - np.roll(c, 1, 0); d *= np.sign((d * t).sum(1))[:, None]; nrm = np.stack([-d[:, 1], d[:, 0]], 1); N = len(c); A = np.zeros((2 * N, 4)); b = np.zeros(2 * N)
    for i in range(N): # front pin of link i (local a,h) = rear pin of link i+1
        j = (i + 1) % N; A[2 * i:2 * i + 2, 0] = d[i]; A[2 * i:2 * i + 2, 1] = nrm[i]; A[2 * i:2 * i + 2, 2] = -d[j]; A[2 * i:2 * i + 2, 3] = -nrm[j]; b[2 * i:2 * i + 2] = c[j] - c[i]
    x, *_ = np.linalg.lstsq(A, b, rcond=None); res = np.linalg.norm((A @ x - b).reshape(-1, 2), axis=1); pins = c + d * x[0] + nrm * x[1]; step = np.linalg.norm(pins - np.roll(pins, 1, 0), axis=1)
    TR[side] = dict(links=[L[i] for i in order], pins=pins, d=d, x=x); say(f'track {side}: {N} links, pins fit within {res.max() * 1000:.1f} mm, pitch {step.mean() * 1000:.1f} mm ({step.min() * 1000:.1f}-{step.max() * 1000:.1f})')
tl = TR['L']; yc = float((tl['pins'][:, 0].min() + tl['pins'][:, 0].max()) / 2); xl = float(np.mean([mid(m)[0] for m in tl['links']]))
i0 = min(range(len(tl['links'])), key=lambda i: abs(tl['pins'][i][0] - yc) + (9 if tl['pins'][i][1] > .5 * tl['pins'][:, 1].max() else 0)); a, b = tl['pins'][i0 - 1], tl['pins'][i0]; link_mid = (a + b) / 2; HIGH['Link'] = tl['links'][i0]
def u(m): q = m['v'][m['f']].astype(float); a = np.linalg.norm(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]), axis=1); return (a * (q.mean(1)[:, 0] - mid(m)[0])).sum() / a.sum() * 1000 # mm from the middle to the centre of the surface
mirrored = bool(np.sign(u(TR['L']['links'][i0])) != np.sign(u(TR['R']['links'][i0]))) and bool(abs(u(TR['L']['links'][i0])) > .5); say('link shape skew L/R', round(u(TR['L']['links'][i0]), 2), round(u(TR['R']['links'][i0]), 2), '-> right side mirrored:', mirrored)

# ---------- wheels: single wheels, front to back; equal ones share one mesh and one place in the texture
wheels = []; kinds = []
for side, sg in (('L', 1), ('R', -1)):
    W = sorted([m for m in loose(zone_of([C['wheels']])) if mid(m)[0] * sg > 0], key=lambda m: mid(m)[1])
    for i, m in enumerate(W):
        lo, hi = box(m); r = float((hi - lo)[1:].max() / 2); wheels.append(dict(id=f'Wheel_{side}_{i + 1:02d}', side=side, m=m, c=mid(m), r=r, width=float(hi[0] - lo[0])))
for w in wheels:
    k = next((k for k in kinds if abs(k['r'] - w['r']) < .002 and abs(k['width'] - w['width']) < .004), None)
    if k is None: k = dict(name=f'WheelKind_{len(kinds)}', r=w['r'], width=w['width'], ref=w); kinds.append(k); HIGH[k['name']] = w['m']
    w['kind'] = k
say(len(wheels), 'wheels of', len(kinds), 'kinds, radius', [round(k['r'], 3) for k in kinds]); ztop = tl['pins'][:, 1].max()

# ---------- reduced meshes, in source space: a near sheet, and a far sheet with the wheels joined to the hull
SHEETS = {'': {}, '_far': {}}; SRC_OF = {}; HIGH['HullFar'] = join([HIGH['Hull'], zone_of([C['wheels']])]); b = C['budget']
large = lambda m: join([q for q in loose(m) if (box(q)[1] - box(q)[0]).max() >= C.get('thin_min', 0)]) # small fittings do not show in the farthest version
OWN = {}
def own_parts(p):
    """Large thin plates that the overall reduction would crumple get their own share of triangles: "own": {"<part>": {"<zone>": [near or first far version, next, ...]}}"""
    m = HIGH[p]; OWN[p] = []
    for q, shares in C.get('own', {}).get(p, {}).items():
        z = C['zones'][q]; ps = loose(pick(m, m['z'] == z)); big = [a for a in ps if (box(a)[1] - box(a)[0]).max() >= C.get('thin_min', 0)]; small = [a for a in ps if (box(a)[1] - box(a)[0]).max() < C.get('thin_min', 0)]
        OWN[p].append((heal(make(p + '_' + q, {**join(big), 'w': None}, weld=True)), list(shares))); m = join([pick(m, m['z'] != z)] + small)
    return m
def low(sheet, name, src, base, n):
    plates = []
    for ob, shares in OWN.get(src, []):
        q = ob.copy(); q.data = ob.data.copy(); SC.collection.objects.link(q); k = shares.pop(0); plates.append(reduce(q, k)); n -= tris(q)
    low_rest(sheet, name, src, base, n)
    if plates: o = SHEETS[sheet][name]; only(*plates, o); bpy.ops.object.join(); say(f'{name:13s} with its large plates {tris(o)}')
def low_rest(sheet, name, src, base, n):
    o = base.copy(); o.data = base.data.copy(); o.name = name; SC.collection.objects.link(o); start = tris(o); keep = C.get('link_keep_low', .02) if src == 'Link' else 0.
    if name.endswith('_LOD2') and (src != 'Gun' or 'gun_skin' in C) and src not in C.get('no_skin', []):
        thin = [C['zones'][q] for q in C.get('thin_zones', {})] if src == 'HullFar' else [] # plates thinner than the skin's grid would vanish: reduce them on their own
        extra = [reduce(heal(make(name + q, {**large(pick(HIGH[src], HIGH[src]['z'] == C['zones'][q])), 'w': None}, weld=True)), k) for q, k in C.get('thin_zones', {}).items()] if thin else []
        o, kd, z = skin(o, src, C['gun_skin'] if src == 'Gun' else .035); reduce(o, n - sum(tris(q) for q in extra)); o.data.polygons.foreach_set('material_index', [int(z[kd.find(q.center)[1]]) for q in o.data.polygons])
        if extra: only(*extra, o); bpy.ops.object.join()
        SHEETS[sheet][name] = o; SRC_OF[name] = src; say(f'{name:13s}{len(HIGH[src]["f"]):8d} -> skin -> {tris(o):6d}  (asked {n})'); return
    reduce(o, int(n * 1.06), keep); h = drop_hidden(o, HIGH[src]) if src != 'Link' and not src.startswith('Wheel') else 0; reduce(o, n, keep); SHEETS[sheet][name] = o; SRC_OF[name] = src; say(f'{name:13s}{len(HIGH[src]["f"]):8d} -> healed {start:6d} -> {tris(o):6d}  (asked {n}, hidden {h})')
for p in list(HIGH):
    base = heal(make(p, {**own_parts(p), 'w': None}, weld=True)); k = next((k for k in kinds if k['name'] == p), None)
    if p != 'HullFar': low('', p, p, base, b['link'] if p == 'Link' else b[p] if p in b else b['wheel_big'] if k['r'] > .2 else b['wheel_small'])
    if not k and p != 'Hull':
        for i, bf in enumerate(C['budget_far']):
            q = {'HullFar': 'Hull', 'Link': 'link'}.get(p, p)
            if q in bf: low('_far', f'{q.capitalize()}_LOD{i + 1}', p, base, bf[q])
    bpy.data.objects.remove(base)
    for ob, _ in OWN.pop(p, []): bpy.data.objects.remove(ob)

# ---------- unwrap each sheet
def unwrap(sheet, size):
    LOW = SHEETS[sheet]
    for i, o in enumerate(LOW.values()): a = o.data.attributes.new('part', 'INT', 'FACE'); a.data.foreach_set('value', np.full(len(o.data.polygons), i, 'i4'))
    only(*LOW.values()); bpy.ops.object.join(); J1 = bpy.context.active_object; bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(C.get('uv_angle', 60)), island_margin=0, area_weight=.4, correct_aspect=False, scale_to_bounds=False); bpy.ops.uv.average_islands_scale(); bpy.ops.object.mode_set(mode='OBJECT')
    me = J1.data; part = np.empty(len(me.polygons), 'i4'); me.attributes['part'].data.foreach_get('value', part); uv = np.empty(len(me.loops) * 2, 'f4'); me.uv_layers.active.data.foreach_get('uv', uv); uv = uv.reshape(-1, 2); lp = np.repeat(part, 3); sc = C['uv_scale']
    for i, p in enumerate(LOW): uv[lp == i] *= sc['wheel'] if p.startswith('Wheel') else sc.get(p.split('_')[0], 1.) * (C.get('uv_scale_lod2', .6) if p.endswith('_LOD2') else 1.)
    me.uv_layers.active.data.foreach_set('uv', uv.ravel()); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method='FRACTION', margin=C.get('uv_margin_px', 2) / size, shape_method='CONCAVE'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.seams_from_islands(mark_seams=True, mark_sharp=True); bpy.ops.object.mode_set(mode='OBJECT')
    uv = np.empty(len(me.loops) * 2, 'f4'); me.uv_layers.active.data.foreach_get('uv', uv); uv = uv.reshape(-1, 3, 2); v = np.empty(len(me.vertices) * 3, 'f4'); me.vertices.foreach_get('co', v); v = v.reshape(-1, 3); f = np.empty(len(me.loops), 'i4'); me.loops.foreach_get('vertex_index', f); f = f.reshape(-1, 3)
    e1, e2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]; ua = abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]) / 2; wa = np.linalg.norm(np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]), axis=1) / 2
    say(f'sheet {sheet or "near"}: {ua.sum() * 100:.0f}% full, surface {wa.sum():.1f} m2, one pixel = {1000 / math.sqrt(ua.sum() * size ** 2 / wa.sum()):.1f} mm on average at {size}')
    only(J1); names = list(LOW); LOW.clear()
    for i, p in enumerate(names):
        o = J1.copy(); o.data = J1.data.copy(); o.name = p + '_low'; SC.collection.objects.link(o); bm = bmesh.new(); bm.from_mesh(o.data); ly = bm.faces.layers.int['part']; bmesh.ops.delete(bm, geom=[x for x in bm.faces if x[ly] != i], context='FACES'); bm.to_mesh(o.data); bm.free(); o.data.attributes.remove(o.data.attributes['part']); LOW[p] = o
    bpy.data.objects.remove(J1)
SIZES = {'': SIZE, '_far': C.get('texture_far', 1024)}
for k, z in SIZES.items(): unwrap(k, z)
if '--stop' in arg: sys.exit(0)

# ---------- bake
SC.render.engine = 'CYCLES'; pr = bpy.context.preferences.addons['cycles'].preferences
for t in ('OPTIX', 'CUDA'):
    try:
        pr.compute_device_type = t; pr.get_devices()
        for d in pr.devices: d.use = d.type == t
        SC.cycles.device = 'GPU'; break
    except Exception as e: say(t, 'not available', e)
say('bake on', SC.cycles.device, pr.compute_device_type); SC.cycles.use_denoising = False; HO = {p: make(p + '_high', m) for p, m in HIGH.items()}
def material(name, build):
    m = bpy.data.materials.new(name); t = m.node_tree; t.nodes.clear(); o = t.nodes.new('ShaderNodeOutputMaterial'); e = t.nodes.new('ShaderNodeEmission'); t.links.new(e.outputs[0], o.inputs[0]); t.links.new(build(t), e.inputs[0]); return m
def attr(key):
    def f(t): a = t.nodes.new('ShaderNodeAttribute'); a.attribute_type = 'GEOMETRY'; a.attribute_name = key; return a.outputs['Color']
    return f
def ao(dist):
    def f(t): a = t.nodes.new('ShaderNodeAmbientOcclusion'); a.samples = 16; a.inputs['Distance'].default_value = dist; return a.outputs['AO']
    return f
IMG = {}
def bake(sheet, key, kind, mat, samples):
    LOW, SIZE = SHEETS[sheet], SIZES[sheet]; key += sheet; im = bpy.data.images.new(key, SIZE, SIZE, float_buffer=True, alpha=False, is_data=True); IMG[key] = im; tm = bpy.data.materials.new('target_' + key); nd = tm.node_tree.nodes.new('ShaderNodeTexImage'); nd.image = im; tm.node_tree.nodes.active = nd
    SC.cycles.samples = samples; first = True
    for p, lo in LOW.items():
        hi = HO[SRC_OF[p]]; hi.data.materials.clear(); hi.data.materials.append(mat); hi.data.polygons.foreach_set('material_index', np.zeros(len(hi.data.polygons), 'i4')); zones = np.empty(len(lo.data.polygons), 'i4'); lo.data.polygons.foreach_get('material_index', zones); lo.data.materials.clear(); lo.data.materials.append(tm); lo.data.polygons.foreach_set('material_index', np.zeros(len(zones), 'i4'))
        for x in HO.values(): x.hide_render = has_wear and x is not hi # nothing else to load: much faster
        only(hi, lo); r = .08 if p.endswith('_LOD2') and SRC_OF[p] != 'Gun' else .045 if sheet and p != 'Link_LOD1' else .012 if p in C['parts'] else .008
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=r, max_ray_distance=r * 2.5, margin=6, margin_type='EXTEND', use_clear=first, normal_space='TANGENT'); first = False; lo.data.polygons.foreach_set('material_index', zones); lo['zones'] = sorted(set(zones.tolist()))
    say('baked', key); a = np.empty(SIZE * SIZE * 4, 'f4'); im.pixels.foreach_get(a); return a.reshape(SIZE, SIZE, 4)
def save(name, a, chans):
    n = len(a); im = bpy.data.images.new(name, n, n, alpha=chans == 4, is_data=True); im.alpha_mode = 'CHANNEL_PACKED'; x = np.ones((n, n, 4), 'f4'); x[:, :, :chans] = a[:, :, :chans]; im.pixels.foreach_set(x.ravel()); im.filepath_raw = str(OUT / f'{NAME}_{name}.png'); im.file_format = 'PNG'; im.save(); say('saved', im.filepath_raw)
plain = material('plain', attr('wear'))
for q in SHEETS:
    save('normal' + q, bake(q, 'normal', 'NORMAL', plain, 16), 3)
    if has_wear: w3 = bake(q, 'wear', 'EMIT', plain, 16)[:, :, :3]; op = bake(q, 'open', 'EMIT', material('open', attr('open')), 16)[:, :, :1]
    else:
        say('no wear data in the model: shading is worked out, edges stay unworn'); w3 = np.ones((SIZES[q], SIZES[q], 3), 'f4'); w3[:, :, 2] = 0; op = bake(q, 'open', 'EMIT', material('open', ao(1.2)), 32)[:, :, :1]
    save('wear' + q, np.concatenate([w3, op], 2), 4)
LOW, FAR = SHEETS[''], SHEETS['_far']

# ---------- game space, zones in the second UV set, pivots, far versions, export
TURN = np.array([[-1, 0, 0], [0, -1, 0], [0, 0, 1.]]); game = lambda p: TURN @ (np.asarray(p, float) - [0, yc, 0])
def finish(o, pivot, name, spin=False): # source space -> game space around its pivot
    M = Matrix(TURN.tolist()).to_4x4() @ Matrix.Translation(-Vector(np.asarray(pivot, float).tolist())); o.data.transform(M)
    if spin: o.data.transform(Matrix.Rotation(math.pi, 4, 'Z'))
    o.data.validate(); o.name = o.data.name = name; return o
def zone_uv(o):
    say('zones', o.name, list(o['zones']))
    z = np.empty(len(o.data.polygons), 'i4'); o.data.polygons.foreach_get('material_index', z); u2 = o.data.uv_layers.new(name='zone', do_init=False); a = np.zeros((len(z) * 3, 2), 'f4'); a[:, 0] = np.repeat((z + .5) / 16, 3); a[:, 1] = 1; u2.data.foreach_set('uv', a.ravel()); o.data.materials.clear(); o.data.uv_layers.active_index = 0
def dup(o, name): q = o.copy(); q.data = o.data.copy(); q.name = name; SC.collection.objects.link(q); return q
for o in [*LOW.values(), *FAR.values()]: zone_uv(o)
for o in HO.values(): bpy.data.objects.remove(o)
tp, gp = np.array(C['turret_pivot']), np.array(C['gun_pivot']); piv = {'Hull': np.array([0, yc, 0]), 'Turret': tp, 'Gun': gp}; link_c = np.array([xl, *link_mid]); made = []; count = {}
def place(o, parent, loc):
    o.parent = parent; o.location = Vector(np.asarray(loc, float).tolist()); made.append(o); return o
hull = place(finish(LOW['Hull'], piv['Hull'], 'Hull'), None, (0, 0, 0)); tur = place(finish(LOW['Turret'], tp, 'Turret'), hull, game(tp)); gun = place(finish(LOW['Gun'], gp, 'Gun'), tur, TURN @ (gp - tp))
mz = bpy.data.objects.new('Muzzle', None); SC.collection.objects.link(mz); place(mz, gun, TURN @ (np.array(C['muzzle']) - gp)); count['near'] = tris(hull) + tris(tur) + tris(gun); wj = []
for w in wheels:
    o = finish(dup(LOW[w['kind']['name']], w['id']), w['kind']['ref']['c'], w['id'], spin=w['side'] != w['kind']['ref']['side']); place(o, hull, game(w['c'])); count['near'] += tris(o); flip = w['side'] != w['kind']['ref']['side']; wj.append(dict(id=w['id'], radius=round(w['r'], 4), centre=np.round(game(w['c']), 4).tolist(), spun=flip, rest=np.round(game(w['kind']['ref']['c']), 4).tolist()))
for i in range(len(C['budget_far'])):
    s = f'_LOD{i + 1}'; q = {k: FAR.get(k + s) for k in ('Hull', 'Turret', 'Gun', 'Link')}
    for k, pv, up in (('Hull', piv['Hull'], hull), ('Turret', tp, tur), ('Gun', gp, gun), ('Link', link_c, None)):
        if q[k]: place(finish(q[k], pv, k + s), up, (0, 0, 0))
    count['far' + str(i + 1)] = sum(tris(q[k]) for k in ('Hull', 'Turret', 'Gun'))
    if q['Link']: count['link_far'] = tris(q['Link'])
place(finish(LOW['Link'], link_c, 'Link'), None, (0, 0, 0)); count['link'] = tris(LOW['Link'])
def export(path, obs):
    only(*obs); bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True, export_materials='NONE', export_tangents=True, export_normals=True, export_texcoords=True, export_yup=True, export_animations=False, export_apply=False, export_attributes=False)
export(OUT / f'{NAME}.glb', made)
g2 = lambda p: [round(float(p[0]), 5), round(float(p[2]), 5), round(float(-p[1]), 5)] # Blender game space -> Godot
info = dict(name=NAME, texture=SIZE, source_triangles=total, triangles=count, paint_origin_z=round(yc, 5), zones=C['zones'], turret=g2(game(tp)), gun=g2(TURN @ (gp - tp)), muzzle=g2(TURN @ (np.array(C['muzzle']) - gp)),
    wheels=[{**w, 'centre': g2(w['centre']), 'rest': g2(w['rest'])} for w in wj],
    track=dict(x=round(xl, 5), width=round(float((box(HIGH['Link'])[1] - box(HIGH['Link'])[0])[0]), 4), links=len(tl['pins']), right_mirrored=mirrored, link_rest=g2(game(link_c)), pins={s: [[round(float(p[1]), 5), round(float(p[0] - yc), 5)] for p in TR[s]['pins']] for s in 'LR'}), **({'muzzles': [g2(TURN @ (np.array(q) - gp)) for q in C['muzzles']]} if 'muzzles' in C else {}), notes=C.get('notes', []) + ['track.pins: [height, z] in Godot space, one per link, starting on the ground and running to the tail.', 'Triangles do not include the track links.'])
(OUT / f'{NAME}_tank.json').write_text(json.dumps(info, indent=1)); say('triangles', count)
if '--original' in arg: # wear and zone travel in the two UV sets
    obs = []
    for p in HIGH:
        if p.startswith('WheelKind') or p in ('Link', 'HullFar'): continue
        m = HIGH[p]; obs.append((p, m))
    obs += [('Wheels', zone_of([C['wheels']])), ('Tracks', zone_of([C['tracks']]))]; hs = []
    for p, m in obs:
        o = make(p + '_o', m); f = m['f'].ravel(); w = m['w'] if m['w'] is not None else np.ones((len(m['v']), 4), 'f4')
        for key, a in (('a', w[f][:, :2]), ('b', np.stack([(np.repeat(m['z'], 3) + .25 + .5 * (w[f, 2] > .5)) / 16, w[f, 3]], 1))): l = o.data.uv_layers.new(name=key, do_init=False); l.data.foreach_set('uv', np.stack([a[:, 0], 1 - a[:, 1]], 1).astype('f4').ravel())
        for k in ('wear', 'open'):
            if k in o.data.attributes: o.data.attributes.remove(o.data.attributes[k])
        o.data.transform(Matrix(TURN.tolist()).to_4x4() @ Matrix.Translation((0, -yc, 0))); o.data.materials.clear(); hs.append(o)
    only(*hs); bpy.ops.export_scene.gltf(filepath=str(OUT / f'{NAME}_original.glb'), export_format='GLB', use_selection=True, export_materials='NONE', export_tangents=False, export_animations=False); say('original saved')
say('done')
