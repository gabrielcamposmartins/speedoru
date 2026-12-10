"""
Gerador procedural do carro de Fórmula 1 do Speedoru (escala real, metros).

Uso (a partir da raiz do projeto):
    blender -b -P blender/build_f1_car.py              # gera .glb + .blend + renders
    blender -b -P blender/build_f1_car.py -- --no-render
    blender -b -P blender/build_f1_car.py -- --only=driver      # exporta só essas peças
    blender -b -P blender/build_f1_car.py -- --driver-preview <pasta>   # prévia do piloto
    blender -b -P blender/build_f1_car.py -- --future           # exporta só as variantes ganháveis
    blender -b -P blender/build_f1_car.py -- --sheets=<pasta> [--sheet-slots=nose,rim]
                                                                # renders de cada variante no carro

Convenções:
  * Coordenadas "de carro" usadas no script: x = lateral (+ esquerda), s = longitudinal
    (+ para frente), z = altura. Origem = chão, no meio do entre-eixos.
  * No Blender a frente do carro aponta para -Y (vista "Front"). O exportador glTF
    converte para Y-up, então no Godot a frente fica em +Z e a esquerda em +X,
    que é exatamente a convenção do VehicleBody3D.
  * Cada peça/variante é exportada em assets/car/parts/<slot>/<variante>.glb, todas com a
    mesma origem do carro (montagem = instanciar na identidade). Pneus e rodas são
    exportados com a origem no cubo da roda (eixo de rotação = X).
  * Os nomes dos materiais são "slots" que o Godot troca por materiais toon da pintura
    (Livery_Primary, Livery_Secondary, Livery_Accent, Carbon, Rim, Helmet...).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
PARTS_DIR = os.path.join(ROOT, "assets", "car", "parts")
BLEND_PATH = os.path.join(HERE, "f1_car.blend")
RENDER_DIR = os.path.join(HERE, "renders")

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DO_RENDER = "--no-render" not in ARGS
# --only=driver,halo: exporta só essas peças (o .blend e os renders continuam completos)
ONLY = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("--only=")), [])
# --future: exporta só as variantes ganháveis (as peças padrão, o carro base, ficam como estão)
FUTURE = "--future" in ARGS
# --sheets=<pasta>: renderiza cada variante montada no carro (não exporta nem salva o .blend)
SHEETS = next((a.split("=", 1)[1] for a in ARGS if a.startswith("--sheets=")), "")
SHEET_SLOTS = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("--sheet-slots=")), [])

# ---------------------------------------------------------------------------
# Dimensões principais (regulamento 2022-2025, aproximadas)
# ---------------------------------------------------------------------------
FRONT_AXLE_S = 1.8          # entre-eixos de 3,6 m
REAR_AXLE_S = -1.8
WHEEL_RADIUS = 0.36         # pneu de 720 mm
BEAD_RADIUS = 0.235         # aro de 18"
FRONT_TYRE_WIDTH = 0.305
REAR_TYRE_WIDTH = 0.405
FRONT_HALF_TRACK = 0.83     # largura total ~1,98 m
REAR_HALF_TRACK = 0.79

# nome: (cor linear, rugosidade, metálico, emissão)
PALETTE = {
    "Livery_Primary": ((0.80, 0.02, 0.06), 0.35, 0.0, 0.0),
    "Livery_Secondary": ((0.90, 0.90, 0.93), 0.35, 0.0, 0.0),
    "Livery_Accent": ((0.0, 0.50, 0.90), 0.35, 0.0, 0.0),
    "Carbon": ((0.022, 0.022, 0.026), 0.30, 0.0, 0.0),
    "Interior": ((0.035, 0.035, 0.04), 0.80, 0.0, 0.0),
    "Tire": ((0.030, 0.030, 0.030), 0.85, 0.0, 0.0),
    "Tire_Stripe": ((0.95, 0.75, 0.0), 0.50, 0.0, 0.0),
    "Rim": ((0.05, 0.05, 0.06), 0.35, 0.6, 0.0),
    "Metal": ((0.55, 0.56, 0.60), 0.25, 1.0, 0.0),
    "Helmet": ((1.0, 0.78, 0.04), 0.25, 0.0, 0.0),
    "Visor": ((0.02, 0.03, 0.08), 0.05, 0.5, 0.0),
    # Vidro transparente dos cockpits fechados (no jogo: CarLivery "Glass")
    "Glass": ((0.10, 0.16, 0.22), 0.04, 0.0, 0.0),
    "Suit": ((0.80, 0.02, 0.06), 0.70, 0.0, 0.0),
    "Light_Red": ((1.0, 0.02, 0.02), 0.30, 0.0, 4.0),
    "Mirror": ((0.60, 0.70, 0.80), 0.05, 1.0, 0.0),
    "Screen": ((0.10, 0.90, 0.80), 0.30, 0.0, 2.0),
}


def P(x, s, z):
    """Coordenada de carro -> coordenada do Blender (frente em -Y)."""
    return Vector((x, -s, z))


# ---------------------------------------------------------------------------
# Materiais
# ---------------------------------------------------------------------------
def get_material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    color, rough, metal, emit = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.roughness = rough
    mat.metallic = metal
    if bpy.app.version < (5, 0, 0) and not mat.use_nodes:
        mat.use_nodes = True
    if mat.node_tree:
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (*color, 1.0)
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metal
            if emit > 0.0:
                bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
                bsdf.inputs["Emission Strength"].default_value = emit
    return mat


# ---------------------------------------------------------------------------
# Construção de malhas
# ---------------------------------------------------------------------------
class FaceCtx:
    """Contexto passado às funções de pintura: centro e normal em coordenadas de carro."""
    __slots__ = ("x", "s", "z", "nx", "ns", "nz", "tag", "u", "v", "el")

    def __init__(self, c, n, tag):
        self.x, self.s, self.z = c.x, -c.y, c.z
        self.nx, self.ns, self.nz = n.x, -n.y, n.z
        if isinstance(tag, tuple):
            self.tag, self.u, self.v = tag
        else:
            self.tag, self.u, self.v = tag, 0.0, 0.0
        # "elevação" no anel do loft: +1 = topo, -1 = fundo (segue as linhas da carroceria)
        self.el = math.sin(2.0 * math.pi * self.u)


class Builder:
    """Acumula geometria (em coordenadas do Blender) e gera um único objeto."""

    def __init__(self, name):
        self.name = name
        self.verts = []
        self.weights = []  # por vértice: {osso: peso} ou None (malhas com esqueleto)
        self.faces = []  # (indices, material ou função, tag)

    def add(self, mesh, mat, mirror=False, transform=None, weights=None):
        """weights: função(posição no Blender) -> {nome_do_osso: peso} para malhas com esqueleto."""
        verts, faces = mesh[0], mesh[1]
        tags = mesh[2] if len(mesh) > 2 else None
        if transform is not None:
            verts = [transform @ v for v in verts]
        for mirrored in ((False, True) if mirror else (False,)):
            base = len(self.verts)
            for v in verts:
                pos = Vector((-v.x, v.y, v.z)) if mirrored else Vector(v)
                self.verts.append(pos)
                self.weights.append(weights(pos) if weights else None)
            for i, f in enumerate(faces):
                idx = [base + k for k in f]
                if mirrored:
                    idx.reverse()
                self.faces.append((idx, mat, tags[i] if tags else "side"))
        return self

    def build(self, collection, origin=None, rot=None, smooth_angle=40.0):
        me = bpy.data.meshes.new(self.name)
        bm = bmesh.new()
        off = Vector(origin) if origin is not None else Vector((0, 0, 0))
        rot_m = rot.to_matrix() if rot is not None else Matrix.Identity(3)
        inv = rot_m.inverted()
        bverts = [bm.verts.new(inv @ (v - off)) for v in self.verts]
        records = []
        for idx, mat, tag in self.faces:
            clean = []
            for i in idx:
                if not clean or clean[-1] != i:
                    clean.append(i)
            if len(clean) < 3:
                continue
            try:
                face = bm.faces.new([bverts[i] for i in clean])
            except ValueError:
                continue
            records.append((face, mat, tag))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        mats = []
        for face, mat, tag in records:
            if callable(mat):
                center = rot_m @ face.calc_center_median() + off
                normal = rot_m @ face.normal
                mat = mat(FaceCtx(center, normal, tag))
            if mat not in mats:
                mats.append(mat)
            face.material_index = mats.index(mat)
        bm.to_mesh(me)
        bm.free()
        for m in mats:
            me.materials.append(get_material(m))
        for poly in me.polygons:
            poly.use_smooth = True
        try:
            me.set_sharp_from_angle(angle=math.radians(smooth_angle))
        except Exception:
            pass
        obj = bpy.data.objects.new(self.name, me)
        collection.objects.link(obj)
        if any(w for w in self.weights):
            groups = {}
            for vi, w in enumerate(self.weights):
                for bone, value in (w or {}).items():
                    if value <= 0.0:
                        continue
                    if bone not in groups:
                        groups[bone] = obj.vertex_groups.new(name=bone)
                    groups[bone].add([vi], value, "REPLACE")
        obj.location = off
        if rot is not None:
            obj.rotation_euler = rot
        return obj


def catmull(p0, p1, p2, p3, t):
    t2 = t * t
    t3 = t2 * t
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                  + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)


def interp_dicts(items, keys, sub):
    """Interpola (Catmull-Rom) uma lista de seções-chave para suavizar o loft."""
    if sub <= 1 or len(items) < 2:
        return [dict(d) for d in items]
    out = []
    n = len(items)
    for i in range(n - 1):
        p0, p1 = items[max(i - 1, 0)], items[i]
        p2, p3 = items[i + 1], items[min(i + 2, n - 1)]
        for k in range(sub):
            t = k / sub
            out.append({key: catmull(p0[key], p1[key], p2[key], p3[key], t) for key in keys})
    out.append(dict(items[-1]))
    return out


def skin(rings, cap0=True, cap1=True, closed=True, wrap=False):
    """Liga anéis de vértices com quads. Retorna (verts, faces, tags)."""
    n = len(rings[0])
    count = len(rings)
    verts = [v for r in rings for v in r]
    faces, tags = [], []
    for k in range(count if wrap else count - 1):
        k2 = (k + 1) % count
        for i in range(n if closed else n - 1):
            i2 = (i + 1) % n
            faces.append([k * n + i, k * n + i2, k2 * n + i2, k2 * n + i])
            tags.append(("side", (i + 0.5) / n, (k + 0.5) / max(count - 1, 1)))
    if closed and cap0:
        faces.append(list(range(n))[::-1])
        tags.append("cap0")
    if closed and cap1:
        base = (count - 1) * n
        faces.append(list(range(base, base + n)))
        tags.append("cap1")
    return verts, faces, tags


# --- Loft de superelipses (carenagens) --------------------------------------
SEC_KEYS = ("s", "cx", "hw", "zb", "zt", "nt", "nb")


def S(s, hw, zb, zt, cx=0.0, nt=2.5, nb=3.0):
    """Seção transversal: posição s, meia-largura, base, topo, centro x e expoentes."""
    return dict(s=s, cx=cx, hw=hw, zb=zb, zt=zt, nt=nt, nb=nb)


def _sgnpow(v, e):
    return math.copysign(abs(v) ** e, v)


def ring(sec, n):
    zm = (sec["zb"] + sec["zt"]) * 0.5
    pts = []
    for i in range(n):
        a = 2.0 * math.pi * i / n
        c, sn = math.cos(a), math.sin(a)
        e = sec["nt"] if sn >= 0 else sec["nb"]
        x = sec["cx"] + sec["hw"] * _sgnpow(c, 2.0 / e)
        half = (sec["zt"] - zm) if sn >= 0 else (zm - sec["zb"])
        z = zm + half * _sgnpow(sn, 2.0 / e)
        pts.append(P(x, sec["s"], z))
    return pts


def loft(secs, n=40, sub=4, cap0=True, cap1=True):
    secs = interp_dicts(secs, SEC_KEYS, sub)
    for d in secs:
        d["hw"] = max(d["hw"], 0.003)
        d["zt"] = max(d["zt"], d["zb"] + 0.003)
        d["nt"] = max(d["nt"], 1.2)
        d["nb"] = max(d["nb"], 1.2)
    return skin([ring(d, n) for d in secs], cap0, cap1)


# --- Asas com perfil aerodinâmico -------------------------------------------
WING_KEYS = ("x", "s", "z", "c", "a", "t", "m")


def W(x, s, z, c, a, t=0.10, m=0.05):
    """Estação de asa: posição x, bordo de ataque (s, z), corda, ângulo (graus)."""
    return dict(x=x, s=s, z=z, c=c, a=a, t=t, m=m)


def airfoil(n=10, t=0.12, m=0.05, p=0.4):
    """Perfil NACA 4 dígitos fechado (u ao longo da corda, v espessura)."""
    xs = [0.5 * (1.0 - math.cos(math.pi * i / n)) for i in range(n + 1)]

    def yt(x):
        return 5 * t * (0.2969 * math.sqrt(x) - 0.1260 * x - 0.3516 * x ** 2
                        + 0.2843 * x ** 3 - 0.1036 * x ** 4)

    def yc(x):
        if m == 0:
            return 0.0
        if x < p:
            return m / p ** 2 * (2 * p * x - x * x)
        return m / (1 - p) ** 2 * ((1 - 2 * p) + 2 * p * x - x * x)

    upper = [(x, yc(x) + yt(x)) for x in reversed(xs)]
    lower = [(x, yc(x) - yt(x)) for x in xs[1:-1]]
    return upper + lower


def wing(stations, n=10, sub=3, symmetric=False):
    """Asa invertida (gera downforce) varrida pelas estações ao longo da envergadura."""
    st = stations
    if symmetric:
        st = [dict(d, x=-d["x"]) for d in reversed(stations) if d["x"] > 1e-6] + stations
    st = interp_dicts(st, WING_KEYS, sub)
    rings = []
    for d in st:
        a = math.radians(d["a"])
        ca, sa = math.cos(a), math.sin(a)
        pts = []
        for u, v in airfoil(n, d["t"], d["m"]):
            u *= d["c"]
            v *= -d["c"]  # perfil invertido
            back = u * ca - v * sa
            up = u * sa + v * ca
            pts.append(P(d["x"], d["s"] - back, d["z"] + up))
        rings.append(pts)
    return skin(rings)


def wing_te(st):
    a = math.radians(st["a"])
    return st["s"] - st["c"] * math.cos(a), st["z"] + st["c"] * math.sin(a)


# --- Primitivas ---------------------------------------------------------------
def plate(profile, x0, th):
    """Placa fina: perfil lateral (s, z) extrudado em x."""
    n = len(profile)
    verts = [P(x0 - th / 2, s, z) for s, z in profile] + [P(x0 + th / 2, s, z) for s, z in profile]
    faces = [list(range(n)), list(range(n, 2 * n))[::-1]]
    for i in range(n):
        j = (i + 1) % n
        faces.append([i, j, n + j, n + i])
    return verts, faces


def slab(profile, z0, z1):
    """Placa horizontal: contorno em planta (x, s) extrudado em z."""
    n = len(profile)
    verts = [P(x, s, z0) for x, s in profile] + [P(x, s, z1) for x, s in profile]
    faces = [list(range(n)), list(range(n, 2 * n))[::-1]]
    for i in range(n):
        j = (i + 1) % n
        faces.append([i, j, n + j, n + i])
    return verts, faces


def box(x, s, z, hx, hs, hz):
    verts = [P(x + dx * hx, s + ds * hs, z + dz * hz)
             for dz in (-1, 1) for ds in (-1, 1) for dx in (-1, 1)]
    faces = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
    return verts, faces


def rod(p1, p2, r, sides=8, flat=1.0):
    """Barra entre dois pontos; flat < 1 achata verticalmente (perfil aerodinâmico)."""
    a, b = P(*p1), P(*p2)
    d = (b - a).normalized()
    ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
    u = d.cross(ref).normalized()
    w = u.cross(d).normalized()
    rings = []
    for c in (a, b):
        rings.append([c + u * (r * math.cos(2 * math.pi * i / sides))
                      + w * (r * flat * math.sin(2 * math.pi * i / sides)) for i in range(sides)])
    return skin(rings)


def tube(points, r, sides=12, sub=6, flat=1.0):
    """Tubo ao longo de uma spline Catmull-Rom (ex.: halo)."""
    pts = [P(*p) for p in points]
    path = []
    for i in range(len(pts) - 1):
        p0, p1 = pts[max(i - 1, 0)], pts[i]
        p2, p3 = pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(sub):
            path.append(catmull(p0, p1, p2, p3, k / sub))
    path.append(pts[-1])
    tangents = [(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
                for i in range(len(path))]
    ref = Vector((0, 0, 1)) if abs(tangents[0].z) < 0.9 else Vector((1, 0, 0))
    normal = tangents[0].cross(ref).normalized()
    rings = []
    for c, t in zip(path, tangents):
        normal = (normal - t * normal.dot(t)).normalized()
        binormal = t.cross(normal)
        rings.append([c + normal * (r * math.cos(2 * math.pi * i / sides))
                      + binormal * (r * flat * math.sin(2 * math.pi * i / sides))
                      for i in range(sides)])
    return skin(rings)


def lathe(profile, segments=48, a0=0.0, a1=2 * math.pi):
    """Revolve um perfil fechado (a = axial em X, r = raio) em torno do eixo X."""
    full = abs((a1 - a0) - 2 * math.pi) < 1e-6
    rings = []
    for k in range(segments if full else segments + 1):
        t = a0 + (a1 - a0) * k / segments
        rings.append([Vector((a, r * math.cos(t), r * math.sin(t))) for a, r in profile])
    return skin(rings, cap0=not full, cap1=not full, wrap=full)


def blade(th0, th1, r0, r1, a0, a1, w):
    """Pá de roda no plano YZ: barra de (r0, th0) até (r1, th1), entre a0 e a1 no eixo X."""
    pa = Vector((0, r0 * math.cos(th0), r0 * math.sin(th0)))
    pb = Vector((0, r1 * math.cos(th1), r1 * math.sin(th1)))
    d = (pb - pa).normalized()
    perp = Vector((0, -d.z, d.y))
    verts = []
    for a in (a0, a1):
        for c in (pa, pb):
            for sgn in (-1, 1):
                verts.append(Vector((a, 0, 0)) + c + perp * (sgn * w / 2))
    faces = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
    return verts, faces


BOX_FACES = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]


def V3(x, s, z):
    """Direção em coordenadas de carro -> Blender."""
    return Vector((x, -s, z))


def obox(c, u, v, hu, hv, hn):
    """Caixa orientada: centro c (x, s, z de carro), eixos u e v (direções de carro), n = u x v."""
    C = P(*c)
    U = V3(*u).normalized()
    Vv = V3(*v).normalized()
    N = U.cross(Vv).normalized()
    Vv = N.cross(U).normalized()
    verts = [C + U * (du * hu) + Vv * (dv * hv) + N * (dn * hn)
             for dn in (-1, 1) for dv in (-1, 1) for du in (-1, 1)]
    return verts, BOX_FACES


def cone(p1, p2, r1, r2=0.002, sides=8):
    """Cone (chifre, espinho, garra) de p1 (base) até p2 (ponta)."""
    a, b = P(*p1), P(*p2)
    d = (b - a).normalized()
    ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
    u = d.cross(ref).normalized()
    w = u.cross(d).normalized()
    rings = []
    for c, r in ((a, r1), (b, r2)):
        rings.append([c + u * (r * math.cos(2 * math.pi * i / sides)) + w * (r * math.sin(2 * math.pi * i / sides))
                      for i in range(sides)])
    return skin(rings)


def thick_patch(grid, th):
    """Membrana com espessura: grade de pontos (x, s, z de carro) [linhas][colunas]; a face de baixo
    fica `th` abaixo."""
    rows, cols = len(grid), len(grid[0])
    top = [P(*pt) for r in grid for pt in r]
    bot = [v - Vector((0, 0, th)) for v in top]
    n = len(top)
    verts = top + bot
    faces = []
    for i in range(rows - 1):
        for j in range(cols - 1):
            a = i * cols + j
            faces.append([a, a + 1, a + cols + 1, a + cols])
            faces.append([n + a + cols, n + a + cols + 1, n + a + 1, n + a])
    border = ([(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)]
              + [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)])
    idx = [i * cols + j for i, j in border]
    for k in range(len(idx)):
        a, b = idx[k], idx[(k + 1) % len(idx)]
        faces.append([a, b, n + b, n + a])
    return verts, faces


def sec_at(secs, s):
    """Seção interpolada (linear) de um loft na posição s (seções da frente para trás)."""
    for a, b in zip(secs, secs[1:]):
        if b["s"] <= s <= a["s"]:
            t = (a["s"] - s) / max(a["s"] - b["s"], 1e-6)
            return {k: a[k] + (b[k] - a[k]) * t for k in SEC_KEYS}
    return None


def loft_top(secs, x, s):
    """Altura do topo de um loft de superelipses no ponto (x, s), ou None fora dele."""
    d = sec_at(secs, s)
    if d is None:
        return None
    t = (x - d["cx"]) / max(d["hw"], 1e-6)
    if abs(t) >= 0.98:
        return None
    zm = (d["zb"] + d["zt"]) * 0.5
    e = d["nt"]
    return zm + (d["zt"] - zm) * (1.0 - abs(t) ** e) ** (1.0 / e)


def lerp_profile(points, s):
    """Interpola linearmente z num perfil [(s, z), ...] ordenado da frente para trás."""
    for (s0, z0), (s1, z1) in zip(points, points[1:]):
        if s1 <= s <= s0:
            t = (s0 - s) / max(s0 - s1, 1e-6)
            return z0 + (z1 - z0) * t
    return points[0][1] if s > points[0][0] else points[-1][1]


def radial_box(theta, r0, r1, a0, a1, w0, w1):
    """Caixa radial (raio de roda) no plano YZ, entre os raios r0 e r1."""
    d = Vector((0, math.cos(theta), math.sin(theta)))
    p = Vector((0, -math.sin(theta), math.cos(theta)))
    verts = []
    for a in (a0, a1):
        for r, w in ((r0, w0), (r1, w1)):
            for sgn in (-1, 1):
                verts.append(Vector((a, 0, 0)) + d * r + p * (sgn * w / 2))
    faces = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
    return verts, faces


# ---------------------------------------------------------------------------
# Pintura (atribuição de materiais por região)
# ---------------------------------------------------------------------------
def paint_body(c):
    if c.tag != "side":
        return "Livery_Primary"
    if c.el < -0.70:
        return "Carbon"
    if c.el > 0.42:
        return "Livery_Primary"
    if c.el > 0.22:
        return "Livery_Accent"
    return "Livery_Secondary"


def paint_nose(c):
    if c.tag != "side":
        return "Livery_Accent"
    if c.el < -0.70:
        return "Carbon"
    if c.v < 0.12:
        return "Livery_Accent"
    if c.el > 0.15:
        return "Livery_Primary"
    return "Livery_Secondary"


def paint_sidepod(c):
    if c.tag == "cap0":
        return "Interior"
    if c.tag != "side":
        return "Livery_Secondary"
    if c.el < -0.60:
        return "Carbon"
    if c.el > 0.50:
        return "Livery_Primary"
    if c.el > 0.28 and c.v > 0.08:
        return "Livery_Accent"
    return "Livery_Secondary"


def paint_wing(top, bottom="Carbon"):
    def fn(c):
        return top if c.nz > -0.2 else bottom
    return fn


# ---------------------------------------------------------------------------
# Peças
# ---------------------------------------------------------------------------
def apply_boolean_difference(obj, cutter_mesh, cutter_mat, collection):
    """Recorta o cockpit; as faces novas herdam o material do cortador."""
    cb = Builder(obj.name + "_cutter")
    cb.add(cutter_mesh, cutter_mat)
    cutter = cb.build(collection)
    mod = obj.modifiers.new("cockpit", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = cutter
    try:
        mod.material_mode = "TRANSFER"
        mod.use_hole_tolerant = True
    except Exception:
        pass
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    new_mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    obj.modifiers.clear()
    old = obj.data
    obj.data = new_mesh
    bpy.data.meshes.remove(old)
    new_mesh.name = obj.name
    cutter_data = cutter.data
    bpy.data.objects.remove(cutter)
    bpy.data.meshes.remove(cutter_data)
    for poly in new_mesh.polygons:
        poly.use_smooth = True
    try:
        new_mesh.set_sharp_from_angle(angle=math.radians(40))
    except Exception:
        pass


COCKPIT_SHIFT = 0.45  # o mesmo de CarPartCatalog.COCKPIT_SHIFT


def build_chassis(col, shift=0.0):
    """shift > 0: o monocoque de cabine avançada — a mesma carroceria com a abertura do cockpit `shift`
    metros à frente. O jogo o usa no lugar do padrão, com o piloto e o cockpit avançados, quando o
    canopy montado é de cabine avançada (CarPartCatalog.cockpit_shift)."""
    b = Builder("Chassis")
    secs = [
        S(1.65, 0.20, 0.23, 0.56, nt=2.6, nb=3.0),
        S(1.20, 0.25, 0.17, 0.62, nt=2.6, nb=4.0),
        S(0.80, 0.31, 0.12, 0.66, nt=2.8, nb=5.0),
        S(0.45, 0.36, 0.08, 0.67, nt=3.0, nb=6.0),
        S(0.00, 0.40, 0.07, 0.665, nt=3.0, nb=6.0),
        S(-0.30, 0.40, 0.07, 0.67, nt=3.0, nb=6.0),
        S(-0.58, 0.38, 0.07, 0.70, nt=3.0, nb=6.0),
    ]
    b.add(loft(secs, n=48, sub=4), paint_body)
    obj = b.build(col)
    cutter = loft([
        S(0.47 + shift, 0.10, 0.32, 1.20, nt=4, nb=4),
        S(0.38 + shift, 0.20, 0.30, 1.20, nt=4, nb=4),
        S(0.10 + shift, 0.255, 0.30, 1.20, nt=4, nb=4),
        S(-0.28 + shift, 0.25, 0.30, 1.20, nt=4, nb=4),
        S(-0.40 + shift, 0.20, 0.30, 1.20, nt=4, nb=4),
        S(-0.44 + shift, 0.10, 0.30, 1.20, nt=4, nb=4),
    ], n=32, sub=3)
    apply_boolean_difference(obj, cutter, "Interior", col)
    return [obj]


def build_nose(col, variant):
    if variant != "standard":
        return build_nose_future(col, variant)
    b = Builder("Nose_" + variant)
    secs = [S(2.81, 0.04, 0.12, 0.19, nt=2.0, nb=2.2),
            S(2.72, 0.095, 0.11, 0.25, nt=2.3, nb=3.0),
            S(2.45, 0.135, 0.12, 0.33, nt=2.5, nb=3.5),
            S(2.15, 0.16, 0.15, 0.42, nt=2.6, nb=3.5),
            S(1.90, 0.185, 0.19, 0.50, nt=2.6, nb=3.0),
            S(1.58, 0.205, 0.23, 0.565, nt=2.6, nb=3.0)]
    b.add(loft(secs, n=40, sub=4), paint_nose)
    # Pilares que ligam o bico ao plano principal da asa
    b.add(plate([(2.66, 0.08), (2.40, 0.08), (2.40, 0.16), (2.66, 0.13)], 0.075, 0.012), "Carbon", mirror=True)
    return [b.build(col)]


def front_wing_elements():
    """Retorna lista de (estações, simétrica?, material) dos elementos da asa dianteira padrão."""
    main = [W(0.00, 2.86, 0.085, 0.44, 2, t=0.07, m=0.04),
            W(0.30, 2.86, 0.085, 0.44, 3, t=0.07, m=0.04),
            W(0.60, 2.81, 0.075, 0.40, 5, t=0.07, m=0.05),
            W(0.90, 2.72, 0.070, 0.34, 7, t=0.07, m=0.05),
            W(0.97, 2.69, 0.070, 0.32, 7, t=0.07, m=0.05)]
    flaps = [
        [W(0.16, 2.48, 0.115, 0.13, 14), W(0.5, 2.47, 0.125, 0.15, 18), W(0.97, 2.47, 0.150, 0.17, 22)],
        [W(0.20, 2.37, 0.155, 0.12, 26), W(0.5, 2.35, 0.175, 0.13, 30), W(0.97, 2.36, 0.210, 0.15, 34)],
        [W(0.24, 2.27, 0.220, 0.10, 38), W(0.5, 2.26, 0.240, 0.11, 42), W(0.97, 2.27, 0.290, 0.12, 46)],
    ]
    flap_mats = ["Livery_Secondary", "Livery_Primary", "Livery_Accent"]
    elements = [(main, True, "Livery_Primary")]
    for i, st in enumerate(flaps):
        elements.append((st, False, flap_mats[i]))
    return elements


def build_front_wing(col, variant):
    if variant != "standard":
        return build_front_wing_future(col, variant)
    b = Builder("FrontWing_" + variant)
    for stations, symmetric, mat in front_wing_elements():
        b.add(wing(stations, n=10, sub=3, symmetric=symmetric), paint_wing(mat), mirror=not symmetric)
    endplate = [(2.71, 0.05), (2.73, 0.12), (2.55, 0.20), (2.36, 0.30), (2.20, 0.34),
                (2.19, 0.27), (2.30, 0.18), (2.45, 0.05)]
    b.add(plate(endplate, 0.975, 0.012), "Livery_Primary", mirror=True)
    # Pequeno "footplate" na base da placa lateral
    b.add(slab([(0.93, 2.70), (0.98, 2.70), (0.98, 2.40), (0.93, 2.45)], 0.045, 0.055), "Carbon", mirror=True)
    return [b.build(col)]


def build_engine_cover(col, variant):
    if variant != "standard":
        return build_engine_cover_future(col, variant)
    b = Builder("EngineCover_" + variant)
    # Entrada de ar (airbox) sobre a cabeça do piloto; a tampa frontal vira a boca escura.
    airbox = [S(-0.30, 0.12, 0.70, 0.95, nt=2.0, nb=2.0),
              S(-0.34, 0.135, 0.66, 0.97, nt=2.2, nb=2.2),
              S(-0.60, 0.15, 0.55, 0.965, nt=2.4, nb=2.4),
              S(-1.00, 0.13, 0.50, 0.83, nt=2.4, nb=2.4),
              S(-1.40, 0.08, 0.45, 0.66, nt=2.4, nb=2.4)]
    b.add(loft(airbox, n=36, sub=4), lambda c: "Interior" if c.tag == "cap0" else paint_body(c))
    cover = [S(-0.50, 0.37, 0.10, 0.72, nt=2.6, nb=6.0),
             S(-0.80, 0.33, 0.10, 0.74, nt=2.6, nb=6.0),
             S(-1.15, 0.26, 0.10, 0.68, nt=2.6, nb=6.0),
             S(-1.50, 0.19, 0.12, 0.58, nt=2.6, nb=5.0),
             S(-1.85, 0.14, 0.15, 0.47, nt=2.6, nb=4.0),
             S(-2.10, 0.10, 0.18, 0.42, nt=2.6, nb=3.0),
             S(-2.25, 0.06, 0.24, 0.36, nt=2.4, nb=2.4)]
    b.add(loft(cover, n=44, sub=4), paint_body)
    # Estrutura de impacto traseira + luz de chuva
    crash = [S(-2.15, 0.07, 0.20, 0.34, nt=2.5, nb=2.5),
             S(-2.35, 0.06, 0.21, 0.31, nt=2.5, nb=2.5),
             S(-2.52, 0.05, 0.22, 0.29, nt=2.5, nb=2.5)]
    b.add(loft(crash, n=20, sub=2), "Carbon")
    b.add(box(0.0, -2.525, 0.255, 0.04, 0.008, 0.022), "Light_Red")
    # T-cam (câmera de TV sobre o airbox)
    b.add(box(0.0, -0.66, 0.985, 0.055, 0.07, 0.02), "Livery_Accent")
    b.add(rod((0.0, -0.66, 0.96), (0.0, -0.66, 0.975), 0.012, sides=8), "Carbon")
    return [b.build(col)]


def build_sidepods(col, variant):
    if variant != "downwash":
        return build_sidepods_future(col, variant)
    b = Builder("Sidepods_" + variant)
    b.add(loft(sidepod_base(), n=40, sub=4), paint_sidepod, mirror=True)
    return [b.build(col)]


def build_floor(col):
    b = Builder("Floor")
    right = [(0.12, 1.38), (0.30, 1.30), (0.50, 1.00), (0.70, 0.70), (0.80, 0.45), (0.82, -0.40),
             (0.80, -0.95), (0.72, -1.25), (0.60, -1.42), (0.56, -1.53)]
    outline = right + [(-x, s) for x, s in reversed(right)]
    b.add(slab(outline, 0.040, 0.056), "Carbon")
    # Prancha (plank) de madeira/carbono sob o assoalho
    b.add(box(0.0, -0.05, 0.034, 0.15, 1.25, 0.007), "Carbon")
    # Borda do assoalho ("edge wing")
    b.add(tube([(0.68, 0.72, 0.058), (0.80, 0.45, 0.075), (0.83, -0.40, 0.09), (0.81, -0.95, 0.08)],
               0.016, sides=8, sub=4, flat=0.6), "Livery_Accent", mirror=True)
    # Difusor: teto em rampa + defletores verticais
    secs = []
    for i in range(7):
        t = i / 6
        z = 0.056 + 0.27 * (t ** 1.6)
        secs.append(S(-1.53 - 0.62 * t, 0.56, z - 0.006, z + 0.006, nt=12, nb=12))
    b.add(loft(secs, n=24, sub=1), "Carbon")
    roof = [(-1.53 - 0.62 * i / 8, 0.056 + 0.27 * ((i / 8) ** 1.6) - 0.004) for i in range(9)]
    for x in (0.0, 0.28, 0.55):
        strake = [(-1.60, 0.05), (-2.15, 0.05)] + [pt for pt in reversed(roof) if pt[0] < -1.62]
        b.add(plate(strake, x, 0.008), "Carbon", mirror=x > 0)
    return [b.build(col)]


def build_halo(col, variant="standard"):
    if variant != "standard":
        return build_halo_future(col, variant)
    b = Builder("Halo")
    loop = [(0.36, -0.40, 0.60), (0.39, -0.30, 0.75), (0.37, -0.08, 0.83), (0.25, 0.15, 0.86),
            (0.0, 0.26, 0.875), (-0.25, 0.15, 0.86), (-0.37, -0.08, 0.83), (-0.39, -0.30, 0.75),
            (-0.36, -0.40, 0.60)]
    b.add(tube(loop, 0.024, sides=14, sub=6), "Livery_Primary")
    b.add(tube([(0.0, 0.26, 0.875), (0.0, 0.36, 0.80), (0.0, 0.48, 0.64)], 0.022, sides=10, sub=4, flat=0.6),
          "Livery_Primary")
    return [b.build(col)]


# Posição dos retrovisores: à frente do piloto e dentro do campo de visão da câmera de 1ª pessoa.
MIRROR_X = 0.50
MIRROR_GLASS_S = 0.424
MIRROR_Z = 0.7475


def build_mirrors(col, variant="standard"):
    """Carcaças + "vidros" separados (MirrorGlassL/R, origem no centro). No Godot o vidro recebe a
    imagem de uma câmera traseira (retrovisor funcional)."""
    if variant != "standard":
        return build_mirrors_future(col, variant)
    b = Builder("Mirrors")
    housing = [S(0.485, 0.012, 0.735, 0.755, cx=MIRROR_X, nt=3, nb=3),
               S(0.470, 0.075, 0.72, 0.775, cx=MIRROR_X, nt=4, nb=4),
               S(0.425, 0.085, 0.715, 0.78, cx=MIRROR_X, nt=4, nb=4)]
    b.add(loft(housing, n=24, sub=2),
          lambda c: "Carbon" if c.tag == "cap1" else "Livery_Primary", mirror=True)
    b.add(rod((0.44, 0.45, 0.725), (0.33, 0.44, 0.63), 0.011, sides=8, flat=0.5), "Carbon", mirror=True)
    return [b.build(col)] + mirror_glasses(col)


def build_suspension_front(col):
    b = Builder("SuspensionFront")
    s = FRONT_AXLE_S
    rods = [((0.17, 1.98, 0.45), (0.70, s, 0.50)), ((0.19, 1.55, 0.50), (0.70, s, 0.50)),
            ((0.16, 2.10, 0.25), (0.73, s, 0.20)), ((0.17, 1.45, 0.24), (0.73, s, 0.20)),
            ((0.70, 1.83, 0.22), (0.20, 1.78, 0.52)), ((0.18, 1.70, 0.36), (0.70, 1.68, 0.33))]
    for p1, p2 in rods:
        b.add(rod(p1, p2, 0.018, sides=8, flat=0.45), "Carbon", mirror=True)
    return [b.build(col)]


def build_suspension_rear(col):
    b = Builder("SuspensionRear")
    s = REAR_AXLE_S
    rods = [((0.14, -1.55, 0.52), (0.66, s, 0.55)), ((0.14, -2.05, 0.50), (0.66, s, 0.55)),
            ((0.13, -1.45, 0.18), (0.68, s, 0.16)), ((0.12, -2.10, 0.20), (0.68, s, 0.16)),
            ((0.66, -1.78, 0.50), (0.15, -1.75, 0.20)), ((0.12, -2.00, 0.30), (0.66, -2.00, 0.30))]
    for p1, p2 in rods:
        b.add(rod(p1, p2, 0.018, sides=8, flat=0.45), "Carbon", mirror=True)
    b.add(rod((0.08, s, 0.36), (0.64, s, 0.36), 0.025, sides=10), "Metal", mirror=True)
    return [b.build(col)]


def build_rear_wing(col, variant):
    if variant != "standard":
        return build_rear_wing_future(col, variant)
    p = dict(main_c=0.30, main_a=10, main_z=0.75, flap_c=0.22, flap_a=32, spoon=0.02)
    b = Builder("RearWing_" + variant)
    span = [0.0, 0.25, 0.42, 0.49]
    main = [W(x, -2.36, p["main_z"] + p["spoon"] * (1 - (x / 0.49) ** 2), p["main_c"], p["main_a"],
              t=0.12, m=0.06) for x in span]
    b.add(wing(main, n=12, sub=3, symmetric=True), paint_wing("Livery_Primary"))
    # Placas laterais (endplates) com luz de chuva LED
    endplate = [(-2.27, 0.58), (-2.29, 0.90), (-2.36, 0.985), (-2.80, 0.99), (-2.84, 0.80),
                (-2.78, 0.62), (-2.56, 0.55)]
    b.add(plate(endplate, 0.50, 0.012), "Livery_Primary", mirror=True)
    b.add(plate([(-2.19, 0.27), (-2.27, 0.60), (-2.40, 0.58), (-2.52, 0.27)], 0.495, 0.010), "Carbon", mirror=True)
    b.add(box(0.50, -2.85, 0.80, 0.004, 0.006, 0.12), "Light_Red", mirror=True)
    # Beam wing
    beam1 = [W(x, -2.20, 0.30, 0.18, 8, t=0.10, m=0.05) for x in (0.0, 0.49)]
    beam2 = [W(x, -2.36, 0.37, 0.16, 22, t=0.10, m=0.05) for x in (0.0, 0.49)]
    b.add(wing(beam1, n=8, sub=1, symmetric=True), "Carbon")
    b.add(wing(beam2, n=8, sub=1, symmetric=True), "Carbon")
    # Pilar central ("swan neck") apoiado na estrutura de impacto
    main_lo = p["main_z"] + p["spoon"] - 0.02
    b.add(plate([(-2.22, 0.27), (-2.42, 0.27), (-2.52, main_lo), (-2.40, main_lo)], 0.0, 0.022), "Carbon")
    wing_obj = b.build(col)

    # Flap do DRS: objeto separado com pivô no bordo de fuga, para animar no Godot
    flap_le_s = -2.36 - p["main_c"] * math.cos(math.radians(p["main_a"])) + 0.07
    flap_le_z = p["main_z"] + p["main_c"] * math.sin(math.radians(p["main_a"])) + 0.035
    flap = [W(x, flap_le_s, flap_le_z + p["spoon"] * (1 - (x / 0.49) ** 2), p["flap_c"], p["flap_a"],
              t=0.11, m=0.06) for x in span]
    pivot_s, pivot_z = wing_te(flap[0])
    fb = Builder("DRSFlap_" + variant)
    fb.add(wing(flap, n=10, sub=3, symmetric=True), paint_wing("Livery_Accent"))
    flap_obj = fb.build(col, origin=P(0.0, pivot_s, pivot_z))
    return [wing_obj, flap_obj]


def rear_support(b, top_z):
    """Pilar central (pescoço de cisne) da estrutura de impacto até a asa, e uma beam wing baixa."""
    b.add(plate([(-2.22, 0.27), (-2.42, 0.27), (-2.52, top_z), (-2.34, top_z)], 0.0, 0.022), "Carbon")
    beam = [W(x, -2.20, 0.30, 0.18, 8, t=0.10, m=0.05) for x in (0.0, 0.42)]
    b.add(wing(beam, n=8, sub=1, symmetric=True), "Carbon")


def drs_flap(col, variant, stations, mat="Livery_Accent"):
    """Flap do DRS de uma asa futurista: objeto DRSFlap_<variante> com o pivô no bordo de fuga."""
    pivot_s, pivot_z = wing_te(stations[0])
    fb = Builder("DRSFlap_" + variant)
    fb.add(wing(stations, n=10, sub=2, symmetric=True), paint_wing(mat))
    return fb.build(col, origin=P(0.0, pivot_s, pivot_z))


STEERING_PIVOT = (0.0, 0.36, 0.585)
STEERING_TILT = math.radians(20)
# Centro da palma nas manoplas, no espaço do volante (x, s, z de carro, antes da inclinação)
GRIP_LOCAL = (0.128, -0.012, -0.01)


def steering_matrix():
    return Matrix.Translation(P(*STEERING_PIVOT)) @ Euler((STEERING_TILT, 0, 0)).to_matrix().to_4x4()


def grip_point(side):
    """Centro da manopla (coordenadas do Blender); side = +1 esquerda, -1 direita."""
    return steering_matrix() @ P(side * GRIP_LOCAL[0], GRIP_LOCAL[1], GRIP_LOCAL[2])


def build_cockpit(col):
    """Volante como objeto separado (pivô no centro) para girar com a direção."""
    tilt = STEERING_TILT
    pivot = P(*STEERING_PIVOT)
    m = steering_matrix()
    b = Builder("SteeringWheel")
    b.add(box(0, 0, 0, 0.115, 0.018, 0.058), "Carbon", transform=m)
    for sx in (-1, 1):
        b.add(rod((sx * 0.125, 0.0, -0.075), (sx * 0.125, 0.0, 0.055), 0.022, sides=10), "Interior",
              transform=m)
    b.add(box(0, -0.020, 0.012, 0.045, 0.003, 0.028), "Screen", transform=m)
    b.add(box(0, -0.020, 0.050, 0.065, 0.003, 0.005), "Light_Red", transform=m)
    for bx, bz in ((-0.08, -0.02), (0.08, -0.02), (-0.08, 0.025), (0.08, 0.025)):
        b.add(box(bx, -0.020, bz, 0.010, 0.004, 0.010), "Livery_Accent", transform=m)
    wheel_obj = b.build(col, origin=pivot, rot=Euler((tilt, 0, 0)))
    # Encostos de cabeça (proteções laterais do cockpit)
    hb = Builder("Headrest")
    hb.add(loft([S(-0.02, 0.05, 0.50, 0.70, cx=0.20, nt=3, nb=3),
                 S(-0.34, 0.06, 0.50, 0.72, cx=0.19, nt=3, nb=3)], n=20, sub=1), "Interior", mirror=True)
    return [wheel_obj, hb.build(col)]


# Distância do pulso ao centro da palma, ao longo do osso da mão (o DriverRig usa o mesmo valor).
HAND_PALM_OFFSET = 0.05


def car_xyz(v):
    """Coordenada do Blender -> (x, s, z) de carro."""
    return (v.x, -v.y, v.z)


# --- Piloto humanoide low poly ---------------------------------------------------
class Sweep:
    """Tubo de seção superelíptica ao longo de um caminho Catmull-Rom (coordenadas de carro).

    secs: uma por ponto do caminho, (rx, ry, expoente[, deslocamento em ry]); rx segue `side`
    (projetado no plano da seção) e ry a normal = tangente × side.
    round0/round1: fecha a ponta com uma calota arredondada (juntas sem "tampa" chapada); o
    comprimento da calota é round * raio. Os índices de anel de point() ignoram as calotas.
    """

    CAP_ANGLES = (80.0, 62.0, 40.0)

    def __init__(self, path, secs, side=(1.0, 0.0, 0.0), sub=2, n=12, round0=0.0, round1=0.0):
        pts = [Vector(p) for p in path]
        self.n = n
        self.centers, params = [], []
        for i in range(len(pts) - 1):
            p0, p1 = pts[max(i - 1, 0)], pts[i]
            p2, p3 = pts[i + 1], pts[min(i + 2, len(pts) - 1)]
            for k in range(sub):
                self.centers.append(catmull(p0, p1, p2, p3, k / sub))
                params.append(i + k / sub)
        self.centers.append(pts[-1])
        params.append(len(pts) - 1.0)
        self.secs = []
        for prm in params:
            i = min(int(prm), len(secs) - 2)
            f = prm - i
            a = tuple(secs[i]) + (0.0,) * (4 - len(secs[i]))
            b = tuple(secs[i + 1]) + (0.0,) * (4 - len(secs[i + 1]))
            self.secs.append(tuple(a[j] + (b[j] - a[j]) * f for j in range(4)))
        self.base0 = self.base1 = 0
        if round0 > 0.0:
            self._cap(0, round0)
        if round1 > 0.0:
            self._cap(-1, round1)
        self.last = len(self.centers) - 1 - self.base0 - self.base1
        side = Vector(side)
        self.frames = []
        m = len(self.centers)
        for i in range(m):
            t = (self.centers[min(i + 1, m - 1)] - self.centers[max(i - 1, 0)]).normalized()
            sd = (side - t * side.dot(t)).normalized()
            self.frames.append((t, sd, t.cross(sd)))

    def _cap(self, end, length):
        c, (rx, ry, e, oy) = self.centers[end], self.secs[end]
        nb = self.centers[1] if end == 0 else self.centers[-2]
        out = (c - nb).normalized()
        rings = []
        for deg in self.CAP_ANGLES:
            ang = math.radians(deg)
            k = math.cos(ang)
            rings.append((c + out * (length * max(rx, ry) * math.sin(ang)), (rx * k, ry * k, e, oy)))
        if end == 0:
            self.centers[:0] = [r[0] for r in rings]
            self.secs[:0] = [r[1] for r in rings]
            self.base0 = len(rings)
        else:
            self.centers.extend(r[0] for r in reversed(rings))
            self.secs.extend(r[1] for r in reversed(rings))
            self.base1 = len(rings)

    def radius(self, fi):
        i = max(0, min(int(fi), self.last)) + self.base0
        return max(self.secs[i][:2])

    def _ring_point(self, i, a, grow):
        rx, ry, e, oy = self.secs[i]
        _, sd, nm = self.frames[i]
        return (self.centers[i] + sd * ((rx + grow) * _sgnpow(math.cos(a), 2.0 / e))
                + nm * (oy + (ry + grow) * _sgnpow(math.sin(a), 2.0 / e)))

    def point(self, fi, a, grow=0.0):
        """Ponto da superfície (coords de carro) no anel fracionário fi e ângulo a (0 = +side,
        pi/2 = +normal), afastado `grow` metros."""
        fi += self.base0
        i = max(0, min(int(fi), len(self.centers) - 2))
        f = max(0.0, min(1.0, fi - i))
        return self._ring_point(i, a, grow).lerp(self._ring_point(i + 1, a, grow), f)

    def mesh(self, cap0=True, cap1=True):
        rings = [[P(*self._ring_point(i, 2 * math.pi * k / self.n, 0.0)) for k in range(self.n)]
                 for i in range(len(self.centers))]
        return skin(rings, cap0, cap1)


def surface_strap(sweep, samples, width, th=0.006, gap=0.002):
    """Faixa (cinto) colada na superfície de um Sweep: samples = [(anel fracionário, ângulo)]."""
    rings = []
    for fi, a in samples:
        r = sweep.radius(fi)
        da = width * 0.5 / max(r, 0.02)
        rings.append([P(*sweep.point(fi, a - da, gap)), P(*sweep.point(fi, a + da, gap)),
                      P(*sweep.point(fi, a + da, gap + th)), P(*sweep.point(fi, a - da, gap + th))])
    return skin(rings)


def chain_weights(chain, power=6.0):
    """Pesos de pele pela distância aos ossos: chain = [(osso, cabeça, cauda)] em coords de carro.
    Cada vértice fica com os dois ossos mais próximos (mistura suave nas juntas)."""
    segs = [(name, Vector(h), Vector(t)) for name, h, t in chain]

    def fn(pos):
        p = Vector((pos.x, -pos.y, pos.z))
        raw = []
        for name, h, t in segs:
            d = t - h
            k = max(0.0, min(1.0, (p - h).dot(d) / d.length_squared))
            raw.append((1.0 / ((h + d * k - p).length ** power + 1e-9), name))
        raw.sort(reverse=True)
        top = raw[:2]
        total = sum(w for w, _ in top)
        return {name: w / total for w, name in top}
    return fn


# Proporções do piloto (≈1,75 m) sentado no cockpit: quadril no fundo do monocoque, tronco
# reclinado, joelhos logo abaixo do volante e pés nos pedais (dentro do bico).
DRIVER_UPPER_ARM = 0.285
DRIVER_LOWER_ARM = 0.26
DRIVER_SHOULDER = (0.175, -0.15, 0.495)
DRIVER_HIP = (0.085, -0.06, 0.17)
DRIVER_KNEE = (0.10, 0.40, 0.36)
DRIVER_ANKLE = (0.095, 0.82, 0.28)
DRIVER_FOOT_DIR = (0.0, 0.42, 0.91)
HELMET_CENTER = (0.0, -0.115, 0.715)
# Linhas de latitude do capacete (graus); a viseira vai de -8° a 22°, ±60° da frente.
HELMET_ROWS = (-78, -60, -42, -24, -8, 6, 22, 38, 54, 70, 84)
HELMET_LON = 18
VISOR_ROWS = (4, 6)
VISOR_HALF = math.radians(60)


def helmet_point(phi, th, grow=0.0):
    """Casca do capacete (coords de carro). phi = 0 na frente (+s), th = latitude.
    Abaixo do equador a frente desce e avança (queixeira) e a nuca desce até o HANS."""
    cx, cs, cz = HELMET_CENTER
    rx, rs = 0.123 + grow, 0.148 + grow
    rz = (0.135 if th > 0 else 0.13) + grow
    cf = math.cos(phi)
    # Metade de baixo mais "cheia" (casca desce quase reta até a borda, cobrindo o pescoço)
    ch = math.cos(th) ** (0.6 if th < 0 else 1.0)
    x = rx * math.sin(phi) * ch
    s = rs * cf * ch
    z = rz * math.sin(th)
    if th < 0:
        k = -math.sin(th)
        z -= 0.045 * k * max(cf, 0.0) ** 1.5
        s += 0.035 * k * max(cf, 0.0) ** 2
        z -= 0.03 * k * max(-cf, 0.0)
    return Vector((cx + x, cs + s, cz + z))


def _helmet_phi(i):
    return -math.pi + 2.0 * math.pi * i / HELMET_LON


def build_helmet(name):
    rows = [math.radians(t) for t in HELMET_ROWS]
    rings = [[P(*helmet_point(_helmet_phi(i), th)) for i in range(HELMET_LON)] for th in rows]
    shell = skin(rings)

    def paint(c):
        if c.tag == "cap0":
            return "Interior"
        if c.tag == "cap1":
            return "Livery_Accent"
        i = int(round(c.u * HELMET_LON - 0.5))
        k = int(round(c.v * (len(rows) - 1) - 0.5))
        phi = abs(_helmet_phi(i + 0.5))
        if VISOR_ROWS[0] <= k < VISOR_ROWS[1] and phi < VISOR_HALF:
            return "Visor"
        if k >= 9:
            return "Livery_Accent"  # coroa
        if k == 3 and phi < math.radians(140):
            return "Livery_Accent"  # faixa abaixo da viseira
        return "Helmet"

    hb = Builder(name)
    hb.add(shell, paint)
    # Viseira em relevo (casca fina sobre a abertura)
    vrows = [math.radians(HELMET_ROWS[k]) for k in range(VISOR_ROWS[0], VISOR_ROWS[1] + 1)]
    steps = 6
    vr = []
    for th in vrows:
        outer = [helmet_point(-VISOR_HALF + 2 * VISOR_HALF * j / steps, th, 0.006) for j in range(steps + 1)]
        inner = [helmet_point(-VISOR_HALF + 2 * VISOR_HALF * j / steps, th, -0.002) for j in range(steps, -1, -1)]
        vr.append([P(*p) for p in outer + inner])
    hb.add(skin(vr), lambda c: "Carbon" if c.tag in ("cap0", "cap1") else "Visor")
    # Aerofólio traseiro e tomada de ar no topo
    sp = helmet_point(math.pi, math.radians(40), 0.008)
    hb.add(box(sp.x, sp.y - 0.01, sp.z + 0.008, 0.058, 0.02, 0.004), "Carbon")
    for sx in (-1, 1):
        fin = helmet_point(math.pi - sx * 0.36, math.radians(36), -0.004)
        hb.add(box(fin.x, fin.y - 0.006, fin.z + 0.004, 0.003, 0.02, 0.012), "Carbon")
    return hb


def add_boot(b, ankle, knee, fd, weights):
    """Bota de corrida no pedal: cano subindo pela canela, corpo do pé com salto e biqueira de
    carbono, tira de velcro e sola. O pé aponta para cima (fd) e a sola olha para os pedais."""
    shin = (ankle - knee).normalized()
    # Cano (aberto em cima, por onde passa a perna) e a borda acolchoada
    b.add(Sweep([ankle - shin * 0.12, ankle - shin * 0.06, ankle],
                [(0.047, 0.045, 2.2), (0.05, 0.048, 2.2), (0.053, 0.051, 2.2)], n=12,
                round1=0.5).mesh(cap0=False), "Livery_Accent", weights=weights)
    b.add(Sweep([ankle - shin * 0.128, ankle - shin * 0.108], [(0.052, 0.05, 2.2), (0.053, 0.051, 2.2)],
                n=12, sub=1).mesh(), "Livery_Secondary", weights=weights)
    # Corpo do pé ao longo de fd: (t ao longo do pé, meia-largura, meia-altura, centro em direção à sola)
    st = [(-0.07, 0.036, 0.04, 0.03), (-0.045, 0.043, 0.054, 0.018), (0.0, 0.047, 0.062, 0.012),
          (0.06, 0.05, 0.052, 0.02), (0.12, 0.052, 0.046, 0.026), (0.165, 0.048, 0.041, 0.03),
          (0.2, 0.04, 0.033, 0.036)]

    def foot_paint(c):
        t = (Vector((c.x, c.s, c.z)) - ankle).dot(fd)
        return "Livery_Secondary" if t > 0.16 or t < -0.065 else "Livery_Accent"

    b.add(Sweep([ankle + fd * t for t, *_ in st], [(hw, hn, 2.5, cn) for _, hw, hn, cn in st], n=12,
                round0=0.6, round1=0.8).mesh(), foot_paint, weights=weights)
    # Tira de velcro no peito do pé
    b.add(Sweep([ankle + fd * 0.03, ankle + fd * 0.056],
                [(0.052, 0.06, 2.5, 0.017), (0.053, 0.056, 2.5, 0.02)], n=12, sub=1).mesh(),
          "Livery_Secondary", weights=weights)
    # Sola fina de borracha (mais grossa no salto), colada na face do pé que pisa no pedal
    sole = [(t, hw * 0.92, 0.009 if t < -0.03 else 0.005, cn + hn - 0.001) for t, hw, hn, cn in st]
    b.add(Sweep([ankle + fd * t for t, *_ in sole], [(hw, hn, 3.0, c) for _, hw, hn, c in sole], n=12,
                round0=0.3, round1=0.5).mesh(), "Carbon", weights=weights)


def build_driver(col):
    """Piloto humanoide (macacão, luvas, botas, HANS, cintos e capacete) sentado no cockpit, com o
    esqueleto do SkeletonProfileHumanoid do Godot (nomes de ossos padrão).

    * DriverBody: malha com pesos de pele (juntas com calotas arredondadas e pesos divididos).
    * DriverHelmet: preso ao osso Head; a câmera de 1ª pessoa o esconde.
    * DriverRig: armature. Na pose de repouso as mãos já seguram as manoplas; no Godot um
      TwoBoneIK3D mantém as mãos no volante enquanto ele gira (o modelo pode ser trocado
      por qualquer personagem com os mesmos nomes de ossos).
    """
    spine = [("Hips", (0, -0.10, 0.20), (0, -0.12, 0.30)),
             ("Spine", (0, -0.12, 0.30), (0, -0.15, 0.40)),
             ("Chest", (0, -0.15, 0.40), (0, -0.19, 0.52)),
             ("Neck", (0, -0.19, 0.52), (0, -0.155, 0.615)),
             ("Head", (0, -0.155, 0.615), (0, -0.11, 0.80))]
    bones = {}
    parent = None
    for name, h, t in spine:
        bones[name] = (h, t, parent)
        parent = name
    bone_pos = {name: (h, t) for name, h, t in spine}
    arms, legs = {}, {}
    fd = Vector(DRIVER_FOOT_DIR).normalized()
    for side, prefix in ((1, "Left"), (-1, "Right")):
        sh = (side * DRIVER_SHOULDER[0], DRIVER_SHOULDER[1], DRIVER_SHOULDER[2])
        hint = P(side * 0.2, 0.0, -1.0)
        shoulder = P(*sh)
        grip = grip_point(side)
        reach = (grip - shoulder).normalized()
        hand_dir = (reach + Vector((0.0, 0.0, 0.25))).normalized()
        wrist = grip - hand_dir * HAND_PALM_OFFSET
        to_wrist = wrist - shoulder
        dist = min(to_wrist.length, DRIVER_UPPER_ARM + DRIVER_LOWER_ARM - 0.01)
        axis = to_wrist.normalized()
        a = (DRIVER_UPPER_ARM ** 2 - DRIVER_LOWER_ARM ** 2 + dist ** 2) / (2 * dist)
        h = math.sqrt(max(DRIVER_UPPER_ARM ** 2 - a * a, 0.0))
        pole = (hint - axis * hint.dot(axis)).normalized()
        elbow = shoulder + axis * a + pole * h
        knuckles = wrist + hand_dir * 0.09
        arms[prefix] = (shoulder, elbow, wrist, knuckles, pole, hand_dir)
        bones[prefix + "Shoulder"] = ((side * 0.04, -0.17, 0.50), sh, "Chest")
        bones[prefix + "UpperArm"] = (sh, car_xyz(elbow), prefix + "Shoulder")
        bones[prefix + "LowerArm"] = (car_xyz(elbow), car_xyz(wrist), prefix + "UpperArm")
        bones[prefix + "Hand"] = (car_xyz(wrist), car_xyz(knuckles), prefix + "LowerArm")

        hip = Vector((side * DRIVER_HIP[0], DRIVER_HIP[1], DRIVER_HIP[2]))
        knee = Vector((side * DRIVER_KNEE[0], DRIVER_KNEE[1], DRIVER_KNEE[2]))
        ankle = Vector((side * DRIVER_ANKLE[0], DRIVER_ANKLE[1], DRIVER_ANKLE[2]))
        toe = ankle + fd * 0.15
        legs[prefix] = (hip, knee, ankle, toe)
        bones[prefix + "UpperLeg"] = (tuple(hip), tuple(knee), "Hips")
        bones[prefix + "LowerLeg"] = (tuple(knee), tuple(ankle), prefix + "UpperLeg")
        bones[prefix + "Foot"] = (tuple(ankle), tuple(toe), prefix + "LowerLeg")

    # --- Armature
    arm_data = bpy.data.armatures.new("DriverRig")
    rig = bpy.data.objects.new("DriverRig", arm_data)
    col.objects.link(rig)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head, tail, parent) in bones.items():
        eb = arm_data.edit_bones.new(name)
        eb.head = P(*head)
        eb.tail = P(*tail)
        if parent:
            eb.parent = arm_data.edit_bones[parent]
            eb.use_connect = (eb.parent.tail - eb.head).length < 1e-4
    for prefix in ("Left", "Right"):
        for part in ("UpperArm", "LowerArm", "Hand"):
            arm_data.edit_bones[prefix + part].align_roll(arms[prefix][4])
        for part in ("UpperLeg", "LowerLeg", "Foot"):
            arm_data.edit_bones[prefix + part].align_roll(Vector((0.0, 0.0, 1.0)))
    bpy.ops.object.mode_set(mode="OBJECT")

    def chain(*names):
        return chain_weights([(n, bones[n][0], bones[n][1]) for n in names])

    b = Builder("DriverBody")
    # --- Tronco (macacão com painéis laterais); base arredondada
    torso = Sweep([(0, -0.075, 0.115), (0, -0.10, 0.21), (0, -0.13, 0.33), (0, -0.16, 0.43),
                   (0, -0.185, 0.505), (0, -0.195, 0.548)],
                  [(0.13, 0.085, 2.6), (0.17, 0.11, 2.8), (0.152, 0.10, 2.6, 0.005),
                   (0.18, 0.115, 2.8, 0.01), (0.195, 0.105, 3.0), (0.115, 0.075, 2.4)], n=16, round0=0.6)
    b.add(torso.mesh(), lambda c: "Livery_Secondary" if abs(c.nx) > 0.85 and c.z > 0.22 else "Suit",
          weights=chain("Hips", "Spine", "Chest"))
    top = torso.last
    # Gola, pescoço (balaclava) e HANS
    b.add(Sweep([(0, -0.197, 0.538), (0, -0.182, 0.595)], [(0.074, 0.068, 2.2), (0.064, 0.058, 2.2)],
                n=16, sub=1).mesh(), "Livery_Accent", weights=chain("Chest", "Neck"))
    b.add(Sweep([(0, -0.19, 0.55), (0, -0.165, 0.61), (0, -0.145, 0.655)],
                [(0.05, 0.05, 2.0), (0.046, 0.046, 2.0), (0.044, 0.044, 2.0)], n=12).mesh(),
          "Interior", weights=chain("Neck", "Head"))
    # (ângulos contínuos: o lado direito é o espelho -pi - a do esquerdo)
    hans_angles = [(top - 2.2, 1.12), (top - 1.2, 1.06), (top - 0.35, 0.9), (top - 0.2, 0.0),
                   (top - 0.2, -math.pi / 2), (top - 0.2, -math.pi), (top - 0.35, -math.pi - 0.9),
                   (top - 1.2, -math.pi - 1.06), (top - 2.2, -math.pi - 1.12)]
    hans_path = [tuple(torso.point(fi, a, 0.012)) for fi, a in hans_angles]
    b.add(Sweep(hans_path, [(0.010, 0.03, 2.4)] * len(hans_path), side=(0, 0, 1), sub=3, n=10,
                round0=0.4, round1=0.4).mesh(), "Carbon", weights=chain("Chest", "Neck"))
    pad = torso.point(top - 0.5, -math.pi / 2, 0.02)
    b.add(box(pad.x, pad.y - 0.004, pad.z + 0.03, 0.055, 0.016, 0.035), "Carbon", weights=chain("Chest", "Neck"))
    # Cintos de 6 pontos (ombros e abdominal) com fivela central
    belt_w = 0.05
    a_top, a_low = math.pi / 2 - 0.55, math.pi / 2 - 0.12
    for sx in (1, -1):
        def m(a, sx=sx):
            return a if sx > 0 else math.pi - a
        # Das costas, por cima do ombro, até a fivela na barriga
        samples = [(top - 1.6, m(-a_top)), (top - 0.6, m(-a_top)), (top, m(-0.6)), (top, m(0.6)),
                   (top - 0.6, m(a_top))]
        for k in range(1, 8):
            samples.append((top - 0.6 - k * (top - 4.9) / 7, m(a_top + (a_low - a_top) * k / 7)))
        b.add(surface_strap(torso, samples, belt_w), "Interior", weights=chain("Hips", "Spine", "Chest"))
        # (nasce na lateral do quadril, escondida pela coxa, e vem até a fivela)
        lap = [(2.3 + 1.65 * k / 8, m(0.05 + 1.42 * k / 8)) for k in range(9)]
        b.add(surface_strap(torso, lap, belt_w), "Interior", weights=chain("Hips", "Spine"))
    buckle = torso.point(4.1, math.pi / 2, 0.012)
    b.add(box(buckle.x, buckle.y, buckle.z, 0.04, 0.012, 0.04), "Metal", weights=chain("Hips", "Spine"))

    for side, prefix in ((1, "Left"), (-1, "Right")):
        shoulder, elbow, wrist, knuckles, pole, hand_dir = arms[prefix]
        g = steering_matrix().to_3x3() @ Vector((0.0, 0.0, 1.0))
        g_car = Vector(car_xyz(g)).normalized()
        hd = Vector(car_xyz(hand_dir))
        sh, el, wr = Vector(car_xyz(shoulder)), Vector(car_xyz(elbow)), Vector(car_xyz(wrist))
        # Braço (manga com faixa na lateral externa). A calota do início vira o deltoide, que
        # entra no tronco e acompanha o ombro (pesos divididos com o osso Shoulder).
        arm = Sweep([sh, sh.lerp(el, 0.5), el, el.lerp(wr, 0.5), wr - hd * 0.03],
                    [(0.058, 0.054, 2.2), (0.048, 0.046, 2.2), (0.042, 0.041, 2.2), (0.039, 0.036, 2.2),
                     (0.033, 0.031, 2.2)], side=tuple(car_xyz(pole)), sub=3, n=12, round0=1.0)
        b.add(arm.mesh(), lambda c, side=side: "Livery_Secondary" if c.nx * side > 0.8 else "Suit",
              weights=chain(prefix + "Shoulder", prefix + "UpperArm", prefix + "LowerArm"))
        # Luva: punho largo sobre a manga + mão fechada na manopla + polegar
        b.add(Sweep([wr - hd * 0.06, wr - hd * 0.02, wr + hd * 0.012],
                    [(0.042, 0.039, 2.4), (0.046, 0.042, 2.4), (0.04, 0.036, 2.4)],
                    side=tuple(g_car), n=12, sub=2).mesh(), "Livery_Accent", weights=chain(prefix + "Hand"))
        b.add(Sweep([wr, wr + hd * 0.035, wr + hd * 0.075, wr + hd * 0.1],
                    [(0.032, 0.025, 2.4), (0.042, 0.03, 2.6), (0.043, 0.032, 2.6), (0.035, 0.027, 2.4)],
                    side=tuple(g_car), n=12, round1=0.6).mesh(),
              "Livery_Accent", weights=chain(prefix + "Hand"))
        b.add(Sweep([wr + hd * 0.025 + g_car * 0.034, wr + hd * 0.08 + g_car * 0.05],
                    [(0.015, 0.014, 2.0), (0.013, 0.012, 2.0)], side=tuple(hd), n=8, sub=2, round1=0.8).mesh(),
              "Livery_Accent", weights=chain(prefix + "Hand"))
        # Perna: a calota do início forma o glúteo, encaixado na base do tronco
        hip, knee, ankle, toe = legs[prefix]
        leg = Sweep([hip, hip.lerp(knee, 0.5), knee, knee.lerp(ankle, 0.5), ankle],
                    [(0.09, 0.087, 2.3), (0.076, 0.071, 2.3), (0.061, 0.058, 2.2), (0.05, 0.046, 2.2),
                     (0.041, 0.039, 2.2)], sub=3, n=12, round0=1.0)
        b.add(leg.mesh(), lambda c, side=side: "Livery_Secondary" if c.nx * side > 0.8 else "Suit",
              weights=chain("Hips", prefix + "UpperLeg", prefix + "LowerLeg"))
        add_boot(b, ankle, knee, fd, chain(prefix + "LowerLeg", prefix + "Foot"))
    body = b.build(col, smooth_angle=60.0)
    body.parent = rig
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = rig

    # --- Capacete preso ao osso Head
    helmet = build_helmet("DriverHelmet").build(col, smooth_angle=50.0)
    head = arm_data.bones["Head"]
    helmet.parent = rig
    helmet.parent_type = "BONE"
    helmet.parent_bone = "Head"
    helmet.matrix_parent_inverse = (rig.matrix_world @ head.matrix_local
                                    @ Matrix.Translation((0, head.length, 0))).inverted()
    return [rig, body, helmet]


# --- Rodas ---------------------------------------------------------------------
def tyre_profile(w, rr=0.05):
    hw = w / 2
    R, rb = WHEEL_RADIUS, BEAD_RADIUS

    def side_a(t):
        return hw - 0.012 * (1 - t) + 0.010 * math.sin(math.pi * t)

    pts = []
    for i in range(6):
        t = i / 6
        pts.append((side_a(t), rb + (R - rr - rb) * t))
    ca, cr = hw - rr, R - rr
    for i in range(7):
        th = math.radians(90 * i / 6)
        pts.append((ca + rr * math.cos(th), cr + rr * math.sin(th)))
    for i in range(7):
        th = math.radians(90 + 90 * i / 6)
        pts.append((-ca + rr * math.cos(th), cr + rr * math.sin(th)))
    for i in range(5, -1, -1):
        t = i / 6
        pts.append((-side_a(t), rb + (R - rr - rb) * t))
    return pts


def build_tyre(col, axle):
    w = FRONT_TYRE_WIDTH if axle == "front" else REAR_TYRE_WIDTH
    hw = w / 2
    b = Builder("Tyre_slick_" + axle)
    b.add(lathe(tyre_profile(w), segments=56), "Tire")
    # Faixa colorida do composto (com falhas, para a rotação ficar visível)
    stripe = [(hw + 0.002, 0.283), (hw + 0.0065, 0.283), (hw + 0.0065, 0.299), (hw + 0.002, 0.299)]
    for a0 in (math.radians(12), math.radians(192)):
        b.add(lathe(stripe, segments=24, a0=a0, a1=a0 + math.radians(150)), "Tire_Stripe")
    return [b.build(col)]


def rim_common(b, hw):
    barrel = [(-hw + 0.02, 0.214), (hw - 0.035, 0.214), (hw - 0.035, 0.200), (hw - 0.012, 0.200),
              (hw - 0.008, 0.236), (-hw + 0.02, 0.236)]
    b.add(lathe(barrel, segments=48), "Rim")
    drum = [(-hw + 0.02, 0.17), (hw - 0.05, 0.17), (hw - 0.05, 0.19), (-hw + 0.02, 0.19)]
    b.add(lathe(drum, segments=32), "Carbon")
    inner = [(-hw + 0.025, 0.002), (-hw + 0.025, 0.21), (-hw + 0.035, 0.21), (-hw + 0.035, 0.002)]
    b.add(lathe(inner, segments=32), "Carbon")


def build_rim(col, variant, axle):
    if variant != "covered":
        return build_rim_future(col, variant, axle)
    w = FRONT_TYRE_WIDTH if axle == "front" else REAR_TYRE_WIDTH
    hw = w / 2
    b = Builder("Rim_%s_%s" % (variant, axle))
    rim_common(b, hw)
    b.add(lathe([(hw - 0.040, 0.002), (hw - 0.030, 0.002), (hw - 0.030, 0.205), (hw - 0.040, 0.205)],
                segments=48), "Rim")
    ring_prof = [(hw - 0.031, 0.13), (hw - 0.026, 0.13), (hw - 0.026, 0.165), (hw - 0.031, 0.165)]
    for k in range(3):
        a0 = 2 * math.pi * k / 3
        b.add(lathe(ring_prof, segments=12, a0=a0, a1=a0 + math.radians(80)), "Livery_Accent")
    for k in range(3):
        th = 2 * math.pi * k / 3 + math.radians(100)
        b.add(radial_box(th, 0.075, 0.115, hw - 0.031, hw - 0.027, 0.025, 0.035), "Carbon")
    # Porca central
    b.add(lathe([(hw - 0.035, 0.002), (hw + 0.008, 0.002), (hw + 0.008, 0.042), (hw - 0.035, 0.042)],
                segments=6), "Metal")
    return [b.build(col)]


# ---------------------------------------------------------------------------
# Peças futuristas (todas as variantes ganháveis)
# ---------------------------------------------------------------------------
# Tema: supercarro futurista montado sobre o chassi de fórmula — pontões à frente das rodas e
# coberturas por cima delas (lugares próprios: fender_front / fender_rear), cockpit fechado de
# vidro, carroceria em camadas de formas fluidas, asas em gaivota / aro / V, filetes de luz. As peças padrão (o carro base) continuam as de sempre; só as variantes das roletas vêm
# daqui. Os ids das variantes são os antigos (estão nas contas dos jogadores); os nomes mudaram.
#
# Limites que o jogo impõe às formas:
#   * tudo dentro da caixa da skin: |x| <= 1,05, z <= 1,18, |s| <= 3,15 (CarSkin.BOX_*);
#   * a roda sobe até ~3,5 cm em relação à carroceria e a dianteira esterça (o pneu esterçado
#     cabe num raio de 0,39 m em volta do eixo): coberturas a 0,41 m do eixo da roda (pneu =
#     0,36); o script confere cada cobertura e avisa (AVISO) se algum ponto entrar ali;
#   * só as traseiras do Sirius e do Altair cobrem a face de fora da roda (como nos carros de
#     referência); nas outras a roda fica à mostra;
#   * bicos e coberturas do motor de kit trazem os braços das rodas (carenagens em volta da
#     suspensão de arame, que continua no carro base) e as ancas; param onde o pneu passa, contando
#     o esterço máximo padrão e a subida da suspensão (in_wheel / wheel_check);
#   * asa traseira: um objeto DRSFlap_<variante> com o pivô no bordo de fuga;
#   * retrovisores: os vidros MirrorGlassL/R no lugar de sempre, e a face de trás da carcaça (em
#     s = 0,425) é o que há de mais recuado perto do vidro (o jogo lê dela o contorno do espelho);
#   * câmeras de bordo: nada alto no eixo do carro entre s -0,3 e -0,6 (T-cam e câmera do capô);
#   * cockpit fechado: vidro transparente (material "Glass") num objeto CockpitGlass_*, junto com
#     as molduras que cruzariam a vista; o jogo esconde esse objeto só na câmera do piloto e na do
#     capô (CarAssembly: camada da cabeça). As molduras são finas e escuras.

def _ev(p, t):
    return p(t) if callable(p) else p


FIN_KEYS = ("lx", "ls", "lz", "tx", "ts", "tz", "t")


def F(le, te, t=0.02):
    """Estação de lâmina livre: bordo de ataque e bordo de fuga (x, s, z de carro) e espessura."""
    return dict(lx=le[0], ls=le[1], lz=le[2], tx=te[0], ts=te[1], tz=te[2], t=t)


def fin(stations, sub=1):
    """Lâmina facetada (perfil em losango de 8 lados) varrida por estações em qualquer direção:
    aletas, lemes, montantes, placas inclinadas, arcos. sub > 1 arredonda o caminho."""
    st = interp_dicts(stations, FIN_KEYS, sub)
    les = [P(d["lx"], d["ls"], d["lz"]) for d in st]
    tes = [P(d["tx"], d["ts"], d["tz"]) for d in st]
    mids = [(a + c) * 0.5 for a, c in zip(les, tes)]
    last = len(st) - 1
    rings = []
    prev_n = Vector((0, 0, 1))
    for i, d in enumerate(st):
        chord = tes[i] - les[i]
        span = mids[min(i + 1, last)] - mids[max(i - 1, 0)]
        n = chord.cross(span)
        n = n.normalized() if n.length > 1e-9 else prev_n
        prev_n = n
        h = max(d["t"], 0.002) * 0.5
        le = les[i]
        rings.append([le, le + chord * 0.12 + n * (h * 0.7), le + chord * 0.42 + n * h,
                      le + chord * 0.82 + n * (h * 0.55), tes[i], le + chord * 0.82 - n * (h * 0.55),
                      le + chord * 0.42 - n * h, le + chord * 0.12 - n * (h * 0.7)])
    return skin(rings)


def paint_fin(top, bottom=None, edge=None, trail=None):
    """Pintura de uma lâmina `fin`: as duas faces, o filete do bordo de ataque e o do bordo de fuga.
    `top` é a face para onde aponta corda x envergadura: numa aleta em pé (estações subindo, bordo de
    ataque à frente) é a face de fora; numa lâmina deitada com as estações indo para fora é a de BAIXO."""
    bottom = bottom or top

    def fn(c):
        if c.tag != "side":
            return top
        i = int(c.u * 8)
        if edge and i in (0, 7):
            return edge
        if trail and i in (3, 4):
            return trail
        return top if i < 4 else bottom
    return fn


def loft_point(secs, s, a, off=0.0):
    """Ponto (x, s, z) na superfície de um loft de superelipses, no ângulo `a` (rad; 0 = lado de
    fora, pi/2 = topo), afastado `off` da superfície."""
    d = sec_at(secs, s)
    if d is None:
        return None
    zm = (d["zb"] + d["zt"]) * 0.5
    c, sn = math.cos(a), math.sin(a)
    e = d["nt"] if sn >= 0 else d["nb"]
    dx = d["hw"] * _sgnpow(c, 2.0 / e)
    dz = ((d["zt"] - zm) if sn >= 0 else (zm - d["zb"])) * _sgnpow(sn, 2.0 / e)
    ln = math.hypot(dx, dz) or 1.0
    return (d["cx"] + dx + off * dx / ln, s, zm + dz + off * dz / ln)


def shell(grid, th, toward=None):
    """Casca com espessura ao longo da normal: grade de pontos (x, s, z de carro) [linhas][colunas].
    `toward` (x, s, z) diz para que lado fica a face de trás (senão, o lado que a ordem da grade der).
    Marcas das faces (para pintar): frente = ("side", u ao longo das colunas, v ao longo das linhas),
    trás = "inner", borda = "edge"."""
    rows, cols = len(grid), len(grid[0])
    top = [[P(*pt) for pt in r] for r in grid]
    tw = P(*toward) if toward is not None else None
    normals = []
    votes = 0
    for i in range(rows):
        for j in range(cols):
            a = top[min(i + 1, rows - 1)][j] - top[max(i - 1, 0)][j]
            c = top[i][min(j + 1, cols - 1)] - top[i][max(j - 1, 0)]
            n = a.cross(c)
            n = n.normalized() if n.length > 1e-9 else Vector((0, 0, 1))
            normals.append(n)
            if tw is not None:
                votes += 1 if n.dot(tw - top[i][j]) > 0 else -1
    # (um sentido só para a grade toda — o da maioria dos pontos — para a casca não se cruzar)
    sign = -1.0 if votes > 0 else 1.0
    bot = [top[i][j] - normals[i * cols + j] * (th * sign) for i in range(rows) for j in range(cols)]
    flat = [v for r in top for v in r]
    n0 = len(flat)
    faces, tags = [], []
    for i in range(rows - 1):
        for j in range(cols - 1):
            a = i * cols + j
            faces.append([a, a + 1, a + cols + 1, a + cols])
            tags.append(("side", (j + 0.5) / (cols - 1), (i + 0.5) / (rows - 1)))
            faces.append([n0 + a + cols, n0 + a + cols + 1, n0 + a + 1, n0 + a])
            tags.append("inner")
    border = ([(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)]
              + [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)])
    idx = [i * cols + j for i, j in border]
    for k in range(len(idx)):
        a, c = idx[k], idx[(k + 1) % len(idx)]
        faces.append([a, c, n0 + c, n0 + a])
        tags.append("edge")
    return flat + bot, faces, tags


def lathe_s(profile, x, s, z, segments=24):
    """Revolução em torno do eixo longitudinal do carro: perfil fechado (a = para a frente a partir
    de s, r = raio), centrado em (x, z)."""
    m = Matrix.Translation(P(x, s, z)) @ Euler((0, 0, math.radians(-90))).to_matrix().to_4x4()
    verts, faces, tags = lathe(profile, segments=segments)
    return [m @ v for v in verts], faces, tags


def strip(points, w, th, up=(0, 0, 1)):
    """Fita reta de seção retangular por uma linha de pontos (filete de luz, friso)."""
    pts = [P(*p) for p in points]
    upv = V3(*up).normalized()
    rings = []
    for i, c in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = t.cross(upv)
        side = side.normalized() if side.length > 1e-6 else Vector((1, 0, 0))
        nrm = side.cross(t).normalized()
        rings.append([c - side * (w / 2) - nrm * (th / 2), c + side * (w / 2) - nrm * (th / 2),
                      c + side * (w / 2) + nrm * (th / 2), c - side * (w / 2) + nrm * (th / 2)])
    return skin(rings)


# --- Kits ---------------------------------------------------------------------
# As variantes ganháveis formam oito kits (um por carro de referência: refs/highspeed_etoile/
# mapa_pecas.json diz, peça a peça, o que cada carro tem e como isso vira peça aqui). Os kits têm
# nomes de estrelas; cada lugar do carro tem uma variante de cada kit:
#   kit      bico          asa diant.  cob. diant.  sidepods   cabine   cob. motor   cob. tras.  asa tras.
#   Vega     pointed       gull        petals       gills      winged   twin_airbox  petals      lowdf
#   Sirius   hammer        biplane     sirius       bulge      crown    sharkfin     sirius      dragon
#   Altair   duckbill      bat         shell        slim       ribbed   spine        shell       omega
#   Spica    drill         ring        drop         periscope  horned   twing        drop        highdf
#   Antares  tusks         scales      ribbon       jet        antares  antares      ribbon      twin
#   Capella  dragon_snout  delta       wave         vents      capella  exhaust      wave        blade
#   Rigel    shark         lowdf       rigel        scales     rigel    scales       rigel       phoenix
#   Polaris  polaris       polaris     polaris      polaris    polaris  horns        polaris     butterfly
# (os ids antigos ficam: estão nas contas dos jogadores. Fora dos kits: o bico e a asa traseira
# Estelar, exclusivos, e o Aeroscreen.)

# --- Bicos --------------------------------------------------------------------
def nose_join():
    """As duas últimas seções de todo bico (casam com o monocoque)."""
    return [S(1.90, 0.185, 0.19, 0.50, nt=2.6, nb=3.0), S(1.58, 0.205, 0.23, 0.565, nt=2.6, nb=3.0)]


def nose_pylons(b, x=0.075, s0=2.66, s1=2.40, z0=0.13, z1=0.16):
    """Pilares que ligam o bico ao plano principal da asa."""
    b.add(plate([(s0, 0.08), (s1, 0.08), (s1, z1), (s0, z0)], x, 0.012), "Carbon", mirror=True)


def glass_strip(b, secs, s0, s1, frac=0.34, n=10, lift=0.004):
    """Faixa de vidro escuro pelo dorso de um loft (leva a linha do cockpit até a ponta do bico)."""
    grid = []
    for i in range(n + 1):
        s = s0 + (s1 - s0) * i / n
        d = sec_at(secs, s)
        w = d["hw"] * frac
        row = []
        for k in (-1.0, -0.5, 0.0, 0.5, 1.0):
            z = loft_top(secs, d["cx"] + w * k, s)
            row.append((d["cx"] + w * k, s, z + lift))
        grid.append(row)
    b.add(thick_patch(grid, 0.012), "Visor")


def flank_line(b, secs, stations, angle, mat="Livery_Accent", w=0.012):
    """Friso que corre ao longo do flanco de um loft, assentado na curva da carroceria."""
    pts = [loft_point(secs, s0, math.radians(angle), 0.003) for s0 in stations]
    b.add(strip(pts, w, 0.006, up=(1, 0, 0)), mat, mirror=True)


def nose_hood(b, secs, top="Livery_Primary", rim=None, rim_r=0.009):
    """Capô: casca larga e rasa por cima do bico, até o monocoque. Nos carros de referência o capô é
    bem mais largo que o bico de um Fórmula 1; aqui ele abre até uns 32 cm de cada lado (as rodas e o
    esterço delas ficam de x 0,56 para fora). rim = friso ao longo da borda."""
    b.add(loft(secs, n=36, sub=4), lambda c: top if (c.tag != "side" or c.el > -0.25) else "Carbon")
    if rim:
        s0, s1 = secs[0]["s"] - 0.02, secs[-1]["s"] + 0.04
        pts = [loft_point(secs, s0 + (s1 - s0) * k / 8.0, 0.0, 0.002) for k in range(9)]
        b.add(tube(pts, rim_r, sides=6, sub=2), rim, mirror=True)


def paint_waist(band, pin=None, low="Carbon", lo=-0.10, hi=0.06, pin_hi=0.12):
    """Pintura de um corpo em loft com a linha de cintura marcada: cor do carro em cima, uma faixa `band` na linha
    mais larga, um filete `pin` logo acima dela (opcional), `low` no flanco de baixo e carbono no fundo. A mesma
    pintura no bico e no casco da cabine faz os dois lerem como uma peça só."""
    def fn(c):
        if c.tag != "side":
            return "Livery_Primary"
        if c.el < -0.5:
            return "Carbon"
        if c.el < lo:
            return low
        if c.el < hi:
            return band
        if pin and c.el < pin_hi:
            return pin
        return "Livery_Primary"
    return fn


def build_nose_future(col, variant):
    b = Builder("Nose_" + variant)
    paint = paint_nose
    pylons = True
    if variant == "pointed":
        # Vega: cunha comprida de seção em losango, dorso de vidro largo até a ponta, uma quina que
        # abre em delta até os ombros e o queixo em V invertido por baixo da ponta
        secs = [S(3.12, 0.012, 0.150, 0.162, nt=1.6, nb=1.6),
                S(2.90, 0.055, 0.125, 0.205, nt=1.5, nb=1.8),
                S(2.55, 0.105, 0.12, 0.30, nt=1.6, nb=2.4),
                S(2.20, 0.150, 0.15, 0.41, nt=1.9, nb=3.0)] + nose_join()
        b.add(fin([F((0.02, 3.06, 0.156), (0.02, 2.98, 0.156), 0.006),
                   F((0.17, 2.56, 0.205), (0.09, 2.34, 0.225), 0.022),
                   F((0.35, 2.06, 0.275), (0.16, 1.80, 0.305), 0.032),
                   F((0.52, 1.76, 0.335), (0.20, 1.60, 0.365), 0.022)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.02, 3.00, 0.130), (0.02, 2.84, 0.122), 0.012),
                   F((0.30, 2.64, 0.100), (0.25, 2.50, 0.100), 0.018),
                   F((0.58, 2.46, 0.088), (0.53, 2.35, 0.090), 0.008)]),
              paint_fin("Carbon", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        glass_strip(b, secs, 2.94, 1.64, frac=0.44)
        flank_line(b, secs, (2.92, 2.62, 2.32, 2.02, 1.72), 56, mat="Livery_Secondary", w=0.010)
        b.add(plate([(3.07, 0.150), (2.74, 0.128), (2.74, 0.080), (2.98, 0.080)], 0.0, 0.016), "Carbon")
    elif variant == "hammer":
        # Sirius: bico curto, baixo e pontudo, com uma quilha vertical por baixo e duas asinhas em
        # flecha nos flancos
        secs = [S(2.82, 0.012, 0.115, 0.130, nt=2.0, nb=2.0),
                S(2.68, 0.070, 0.105, 0.200, nt=2.0, nb=2.4),
                S(2.42, 0.125, 0.120, 0.325, nt=2.3, nb=3.0),
                S(2.15, 0.155, 0.150, 0.420, nt=2.5, nb=3.2)] + nose_join()
        b.add(fin([F((0.0, 2.80, 0.112), (0.0, 2.42, 0.125), 0.022), F((0.0, 2.72, 0.086), (0.0, 2.44, 0.086), 0.014)]),
              "Carbon")
        b.add(fin([F((0.10, 2.52, 0.250), (0.10, 2.26, 0.272), 0.022),
                   F((0.32, 2.30, 0.262), (0.29, 2.17, 0.272), 0.007)]),
              paint_fin("Carbon", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        b.add(box(0.0, 2.80, 0.134, 0.012, 0.014, 0.004), "Screen")
        hood = [S(2.74, 0.090, 0.150, 0.200, nt=4.0, nb=3.0), S(2.52, 0.200, 0.200, 0.300, nt=4.0, nb=3.0),
                S(2.22, 0.260, 0.290, 0.405, nt=4.0, nb=3.0), S(1.92, 0.245, 0.385, 0.500, nt=3.5, nb=3.0),
                S(1.62, 0.200, 0.480, 0.566, nt=3.0, nb=3.0)]
        nose_hood(b, hood, rim="Livery_Secondary", rim_r=0.008)
        for ang, w, mat in ((62, 0.040, "Livery_Secondary"), (44, 0.016, "Livery_Accent")):
            pts = [loft_point(hood, s0, math.radians(ang), 0.003) for s0 in (1.72, 2.05, 2.40, 2.68)]
            b.add(strip(pts, w, 0.006, up=(0.5, 0, 1)), mat, mirror=True)
    elif variant == "duckbill":
        # Altair: o bico é a metade da frente do corpo do kit (KIT_BODY; kb_nose, mais abaixo): um capô largo e alto,
        # em colher, com a faixa na cor 3 por baixo da borda, o filete de metal e a boca escura. Aqui fica só o fim
        # comum dos bicos, que casa com o monocoque
        secs = nose_join()
        pylons = False
    elif variant == "drill":
        # Spica: bico oval, largo e baixo. A frente é uma boca de ar: a abertura escura fica entre o lábio do capô,
        # em cima, e a ponta do bico, embaixo (a ponta subiu: antes o bico acabava num queixo caído abaixo do capô)
        secs = [S(2.80, 0.180, 0.150, 0.228, nt=2.4, nb=2.4),
                S(2.68, 0.194, 0.128, 0.275, nt=2.3, nb=2.6),
                S(2.42, 0.188, 0.122, 0.342, nt=2.3, nb=3.0),
                S(2.15, 0.170, 0.150, 0.430, nt=2.5, nb=3.2)] + nose_join()
        paint = lambda c: "Interior" if c.tag == "cap0" else ("Livery_Primary" if (c.tag == "side" and c.v < 0.12 and c.el > -0.70) else paint_nose(c))
        lip = [loft_point(secs, 2.797, math.radians(a), 0.004) for a in range(0, 361, 20)]
        b.add(tube(lip, 0.008, sides=6, sub=2), "Livery_Secondary")
        hood = [S(2.82, 0.214, 0.212, 0.262, nt=2.4, nb=2.2), S(2.62, 0.275, 0.215, 0.300, nt=2.4, nb=2.2),
                S(2.34, 0.295, 0.280, 0.390, nt=2.4, nb=2.4), S(2.02, 0.260, 0.365, 0.480, nt=2.5, nb=2.6),
                S(1.62, 0.200, 0.480, 0.566, nt=2.6, nb=3.0)]
        nose_hood(b, hood, rim="Livery_Secondary")
        # (e um quadro fino, claro, em volta do miolo do capô)
        frame = [(x, s0, (loft_top(hood, x, s0) or 0.3) + 0.003) for x, s0 in ((0.13, 2.56), (0.17, 2.34), (0.15, 2.06), (0.10, 1.80))]
        b.add(strip(frame, 0.012, 0.006), "Livery_Secondary", mirror=True)
    elif variant == "tusks":
        # Antares: bico curto e arredondado entre dois braços que saem dos ombros e abrem para a
        # frente e para fora (a metade da frente do X)
        # (a ponta fina é a metade da frente do corpo do kit — KIT_BODY; kb_nose, mais abaixo —; aqui fica o miolo,
        # por dentro dele, até o monocoque)
        secs = [S(2.38, 0.125, 0.135, 0.335, nt=2.3, nb=3.0),
                S(2.15, 0.150, 0.150, 0.415, nt=2.5, nb=3.2)] + nose_join()
        arm = [S(2.72, 0.014, 0.262, 0.290, cx=0.655, nt=1.5, nb=1.5),
               S(2.62, 0.040, 0.240, 0.312, cx=0.575, nt=1.5, nb=1.5),
               S(2.44, 0.056, 0.225, 0.345, cx=0.420, nt=1.5, nb=1.6),
               S(2.20, 0.062, 0.225, 0.388, cx=0.258, nt=1.6, nb=1.8),
               S(1.96, 0.050, 0.250, 0.432, cx=0.150, nt=1.8, nb=2.0)]
        b.add(loft(arm, n=20, sub=4), lambda c: "Livery_Accent" if c.tag != "side" else
              ("Livery_Primary" if c.el > 0.35 else ("Livery_Secondary" if c.el > -0.25 else "Carbon")), mirror=True)
        waist = paint_waist("Livery_Secondary", None, low="Livery_Primary")
        paint = lambda c: "Livery_Secondary" if (c.tag != "side" or (c.v < 0.12 and c.el > -0.70)) else waist(c)
    elif variant == "dragon_snout":
        # Capella: bico de caça — comprido, baixo e pontudo, dorso de vidro até a ponta e dois frisos
        # em cada flanco
        secs = [S(3.12, 0.012, 0.140, 0.155, nt=1.8, nb=1.8),
                S(2.92, 0.055, 0.120, 0.210, nt=1.8, nb=2.0),
                S(2.56, 0.105, 0.115, 0.300, nt=2.0, nb=2.6),
                S(2.20, 0.150, 0.150, 0.410, nt=2.3, nb=3.0)] + nose_join()
        glass_strip(b, secs, 2.96, 1.64, frac=0.46)
        flank_line(b, secs, (2.90, 2.60, 2.30, 2.00, 1.70), 20)
        flank_line(b, secs, (2.70, 2.40, 2.10, 1.80), -12)
        for s_a in (2.90, 2.68):
            pts = [loft_point(secs, s_a - d, math.radians(a), 0.003) for d, a in ((0.0, 66), (0.09, 42), (0.20, 10))]
            b.add(strip(pts, 0.030, 0.006, up=(1, 0, 0)), "Livery_Accent", mirror=True)
    elif variant == "shark":
        # Rigel: cunha larga e facetada, de topo chato, com dois frisos formando um V no dorso
        secs = [S(2.88, 0.150, 0.100, 0.126, nt=6.0, nb=6.0),
                S(2.76, 0.200, 0.090, 0.190, nt=5.0, nb=5.0),
                S(2.46, 0.215, 0.100, 0.300, nt=4.5, nb=4.5),
                S(2.18, 0.200, 0.140, 0.400, nt=3.5, nb=4.0)] + nose_join()
        paint = lambda c: "Interior" if c.tag == "cap0" else paint_nose(c)
        vee = [(x, s0, (loft_top(secs, x, s0) or 0.3) + 0.004) for x, s0 in ((0.012, 2.84), (0.07, 2.62), (0.13, 2.40), (0.17, 2.20))]
        b.add(strip(vee, 0.018, 0.006), "Livery_Accent", mirror=True)
        pylons = False
        hood = [S(2.86, 0.210, 0.118, 0.150, nt=6.0, nb=5.0), S(2.70, 0.290, 0.150, 0.225, nt=5.0, nb=5.0),
                S(2.40, 0.320, 0.235, 0.335, nt=5.0, nb=4.0), S(2.05, 0.280, 0.345, 0.462, nt=4.5, nb=4.0),
                S(1.62, 0.200, 0.480, 0.566, nt=3.0, nb=3.0)]
        nose_hood(b, hood)
        pts = [loft_point(hood, s0, math.radians(40), 0.003) for s0 in (1.70, 2.05, 2.40, 2.70, 2.845)]
        b.add(strip(pts + [(0.0, 2.862, 0.153)], 0.034, 0.006, up=(0.4, 0, 1)), "Livery_Accent", mirror=True)
        pts = [loft_point(hood, s0, math.radians(58), 0.003) for s0 in (1.70, 2.05, 2.40, 2.68)]
        b.add(strip(pts + [(0.0, 2.80, (loft_top(hood, 0.0, 2.80) or 0.18) + 0.004)], 0.020, 0.006, up=(0.2, 0, 1)), "Livery_Secondary", mirror=True)
    elif variant == "polaris":
        # Polaris: dois andares (convés de cima, quilha de baixo mais longa) e duas garras por lado,
        # em alturas diferentes, apontando para a frente e para fora
        secs = [S(3.02, 0.015, 0.215, 0.232, nt=1.6, nb=1.6),
                S(2.84, 0.058, 0.200, 0.272, nt=1.6, nb=1.8),
                S(2.50, 0.108, 0.185, 0.345, nt=1.8, nb=2.2),
                S(2.20, 0.150, 0.170, 0.420, nt=2.2, nb=2.8)] + nose_join()
        keel = [S(3.14, 0.010, 0.105, 0.116, nt=1.6, nb=1.6),
                S(2.90, 0.068, 0.095, 0.150, nt=1.6, nb=2.0),
                S(2.55, 0.098, 0.100, 0.180, nt=2.0, nb=2.5),
                S(2.25, 0.090, 0.130, 0.200, nt=2.0, nb=2.5),
                S(2.02, 0.050, 0.170, 0.215, nt=2.0, nb=2.0)]
        b.add(loft(keel, n=24, sub=4), lambda c: "Livery_Accent" if c.tag == "side" and c.el > 0.2 else "Carbon")
        b.add(fin([F((0.10, 2.40, 0.262), (0.10, 2.14, 0.282), 0.024),
                   F((0.26, 2.68, 0.240), (0.22, 2.44, 0.252), 0.016),
                   F((0.35, 2.96, 0.224), (0.34, 2.88, 0.226), 0.005)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.15, 2.10, 0.392), (0.15, 1.86, 0.414), 0.022),
                   F((0.28, 2.36, 0.362), (0.25, 2.16, 0.374), 0.014),
                   F((0.345, 2.60, 0.336), (0.338, 2.53, 0.338), 0.005)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        glass_strip(b, secs, 2.90, 1.64, frac=0.30)
        flank_line(b, secs, (2.88, 2.60, 2.30, 2.00, 1.72), 50, mat="Livery_Secondary", w=0.010)
        pylons = False
        b.add(plate([(2.70, 0.08), (2.44, 0.08), (2.44, 0.12), (2.70, 0.11)], 0.06, 0.012), "Carbon", mirror=True)
    else:  # lance
        # Estelar (exclusivo, fora dos kits): dois andares — convés de cima com dorso de vidro, quilha
        # de baixo mais longa, um filete de luz no vão entre os dois e aletas em estrela
        secs = [S(3.05, 0.015, 0.215, 0.232, nt=1.6, nb=1.6),
                S(2.85, 0.060, 0.200, 0.272, nt=1.6, nb=1.8),
                S(2.50, 0.110, 0.185, 0.345, nt=1.8, nb=2.2),
                S(2.20, 0.150, 0.170, 0.420, nt=2.2, nb=2.8)] + nose_join()
        keel = [S(3.16, 0.010, 0.105, 0.116, nt=1.6, nb=1.6),
                S(2.90, 0.072, 0.095, 0.150, nt=1.6, nb=2.0),
                S(2.55, 0.100, 0.100, 0.180, nt=2.0, nb=2.5),
                S(2.25, 0.090, 0.130, 0.200, nt=2.0, nb=2.5),
                S(2.02, 0.050, 0.170, 0.215, nt=2.0, nb=2.0)]
        b.add(loft(keel, n=24, sub=4), lambda c: "Livery_Accent" if c.tag == "side" and c.el > 0.2 else "Carbon")
        b.add(strip([(0.0, 2.96, 0.168), (0.0, 2.60, 0.186), (0.0, 2.24, 0.190)], 0.03, 0.008), "Screen")
        b.add(fin([F((0.10, 2.60, 0.250), (0.10, 2.24, 0.275), 0.024), F((0.40, 2.28, 0.275), (0.35, 2.10, 0.288), 0.008)]),
              paint_fin("Carbon", "Livery_Accent"), mirror=True)
        b.add(fin([F((0.15, 2.14, 0.385), (0.15, 1.88, 0.410), 0.022), F((0.40, 1.92, 0.430), (0.36, 1.80, 0.442), 0.006)]),
              paint_fin("Carbon", "Livery_Secondary"), mirror=True)
        glass_strip(b, secs, 2.92, 1.64, frac=0.32)
        pylons = False
        b.add(plate([(2.70, 0.08), (2.44, 0.08), (2.44, 0.12), (2.70, 0.11)], 0.06, 0.012), "Carbon", mirror=True)
    b.add(loft(secs, n=40, sub=4), paint)
    if pylons:
        nose_pylons(b)
    front_arms(b, variant)
    squash_front(b, NOSE_PIVOT, NOSE_K.get(variant, 1.0))
    if variant in KB_NOSE:
        kb_nose(b, variant)
    wheel_check("bico " + variant, b.verts, True)
    return [b.build(col)]


# --- Asas dianteiras ------------------------------------------------------------
def pod_sections(shape="drop", tall=0.52):
    """Seções do pontão: "drop" (gota), "box" (faces planas, como um escudo), "egg" (bulbo redondo),
    "wall" (parede estreita, só do lado de fora), "wedge" (cunha baixa na frente e alta atrás) ou "beak"
    (bico: a ponta fica alta, à frente, com a barriga subindo)."""
    if shape == "box":
        return [S(2.92, 0.100, 0.085, 0.200, cx=0.840, nt=4.0, nb=4.0),
                S(2.80, 0.160, 0.065, 0.370, cx=0.832, nt=5.0, nb=5.0),
                S(2.55, 0.178, 0.055, tall - 0.03, cx=0.828, nt=5.0, nb=5.0),
                S(2.235, 0.175, 0.060, tall, cx=0.826, nt=5.0, nb=5.0)]
    if shape == "egg":
        return [S(2.88, 0.060, 0.170, 0.300, cx=0.835, nt=2.0, nb=2.0),
                S(2.78, 0.140, 0.095, 0.440, cx=0.830, nt=2.0, nb=2.2),
                S(2.54, 0.180, 0.060, tall, cx=0.828, nt=2.1, nb=2.6),
                S(2.235, 0.172, 0.060, tall - 0.01, cx=0.826, nt=2.2, nb=3.0)]
    if shape == "wall":
        return [S(2.94, 0.045, 0.075, 0.190, cx=0.948, nt=4.0, nb=4.0),
                S(2.82, 0.068, 0.062, 0.340, cx=0.942, nt=5.0, nb=5.0),
                S(2.56, 0.078, 0.055, tall - 0.06, cx=0.936, nt=5.0, nb=5.0),
                S(2.245, 0.078, 0.060, tall, cx=0.932, nt=5.0, nb=5.0)]
    if shape == "beak":
        return [S(2.88, 0.030, 0.360, 0.440, cx=0.850, nt=3.0, nb=3.0),
                S(2.68, 0.120, 0.220, 0.500, cx=0.838, nt=4.0, nb=3.0),
                S(2.46, 0.160, 0.100, tall - 0.04, cx=0.830, nt=4.5, nb=3.5),
                S(2.240, 0.165, 0.060, tall, cx=0.828, nt=5.0, nb=4.0)]
    if shape == "wedge":
        return [S(2.92, 0.060, 0.075, 0.150, cx=0.842, nt=5.0, nb=4.0),
                S(2.72, 0.135, 0.065, 0.310, cx=0.836, nt=5.0, nb=4.0),
                S(2.50, 0.160, 0.058, tall - 0.07, cx=0.830, nt=5.0, nb=4.0),
                S(2.240, 0.165, 0.060, tall, cx=0.828, nt=5.0, nb=4.0)]
    return [S(2.90, 0.030, 0.090, 0.150, cx=0.845, nt=2.0, nb=2.0),
            S(2.78, 0.105, 0.065, 0.265, cx=0.835, nt=2.4, nb=3.0),
            S(2.56, 0.165, 0.055, tall - 0.10, cx=0.828, nt=2.8, nb=4.0),
            S(2.37, 0.178, 0.055, tall - 0.02, cx=0.826, nt=3.0, nb=4.0),
            S(2.235, 0.170, 0.060, tall, cx=0.826, nt=3.0, nb=4.0)]


# Quanto cada frente encurta (medido na lateral das referências, na escala do pneu: elas chegam de
# 0,76 a 1,26 m além do eixo dianteiro, bem menos que um Fórmula 1). O bico encurta além de s 2,30
# (os braços das rodas ficam como estão) e a asa além de s 2,245 (onde ela começa).
NOSE_PIVOT, WING_PIVOT = 2.30, 2.245
NOSE_K = {"pointed": 0.80, "hammer": 0.77, "duckbill": 0.48, "drill": 0.40, "dragon_snout": 0.79, "shark": 0.66, "polaris": 0.67}
WING_K = {"gull": 0.81, "biplane": 0.81, "bat": 0.68, "ring": 0.40, "scales": 0.92, "delta": 0.93, "lowdf": 0.75, "polaris": 0.72}


def squash_front(b, pivot, k):
    """Encurta a peça para a frente: tudo o que ela tem além de s = pivot fica k vezes mais curto."""
    if k >= 0.999:
        return
    for v in b.verts:
        s0 = -v.y
        if s0 > pivot:
            v.y = -(pivot + (s0 - pivot) * k)


def front_pod(b, shape="drop", top="Livery_Primary", side="Livery_Secondary", tall=0.52, lights="bars", line="Livery_Accent",
              vent=True, secs=None):
    """Pontão: corpo à frente da roda dianteira (a roda esterça livre atrás dele). É a continuação, para
    a frente, da cobertura da roda: o dorso fica na cor do carro e na altura em que o para-lama começa.
    Faróis de LED (barras deitadas no dorso, barras em pé na face de fora, ou nenhum) e um rasgo de
    saída de ar na lateral."""
    secs = secs or pod_sections(shape, tall)

    def paint(c):
        if c.tag != "side":
            return "Interior"
        if c.el < -0.55:
            return "Carbon"
        if c.el > 0.45:
            return top
        return line if c.el > 0.27 and line else side
    b.add(loft(secs, n=36, sub=4), paint, mirror=True)
    if lights == "bars":
        for k in range(3):
            s0 = secs[0]["s"] - 0.075 - 0.05 * k
            pts = [loft_point(secs, s0, math.radians(a), 0.002) for a in (46, 68, 90, 112, 134)]
            b.add(strip(pts, 0.014, 0.006), "Screen", mirror=True)
    elif lights == "upright":
        for k in range(3):
            s0 = 2.78 - 0.085 * k
            pts = [loft_point(secs, s0, math.radians(a), 0.003) for a in (-28, -8, 12, 32)]
            b.add(strip(pts, 0.034, 0.006, up=(1, 0, 0)), "Screen", mirror=True)
    if vent and lights != "upright":
        pts = [loft_point(secs, s0, math.radians(4), 0.002) for s0 in (2.62, 2.53, 2.44, 2.35, 2.27)]
        b.add(strip(pts, 0.062, 0.006, up=(1, 0, 0)), "Interior", mirror=True)
    return secs


def fw_splitter(b, lead, mat="Carbon", edge="Livery_Accent", back=2.24, band=None):
    """Divisor: a lâmina baixa, rente ao chão, que nos carros de referência fica no lugar da asa
    dianteira — vai de ponta a ponta por baixo do bico e dos pontões, escura, com um friso de cor no
    bordo de ataque. lead = bordo de ataque em planta [(x, s), ...], do centro para fora. O bico de
    qualquer kit pousa nela pelos dois pilares."""
    pts = list(lead) + [(lead[-1][0], back), (0.0, back)]
    b.add(slab(pts, 0.050, 0.082), mat, mirror=True)
    b.add(strip([(x, s - 0.004, 0.068) for x, s in lead], 0.020, 0.034), edge, mirror=True)
    if band:
        # (uma faixa na cor do carro por cima do divisor, acompanhando o bordo de ataque)
        pts = list(lead) + [(x, s0 - band[1]) for x, s0 in reversed(lead)]
        b.add(slab(pts, 0.080, 0.090), band[0], mirror=True)


def build_front_wing_future(col, variant):
    b = Builder("FrontWing_" + variant)
    kit = None  # kit cujo corpo da frente (front_body) esta asa divide com a cobertura da roda
    q = lambda s0: WING_PIVOT + (s0 - WING_PIVOT) * WING_K[variant]  # onde um ponto em s0 fica depois de encurtar
    if variant == "gull":
        # Vega: dois grandes escudos planos que sobem do bico (baixos, no centro) até o dorso dos pontões,
        # que escondem a frente dos pneus e continuam, sem degrau, a linha da cobertura da roda; por baixo,
        # o divisor em flecha com friso
        fw_splitter(b, [(0.0, 3.13), (0.10, 3.04), (0.34, 2.90), (0.60, 2.98), (0.80, 3.12), (0.98, 3.02), (1.02, 2.80)])
        kit = "vega"
        z = lambda s0: front_line_z("vega", q(s0)) - 0.020
        b.add(fin([F((0.13, 3.02, 0.150), (0.15, 2.44, 0.250), 0.030), F((0.68, 2.96, z(2.96)), (0.68, 2.30, z(2.30)), 0.030)]),
              paint_fin("Carbon", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.30, 2.84, 0.215), (0.31, 2.60, 0.300), 0.004), F((0.60, 2.80, 0.300), (0.60, 2.52, 0.420), 0.004)]),
              paint_fin("Livery_Secondary"), mirror=True)
        b.add(fin([F((0.16, 2.98, 0.105), (0.17, 2.74, 0.125), 0.016), F((0.66, 2.92, 0.165), (0.66, 2.68, 0.195), 0.014)]),
              paint_fin("Carbon", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((1.022, 3.04, 0.085), (1.022, 2.72, 0.085), 0.012), F((1.030, 2.90, 0.235), (1.030, 2.78, 0.255), 0.004)]),
              paint_fin("Carbon", edge="Livery_Accent"), mirror=True)
    elif variant == "biplane":
        # Sirius: à frente de cada roda, uma parede que é a continuação da cobertura (o dorso desce na
        # mesma linha, do alto da roda até a ponta, junto do divisor) e, entre ela e o bico, três lâminas em chevron
        # empilhadas (cada uma mais alta e recuada), brancas e azuis, com pontos de LED; divisor de
        # friso claro por baixo
        fw_splitter(b, [(0.0, 3.12), (0.30, 3.08), (0.62, 2.98), (0.86, 3.02), (1.01, 2.98)], edge="Livery_Secondary")
        kit = "sirius"
        tiers = [(2.86, 0.140, 0.28, 3, "Livery_Secondary", 0.14), (2.72, 0.230, 0.22, 8, "Livery_Primary", 0.16),
                 (2.58, 0.320, 0.18, 13, "Livery_Secondary", 0.17)]
        for s0, z0, c, a, mat, x_in in tiers:
            st = [W(x_in, s0 + 0.05, z0 - 0.035, c, a, t=0.08, m=0.04), W(0.50, s0 - 0.02, z0 + 0.005, c, a + 1, t=0.08, m=0.04),
                  W(0.790, s0 - 0.11, z0 + 0.045, c * 0.85, a + 3, t=0.08, m=0.04)]
            b.add(wing(st, n=10, sub=1), paint_wing(mat), mirror=True)
        b.add(strip([(0.18, 2.774, 0.207), (0.50, 2.704, 0.247), (0.77, 2.620, 0.285)], 0.010, 0.006), "Screen", mirror=True)
        b.add(box(0.50, 2.50, 0.420, 0.25, 0.024, 0.013), "Carbon", mirror=True)
        for x0 in (0.30, 0.40, 0.50, 0.60, 0.70):
            b.add(lathe_s([(0.0, 0.0), (0.0, 0.021), (0.012, 0.018), (0.021, 0.0)], x0, 2.524, 0.420, segments=10), "Metal", mirror=True)
    elif variant == "bat":
        # Altair: sem pontões — a asa fica toda por baixo do bulbo da cobertura da roda: um divisor comprido
        # com uma faixa larga da cor do carro, de bordo ondulado, um plano fino e curvo do bico até a roda
        # e, à frente de cada roda, uma cunha baixa da cor do carro que sai de dentro do bulbo (as duas
        # peças se sobrepõem: não há fresta)
        fw_splitter(b, [(0.0, 3.08), (0.25, 3.12), (0.50, 3.04), (0.70, 2.94), (0.92, 3.02), (1.01, 2.90)],
                    edge="Livery_Secondary", band=("Livery_Primary", 0.20))
        bridge = [W(0.14, 2.62, 0.300, 0.20, 5, t=0.09, m=0.05), W(0.40, 2.62, 0.335, 0.19, 6, t=0.09, m=0.05),
                  W(0.70, 2.54, 0.400, 0.20, 8, t=0.09, m=0.05)]
        b.add(wing(bridge, n=10, sub=3), paint_wing("Livery_Primary", "Carbon"), mirror=True)
        b.add(strip([(0.15, 2.624, 0.307), (0.40, 2.624, 0.342), (0.69, 2.546, 0.406)], 0.018, 0.008), "Livery_Secondary", mirror=True)
        b.add(fin([F((0.900, 3.02, 0.085), (0.900, 2.80, 0.085), 0.010), F((0.940, 2.96, 0.190), (0.940, 2.86, 0.200), 0.004)]),
              paint_fin("Carbon", edge="Livery_Secondary"), mirror=True)
        low = [S(3.06, 0.040, 0.062, 0.100, cx=0.930, nt=2.4, nb=3.0), S(2.84, 0.120, 0.060, 0.160, cx=0.868, nt=2.4, nb=3.0),
               S(2.55, 0.175, 0.058, 0.225, cx=0.836, nt=2.4, nb=3.0), S(2.245, 0.186, 0.058, 0.290, cx=0.832, nt=2.4, nb=3.0)]
        front_pod(b, secs=low, side="Livery_Primary", lights="none", line=None, vent=False)
    elif variant == "ring":
        # Spica: sem pontões (a frente das rodas fica à mostra) — um divisor largo e fino, dois bigodes
        # que descem do bico até as pontas dele, uma aleta pequena junto ao bico e, em cada ponta, uma
        # saia pontuda à frente da roda
        fw_splitter(b, [(0.0, 3.02), (0.30, 3.04), (0.66, 2.96), (0.98, 2.82), (1.03, 2.64)], edge="Livery_Secondary")
        b.add(fin([F((0.16, 2.82, 0.160), (0.16, 2.64, 0.170), 0.020), F((0.50, 2.86, 0.120), (0.50, 2.72, 0.125), 0.012)]),
              paint_fin("Carbon", "Livery_Secondary"), mirror=True)
        b.add(fin([F((1.005, 2.74, 0.060), (1.005, 2.26, 0.060), 0.014), F((1.020, 2.44, 0.270), (1.020, 2.28, 0.310), 0.006)]),
              paint_fin("Livery_Primary", "Livery_Primary", edge="Livery_Secondary"), mirror=True)
        b.add(fin([F((0.585, 2.44, 0.585), (0.700, 2.34, 0.560), 0.020), F((0.400, 2.66, 0.330), (0.515, 2.58, 0.315), 0.018),
                   F((0.220, 2.90, 0.090), (0.330, 2.84, 0.086), 0.012)]),
              paint_fin("Livery_Primary", "Livery_Primary", edge="Livery_Secondary", trail="Livery_Secondary"), mirror=True)
        b.add(box(0.500, 2.40, 0.445, 0.095, 0.030, 0.013), "Carbon", mirror=True)
        for x0 in (0.435, 0.500, 0.565):
            b.add(box(x0, 2.434, 0.445, 0.024, 0.006, 0.007), "Screen", mirror=True)
    elif variant == "scales":
        # Antares: pontões em cunha à frente das rodas (o dorso continua a linha da cobertura), uma lasca na cor 3 apontada para a
        # frente no canto de dentro de cada um, aletas finas em pé nas pontas e divisor em degraus
        fw_splitter(b, [(0.0, 3.10), (0.22, 3.10), (0.40, 2.98), (0.62, 2.98), (0.74, 3.12), (1.00, 3.12), (1.02, 2.92)],
                    edge="Livery_Secondary")
        kit = "antares"
        b.add(fin([F((0.660, 3.00, 0.105), (0.660, 2.60, 0.105), 0.016), F((0.520, 3.13, 0.088), (0.520, 3.09, 0.088), 0.004)]),
              paint_fin("Livery_Accent"), mirror=True)
        b.add(fin([F((1.022, 3.10, 0.050), (1.022, 2.76, 0.050), 0.012), F((1.028, 2.92, 0.300), (1.028, 2.80, 0.330), 0.004)]),
              paint_fin("Livery_Accent"), mirror=True)
    elif variant == "delta":
        # Capella: divisor em delta de ponta a ponta com friso no bordo de ataque, pontões em cunha
        # (baixos na frente, altos atrás) e facas finas empilhadas, de bordo na cor 3, entre eles e o bico
        plank = [W(0.0, 3.02, 0.070, 0.60, 2, t=0.06, m=0.02), W(0.34, 2.84, 0.150, 0.48, 2, t=0.06, m=0.02),
                 W(0.70, 2.56, 0.110, 0.34, 3, t=0.06, m=0.02), W(0.985, 2.32, 0.075, 0.15, 4, t=0.06, m=0.02)]
        b.add(wing(plank, n=10, sub=3, symmetric=True), paint_wing("Carbon", "Carbon"))
        b.add(strip([(0.03, 3.005, 0.086), (0.18, 2.925, 0.126), (0.34, 2.828, 0.166), (0.52, 2.690, 0.145), (0.70, 2.548, 0.126),
                     (0.975, 2.31, 0.090)], 0.022, 0.006), "Livery_Accent", mirror=True)
        kit = "capella"
        for z0, s0, mat in ((0.200, 2.78, "Livery_Secondary"), (0.285, 2.66, "Livery_Primary"), (0.370, 2.54, "Livery_Secondary")):
            b.add(fin([F((0.15, s0 + 0.10, z0), (0.15, s0 - 0.10, z0 + 0.010), 0.014),
                       F((0.67, s0, z0 + 0.020), (0.67, s0 - 0.16, z0 + 0.034), 0.012)]),
                  paint_fin("Carbon", mat, edge="Livery_Accent"), mirror=True)
    elif variant == "lowdf":
        # Rigel: pontões de faces planas com três faróis em pé, ligados ao bico por um ombro facetado;
        # divisor escuro com um degrau à frente de cada pontão
        fw_splitter(b, [(0.0, 3.02), (0.36, 3.02), (0.62, 2.94), (0.66, 3.05), (1.01, 3.05), (1.03, 2.86)])
        kit = "rigel"
        b.add(fin([F((0.14, 2.74, 0.200), (0.15, 2.40, 0.290), 0.034), F((0.67, 2.64, front_line_z("rigel", q(2.64)) - 0.03), (0.67, 2.30, front_line_z("rigel", q(2.30)) - 0.03), 0.030)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
    else:  # polaris
        # Polaris: pontões em bico (a ponta alta, à frente) saindo de junto do alto da roda; uma garra que sai do bico e abre
        # para fora, por cima do divisor; a garra de fora faz de placa lateral; divisor de friso claro
        fw_splitter(b, [(0.0, 3.10), (0.14, 3.00), (0.40, 2.90), (0.70, 2.98), (0.98, 3.10), (1.02, 2.88)], edge="Livery_Secondary")
        b.add(fin([F((0.26, 2.44, 0.205), (0.26, 2.26, 0.215), 0.030),
                   F((0.50, 2.62, 0.235), (0.46, 2.42, 0.245), 0.022),
                   F((0.68, 2.84, 0.270), (0.67, 2.78, 0.272), 0.006)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(strip([(0.34, 2.925, 0.092), (0.58, 2.945, 0.092)], 0.030, 0.006), "Livery_Accent", mirror=True)
        b.add(fin([F((1.000, 2.74, 0.050), (1.000, 2.24, 0.050), 0.016),
                   F((1.006, 2.90, 0.270), (1.006, 2.30, 0.310), 0.016),
                   F((1.010, 3.06, 0.440), (1.010, 2.98, 0.446), 0.005)], sub=2),
              paint_fin("Livery_Primary", "Livery_Primary", edge="Livery_Accent"), mirror=True)
    squash_front(b, WING_PIVOT, WING_K[variant])
    if kit:
        # (o corpo da frente: a metade da asa — a outra metade é a cobertura da roda do mesmo kit)
        b.add(front_body(kit, "wing"), paint_front_body(kit), mirror=True)
    if variant == "lowdf":
        for d in (0.80, 0.70, 0.60):
            s0 = FRONT_AXLE_S + d
            b.add(strip([(0.835, s0 + 0.034, front_line_z("rigel", s0 + 0.034) + 0.003),
                         (0.835, s0 - 0.034, front_line_z("rigel", s0 - 0.034) + 0.003)], 0.050, 0.008), "Screen", mirror=True)
    elif variant == "biplane":
        b.add(fin([F((1.012, 2.50, front_line_z("sirius", 2.50) - 0.02), (1.012, 2.31, front_line_z("sirius", 2.31) - 0.02), 0.012),
                   F((1.024, 2.335, 0.725), (1.024, 2.290, 0.730), 0.004)]), paint_fin("Livery_Secondary"), mirror=True)
    elif variant == "ring":
        # (a cunha baixa da cor do carro que sai de baixo da faixa da roda, até a ponta do divisor)
        low = [S(2.55, 0.040, 0.060, 0.095, cx=0.900, nt=2.4, nb=3.0), S(2.42, 0.130, 0.058, 0.150, cx=0.850, nt=2.4, nb=3.0),
               S(2.215, 0.172, 0.058, 0.215, cx=0.832, nt=2.4, nb=3.0)]
        front_pod(b, secs=low, side="Livery_Primary", lights="none", line=None, vent=False)
    elif variant == "polaris":
        front_pod(b, "beak", top="Livery_Primary", side="Livery_Primary", tall=0.60, lights="none", vent=False)
    wheel_check("asa dianteira " + variant, b.verts, True)
    return [b.build(col)]


# --- Asas traseiras -------------------------------------------------------------
def rear_beam(b, half=0.42):
    """Beam wing baixa (sobre a estrutura de impacto): a base das asas sem pilar central."""
    beam = [W(x, -2.20, 0.30, 0.18, 8, t=0.10, m=0.05) for x in (0.0, half)]
    b.add(wing(beam, n=8, sub=1, symmetric=True), "Carbon")


def rear_neck(b, top_z):
    """Pilar central fino até um flap no centro."""
    b.add(plate([(-2.22, 0.27), (-2.42, 0.27), (-2.56, top_z), (-2.42, top_z)], 0.0, 0.022), "Carbon")


def build_rear_wing_future(col, variant):
    b = Builder("RearWing_" + variant)
    flap_mat = "Livery_Accent"
    if variant in REAR_TAIL:
        # A cauda da cobertura da roda de trás do kit (rear_tail): a asa nasce dela, de cada lado, e os planos
        # ligam as duas caudas — não há pilares no centro
        b.add(rear_tail(variant), rear_cover_paint(REAR_TAIL[variant]["cover"]), mirror=True)
    if variant == "lowdf":
        # Vega: um plano largo em gaivota rasa (mais baixo no centro) de ponta a ponta entre as caudas, um segundo
        # plano mais curto por cima e à frente, montantes escuros, uma antena fina em pé em cada ponta e um par de
        # aletas baixas atrás das rodas
        main = [W(0.0, -2.44, 0.985, 0.34, 6, t=0.09, m=0.04), W(0.50, -2.46, 1.005, 0.33, 6, t=0.09, m=0.04),
                W(0.955, -2.52, 1.035, 0.30, 7, t=0.09, m=0.04)]
        b.add(wing(main, n=12, sub=3, symmetric=True), paint_wing("Livery_Primary", "Livery_Primary"))
        upper = [W(0.0, -2.16, 1.100, 0.22, 10, t=0.09, m=0.04), W(0.45, -2.20, 1.110, 0.21, 10, t=0.09, m=0.04),
                 W(0.84, -2.30, 1.125, 0.17, 10, t=0.09, m=0.04)]
        b.add(wing(upper, n=10, sub=3, symmetric=True), paint_wing("Livery_Secondary"))
        b.add(fin([F((0.955, -2.36, 1.030), (0.955, -2.56, 1.050), 0.014), F((0.840, -2.30, 1.125), (0.840, -2.47, 1.155), 0.010)]),
              paint_fin("Carbon", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.30, -2.46, 0.997), (0.30, -2.64, 1.013), 0.016), F((0.30, -2.22, 1.106), (0.30, -2.36, 1.124), 0.012)]),
              "Carbon", mirror=True)
        b.add(fin([F((1.000, -2.84, 1.060), (1.000, -3.08, 1.115), 0.014), F((1.035, -2.98, 1.150), (1.035, -3.11, 1.165), 0.004)]),
              paint_fin("Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.975, -2.60, 1.045), (0.975, -2.75, 1.052), 0.010), F((0.985, -2.71, 1.176), (0.985, -2.75, 1.176), 0.004)]),
              paint_fin("Carbon", edge="Livery_Accent", trail="Livery_Accent"), mirror=True)
        b.add(fin([F((0.62, -2.24, 0.400), (0.62, -2.50, 0.395), 0.022),
                   F((0.86, -2.46, 0.430), (0.86, -2.66, 0.428), 0.014),
                   F((1.00, -2.70, 0.460), (1.00, -2.80, 0.460), 0.005)]),
              paint_fin("Carbon", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        rear_beam(b, 0.62)
        b.add(box(0.0, -2.792, 1.016, 0.30, 0.006, 0.006), "Light_Red")
        flap = [W(0.0, -2.723, 1.050, 0.12, 16, t=0.10, m=0.05), W(0.50, -2.743, 1.070, 0.12, 16, t=0.10, m=0.05),
                W(0.88, -2.790, 1.098, 0.11, 16, t=0.10, m=0.05)]
    elif variant == "dragon":
        # Sirius: duas asas em bumerangue, uma de cada lado — cada uma sobe da cauda da cúpula para dentro até um
        # pico e dali desce, numa quebra, até o dorso do carro (um M visto de trás); o centro fica aberto, só o flap
        # liga as duas pontas de dentro; plaquinha na ponta de cada cauda
        outer = [W(0.975, -2.58, 0.935, 0.27, 9, t=0.13, m=0.05), W(0.72, -2.50, 1.010, 0.30, 12, t=0.13, m=0.05),
                 W(0.46, -2.42, 1.078, 0.31, 12, t=0.13, m=0.05)]
        inner = [W(0.46, -2.42, 1.078, 0.31, 12, t=0.13, m=0.05), W(0.31, -2.38, 0.975, 0.29, 12, t=0.13, m=0.05),
                 W(0.17, -2.34, 0.872, 0.26, 12, t=0.13, m=0.05)]
        b.add(wing(outer, n=12, sub=1), paint_wing("Livery_Primary", "Livery_Primary"), mirror=True)
        b.add(wing(inner, n=12, sub=1), paint_wing("Livery_Primary", "Livery_Primary"), mirror=True)
        b.add(strip([(0.94, -2.578, 0.953), (0.72, -2.500, 1.022), (0.47, -2.424, 1.090)], 0.016, 0.008), "Livery_Secondary", mirror=True)
        b.add(strip([(0.62, -2.60, 1.052), (0.56, -2.74, 1.088)], 0.030, 0.006), "Livery_Accent", mirror=True)
        b.add(fin([F((1.010, -2.86, 0.960), (1.010, -3.10, 1.000), 0.012), F((1.040, -2.98, 1.100), (1.040, -3.11, 1.110), 0.004)]),
              paint_fin("Livery_Accent"), mirror=True)
        rear_neck(b, 0.85)
        rear_beam(b)
        flap = [W(0.0, -2.50, 0.852, 0.16, 20, t=0.10, m=0.05), W(0.10, -2.50, 0.862, 0.16, 20, t=0.10, m=0.05),
                W(0.17, -2.50, 0.872, 0.15, 20, t=0.10, m=0.05)]
    elif variant == "omega":
        # Altair: as "orelhas" — de cada lado, a cauda gorda do tambor e, saindo do alto dela, uma pá larga que sobe
        # e dobra para dentro por cima do carro, de ponta quadrada com uma plaquinha; por baixo, uma segunda pá mais
        # curta; as duas orelhas não se tocam
        path = [(0.985, 0.980, -2.42, 0.34, 0.044), (0.935, 1.070, -2.46, 0.36, 0.042), (0.770, 1.116, -2.50, 0.38, 0.040),
                (0.500, 1.122, -2.52, 0.38, 0.038), (0.230, 1.116, -2.52, 0.34, 0.034)]
        st = [F((x, s0, z), (x, s0 - c, z + 0.05), t) for x, z, s0, c, t in path]
        b.add(fin(st, sub=3), paint_fin("Livery_Primary", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.230, -2.50, 1.090), (0.230, -2.88, 1.140), 0.012), F((0.230, -2.60, 1.150), (0.230, -2.87, 1.178), 0.006)]),
              paint_fin("Livery_Accent"), mirror=True)
        low = [(0.975, 0.900, -2.52, 0.24, 0.030), (0.830, 0.972, -2.54, 0.25, 0.026), (0.620, 0.990, -2.54, 0.20, 0.016)]
        b.add(fin([F((x, s0, z), (x, s0 - c, z + 0.012), t) for x, z, s0, c, t in low], sub=3),
              paint_fin("Livery_Secondary", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.52, -2.36, 0.155), (0.52, -2.56, 0.150), 0.016), F((1.00, -2.44, 0.150), (1.00, -2.56, 0.145), 0.010)]),
              "Carbon", mirror=True)
        rear_neck(b, 0.80)
        rear_beam(b)
        flap = [W(x, -2.42, 0.80, 0.16, 22, t=0.10, m=0.05) for x in (0.0, 0.12, 0.20)]
    elif variant == "highdf":
        # Spica: um plano largo de ponta a ponta entre as duas placas laterais esculpidas (as caudas das coberturas),
        # com as pontas viradas para cima e para fora em aletas; por baixo, um segundo plano mais estreito com a
        # barra de luz no bordo de fuga
        main = [W(0.0, -2.40, 0.985, 0.36, 8, t=0.10, m=0.05), W(0.50, -2.42, 1.000, 0.35, 8, t=0.10, m=0.05),
                W(0.965, -2.48, 1.030, 0.32, 9, t=0.10, m=0.05)]
        b.add(wing(main, n=12, sub=3, symmetric=True), paint_wing("Livery_Primary", "Livery_Secondary"))
        b.add(fin([F((0.975, -2.46, 1.035), (0.975, -2.80, 1.070), 0.020), F((1.038, -2.64, 1.172), (1.038, -2.86, 1.176), 0.008)]),
              paint_fin("Livery_Primary", "Livery_Primary", edge="Livery_Secondary"), mirror=True)
        lower = [W(0.0, -2.52, 0.880, 0.22, 6, t=0.09, m=0.04), W(0.45, -2.54, 0.886, 0.21, 6, t=0.09, m=0.04),
                 W(0.80, -2.58, 0.900, 0.18, 7, t=0.09, m=0.04)]
        b.add(wing(lower, n=10, sub=2, symmetric=True), paint_wing("Livery_Secondary"))
        b.add(fin([F((0.80, -2.58, 0.900), (0.80, -2.75, 0.920), 0.012), F((0.80, -2.50, 1.005), (0.80, -2.72, 1.035), 0.012)]),
              "Carbon", mirror=True)
        b.add(box(0.0, -2.742, 0.906, 0.70, 0.006, 0.008), "Light_Red")
        rear_beam(b)
        flap = [W(0.0, -2.700, 1.065, 0.14, 24, t=0.11, m=0.06), W(0.45, -2.720, 1.080, 0.14, 24, t=0.11, m=0.06),
                W(0.88, -2.760, 1.100, 0.12, 24, t=0.11, m=0.06)]
    elif variant == "twin":
        # Antares: duas asas separadas e inclinadas, uma de cada lado — a ponta de fora alta, pousada no braço que
        # sobe da cobertura (a cauda), e a de dentro baixa, num montante escuro que desce até o dorso; leme curto na
        # ponta da cauda; o centro fica livre (só o flap, fino, liga as duas)
        side = [W(0.300, -2.36, 0.905, 0.26, 10, t=0.12, m=0.06), W(0.620, -2.42, 0.985, 0.28, 10, t=0.12, m=0.06),
                W(0.940, -2.48, 1.060, 0.26, 10, t=0.12, m=0.06)]
        b.add(wing(side, n=12, sub=1), paint_wing("Livery_Primary", "Livery_Secondary"), mirror=True)
        b.add(strip([(0.31, -2.362, 0.922), (0.62, -2.422, 1.002), (0.93, -2.482, 1.077)], 0.016, 0.008), "Livery_Accent", mirror=True)
        b.add(fin([F((0.300, -2.36, 0.910), (0.300, -2.62, 0.950), 0.016), F((0.240, -2.24, 0.600), (0.240, -2.44, 0.600), 0.022)]),
              "Carbon", mirror=True)
        b.add(fin([F((0.962, -2.86, 0.990), (0.962, -3.03, 1.030), 0.016), F((0.978, -2.97, 1.150), (0.978, -3.08, 1.160), 0.004)]),
              paint_fin("Livery_Primary", edge="Livery_Accent", trail="Livery_Accent"), mirror=True)
        rear_beam(b, 0.50)
        b.add(box(0.962, -3.022, 1.085, 0.004, 0.006, 0.05), "Light_Red", mirror=True)
        flap = [W(0.0, -2.600, 0.975, 0.08, 22, t=0.10, m=0.05), W(0.30, -2.585, 0.975, 0.15, 24, t=0.11, m=0.06),
                W(0.88, -2.700, 1.112, 0.13, 24, t=0.11, m=0.06)]
    elif variant == "blade":
        # Capella: a prancha em coroa — de ponta a ponta sobre as caudas das coberturas, com um pico no centro, um
        # trecho baixo e um degrau que sobe para as pontas —, friso no bordo de ataque e as pontas viradas para
        # cima em aletas
        main = [W(0.0, -2.42, 0.990, 0.36, 5, t=0.07, m=0.04), W(0.22, -2.44, 0.935, 0.35, 5, t=0.07, m=0.04),
                W(0.62, -2.48, 0.935, 0.32, 5, t=0.07, m=0.04), W(0.80, -2.52, 0.978, 0.29, 6, t=0.07, m=0.04),
                W(0.960, -2.54, 0.985, 0.28, 6, t=0.07, m=0.04)]
        b.add(wing(main, n=12, sub=1, symmetric=True), paint_wing("Livery_Primary", "Carbon"))
        b.add(strip([(0.02, -2.416, 1.008), (0.22, -2.436, 0.953), (0.62, -2.476, 0.953), (0.80, -2.516, 0.996), (0.94, -2.536, 1.003)],
                    0.018, 0.008), "Livery_Accent", mirror=True)
        b.add(fin([F((1.000, -2.84, 1.020), (1.000, -3.08, 1.055), 0.014), F((1.035, -2.98, 1.140), (1.035, -3.11, 1.150), 0.004)]),
              paint_fin("Livery_Accent"), mirror=True)
        rear_beam(b, 0.62)
        flap = [W(0.0, -2.724, 1.046, 0.14, 20, t=0.10, m=0.05), W(0.24, -2.740, 0.996, 0.14, 20, t=0.10, m=0.05),
                W(0.60, -2.770, 0.996, 0.13, 20, t=0.10, m=0.05), W(0.88, -2.800, 1.040, 0.12, 20, t=0.10, m=0.05)]
    elif variant == "phoenix":
        # Rigel: sem asa alta — de cada lado, a cauda da cobertura (uma lâmina comprida apontada para trás) e, por
        # cima da cobertura, uma barbatana alta de faces planas com uma faixa; uma lâmina baixa em flecha sai do dorso
        # e pousa em cada cauda
        b.add(fin([F((0.800, -1.62, 0.845), (0.800, -2.32, 0.845), 0.220),
                   F((0.830, -1.94, 1.020), (0.830, -2.38, 1.000), 0.150),
                   F((0.850, -2.24, 1.160), (0.850, -2.42, 1.150), 0.034)]),
              paint_fin("Livery_Primary", "Livery_Primary", edge="Livery_Secondary", trail="Livery_Accent"), mirror=True)
        root, tip = (0.07, -2.20, 0.66), (0.955, -2.70, 0.86)
        mid = ((root[0] + tip[0]) * 0.5, (root[1] + tip[1]) * 0.5 + 0.03, (root[2] + tip[2]) * 0.5 - 0.01)
        b.add(fin([F(root, (root[0], root[1] - 0.34, root[2] + 0.02), 0.034),
                   F(mid, (mid[0], mid[1] - 0.27, mid[2] + 0.015), 0.028),
                   F(tip, (tip[0], tip[1] - 0.16, tip[2] + 0.010), 0.014)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        spine = [S(-2.12, 0.060, 0.56, 0.70, nt=1.8, nb=1.8), S(-2.40, 0.080, 0.60, 0.80, nt=1.8, nb=1.8),
                 S(-2.75, 0.060, 0.70, 0.86, nt=1.8, nb=1.8), S(-3.06, 0.012, 0.80, 0.83, nt=1.8, nb=1.8)]
        b.add(loft(spine, n=16, sub=3), lambda c: "Livery_Primary" if c.el > 0 else "Carbon")
        b.add(box(0.0, -3.06, 0.815, 0.012, 0.01, 0.012), "Light_Red")
        rear_support(b, 0.62)
        flap = [W(x, -2.80, 0.86, 0.12, 18, t=0.10, m=0.05) for x in (0.0, 0.10, 0.16)]
    elif variant == "butterfly":
        # Polaris: um plano largo de ponta a ponta sobre as caudas das coberturas, preso no centro por um mastro em
        # A cujo pico passa acima dele, com uma antena fina em pé e uma ponta afiada em cada canto
        main = [W(0.0, -2.56, 1.045, 0.30, 6, t=0.09, m=0.04), W(0.50, -2.58, 1.030, 0.30, 6, t=0.09, m=0.04),
                W(0.955, -2.62, 1.000, 0.27, 7, t=0.09, m=0.04)]
        b.add(wing(main, n=12, sub=3, symmetric=True), paint_wing("Livery_Primary", "Livery_Primary"))
        b.add(strip([(0.20, -2.66, 1.068), (0.52, -2.69, 1.056), (0.80, -2.72, 1.038)], 0.050, 0.006), "Carbon", mirror=True)
        b.add(strip([(0.34, -2.60, 1.058), (0.42, -2.80, 1.078)], 0.022, 0.006), "Livery_Accent", mirror=True)
        b.add(fin([F((0.160, -2.22, 0.620), (0.160, -2.46, 0.620), 0.030), F((0.080, -2.44, 0.950), (0.080, -2.64, 0.950), 0.024),
                   F((0.012, -2.58, 1.170), (0.012, -2.70, 1.170), 0.010)]),
              paint_fin("Livery_Primary", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.985, -2.82, 1.040), (0.985, -2.99, 1.080), 0.016), F((1.000, -3.08, 1.140), (1.000, -3.13, 1.142), 0.003)]),
              paint_fin("Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.972, -2.64, 1.012), (0.972, -2.80, 1.024), 0.010), F((0.980, -2.76, 1.176), (0.980, -2.80, 1.176), 0.004)]),
              paint_fin("Carbon", edge="Livery_Primary", trail="Livery_Primary"), mirror=True)
        low = [W(0.0, -2.20, 0.30, 0.20, 8, t=0.10, m=0.05), W(0.40, -2.21, 0.31, 0.20, 8, t=0.10, m=0.05),
               W(0.70, -2.23, 0.335, 0.19, 8, t=0.10, m=0.05)]
        b.add(wing(low, n=8, sub=2, symmetric=True), "Carbon")
        b.add(strip([(0.0, -2.862, 1.080), (0.50, -2.882, 1.065), (0.90, -2.888, 1.038)], 0.012, 0.004), "Light_Red", mirror=True)
        flap = [W(0.0, -2.800, 1.108, 0.12, 18, t=0.10, m=0.05), W(0.45, -2.820, 1.094, 0.12, 18, t=0.10, m=0.05),
                W(0.86, -2.850, 1.068, 0.11, 18, t=0.10, m=0.05)]
    else:  # royal
        # Estelar (exclusivo, fora dos kits): dois lemes varridos de pé atrás das rodas, asa em gaivota
        # invertida entre eles, uma segunda lâmina por baixo e barra de luz
        b.add(fin([F((0.80, -2.22, 0.300), (0.80, -2.62, 0.300), 0.030),
                   F((0.80, -2.24, 0.700), (0.80, -2.66, 0.680), 0.036),
                   F((0.80, -2.36, 0.980), (0.80, -2.78, 0.950), 0.030),
                   F((0.80, -2.60, 1.150), (0.80, -2.98, 1.140), 0.008)], sub=2),
              paint_fin("Livery_Primary", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        low = [W(0.0, -2.20, 0.30, 0.20, 8, t=0.10, m=0.05), W(0.42, -2.21, 0.30, 0.20, 8, t=0.10, m=0.05),
               W(0.80, -2.24, 0.31, 0.18, 8, t=0.10, m=0.05)]
        b.add(wing(low, n=8, sub=2, symmetric=True), "Carbon")
        upper = [W(0.0, -2.36, 0.90, 0.34, 8, t=0.10, m=0.05), W(0.30, -2.38, 0.93, 0.32, 8, t=0.10, m=0.05),
                 W(0.60, -2.44, 1.00, 0.28, 8, t=0.10, m=0.05), W(0.795, -2.50, 1.05, 0.24, 8, t=0.10, m=0.05)]
        b.add(wing(upper, n=12, sub=3, symmetric=True), paint_wing("Livery_Primary", "Livery_Secondary"))
        lower = [W(0.0, -2.26, 0.66, 0.22, 6, t=0.09, m=0.05), W(0.50, -2.30, 0.70, 0.20, 6, t=0.09, m=0.05),
                 W(0.795, -2.36, 0.78, 0.18, 6, t=0.09, m=0.05)]
        b.add(wing(lower, n=8, sub=2, symmetric=True), paint_wing("Livery_Accent", "Carbon"))
        b.add(strip([(0.0, -2.705, 0.948), (0.30, -2.705, 0.975), (0.60, -2.725, 1.04), (0.78, -2.745, 1.085)], 0.012, 0.006),
              "Light_Red", mirror=True)
        rear_support(b, 0.88)
        fs = -2.36 - 0.34 * math.cos(math.radians(8)) + 0.07
        fz = 0.90 + 0.34 * math.sin(math.radians(8)) + 0.035
        flap = [W(0.0, fs, fz, 0.18, 28, t=0.11, m=0.06), W(0.30, fs - 0.02, fz + 0.03, 0.18, 28, t=0.11, m=0.06),
                W(0.55, fs - 0.07, fz + 0.09, 0.16, 28, t=0.11, m=0.06)]
    return [b.build(col), drs_flap(col, variant, flap, flap_mat)]


# --- Sidepods -------------------------------------------------------------------
def sidepod_base():
    """As seções do sidepod padrão (downwash)."""
    return [S(0.34, 0.15, 0.52, 0.665, cx=0.55, nt=3.0, nb=3.0),
            S(0.24, 0.19, 0.36, 0.68, cx=0.56, nt=3.0, nb=3.0),
            S(0.08, 0.215, 0.14, 0.68, cx=0.55, nt=3.0, nb=4.0),
            S(-0.10, 0.23, 0.10, 0.66, cx=0.52, nt=2.8, nb=5.0),
            S(-0.50, 0.22, 0.08, 0.56, cx=0.47, nt=2.4, nb=5.0),
            S(-0.90, 0.17, 0.08, 0.44, cx=0.38, nt=2.4, nb=5.0),
            S(-1.30, 0.11, 0.08, 0.33, cx=0.28, nt=2.4, nb=4.0),
            S(-1.60, 0.06, 0.08, 0.25, cx=0.20, nt=2.4, nb=3.0)]


def pod_shoulder(e=3.0, eb=2.2, drop=0.0):
    """Ombro: o corpo de cima de um sidepod de kit, na linha de cintura do carro. Discreto: a boca fica
    24 cm atrás da do sidepod padrão e o lado de fora não passa de x 0,645 (o padrão vai a 0,75).
    e = expoente de cima (alto = topo chato), eb = o de baixo (baixo = quina viva no rebaixo), drop =
    quanto o dorso desce para trás."""
    return [S(0.10, 0.100, 0.500, 0.650, cx=0.470, nt=e, nb=3.0),
            S(-0.05, 0.140, 0.440, 0.668, cx=0.490, nt=e, nb=eb),
            S(-0.35, 0.155, 0.400, 0.658, cx=0.490, nt=e, nb=eb),
            S(-0.70, 0.150, 0.380, 0.612 - drop * 0.5, cx=0.460, nt=e, nb=eb),
            S(-1.05, 0.140, 0.360, 0.560 - drop, cx=0.400, nt=e, nb=eb),
            S(-1.38, 0.110, 0.330, 0.490 - drop, cx=0.320, nt=e, nb=eb),
            S(-1.62, 0.060, 0.260, 0.380, cx=0.230, nt=2.4, nb=2.4)]


def pod_hull(wide=0.0, tall=0.0):
    """Casco de baixo de um sidepod de kit: fino, colado ao chassi (o vão até o ombro é o rebaixo)."""
    return [S(0.06, 0.070 + wide, 0.08, 0.390 + tall, cx=0.400 + wide, nt=2.4, nb=4.0),
            S(-0.25, 0.090 + wide, 0.08, 0.375 + tall, cx=0.405 + wide, nt=2.4, nb=5.0),
            S(-0.65, 0.090 + wide, 0.08, 0.355 + tall, cx=0.385 + wide, nt=2.4, nb=5.0),
            S(-1.10, 0.080 + wide * 0.6, 0.08, 0.325 + tall * 0.5, cx=0.320 + wide * 0.6, nt=2.4, nb=4.0),
            S(-1.55, 0.060, 0.08, 0.260, cx=0.220, nt=2.4, nb=3.0)]


def paint_shoulder(top="Livery_Primary", side="Livery_Primary", line=None):
    def fn(c):
        if c.tag == "cap0":
            return "Interior"
        if c.tag != "side":
            return side
        if c.el < -0.45:
            return "Carbon"
        if line and 0.30 < c.el < 0.46:
            return line
        return top if c.el > 0.30 else side
    return fn


def paint_hull(mat="Carbon"):
    return lambda c: "Interior" if c.tag == "cap0" else mat


# Todo sidepod de kit tem a estrutura dos carros de referência, em tamanho discreto: um OMBRO no alto,
# na linha de cintura, que segue para trás até entrar na anca da cobertura do motor, e por baixo um
# rebaixo com um casco fino e escuro colado ao chassi. O que muda de kit para kit é o corte do ombro
# e o que há no rebaixo. A ponta da frente da cobertura da roda de trás encosta no flanco dele.
def build_sidepods_future(col, variant):
    b = Builder("Sidepods_" + variant)
    if variant == "gills":
        # Vega: ombro de faces planas e, no rebaixo escuro, três garras inclinadas de borda na cor 3
        b.add(loft(pod_shoulder(e=4.5, eb=2.0), n=40, sub=4), paint_shoulder(), mirror=True)
        b.add(loft(pod_hull(), n=28, sub=3), paint_hull(), mirror=True)
        for k in range(3):
            s0 = -0.10 - 0.27 * k
            b.add(fin([F((0.470, s0, 0.345), (0.455, s0 - 0.11, 0.345), 0.022),
                       F((0.580, s0 - 0.09, 0.190), (0.565, s0 - 0.18, 0.190), 0.016),
                       F((0.680, s0 - 0.18, 0.065), (0.665, s0 - 0.24, 0.065), 0.006)]),
                  paint_fin("Carbon", edge="Livery_Accent", trail="Livery_Accent"), mirror=True)
    elif variant == "bulge":
        # Sirius: ombro liso com uma quina viva por baixo (friso na cor 3 ao longo dela), rebaixo oco
        # e, na frente de baixo, uma placa lateral curta
        sh = pod_shoulder(e=3.0, eb=1.7)
        b.add(loft(sh, n=40, sub=4), paint_shoulder(), mirror=True)
        b.add(loft(pod_hull(), n=28, sub=3), paint_hull(), mirror=True)
        crest = [loft_point(sh, s0, math.radians(-12), 0.004) for s0 in (0.04, -0.20, -0.45, -0.70, -0.95, -1.20)]
        b.add(strip(crest, 0.016, 0.008, up=(1, 0, 0)), "Livery_Accent", mirror=True)
        b.add(fin([F((0.585, 0.06, 0.085), (0.585, -0.42, 0.085), 0.014),
                   F((0.600, 0.02, 0.340), (0.600, -0.32, 0.325), 0.012)]),
              paint_fin("Livery_Secondary", "Carbon"), mirror=True)
    elif variant == "slim":
        # Altair: dois sidepods de cada lado, como na referência. O de cima é fino e fica colado à cabine: a boca
        # (uma gota escura de aro de metal) abre junto do vidro, logo atrás do retrovisor, e o corpo segue para trás
        # até a anca. O de baixo é escuro e bojudo, e a boca dele abre em V vista de lado: um lábio de cima que
        # desce para trás e um de baixo que sobe para trás, até se encontrarem
        up = [S(0.30, 0.050, 0.610, 0.690, cx=0.385, nt=2.4, nb=2.4),
              S(0.16, 0.080, 0.580, 0.700, cx=0.410, nt=2.4, nb=2.4),
              S(-0.10, 0.100, 0.540, 0.700, cx=0.440, nt=2.4, nb=2.4),
              S(-0.40, 0.115, 0.470, 0.675, cx=0.455, nt=2.4, nb=2.4),
              S(-0.70, 0.135, 0.390, 0.625, cx=0.455, nt=2.4, nb=2.4),
              S(-1.05, 0.140, 0.360, 0.560, cx=0.400, nt=2.4, nb=2.4),
              S(-1.38, 0.110, 0.330, 0.490, cx=0.320, nt=2.4, nb=2.4),
              S(-1.62, 0.060, 0.260, 0.380, cx=0.230, nt=2.4, nb=2.4)]
        b.add(loft(up, n=40, sub=4), paint_shoulder(line="Livery_Accent"), mirror=True)
        ring_pts = [loft_point(up, 0.296, math.radians(a), 0.003) for a in range(0, 361, 30)]
        b.add(tube(ring_pts, 0.007, sides=6, sub=2), "Metal", mirror=True)
        jaw_up = [S(0.24, 0.100, 0.426, 0.446, cx=0.436, nt=4.0, nb=4.0), S(-0.06, 0.125, 0.345, 0.436, cx=0.447, nt=4.0, nb=4.0),
                  S(-0.38, 0.134, 0.255, 0.410, cx=0.440, nt=3.0, nb=4.0)]
        jaw_low = [S(0.24, 0.100, 0.086, 0.104, cx=0.436, nt=4.0, nb=4.0), S(-0.06, 0.125, 0.090, 0.165, cx=0.447, nt=4.0, nb=4.0),
                   S(-0.38, 0.134, 0.090, 0.262, cx=0.440, nt=4.0, nb=4.0)]
        b.add(loft(jaw_up, n=28, sub=3), lambda c: "Interior" if (c.tag != "side" or c.el < -0.30) else "Livery_Secondary", mirror=True)
        b.add(loft(jaw_low, n=28, sub=3), lambda c: "Interior" if (c.tag != "side" or c.el > 0.30) else "Livery_Secondary", mirror=True)
        belly = [S(-0.36, 0.134, 0.09, 0.409, cx=0.440, nt=2.6, nb=4.0),
                 S(-0.65, 0.130, 0.09, 0.395, cx=0.420, nt=2.2, nb=4.0),
                 S(-1.10, 0.100, 0.09, 0.355, cx=0.350, nt=2.2, nb=4.0),
                 S(-1.55, 0.065, 0.09, 0.280, cx=0.240, nt=2.2, nb=3.0)]
        b.add(loft(belly, n=32, sub=4), paint_hull("Livery_Secondary"), mirror=True)
    elif variant == "periscope":
        # Spica: ombro liso e orgânico com um friso em S (um arabesco) e, por baixo, um lábio fino
        # que nasce no chão e sobe até a roda de trás
        sh = pod_shoulder(e=2.4, eb=2.0)
        b.add(loft(sh, n=40, sub=4), paint_shoulder(), mirror=True)
        b.add(loft(pod_hull(), n=28, sub=3), paint_hull(), mirror=True)
        curl = []
        for i in range(13):
            t = i / 12
            a = 30 - 56 * math.sin(math.pi * t) ** 1.2 + 22 * t
            curl.append(loft_point(sh, 0.04 - 1.34 * t, math.radians(a), 0.004))
        b.add(tube(curl, 0.009, sides=6, sub=2), "Livery_Accent", mirror=True)
        b.add(fin([F((0.520, 0.02, 0.100), (0.490, -0.16, 0.100), 0.022),
                   F((0.620, -0.60, 0.150), (0.570, -0.80, 0.170), 0.024),
                   F((0.600, -1.22, 0.330), (0.560, -1.38, 0.380), 0.010)], sub=3),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
    elif variant == "jet":
        # Antares: duas fitas com um vão entre elas — a de cima sai da boca e desce para trás, a de
        # baixo nasce rente ao chão e sobe até a roda de trás; uma terceira, fina, cruza o vão
        upper = [S(0.10, 0.100, 0.575, 0.652, cx=0.470, nt=3.0, nb=3.0),
                 S(-0.10, 0.150, 0.555, 0.668, cx=0.490, nt=3.2, nb=3.0),
                 S(-0.50, 0.150, 0.500, 0.625, cx=0.480, nt=3.2, nb=3.0),
                 S(-0.90, 0.135, 0.425, 0.530, cx=0.430, nt=3.0, nb=3.0),
                 S(-1.25, 0.090, 0.360, 0.440, cx=0.370, nt=2.6, nb=3.0)]
        b.add(loft(upper, n=36, sub=4), lambda c: "Interior" if c.tag == "cap0" else
              ("Carbon" if c.tag == "side" and c.el < -0.5 else
               ("Livery_Primary" if c.tag != "side" or c.el > 0.3 else "Livery_Accent")), mirror=True)
        lower = [S(0.06, 0.070, 0.08, 0.250, cx=0.400, nt=2.6, nb=4.0),
                 S(-0.30, 0.100, 0.08, 0.235, cx=0.430, nt=2.8, nb=4.0),
                 S(-0.75, 0.115, 0.10, 0.275, cx=0.455, nt=2.8, nb=4.0),
                 S(-1.12, 0.105, 0.16, 0.355, cx=0.480, nt=2.8, nb=3.0),
                 S(-1.42, 0.070, 0.26, 0.420, cx=0.500, nt=2.6, nb=2.6)]
        b.add(loft(lower, n=32, sub=4), lambda c: "Interior" if c.tag == "cap0" else
              ("Carbon" if c.el < -0.5 else ("Livery_Secondary" if c.el < 0.4 else "Livery_Primary")), mirror=True)
        b.add(fin([F((0.630, 0.04, 0.600), (0.625, -0.10, 0.590), 0.014),
                   F((0.600, -0.30, 0.440), (0.595, -0.44, 0.430), 0.014),
                   F((0.565, -0.62, 0.290), (0.560, -0.74, 0.285), 0.012)]),
              paint_fin("Livery_Accent"), mirror=True)
        b.add(loft(pod_hull(wide=-0.02), n=24, sub=3), paint_hull(), mirror=True)
    elif variant == "vents":
        # Capella: ombro em cunha de topo chato com dois frisos compridos, rebaixo escuro e, por
        # baixo, um painel que sobe do chão até a roda de trás
        sh = pod_shoulder(e=4.5, eb=2.0)
        b.add(loft(sh, n=40, sub=4), paint_shoulder(), mirror=True)
        b.add(loft(pod_hull(), n=28, sub=3), paint_hull(), mirror=True)
        for a, w in ((34, 0.014), (2, 0.010)):
            line = [loft_point(sh, s0, math.radians(a), 0.004) for s0 in (0.04, -0.25, -0.55, -0.85, -1.12, -1.36)]
            b.add(strip(line, w, 0.008, up=(1, 0, 0)), "Livery_Accent", mirror=True)
        sweep = [S(-0.30, 0.035, 0.08, 0.150, cx=0.560, nt=2.4, nb=3.0),
                 S(-0.68, 0.060, 0.08, 0.220, cx=0.600, nt=2.6, nb=3.0),
                 S(-1.02, 0.075, 0.09, 0.330, cx=0.640, nt=2.8, nb=3.0),
                 S(-1.34, 0.085, 0.10, 0.480, cx=0.660, nt=3.0, nb=3.0)]
        b.add(loft(sweep, n=24, sub=4), lambda c: "Interior" if c.tag != "side" else
              ("Carbon" if c.el < -0.5 else ("Livery_Accent" if c.el > 0.8 else "Livery_Primary")), mirror=True)
    elif variant == "scales":
        # Rigel: ombro de faces planas (poucos lados) com um friso em diagonal, do alto na frente até
        # embaixo atrás, sobre o rebaixo escuro
        sh = pod_shoulder(e=5.0, eb=2.0)
        b.add(loft(sh, n=12, sub=2), paint_shoulder(), mirror=True)
        b.add(loft(pod_hull(), n=28, sub=3), paint_hull(), mirror=True)
        diag = [loft_point(sh, 0.02 - 1.25 * i / 6, math.radians(44 - 60 * i / 6), 0.006) for i in range(7)]
        b.add(strip(diag, 0.030, 0.008, up=(1, 0, 0)), "Livery_Accent", mirror=True)
    else:  # polaris
        # Polaris: uma faixa por cima que desce para trás, um painel na cor 2 no meio, uma lâmina
        # por baixo que sobe até a roda de trás, e o chifre curvo que sobe do ombro
        upper = [S(0.10, 0.100, 0.555, 0.652, cx=0.470, nt=3.0, nb=3.0),
                 S(-0.10, 0.150, 0.520, 0.668, cx=0.490, nt=3.0, nb=2.6),
                 S(-0.50, 0.155, 0.440, 0.615, cx=0.480, nt=3.0, nb=2.6),
                 S(-0.90, 0.140, 0.360, 0.520, cx=0.430, nt=3.0, nb=2.6),
                 S(-1.28, 0.100, 0.300, 0.420, cx=0.360, nt=2.6, nb=2.6)]
        b.add(loft(upper, n=36, sub=4), paint_shoulder(), mirror=True)
        panel = [S(0.02, 0.090, 0.140, 0.430, cx=0.420, nt=2.6, nb=3.0),
                 S(-0.30, 0.120, 0.120, 0.430, cx=0.440, nt=2.6, nb=3.0),
                 S(-0.75, 0.115, 0.120, 0.395, cx=0.420, nt=2.6, nb=3.0),
                 S(-1.14, 0.085, 0.120, 0.340, cx=0.350, nt=2.6, nb=3.0)]
        b.add(loft(panel, n=28, sub=4), lambda c: "Interior" if c.tag == "cap0" else
              ("Carbon" if c.tag == "side" and c.el < -0.6 else "Livery_Secondary"), mirror=True)
        b.add(fin([F((0.520, 0.04, 0.100), (0.490, -0.14, 0.100), 0.024),
                   F((0.600, -0.55, 0.130), (0.550, -0.78, 0.150), 0.028),
                   F((0.590, -1.20, 0.300), (0.555, -1.37, 0.360), 0.012)], sub=3),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.440, -0.56, 0.555), (0.400, -0.86, 0.500), 0.040),
                   F((0.515, -0.92, 0.800), (0.495, -1.09, 0.760), 0.024),
                   F((0.580, -1.20, 0.975), (0.580, -1.28, 0.965), 0.005)], sub=3),
              paint_fin("Livery_Primary", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
    return [b.build(col)]


# --- Coberturas do motor ----------------------------------------------------------
def cover_airbox():
    return [S(-0.30, 0.12, 0.70, 0.95, nt=2.0, nb=2.0),
            S(-0.34, 0.135, 0.66, 0.97, nt=2.2, nb=2.2),
            S(-0.60, 0.15, 0.55, 0.965, nt=2.4, nb=2.4),
            S(-1.00, 0.13, 0.50, 0.83, nt=2.4, nb=2.4),
            S(-1.40, 0.08, 0.45, 0.66, nt=2.4, nb=2.4)]


def cover_airbox_short():
    """Tomada de ar curta, cortada reta atrás."""
    return [S(-0.30, 0.12, 0.70, 0.95, nt=2.0, nb=2.0),
            S(-0.34, 0.135, 0.66, 0.97, nt=2.2, nb=2.2),
            S(-0.60, 0.15, 0.55, 0.965, nt=2.4, nb=2.4),
            S(-0.98, 0.145, 0.52, 0.905, nt=2.4, nb=2.4),
            S(-1.10, 0.110, 0.54, 0.850, nt=2.4, nb=2.4)]


def cover_body():
    return [S(-0.50, 0.37, 0.10, 0.72, nt=2.6, nb=6.0),
            S(-0.80, 0.33, 0.10, 0.74, nt=2.6, nb=6.0),
            S(-1.15, 0.26, 0.10, 0.68, nt=2.6, nb=6.0),
            S(-1.50, 0.19, 0.12, 0.58, nt=2.6, nb=5.0),
            S(-1.85, 0.14, 0.15, 0.47, nt=2.6, nb=4.0),
            S(-2.10, 0.10, 0.18, 0.42, nt=2.6, nb=3.0),
            S(-2.25, 0.06, 0.24, 0.36, nt=2.4, nb=2.4)]


def cover_tail(b):
    """Estrutura de impacto traseira e luz de chuva (as da cobertura padrão)."""
    crash = [S(-2.15, 0.07, 0.20, 0.34, nt=2.5, nb=2.5),
             S(-2.35, 0.06, 0.21, 0.31, nt=2.5, nb=2.5),
             S(-2.52, 0.05, 0.22, 0.29, nt=2.5, nb=2.5)]
    b.add(loft(crash, n=20, sub=2), "Carbon")
    b.add(box(0.0, -2.525, 0.255, 0.04, 0.008, 0.022), "Light_Red")


def cover_tcam(b, dz=0.0):
    """T-cam, sobre o dorso (dz = quanto o dorso do kit fica abaixo do da cobertura padrão)."""
    b.add(box(0.0, -0.66, 0.985 + dz, 0.055, 0.07, 0.02), "Livery_Accent")
    b.add(rod((0.0, -0.66, 0.86 + dz), (0.0, -0.66, 0.975 + dz), 0.012, sides=8), "Carbon")


def paint_airbox(c):
    return "Interior" if c.tag == "cap0" else paint_body(c)


def paint_airbox_cut(c):
    return "Interior" if c.tag != "side" else paint_body(c)



# --- Halo / cockpit fechado -------------------------------------------------------
HALO_LOOP = [(0.36, -0.40, 0.60), (0.39, -0.30, 0.75), (0.37, -0.08, 0.83), (0.25, 0.15, 0.86),
             (0.0, 0.26, 0.875), (-0.25, 0.15, 0.86), (-0.37, -0.08, 0.83), (-0.39, -0.30, 0.75),
             (-0.36, -0.40, 0.60)]


def spline_pts(points, n):
    """n + 1 pontos (x, s, z) igualmente espaçados no parâmetro de uma Catmull-Rom pelos pontos."""
    pts = [Vector(p) for p in points]
    out = []
    last = len(pts) - 1
    for k in range(n + 1):
        u = last * k / n
        i = min(int(u), last - 1)
        t = u - i
        p = catmull(pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, last)], t)
        out.append((p.x, p.y, p.z))
    return out


def canopy_bow(b, secs, s, mat, r=0.007, a0=8, a1=172):
    """Arco fino de moldura por cima de um canopy, na estação s."""
    pts = [loft_point(secs, s, math.radians(a0 + (a1 - a0) * k / 12), 0.001) for k in range(13)]
    b.add(tube(pts, r, sides=6, sub=2), mat)


# Canopies dos kits, medidos na lateral de cada carro de referência (escala do pneu): começam junto
# do eixo dianteiro, chegam a 0,95-1,12 m e acabam logo atrás da cabeça do piloto; daí para trás
# segue uma carenagem na cor do carro, na mesma altura, até a tomada de ar. O vidro é uma bolha
# inteira, que desce até o dorso do carro. Com estes canopies o piloto senta 0,45 m mais à frente
# (CarPartCatalog.COCKPIT_SHIFT), menos no Spica, cuja cabine fica mais atrás.
# Abaixo da linha mais larga o vidro desce em parede reta (uma saia) até dentro da carroceria: não há
# fresta entre o vidro e a lataria (uma bolha que voltasse para dentro por baixo deixaria uma faixa sem
# vidro, porque só a face de fora é desenhada).
#   glass: estações do vidro (s, meia-largura, altura do topo), da frente para trás; topo None = a
#          ponta da frente, que nasce rente ao dorso do carro. A meia-largura ao longo de s é o
#          contorno em planta, tirado das vistas de frente e de 3/4 de cada referência: dardo de
#          lados retos (Rin), cúpula larga de frente arredondada (Kanata, Towa, Sophia), cápsula
#          redonda (Youran), ogiva estreita (Alice), trapézio de faces planas (Richard), cunha
#          estreita e baixa (Lorenzo)
#   nt:    expoente da seção (abaixo de 2 = em ogiva, com o dorso em quina; 2 = redonda; 4 ou mais =
#          facetada, de topo chato)
#   end:   o dorso da cobertura do motor do mesmo kit (chave de SPINE): a carenagem de trás acaba na
#          seção dele em s -0,64 (spine_head), para a cabine e o dorso formarem uma gota só
#   nose:  (s da ponta, s onde chega ao tamanho cheio, meia-largura, topo, p da largura, p da altura) —
#          a frente da bolha gerada em arco. p da largura perto de 2 = contorno redondo em planta (sem
#          ponta); p da altura perto de 1 = para-brisa raso, que sobe quase em rampa (2 = frente em
#          cúpula, rombuda); as estações de `glass` vêm depois dela
CANOPY = {
    "winged": dict(nt=1.7, glass=[(1.85, 0.030, None), (1.50, 0.105, 0.845), (1.10, 0.185, 0.915), (0.70, 0.250, 0.985),
                                  (0.35, 0.300, 1.035), (0.18, 0.305, 1.035)],
                   end="facet"),
    "crown": dict(nt=2.2, nose=(1.75, 0.70, 0.300, 1.000, 1.7, 1.35), glass=[(0.35, 0.310, 1.040), (0.20, 0.305, 1.035)],
                  end="round"),
    "ribbed": dict(nt=2.0, nose=(1.55, 0.70, 0.320, 1.010, 1.7, 1.35), glass=[(0.35, 0.315, 1.030), (0.20, 0.305, 1.020)],
                   end="roof"),
    "horned": dict(nt=2.6, glass=[(0.80, 0.080, None), (0.66, 0.190, 0.845), (0.40, 0.270, 0.915), (0.10, 0.310, 0.965),
                                  (-0.25, 0.315, 1.000), (-0.50, 0.250, 0.965), (-0.64, 0.150, 0.925)],
                   end=None),
    # Antares: a cápsula — a mais avançada (começa sobre o bico, à frente do eixo dianteiro) e de
    # contorno redondo, tanto na seção quanto em planta (a frente é rombuda, não em ponta)
    "antares": dict(nt=2.5, nose=(2.06, 1.00, 0.336, 0.985, 2.0, 1.45), glass=[(0.70, 0.345, 0.992), (0.42, 0.338, 0.976), (0.15, 0.314, 0.940)],
                    end="round", dome=True, nose_top=[(2.15, 0.420), (1.90, 0.500), (1.62, 0.566)]),
    "capella": dict(nt=2.0, nose=(1.75, 0.60, 0.250, 0.995, 1.6, 1.25), glass=[(0.15, 0.250, 1.030), (-0.05, 0.245, 1.000)],
                    end="airbox"),
    "rigel": dict(nt=2.8, nose=(1.45, 0.65, 0.300, 0.950, 1.6, 1.3), glass=[(0.30, 0.320, 0.965), (0.05, 0.305, 0.955)],
                  end="deck"),
    "polaris": dict(nt=1.6, glass=[(1.50, 0.020, None), (1.10, 0.130, 0.805), (0.85, 0.235, 0.862), (0.55, 0.282, 0.918),
                                   (0.30, 0.285, 0.945), (0.18, 0.280, 0.950)],
                    end="airbox", dome=True),
}
# O dorso do carro base onde os canopies pousam: (s, meia-largura, altura)
BODY_RIM = [(1.90, 0.185, 0.50), (1.65, 0.20, 0.56), (1.20, 0.25, 0.62), (0.80, 0.31, 0.66), (0.45, 0.36, 0.67),
            (0.00, 0.40, 0.665), (-0.30, 0.40, 0.67), (-0.64, 0.38, 0.70)]


def body_rim(s):
    """(meia-largura, altura) do dorso do carro base na posição s."""
    if s >= BODY_RIM[0][0]:
        return BODY_RIM[0][1], BODY_RIM[0][2]
    for (s0, w0, z0), (s1, w1, z1) in zip(BODY_RIM, BODY_RIM[1:]):
        if s0 >= s >= s1:
            t = (s0 - s) / (s0 - s1)
            return w0 + (w1 - w0) * t, z0 + (z1 - z0) * t
    return BODY_RIM[-1][1], BODY_RIM[-1][2]


def canopy_nose(s0, s_full, w, h, pw=2.0, ph=2.0, n=8):
    """Estações (s, meia-largura, topo) da frente de uma bolha: da ponta (s0), rente ao dorso do carro,
    até onde ela chega à largura w e à altura h (s_full), em arco de superelipse: a largura com o
    expoente pw (redonda em planta) e a altura com ph (mais baixo = mais rasa, deitada)."""
    out = []
    for k in range(n + 1):
        u = k / float(n)
        s = s0 + (s_full - s0) * u
        fw = (1.0 - (1.0 - u) ** pw) ** (1.0 / pw)
        fh = (1.0 - (1.0 - u) ** ph) ** (1.0 / ph)
        base = body_rim(s)[1] + 0.03
        out.append((s, max(w * fw, 0.015), base + (h - base) * fh))
    return out


GLASS_KEYS = SEC_KEYS + ("zl",)
SKIRT_E = 10.0


def glass_floor(s, hw):
    """Até onde desce a saia do vidro em s: 5 cm abaixo do dorso do carro na borda do vidro (sobre o bico,
    onde cada bico tem um capô de altura diferente, 16 cm abaixo da linha de centro)."""
    rim = body_rim(s)[1]
    if s > 1.55:
        return rim - 0.16
    return max(min(chassis_z(s, hw), chassis_z(s, 0.0)) - 0.05, rim - 0.18)


def glass_loft(secs, n=40, sub=5):
    """A bolha de vidro: a metade de cima de cada seção é a superelipse de sempre; da linha mais larga para
    baixo, uma parede reta até zl (dentro da carroceria)."""
    rings = []
    for d in interp_dicts(secs, GLASS_KEYS, sub):
        hw, nt = max(d["hw"], 0.003), max(d["nt"], 1.2)
        zt = max(d["zt"], d["zb"] + 0.003)
        zm = (d["zb"] + zt) * 0.5
        zl = min(d["zl"], zm - 0.01)
        pts = []
        for i in range(n):
            a = 2.0 * math.pi * i / n
            c, sn = math.cos(a), math.sin(a)
            if sn >= 0:
                pts.append(P(d["cx"] + hw * _sgnpow(c, 2.0 / nt), d["s"], zm + (zt - zm) * _sgnpow(sn, 2.0 / nt)))
            else:
                pts.append(P(d["cx"] + hw * _sgnpow(c, 2.0 / SKIRT_E), d["s"], zm - (zm - zl) * abs(sn) ** (2.0 / SKIRT_E)))
        rings.append(pts)
    return skin(rings)


# Degradê do vidro (cor de vértice; CarLivery._glass multiplica por ela): no alto, onde o piloto está, o
# vidro de sempre; escurece para a frente e para as bordas. (alfa onde o piloto está, alfa nas bordas da
# frente — o segundo é o alfa base do material do jogo)
GLASS_ALPHA = (0.82, 0.985)
HEAD_S = -0.10


def glass_tint(obj, variant):
    me = obj.data
    attr = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="POINT")
    p = CANOPY.get(variant)
    if p:
        gl = (canopy_nose(*p["nose"]) if p.get("nose") else []) + p["glass"]
        s_tip = gl[0][0]
        z_top = max(t for _s, _w, t in gl if t is not None)
        s_head = HEAD_S + (0.0 if variant == "horned" else COCKPIT_SHIFT)
    for i, v in enumerate(me.vertices):
        d = 0.0
        if p:
            s, z = -v.co.y, v.co.z
            base = body_rim(s)[1]
            sf = min(max((s - s_head - 0.10) / max(s_tip - s_head - 0.10, 0.05), 0.0), 1.0) ** 1.2
            e = 1.0 - min(max((z - base) / max(z_top - base, 0.05), 0.0), 1.0)
            d = min(sf + (1.0 - sf) * 0.45 * e * e, 1.0)
            d = d * d * (3.0 - 2.0 * d)
        m = 1.0 - 0.7 * d
        attr.data[i].color = (m, m, m, (GLASS_ALPHA[0] + (GLASS_ALPHA[1] - GLASS_ALPHA[0]) * d) / GLASS_ALPHA[1])
    me.color_attributes.active_color_index = 0
    me.color_attributes.render_color_index = 0


# Abertura do cockpit no monocoque (as seções do cortador de build_chassis): (s, meia-largura)
COCKPIT_HOLE = [(0.47, 0.10), (0.38, 0.20), (0.10, 0.255), (-0.28, 0.25), (-0.40, 0.20), (-0.44, 0.10)]
LINER_UP = 0.012


def in_cockpit_hole(x, s, shift):
    r = s - shift
    if r > COCKPIT_HOLE[0][0] or r < COCKPIT_HOLE[-1][0]:
        return False
    for (s0, w0), (s1, w1) in zip(COCKPIT_HOLE, COCKPIT_HOLE[1:]):
        if s0 >= r >= s1:
            return abs(x) < w0 + (w1 - w0) * (s0 - r) / (s0 - s1) - 0.012
    return False


def canopy_liner(secs, shift):
    """Forro do canopy: uma folha escura logo acima do dorso do carro (monocoque e capô), do tamanho do
    que o vidro cobre, com o buraco do cockpit — dentro do vidro não aparece lataria na cor do carro,
    só o escuro do cockpit. Vai no objeto do vidro (some com ele nas câmeras do piloto e do capô)."""
    fs = interp_dicts(secs, SEC_KEYS, 5)
    s_hi, s_lo = fs[0]["s"], fs[-1]["s"]
    n, nx = max(int(round((s_hi - s_lo) / 0.03)), 2), 14

    def half(d, s, x):
        # meia-largura do vidro na altura do forro em x
        zl = chassis_z(s, x) + LINER_UP
        zm = (d["zb"] + d["zt"]) * 0.5
        if zl >= d["zt"] - 0.004:
            return 0.0
        if zl >= zm:
            return d["hw"] * (1.0 - min((zl - zm) / (d["zt"] - zm), 1.0) ** d["nt"]) ** (1.0 / d["nt"])
        return d["hw"]      # (abaixo da linha mais larga o vidro é a saia reta)

    rows = []
    for i in range(n + 1):
        s = s_hi + (s_lo - s_hi) * i / n
        d = _lin(fs, s) or fs[-1]
        # (o forro não passa da largura do dorso do carro)
        lo, hi = 0.0, min(d["hw"], body_rim(s)[0] - 0.012)
        if half(d, s, 0.0) <= 0.006:
            hi = 0.0
        for _ in range(22):
            mid = (lo + hi) * 0.5
            if half(d, s, mid) - 0.005 >= mid:
                lo = mid
            else:
                hi = mid
        rows.append([(lo * (2.0 * j / nx - 1.0), s, chassis_z(s, lo * (2.0 * j / nx - 1.0)) + LINER_UP) for j in range(nx + 1)])
    verts = [P(*pt) for row in rows for pt in row]
    faces = []
    for i in range(n):
        if abs(rows[i][0][0]) < 1e-4 and abs(rows[i + 1][0][0]) < 1e-4:
            continue
        for j in range(nx):
            quad = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            if all(in_cockpit_hole(rows[a][b][0], rows[a][b][1], shift) for a, b in quad):
                continue
            idx = [a * (nx + 1) + b for a, b in quad]
            faces.append(idx)
            faces.append(idx[::-1])
    return verts, faces


# --- O corpo dos kits: bico e cabine numa peça só ---------------------------------------------------------------
# No Altair e no Antares o corpo é UMA superfície mestra (KIT_BODY), da ponta do bico até o fim da cabine, gerada de
# uma vez e cortada em duas peças num plano (split): da ponta até o corte é do bico, do corte para trás é da cabine.
# As duas metades passam pelo mesmo anel no corte, com a mesma seção e a mesma pintura: com o kit inteiro não há
# degrau, fresta nem quebra de linha (como o corpo da frente, que a asa e a cobertura da roda dividem). Para cada
# peça ficar inteira também sozinha, a do bico continua atrás do corte numa cauda que encolhe até o monocoque, e a
# da cabine, à frente do corte, numa proa que encolhe até o fim comum dos bicos; as duas saem do corte na tangente
# da mestra e, com o kit inteiro, ficam por dentro da outra metade.
# A seção: em cima, uma capa em cúpula (meia-largura hw na linha mais larga, que fica na altura zw; topo zt no
# centro); embaixo, o casco (meia-largura hl, fundo zb, expoente nb: 2 = em V, 4 = de paredes em pé). Entre os dois
# pode haver um chanfro (a borda da capa, voltada para baixo) e a face de baixo da capa, que avança além do casco.
# Ao lado das rodas da frente o corpo pode ter até uns 54 cm de meia-largura (in_wheel); aqui não passa de 50.
KB_KEYS = ("s", "hw", "zt", "zw", "hl", "zb", "tk", "nb")
KB_STEP = 0.03


def BS(s, hw, zt, zw, hl, zb, tk=1.0, nb=4.0):
    return dict(s=s, hw=hw, zt=zt, zw=zw, hl=hl, zb=zb, tk=tk, nb=nb)


KIT_BODY = {
    # Altair: uma capa larga e lisa — o capô em colher, que segue em volta da cabine — por cima de um casco mais
    # estreito e escuro (na frente a capa avança bem além dele, por cima da suspensão). Na borda da capa, um filete
    # de metal; no chanfro por baixo dela, a faixa na cor 3; a face de baixo da capa em carbono; o casco na cor 2
    "altair": dict(nose="duckbill", halo="ribbed", split=1.62, tail=0.40, prow=0.36, nt=2.2, n_top=48, n_low=18,
                   # (a borda da capa é de chapa, não redonda: a capa chega a ela inclinada, numa quina viva, e a borda
                   # desce em faces retas — um filete de metal, um sulco escuro e a faixa na cor 3, com a parte de baixo
                   # um pouco para dentro)
                   cap="lens", edge=[(0.004, 0.014), (0.006, 0.002), (0.012, 0.050)], under=0.018,
                   colors=dict(top="Livery_Primary", pin="Metal", pin_rows=0, edge=("Metal", "Carbon", "Livery_Accent"),
                               under="Carbon", hull="Livery_Secondary", rim_rows=0, lip_front=2.50),
                   # (na ponta o casco acaba antes do capô: o lábio avança por cima de um recesso, e a face da frente do
                   # casco leva a boca escura)
                   sec=[BS(2.660, 0.030, 0.262, 0.240, 0.012, 0.215, 0.3, 3.0), BS(2.630, 0.180, 0.300, 0.250, 0.016, 0.200, 0.7, 3.0),
                        BS(2.598, 0.265, 0.332, 0.262, 0.020, 0.195, 1.0, 3.0), BS(2.570, 0.320, 0.354, 0.272, 0.175, 0.140, 1.0, 3.0),
                        BS(2.450, 0.440, 0.430, 0.320, 0.240, 0.110, 1.0, 3.0),
                        BS(2.300, 0.490, 0.500, 0.385, 0.265, 0.105, 1.0, 3.0), BS(2.100, 0.500, 0.550, 0.450, 0.270, 0.110, 1.0, 3.0),
                        BS(1.900, 0.497, 0.580, 0.490, 0.270, 0.115, 1.0, 3.0), BS(1.700, 0.492, 0.600, 0.510, 0.270, 0.130, 1.0, 3.0),
                        BS(1.620, 0.490, 0.608, 0.516, 0.275, 0.140, 1.0, 3.2), BS(1.450, 0.482, 0.625, 0.528, 0.330, 0.150, 1.0, 3.6),
                        BS(1.250, 0.472, 0.648, 0.540, 0.420, 0.150, 1.0, 4.0), BS(1.000, 0.458, 0.676, 0.548, 0.412, 0.130, 1.0, 4.5),
                        BS(0.750, 0.440, 0.698, 0.552, 0.394, 0.110, 1.0, 4.5), BS(0.500, 0.410, 0.690, 0.548, 0.366, 0.095, 0.6, 4.5),
                        BS(0.300, 0.380, 0.674, 0.520, 0.374, 0.085, 0.05, 4.5)]),
    # Antares: uma gota — a ponta fina do bico engrossa em linha contínua até o corpo largo da cabine. O casco é em V
    # na frente (uma proa) e vai ficando de paredes em pé para trás; a borda de cima, em volta do vidro, é uma faixa
    # clara (a moldura da cápsula)
    "antares": dict(nose="tusks", halo="antares", split=2.20, tail=0.26, prow=0.24, nt=2.0, n_top=48, n_low=20,
                    edge=None, under=0.0,
                    colors=dict(top="Livery_Primary", pin="Livery_Secondary", pin_rows=6, hull="Livery_Primary", rim_rows=2),
                    sec=[BS(2.770, 0.014, 0.200, 0.192, 0.014, 0.184, 0.0, 2.0), BS(2.680, 0.070, 0.245, 0.215, 0.070, 0.150, 0.0, 2.0),
                         BS(2.550, 0.125, 0.305, 0.255, 0.125, 0.130, 0.0, 2.0), BS(2.380, 0.190, 0.380, 0.320, 0.190, 0.128, 0.0, 2.0),
                         BS(2.200, 0.262, 0.452, 0.390, 0.262, 0.140, 0.0, 2.1), BS(2.000, 0.335, 0.520, 0.458, 0.335, 0.155, 0.0, 2.2),
                         BS(1.800, 0.395, 0.568, 0.505, 0.395, 0.160, 0.0, 2.3), BS(1.550, 0.445, 0.612, 0.550, 0.445, 0.150, 0.0, 2.7),
                         BS(1.300, 0.468, 0.650, 0.588, 0.468, 0.130, 0.0, 3.3), BS(1.000, 0.472, 0.690, 0.628, 0.472, 0.110, 0.0, 4.0),
                         BS(0.700, 0.462, 0.706, 0.640, 0.462, 0.100, 0.0, 4.5), BS(0.450, 0.425, 0.692, 0.600, 0.425, 0.092, 0.0, 4.5),
                         BS(0.280, 0.385, 0.673, 0.520, 0.385, 0.085, 0.0, 4.5)]),
}
KB_NOSE = dict((kb["nose"], k) for k, kb in KIT_BODY.items())
KB_HALO = dict((kb["halo"], k) for k, kb in KIT_BODY.items())
# O que há por baixo do corpo — o fim comum dos bicos e o monocoque: (s, meia-largura, base, topo)
KB_CORE = [(2.40, 0.125, 0.135, 0.335), (2.15, 0.150, 0.150, 0.415), (1.90, 0.185, 0.190, 0.500), (1.62, 0.202, 0.226, 0.560),
           (1.20, 0.250, 0.170, 0.620), (0.80, 0.310, 0.120, 0.660), (0.45, 0.360, 0.080, 0.670), (0.00, 0.400, 0.070, 0.665)]


def kb_secs(kb):
    """As seções mestras suavizadas, da frente para trás."""
    if "_secs" not in kb:
        kb["_secs"] = interp_dicts(kb["sec"], KB_KEYS, 6)
    return kb["_secs"]


def kb_at(kb, s):
    """A seção mestra em s (fora dela vale a ponta)."""
    secs = kb_secs(kb)
    out = dict(secs[-1])
    if s >= secs[0]["s"]:
        out = dict(secs[0])
    else:
        for d0, d1 in zip(secs, secs[1:]):
            if d0["s"] >= s >= d1["s"]:
                t = (d0["s"] - s) / ((d0["s"] - d1["s"]) or 1.0)
                out = dict((k, d0[k] + (d1[k] - d0[k]) * t) for k in KB_KEYS)
                break
    out["s"] = s
    return out


def kb_core(s):
    """A seção (nas chaves do corpo) do que há por baixo dele em s, com 4 mm de folga."""
    row = KB_CORE[-1]
    if s >= KB_CORE[0][0]:
        row = KB_CORE[0]
    else:
        for a, c in zip(KB_CORE, KB_CORE[1:]):
            if a[0] >= s >= c[0]:
                t = (a[0] - s) / (a[0] - c[0])
                row = [a[i] + (c[i] - a[i]) * t for i in range(4)]
                break
    hw, zb, zt = row[1], row[2], row[3]
    return dict(s=s, hw=hw + 0.004, zt=zt + 0.004, zw=(zb + zt) * 0.5, hl=hw + 0.004, zb=zb + 0.006, tk=0.0, nb=3.5)


def kb_blend(kb, s, w):
    """A seção mestra em s misturada com a do que há por baixo (w: 0 = a mestra, 1 = a de baixo)."""
    d = kb_at(kb, s)
    if w <= 0.0:
        return d
    c = kb_core(s)
    out = dict((k, d[k] + (c[k] - d[k]) * w) for k in KB_KEYS)
    out["s"] = s
    return out


def kb_cap_z(kb, d, u):
    """Altura da capa na fração u da meia-largura (0 = centro, 1 = borda). cap "lens": uma lente que chega à borda
    inclinada (a borda fica em quina viva, de chapa); senão, uma cúpula que chega à borda em pé (borda redonda)."""
    zt = max(d["zt"], d["zw"] + 0.004)
    u = min(max(u, 0.0), 1.0)
    if kb.get("cap") == "lens":
        return d["zw"] + (zt - d["zw"]) * (1.0 - u ** kb["nt"])
    return d["zw"] + (zt - d["zw"]) * (1.0 - u ** kb["nt"]) ** (1.0 / kb["nt"])


def kb_top(kb, s, x):
    """Altura da capa (a face de cima do corpo) em (s, x); fora da largura, a da linha mais larga."""
    d = kb_at(kb, s)
    return kb_cap_z(kb, d, abs(x) / max(d["hw"], 0.004))


def kb_count(kb):
    """Número de faces em volta de um anel do corpo."""
    n_e = len(kb.get("edge") or ())
    return kb["n_top"] + kb["n_low"] + (2 * (n_e + 1) if n_e else 0)


def kb_ring(d, kb):
    """O anel de uma seção: a capa de um lado ao outro por cima; depois, descendo pelo lado esquerdo, as faces da
    borda (edge: passos (para dentro, para baixo) a partir da quina de cima) e a face de baixo da capa, o casco por
    baixo até o lado direito, e de volta."""
    nt, n_top, n_low = kb["nt"], kb["n_top"], kb["n_low"]
    hw = max(d["hw"], 0.004)
    zw = d["zw"]
    lens = kb.get("cap") == "lens"
    pts = []
    for i in range(n_top + 1):
        c = math.cos(math.pi * i / n_top)
        x = hw * (c if lens else _sgnpow(c, 2.0 / nt))
        pts.append((x, kb_cap_z(kb, d, abs(x) / hw)))
    edge = kb.get("edge")
    hl, z2, side = hw, zw, []
    if edge:
        tk = min(max(d["tk"], 0.02), 1.0)
        x_e, z_e = hw, zw
        for dx, dz in edge:
            x_e -= min(dx * tk, x_e * 0.3)
            z_e -= dz * tk
            side.append((x_e, z_e))
        z2 = z_e - kb["under"] * tk
        hl = max(min(d["hl"], x_e - 0.003), 0.003)
        side.append((hl, z2))
    pts += [(-x, z) for x, z in side]
    zb = min(d["zb"], z2 - 0.012)
    nb = max(d["nb"], 1.4)
    for j in range(1, n_low):
        a = math.pi * j / n_low
        pts.append((-hl * _sgnpow(math.cos(a), 2.0 / nb), z2 - (z2 - zb) * abs(math.sin(a)) ** (2.0 / nb)))
    pts += list(reversed(side))
    return [P(x, d["s"], z) for x, z in pts]


def kb_zone(kb, u):
    """De que parte do anel é a face de fração u: ("top" | "edge" | "under" | "hull", índice: fileiras até a borda
    da parte, ou qual face da borda)."""
    n_top, n_low = kb["n_top"], kb["n_low"]
    n_e = len(kb.get("edge") or ())
    i = min(int(u * kb_count(kb)), kb_count(kb) - 1)
    if i < n_top:
        return "top", min(i, n_top - 1 - i)
    k = i - n_top
    if n_e:
        if k < n_e:
            return "edge", k
        if k == n_e:
            return "under", 0
        k -= n_e + 1
        if k >= n_low:
            return ("under", 0) if k == n_low else ("edge", n_e - (k - n_low))
    return "hull", min(k, n_low - 1 - k)


def kb_paint(kb, hole=None):
    """Pintura do corpo, a mesma nas duas metades. hole(c) = a face fica por dentro do vidro (escura)."""
    col = kb["colors"]

    def fn(c):
        if c.tag != "side":
            return col["top"]
        zone, e = kb_zone(kb, c.u)
        if zone == "top":
            if hole and hole(c):
                return "Interior"
            return col["pin"] if e < col.get("pin_rows", 0) else col["top"]
        if zone == "edge":
            # (a última face da borda é a faixa; à frente de lip_front ela é o lábio de metal do capô)
            if e == len(col["edge"]) - 1 and c.s > col.get("lip_front", 99.0):
                return col["pin"]
            return col["edge"][e]
        if zone == "under":
            return col["under"]
        if e < col.get("rim_rows", 0):
            return col["pin"]
        return "Carbon" if e >= kb["n_low"] // 2 - 3 else col["hull"]
    return fn


def kb_stations(kb, part):
    """As seções de uma das metades, da frente para trás: part = "nose" (da ponta até o corte, e a cauda) ou "halo"
    (a proa, e do corte até o fim). As duas têm exatamente a mesma seção no corte."""
    secs = kb_secs(kb)
    s_hi, s_lo, cut = secs[0]["s"], secs[-1]["s"], kb["split"]
    smooth = lambda u: u * u * (3.0 - 2.0 * u)
    if part == "nose":
        n = max(int(round((s_hi - cut) / KB_STEP)), 2)
        out = [kb_blend(kb, s_hi + (cut - s_hi) * i / n, 0.0) for i in range(n)] + [kb_blend(kb, cut, 0.0)]
        m = max(int(round(kb["tail"] / KB_STEP)), 3)
        return out + [kb_blend(kb, cut - kb["tail"] * i / m, smooth(i / float(m))) for i in range(1, m + 1)]
    m = max(int(round(kb["prow"] / KB_STEP)), 3)
    out = [kb_blend(kb, cut + kb["prow"] * i / m, smooth(i / float(m))) for i in range(m, 0, -1)] + [kb_blend(kb, cut, 0.0)]
    n = max(int(round((cut - s_lo) / KB_STEP)), 2)
    return out + [kb_blend(kb, cut + (s_lo - cut) * i / n, 0.0) for i in range(1, n)] + [kb_blend(kb, s_lo, 0.0)]


def kb_nose(b, variant):
    """A metade do bico do corpo do kit (em coordenadas reais: entra depois de o bico ser encurtado)."""
    name = KB_NOSE[variant]
    kb = KIT_BODY[name]
    b.add(skin([kb_ring(d, kb) for d in kb_stations(kb, "nose")]), kb_paint(kb))
    if name == "altair":
        # (detalhe da referência: por baixo do lábio do capô, o recesso escuro com a boca no centro)
        b.add(box(0.0, 2.590, 0.176, 0.085, 0.012, 0.022), "Interior")


def glass_cut(d, top):
    """Meia-largura em que a metade de cima da seção de vidro d entra na superfície top(x) (0 = o vidro ainda está
    abaixo dela; a meia-largura inteira = entra pela saia)."""
    hw, nt = max(d["hw"], 0.003), max(d["nt"], 1.2)
    zt = max(d["zt"], d["zb"] + 0.003)
    zm = (d["zb"] + zt) * 0.5
    gz = lambda x: zm + (zt - zm) * (1.0 - min(x / hw, 1.0) ** nt) ** (1.0 / nt)
    if gz(0.0) <= top(0.0) + 0.004:
        return 0.0
    if zm >= top(hw):
        return hw
    lo, hi = 0.0, hw
    for _ in range(24):
        mid = (lo + hi) * 0.5
        if gz(mid) > top(mid):
            lo = mid
        else:
            hi = mid
    return lo


def kb_canopy(b, secs, kb):
    """A metade da cabine do corpo do kit. O vidro sai de dentro dela, como o para-brisa de um carro: a capa é
    aberta por dentro do vidro e fechada por uma parede escura que desce até o dorso do carro."""
    ss = kb_secs(kb)
    s_lo, cut = ss[-1]["s"], kb["split"]
    g_hi, g_lo = secs[0]["s"], secs[-1]["s"]
    cache = {}

    def edge(s):
        # meia-largura em que o vidro entra na capa em s (0 à frente da ponta do vidro e à frente do corte)
        key = round(s, 3)
        if key not in cache:
            x = 0.0
            if s <= min(g_hi, cut):
                d = sec_at(secs, max(s, g_lo))
                if d:
                    x = glass_cut(d, lambda xx: kb_top(kb, s, xx))
            cache[key] = x
        return cache[key]

    verts, faces, tags = skin([kb_ring(d, kb) for d in kb_stations(kb, "halo")])
    keep_f, keep_t = [], []
    for f, t in zip(faces, tags):
        if isinstance(t, tuple) and kb_zone(kb, t[1])[0] == "top" and all(abs(verts[i].x) < edge(-verts[i].y) - 0.02 for i in f):
            continue
        keep_f.append(f)
        keep_t.append(t)
    b.add((verts, keep_f, keep_t), kb_paint(kb, lambda c: abs(c.x) < edge(c.s) + 0.004))
    # a parede escura por dentro do vidro: da capa até abaixo do dorso do carro
    wall = []
    top_s = min(g_hi, cut)
    m = max(int(round((top_s - s_lo) / 0.03)), 4)
    for i in range(m + 1):
        s = top_s + (s_lo - top_s) * i / m
        x = edge(s) - 0.02
        if x < 0.012:
            continue
        zt = kb_top(kb, s, x)
        zb = min(chassis_z(s, max(min(x, body_rim(s)[0] - 0.012), 0.0)) - 0.03, zt - 0.01)
        wall.append((x, s, zt, zb))
    if len(wall) >= 2:
        wv, wf = [], []
        for x, s, zt, zb in wall:
            wv += [P(x, s, zt), P(x, s, zb)]
        for i in range(len(wall) - 1):
            q = [2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2]
            wf += [q, q[::-1]]
        b.add((wv, wf), "Interior", mirror=True)
        x, s, zt, zb = wall[0]
        fv = [P(x, s, zt), P(x, s, zb), P(-x, s, zb), P(-x, s, zt)]
        b.add((fv, [[0, 1, 2, 3], [3, 2, 1, 0]]), "Interior")


def glass_seal(g, secs, closed, nose_top=None, r=0.013, kb=None):
    """Encaixe do vidro: um filete preto ao longo da linha em que o vidro entra na lataria, em volta da bolha (da
    carenagem de trás até a ponta e de volta; closed = a bolha fecha atrás e o filete dá a volta inteira). Vai no
    objeto do vidro. nose_top = [(s, altura)] do capô do bico do mesmo kit, onde ele é mais baixo que o mais alto
    dos bicos (o filete pousa nele)."""
    def body(s, x):
        z = chassis_z(s, x)
        if nose_top and s >= nose_top[-1][0]:
            for (s0, z0), (s1, z1) in zip(nose_top, nose_top[1:]):
                if s0 >= s >= s1:
                    return min(z, z0 + (z1 - z0) * (s0 - s) / (s0 - s1))
            return min(z, nose_top[0][1])
        return z

    pts = []
    for d in interp_dicts(secs, GLASS_KEYS, 4):
        s, hw, nt = d["s"], max(d["hw"], 0.003), max(d["nt"], 1.2)
        zt = max(d["zt"], d["zb"] + 0.003)
        zm = (d["zb"] + zt) * 0.5
        xb = max(min(hw, body_rim(s)[0] - 0.015), 0.0)
        gz = lambda x: zm + (zt - zm) * (1.0 - min(x / hw, 1.0) ** nt) ** (1.0 / nt)
        if kb and kb_secs(kb)[-1]["s"] <= s <= kb["split"]:
            # (no corpo do kit o vidro entra numa superfície mais alta que o dorso do carro: o filete pousa nela)
            top = lambda xx: max(kb_top(kb, s, xx), body(s, xx))
            x = glass_cut(d, top)
            if x > 0.0:
                pts.append((x + 0.003, s, top(x) + 0.005))
            continue
        if gz(0.0) <= body(s, 0.0) + 0.004:
            continue
        if xb >= hw - 1e-6 and zm < body(s, hw):
            lo, hi = 0.0, hw
            for _ in range(24):
                mid = (lo + hi) * 0.5
                if gz(mid) > body(s, mid):
                    lo = mid
                else:
                    hi = mid
            x = lo
        else:
            x = hw
        pts.append((x + 0.003, s, body(s, min(x, xb)) + 0.005))
    if len(pts) < 3:
        return
    tip = (0.0, pts[0][1] + 0.014, pts[0][2])
    path = list(reversed(pts)) + [tip] + [(-x, s, z) for x, s, z in pts]
    if closed:
        path += [(0.0, pts[-1][1] - 0.014, pts[-1][2]), path[0]]
    g.add(tube(path, r, sides=8, sub=2), "Carbon")


def build_canopy(b, g, variant):
    """Canopy de kit: a bolha de vidro, que desce até o dorso do carro (no objeto do vidro, g, que o
    jogo esconde nas câmeras do piloto e do capô), e a carenagem na cor do carro atrás da cabeça do
    piloto, até a tomada de ar (no halo, b)."""
    p = CANOPY[variant]
    gl, nt = (canopy_nose(*p["nose"], n=12 if p.get("dome") else 8) if p.get("nose") else []) + p["glass"], p["nt"]
    secs = [S(s0, hw, body_rim(s0)[1] - 0.06, top if top is not None else body_rim(s0)[1] + 0.05, nt=nt, nb=2.0)
            for s0, hw, top in gl]
    s_end = gl[-1][0]
    rail = [d["s"] for d in secs[1:-1]]
    if p.get("dome"):
        # (a seção inteira é uma cúpula que nasce na lataria: a linha mais larga desce até a borda do dorso do carro)
        for d in secs:
            edge = min(chassis_z(d["s"], max(min(d["hw"], body_rim(d["s"])[0] - 0.015), 0.0)), body_rim(d["s"])[1])
            d["zb"] = min(d["zb"], 2.0 * (edge + 0.01) - d["zt"])
    for d in secs:
        d["zl"] = glass_floor(d["s"], d["hw"])
    g.add(glass_loft(secs, n=56 if p.get("dome") else 40, sub=6 if p.get("dome") else 5), "Glass")
    kb = KIT_BODY.get(KB_HALO.get(variant, ""))
    glass_seal(g, secs, not p.get("end"), p.get("nose_top"), kb=kb)
    if kb:
        kb_canopy(b, secs, kb)
    g.add(canopy_liner(secs, 0.0 if variant == "horned" else COCKPIT_SHIFT), "Interior")
    # a carenagem atrás da cabeça: a continuação da bolha, na cor do carro, afinando em linha reta até a
    # seção da espinha da cobertura do motor (em s -0,64) — cabine e dorso formam uma gota só
    if p.get("end"):
        _s, hw_e, top_e = gl[-1]
        hw_c, top_c, nt_c, bell = SPINE[p["end"]]
        s0 = s_end - 0.003
        first = S(s0, hw_e, secs[-1]["zb"], top_e, nt=nt, nb=3.0)
        first["fl"] = 0.0
        last = spine_head(hw_c, top_c, nt_c)
        fair = []
        for t, fl in ((0.0, 0.0), (0.34, 0.85), (0.67, 1.0), (1.0, 1.0)):
            # (a altura e a largura descem em S: saem do vidro e chegam ao dorso sem quebra de linha)
            e = t * t * (3.0 - 2.0 * t)
            d = {k: first[k] + (last[k] - first[k]) * t for k in first}
            d["zt"] = first["zt"] + (last["zt"] - first["zt"]) * e
            d["hw"] = first["hw"] + (last["hw"] - first["hw"]) * e
            d["fl"] = fl
            fair.append(d)
        b.add(flare_loft(fair, n=48, sub=4, p=bell), lambda c: "Interior" if c.tag == "cap0" else
              ("Carbon" if c.tag == "side" and c.el < -0.6 else "Livery_Primary"))
        canopy_bow(b, secs, s_end + 0.004, "Carbon", r=0.006, a0=20, a1=160)
    else:
        canopy_bow(b, secs, s_end + 0.14, "Carbon", r=0.008)
    if variant == "crown":
        # Sirius: um arco fino de armação no meio do vidro
        canopy_bow(g, secs, 0.80, "Carbon", a0=20, a1=160)
    elif variant in ("ribbed", "polaris"):
        # Altair e Polaris: uma espinha fina no dorso do vidro
        g.add(strip([(0.0, s0, loft_point(secs, s0, math.radians(90), 0.002)[2]) for s0 in rail + [s_end + 0.004]], 0.016, 0.006), "Carbon")
    elif variant == "capella":
        # Capella: canopy de caça com um arco fino à frente do piloto
        canopy_bow(g, secs, 0.80, "Carbon", a0=20, a1=160)


def build_halo_future(col, variant):
    b = Builder("Halo_" + variant)
    # Vidro do cockpit fechado (transparente) e as molduras que passariam na frente dos olhos do
    # piloto: o jogo esconde este objeto só na câmera do piloto e na do capô
    g = Builder("CockpitGlass_" + variant)
    if variant == "airfoil":
        # Aeroscreen (fora dos kits): para-brisa envolvente de vidro preso a um arco fino, aberto em cima
        b.add(tube(HALO_LOOP, 0.015, sides=12, sub=6), "Carbon")
        b.add(tube([(0.0, 0.26, 0.875), (0.0, 0.52, 0.775), (0.0, 0.74, 0.655)], 0.007, sides=8, sub=4, flat=0.7),
              "Carbon")
        top = spline_pts(HALO_LOOP[1:-1], 20)
        base = spline_pts([(0.375, -0.26, 0.640), (0.385, 0.02, 0.625), (0.31, 0.40, 0.630), (0.17, 0.66, 0.645),
                           (0.0, 0.74, 0.655), (-0.17, 0.66, 0.645), (-0.31, 0.40, 0.630), (-0.385, 0.02, 0.625),
                           (-0.375, -0.26, 0.640)], 20)
        grid = []
        for i in range(7):
            v = i / 6
            row = []
            for k in range(21):
                p = Vector(base[k]).lerp(Vector(top[k]), v)
                out = Vector((p.x, p.y - 0.05, 0.0))
                if out.length > 1e-6:
                    p += out.normalized() * (0.035 * math.sin(math.pi * v))
                row.append((p.x, p.y, p.z))
            grid.append(row)
        g.add(shell(grid, 0.006, toward=(0.0, 0.0, 0.72)), "Glass")
        g.add(tube(base, 0.005, sides=5, sub=1), "Carbon")
    else:
        build_canopy(b, g, variant)
        wheel_check("cabine " + variant, b.verts, True)
    halo, glass = b.build(col), g.build(col)
    glass_tint(glass, variant)
    return [halo, glass]
# --- Retrovisores -----------------------------------------------------------------
def mirror_glasses(col):
    """Os dois "vidros" (MirrorGlassL/R, origem no centro), iguais em todas as variantes."""
    objs = []
    for side, suffix in ((1, "L"), (-1, "R")):
        gb = Builder("MirrorGlass" + suffix)
        gb.add(box(side * MIRROR_X, MIRROR_GLASS_S, MIRROR_Z, 0.078, 0.0015, 0.029), "Mirror")
        objs.append(gb.build(col, origin=P(side * MIRROR_X, MIRROR_GLASS_S, MIRROR_Z)))
    return objs


def paint_mirror(c):
    return "Carbon" if c.tag == "cap1" else "Livery_Primary"


def build_mirrors_future(col, variant):
    # (perto do vidro, nada pode ficar mais recuado que a face de trás da carcaça, em s = 0,425)
    b = Builder("Mirrors_" + variant)
    X = MIRROR_X
    if variant == "bullet":
        # Cápsula: carcaça longa em gota sobre uma lâmina, com uma aleta no dorso
        housing = [S(0.74, 0.005, 0.745, 0.750, cx=X, nt=2.0, nb=2.0),
                   S(0.64, 0.040, 0.728, 0.768, cx=X, nt=2.2, nb=2.2),
                   S(0.52, 0.075, 0.716, 0.778, cx=X, nt=3.0, nb=3.0),
                   S(0.425, 0.085, 0.713, 0.782, cx=X, nt=3.5, nb=3.5)]
        b.add(loft(housing, n=24, sub=3), paint_mirror, mirror=True)
        b.add(fin([F((0.33, 0.62, 0.615), (0.33, 0.45, 0.615), 0.022), F((0.50, 0.58, 0.718), (0.50, 0.46, 0.718), 0.014)]),
              paint_fin("Carbon"), mirror=True)
        b.add(plate([(0.62, 0.766), (0.46, 0.781), (0.45, 0.825), (0.53, 0.818)], X, 0.008), "Livery_Accent", mirror=True)
    elif variant == "eye":
        # Câmera: caixa facetada compacta com um colar na cor de destaque e um LED
        housing = [S(0.585, 0.012, 0.740, 0.754, cx=X, nt=2.0, nb=2.0),
                   S(0.520, 0.070, 0.716, 0.779, cx=X, nt=3.0, nb=3.0),
                   S(0.425, 0.086, 0.710, 0.785, cx=X, nt=3.2, nb=3.2)]
        b.add(loft(housing, n=24, sub=3), paint_mirror, mirror=True)
        ring = [loft_point(housing, 0.452, 2 * math.pi * k / 20, 0.003) for k in range(21)]
        b.add(tube(ring, 0.005, sides=5, sub=1), "Livery_Accent", mirror=True)
        b.add(box(X, 0.545, 0.763, 0.010, 0.010, 0.003), "Screen", mirror=True)
        b.add(fin([F((0.33, 0.57, 0.600), (0.33, 0.45, 0.600), 0.020), F((0.47, 0.54, 0.714), (0.47, 0.46, 0.714), 0.012)]),
              paint_fin("Carbon"), mirror=True)
    elif variant == "fin":
        # Aleta: o espelho no alto de um leme varrido que sobe do ombro do monocoque
        housing = [S(0.560, 0.010, 0.740, 0.752, cx=X, nt=2.0, nb=2.0),
                   S(0.500, 0.070, 0.720, 0.775, cx=X, nt=3.0, nb=3.0),
                   S(0.425, 0.085, 0.714, 0.781, cx=X, nt=3.5, nb=3.5)]
        b.add(loft(housing, n=24, sub=3), paint_mirror, mirror=True)
        b.add(fin([F((0.34, 0.74, 0.560), (0.34, 0.46, 0.560), 0.030),
                   F((0.46, 0.62, 0.716), (0.46, 0.45, 0.716), 0.020)]),
              paint_fin("Livery_Primary", "Carbon", edge="Livery_Accent"), mirror=True)
        b.add(plate([(0.52, 0.779), (0.44, 0.781), (0.44, 0.875), (0.475, 0.865)], X, 0.008), "Livery_Accent", mirror=True)
    elif variant == "spiked":
        # Delta: carcaça em ponta de flecha com uma asinha para fora
        housing = [S(0.680, 0.004, 0.746, 0.750, cx=X, nt=2.0, nb=2.0),
                   S(0.550, 0.058, 0.724, 0.771, cx=X, nt=1.7, nb=1.7),
                   S(0.425, 0.088, 0.711, 0.784, cx=X, nt=2.6, nb=2.6)]
        b.add(loft(housing, n=24, sub=3), lambda c: "Carbon" if c.tag == "cap1" else
              ("Livery_Accent" if c.v < 0.34 else "Livery_Primary"), mirror=True)
        b.add(fin([F((X + 0.07, 0.53, 0.748), (X + 0.07, 0.445, 0.748), 0.012),
                   F((X + 0.17, 0.475, 0.752), (X + 0.17, 0.445, 0.752), 0.004)]),
              paint_fin("Livery_Accent"), mirror=True)
        b.add(rod((0.45, 0.47, 0.722), (0.33, 0.46, 0.63), 0.011, sides=8, flat=0.5), "Carbon", mirror=True)
    else:  # winglet
        # Asa: o espelho no meio de uma asa que sai do monocoque e termina numa plaquinha
        housing = [S(0.485, 0.012, 0.735, 0.755, cx=X, nt=3.0, nb=3.0),
                   S(0.470, 0.075, 0.720, 0.775, cx=X, nt=4.0, nb=4.0),
                   S(0.425, 0.085, 0.715, 0.780, cx=X, nt=4.0, nb=4.0)]
        b.add(loft(housing, n=24, sub=2), paint_mirror, mirror=True)
        b.add(fin([F((0.33, 0.60, 0.655), (0.33, 0.45, 0.650), 0.022),
                   F((0.50, 0.585, 0.722), (0.50, 0.465, 0.718), 0.016),
                   F((0.665, 0.55, 0.748), (0.665, 0.455, 0.745), 0.010)]),
              paint_fin("Carbon", "Livery_Accent"), mirror=True)
        b.add(plate([(0.565, 0.705), (0.445, 0.705), (0.445, 0.805), (0.535, 0.795)], 0.668, 0.008), "Livery_Primary",
              mirror=True)
    return [b.build(col)] + mirror_glasses(col)


# --- Rodas ------------------------------------------------------------------------
def rim_glow(b, hw, r0=0.188, r1=0.204, a0=0.030, a1=0.021):
    """Anel de luz na borda da roda."""
    b.add(lathe([(hw - a0, r0), (hw - a1, r0), (hw - a1, r1), (hw - a0, r1)], segments=48), "Screen")


def swept_blade(th0, sweep, r0, r1, a0, a1, w0, w1, n=8):
    """Pá curva de roda no plano YZ: do raio r0 (ângulo th0) ao r1 (ângulo th0 + sweep), em espiral, com
    a largura indo de w0 a w1; entre a0 e a1 no eixo X."""
    centre = []
    for k in range(n + 1):
        t = k / n
        r = r0 + (r1 - r0) * t
        th = th0 + sweep * t ** 1.4
        centre.append(Vector((0, r * math.cos(th), r * math.sin(th))))
    left, right = [], []
    for k, c in enumerate(centre):
        d = (centre[min(k + 1, n)] - centre[max(k - 1, 0)]).normalized()
        p = Vector((0, -d.z, d.y))
        w = (w0 + (w1 - w0) * (k / n)) * 0.5
        left.append(c + p * w)
        right.append(c - p * w)
    verts, faces = [], []
    for k in range(n + 1):
        for a in (a0, a1):
            verts.append(Vector((a, 0, 0)) + left[k])
            verts.append(Vector((a, 0, 0)) + right[k])
    for k in range(n):
        i = k * 4
        faces.append([i, i + 1, i + 5, i + 4])          # face de trás
        faces.append([i + 2, i + 6, i + 7, i + 3])      # face da frente
        faces.append([i, i + 4, i + 6, i + 2])          # borda de um lado
        faces.append([i + 1, i + 3, i + 7, i + 5])      # borda do outro
    faces.append([0, 2, 3, 1])
    e = n * 4
    faces.append([e, e + 1, e + 3, e + 2])
    return verts, faces


def rim_back(b, hw):
    """Disco de carbono no fundo (atrás dos raios)."""
    b.add(lathe([(hw - 0.13, 0.07), (hw - 0.10, 0.07), (hw - 0.10, 0.17), (hw - 0.13, 0.17)], segments=32), "Carbon")


def build_rim_future(col, variant, axle):
    w = FRONT_TYRE_WIDTH if axle == "front" else REAR_TYRE_WIDTH
    hw = w / 2
    b = Builder("Rim_%s_%s" % (variant, axle))
    rim_common(b, hw)
    nut = True
    if variant == "disc":
        # Disco aero: calota lisa e abaulada, com anel de luz e três rasgos
        b.add(lathe([(hw - 0.045, 0.002), (hw - 0.010, 0.002), (hw - 0.014, 0.10), (hw - 0.032, 0.186),
                     (hw - 0.045, 0.186)], segments=48), "Rim")
        rim_glow(b, hw)
        b.add(lathe([(hw - 0.016, 0.062), (hw - 0.011, 0.062), (hw - 0.012, 0.074), (hw - 0.017, 0.074)], segments=32),
              "Livery_Accent")
        for k in range(3):
            th = 2 * math.pi * k / 3
            b.add(radial_box(th, 0.105, 0.160, hw - 0.030, hw - 0.0165, 0.022, 0.034), "Interior")
        nut = False
    elif variant == "turbine":
        # Turbina: doze pás curvas em volta de um cone, com anel de luz
        for i in range(12):
            th = 2 * math.pi * i / 12
            b.add(swept_blade(th, 0.62, 0.060, 0.204, hw - 0.060, hw - 0.034, 0.030, 0.014),
                  "Rim" if i % 2 else "Livery_Accent")
        b.add(lathe([(hw - 0.06, 0.002), (hw + 0.012, 0.002), (hw - 0.010, 0.045), (hw - 0.06, 0.072)], segments=24), "Rim")
        rim_back(b, hw)
        rim_glow(b, hw, 0.196, 0.207)
        nut = False
    elif variant == "star":
        # Estrela: cinco raios em cunha formando uma estrela, com filete na cor de destaque
        for i in range(5):
            th = 2 * math.pi * i / 5 + math.radians(90)
            b.add(radial_box(th, 0.035, 0.206, hw - 0.060, hw - 0.034, 0.125, 0.014), "Rim")
            b.add(radial_box(th, 0.060, 0.195, hw - 0.034, hw - 0.029, 0.040, 0.006), "Livery_Accent")
        rim_back(b, hw)
        rim_glow(b, hw, 0.198, 0.207)
    elif variant == "mesh":
        # Hexa: calota com seis janelas hexagonais e anel de luz em gomos
        b.add(lathe([(hw - 0.042, 0.002), (hw - 0.030, 0.002), (hw - 0.030, 0.206), (hw - 0.042, 0.206)], segments=48),
              "Rim")
        for k in range(6):
            th = 2 * math.pi * k / 6
            y, z = 0.125 * math.cos(th), 0.125 * math.sin(th)
            b.add(rod((hw - 0.036, -y, z), (hw - 0.027, -y, z), 0.046, sides=6), "Interior")
            b.add(rod((hw - 0.036, -y, z), (hw - 0.025, -y, z), 0.016, sides=6), "Livery_Accent")
            a0 = th + math.radians(8)
            b.add(lathe([(hw - 0.031, 0.186), (hw - 0.025, 0.186), (hw - 0.025, 0.203), (hw - 0.031, 0.203)],
                        segments=8, a0=a0, a1=a0 + math.radians(44)), "Screen")
    elif variant == "yspoke":
        # Tri-lâmina: três pás largas como as de uma hélice, com anel de luz
        for i in range(3):
            th = 2 * math.pi * i / 3 + math.radians(90)
            b.add(swept_blade(th, 0.85, 0.040, 0.203, hw - 0.060, hw - 0.034, 0.120, 0.040, n=10), "Rim")
            b.add(swept_blade(th + 0.05, 0.85, 0.070, 0.196, hw - 0.034, hw - 0.029, 0.022, 0.008, n=10), "Livery_Accent")
        rim_back(b, hw)
        rim_glow(b, hw)
    elif variant == "spoked":
        # Raios de luz: dez raios finos, cada um com um filete aceso
        for i in range(10):
            th = 2 * math.pi * i / 10
            b.add(radial_box(th, 0.055, 0.208, hw - 0.060, hw - 0.038, 0.026, 0.016), "Rim")
            b.add(radial_box(th, 0.075, 0.200, hw - 0.038, hw - 0.034, 0.007, 0.007), "Screen")
        b.add(lathe([(hw - 0.07, 0.03), (hw - 0.02, 0.03), (hw - 0.02, 0.062), (hw - 0.07, 0.062)], segments=24), "Rim")
        rim_back(b, hw)
    else:  # shuriken
        # Shuriken: quatro lâminas curvas grandes, quatro menores e o miolo aceso
        for i in range(4):
            th = 2 * math.pi * i / 4
            b.add(swept_blade(th, 1.15, 0.045, 0.205, hw - 0.060, hw - 0.034, 0.100, 0.012, n=10), "Livery_Accent")
            b.add(swept_blade(th + 0.78, 0.80, 0.060, 0.190, hw - 0.062, hw - 0.046, 0.034, 0.010), "Rim")
        b.add(lathe([(hw - 0.036, 0.046), (hw - 0.028, 0.046), (hw - 0.028, 0.064), (hw - 0.036, 0.064)], segments=24),
              "Screen")
        rim_back(b, hw)
        rim_glow(b, hw, 0.198, 0.207)
    if nut:
        b.add(lathe([(hw - 0.035, 0.002), (hw + 0.008, 0.002), (hw + 0.008, 0.042), (hw - 0.035, 0.042)], segments=6),
              "Metal")
    return [b.build(col)]



# --- Coberturas das rodas (para-lamas) ------------------------------------------------
# Lugares próprios (fender_front e fender_rear; o padrão é não ter). Como nos carros de referência,
# cada cobertura é um para-lama com volume: por baixo é recortado num arco rente ao pneu, a face de
# fora fica no plano da roda e a silhueta vista de lado é a do carro do kit (um contorno em volta
# do eixo). Liga-se ao resto do carro pela linha de cintura: a dianteira por um braço que volta até
# o flanco do monocoque, logo atrás da roda; a traseira por um convés até a cobertura do motor e
# pela ponta da frente, que encosta no ombro do sidepod.
# Raio do arco em volta do eixo da roda: pneu de 0,36 m + 5 cm (medido no jogo: a roda sobe até
# ~3,5 cm em relação à carroceria, a 245 km/h)
FENDER_CLEAR = 0.41
# Coberturas arredondadas (as que acompanham a curva do pneu): em vez de uma casca contínua, uma chapa com uma
# dobra pequena ao longo da crista — a metade de fora inclinada para fora, a de dentro para dentro, como nas
# coberturas do Spica, do Altair e do Sirius de referência. (graus de fora, graus de dentro, altura da borda;
# onde a chapa é fina a dobra fica mais rasa). Os objetos com dobra usam um ângulo de aresta viva menor.
FOLD = (20.0, 14.0, 0.018)
FOLD_SHARP = 13.0
FOLDED_FRONT = ("shell", "drop")


def ray_radius(poly, a):
    """Distância do eixo da roda até o contorno `poly` (pontos (d, h): d para a frente, h para cima,
    em ordem de ângulo) na direção do ângulo a (rad)."""
    c, s = math.cos(a), math.sin(a)
    best = 0.0
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        dx, dy = x2 - x1, y2 - y1
        den = s * dx - c * dy
        if abs(den) < 1e-9:
            continue
        t = (dx * y1 - x1 * dy) / den
        u = (c * y1 - s * x1) / den
        if t > 0.0 and -1e-6 <= u <= 1.0 + 1e-6:
            best = max(best, t)
    return best


def arc_pts(a_from, a_to, th, step=8.0):
    """Pontos do contorno de fora de um arco de para-lama: do ângulo a_from ao a_to (graus), com a
    espessura th (número, ou função do ângulo) por cima do raio livre."""
    out = []
    count = max(int(round(abs(a_to - a_from) / step)), 1)
    for i in range(count + 1):
        a = a_from + (a_to - a_from) * i / count
        r = FENDER_CLEAR + _ev(th, a)
        out.append((r * math.cos(math.radians(a)), r * math.sin(math.radians(a))))
    return out


def ends(a, a0, a1, th, tip=0.014, ramp=16.0):
    """Espessura que afina nas duas pontas de um arco."""
    k = min(1.0, max(0.0, (a - a0) / ramp), max(0.0, (a1 - a) / ramp))
    return tip + (th - tip) * math.sin(k * math.pi * 0.5)


def fold_drop(th, half, deg, lip):
    """Quanto a borda de uma chapa dobrada fica abaixo da crista: a inclinação pedida, até onde a espessura deixa."""
    return max(min(math.tan(math.radians(deg)) * half, th - min(lip, th)), 0.0)


def fold_section(xa, xb, xc, ro, fold):
    """Seção em chapa dobrada (x, raio), de fora para dentro: a crista em xc, a metade de fora caindo para fora
    e a de dentro para dentro (fold = graus de fora, graus de dentro, altura da borda), e bordas curtas em pé."""
    deg_o, deg_i, lip = fold
    th = ro - FENDER_CLEAR
    r_o = ro - fold_drop(th, xb - xc, deg_o, lip)
    r_i = ro - fold_drop(th, xc - xa, deg_i, lip)
    pts = [(xb, FENDER_CLEAR), (xb, r_o), ((xb + xc) * 0.5, (r_o + ro) * 0.5), (xc, ro)]
    pts += [(xc + (xa - xc) * f, ro + (r_i - ro) * f) for f in (0.25, 0.5, 0.75, 1.0)]
    pts += [(xa, r_i - (r_i - FENDER_CLEAR) * f) for f in (1.0 / 3.0, 2.0 / 3.0, 1.0)]
    return pts


def fender_solid(axle, poly, a0, a1, x0, x1, e_out=5.0, e_in=3.0, k=0.5, step=4.0, n=10, min_th=0.012, tuck=None,
                 fold=None):
    """Para-lama: sólido em volta do eixo de uma roda (s = axle), do ângulo a0 ao a1 (graus; 0 = à
    frente, 90 = em cima, 180 = atrás). Por dentro é o arco de raio FENDER_CLEAR; por fora, o contorno
    `poly` visto de lado. Em cada ângulo a seção vai de x0 (dentro) a x1 (fora) — números ou funções
    de t (0..1 ao longo do arco) — com a parede de fora de expoente e_out (alto = parede em pé e topo
    chato) e a de dentro e_in; k é a posição da crista entre as duas. Com fold, a seção é uma chapa dobrada
    na crista (fold_section) em vez da superelipse. tuck = (d0, d1, x_dentro, x_fora):
    à frente da roda (de d0 a d1 metros à frente do eixo) a seção recolhe para dentro até ficar entre
    x_dentro e x_fora — é a ponta que encosta no flanco do sidepod."""
    rings = []
    count = max(int(round((a1 - a0) / step)), 2)
    for i in range(count + 1):
        t = i / count
        a = math.radians(a0 + (a1 - a0) * t)
        ro = max(ray_radius(poly, a), FENDER_CLEAR + min_th)
        xa, xb = _ev(x0, t), _ev(x1, t)
        xc = xa + (xb - xa) * _ev(k, t)
        ca, sa = math.cos(a), math.sin(a)
        if fold:
            sec = fold_section(xa, xb, xc, ro, fold)
        else:
            sec = []
            for j in range(n + 1):
                ph = math.pi * j / n
                c, sn = math.cos(ph), math.sin(ph)
                e = e_out if c > 0 else e_in
                sec.append((xc + ((xb - xc) if c > 0 else (xc - xa)) * _sgnpow(c, 2.0 / e),
                            FENDER_CLEAR + (ro - FENDER_CLEAR) * abs(sn) ** (2.0 / e)))
        pts = []
        for x, r in sec:
            if tuck and r * ca > tuck[0]:
                w = min(1.0, (r * ca - tuck[0]) / (tuck[1] - tuck[0]))
                w = w * w * (3.0 - 2.0 * w)
                f = (x - xa) / (xb - xa) if xb != xa else 0.0
                x += w * (tuck[2] + (tuck[3] - tuck[2]) * f - x)
            pts.append(P(x, axle + r * ca, WHEEL_RADIUS + r * sa))
        rings.append(pts)
    return skin(rings)


def paint_fender(top="Livery_Primary", wall=None, inner=None, line=None, n=10, wall_n=3):
    """Pintura de um `fender_solid`: parede de fora, topo, rampa de dentro, um friso na quina de
    fora e o avesso (a face do arco, do lado do pneu) em carbono."""
    wall = wall or top
    inner = inner or top

    def fn(c):
        if c.tag != "side":
            return wall
        i = int(c.u * (n + 1))
        if i >= n:
            return "Carbon"
        if line and i == wall_n:
            return line
        if i < wall_n:
            return wall
        return top if i < n - 2 else inner
    return fn


def face_plate(axle, a0, a1, r0, r1, x0, x1, step=6.0):
    """Calota: placa fina sobre a face de fora da roda (só nas traseiras, que não esterçam), do raio
    r0 ao r1, entre os ângulos a0 e a1."""
    rings = []
    count = max(int(round((a1 - a0) / step)), 2)
    for i in range(count + 1):
        t = i / count
        a = math.radians(a0 + (a1 - a0) * t)
        ca, sa = math.cos(a), math.sin(a)
        ra, rb = _ev(r0, t), _ev(r1, t)
        rings.append([P(x0, axle + ra * ca, WHEEL_RADIUS + ra * sa), P(x1, axle + ra * ca, WHEEL_RADIUS + ra * sa),
                      P(x1, axle + rb * ca, WHEEL_RADIUS + rb * sa), P(x0, axle + rb * ca, WHEEL_RADIUS + rb * sa)])
    return skin(rings)


def wheel_dish(variant, a0, a1, r_in=0.30, x_face=1.047, roll=0.034, fade=28.0, step=4.0):
    """Tampa da roda de trás fechada (Sirius, Altair): um anel liso sobre a face de fora da roda, do ângulo a0 ao a1,
    com a abertura do meio grande (raio r_in: o aro aparece por ela). As bordas não são marcadas: por fora o anel
    acaba na aresta da parede da cobertura (rear_cover_r), a borda da abertura é enrolada para dentro num quarto de
    círculo, em passos pequenos, e as pontas afinam até sumir."""
    c = REAR_COVER[variant]
    rings = []
    count = max(int(round((a1 - a0) / step)), 2)
    for i in range(count + 1):
        a = a0 + (a1 - a0) * i / count
        r_out = FENDER_CLEAR + 0.022
        if c["a0"] <= a <= c["a1"]:
            xb = _ev(c["x1"], (a - c["a0"]) / float(c["a1"] - c["a0"]))
            r_out = max(rear_cover_r(variant, a, xb), r_out)
        k = max(min(1.0, (a - a0) / fade, (a1 - a) / fade), 0.0)
        k = k * k * (3.0 - 2.0 * k)
        r_out = r_in + 0.014 + (r_out - r_in - 0.014) * k
        rho = min(roll, (r_out - r_in) * 0.8)
        prof = [(x_face, r_out)]
        for j in range(10):
            ph = math.radians(10.0 * j)
            prof.append((x_face - rho * (1.0 - math.cos(ph)), r_in + rho * (1.0 - math.sin(ph))))
        # (a volta por trás, do lado do pneu)
        prof += [(x_face - rho, r_in + 0.010), (x_face - 0.016, r_in + rho + 0.004), (x_face - 0.014, r_out)]
        ar = math.radians(a)
        rings.append([P(x, REAR_AXLE_S + r * math.cos(ar), WHEEL_RADIUS + r * math.sin(ar)) for x, r in prof])
    return skin(rings)


def paint_dish(c):
    return "Carbon" if (c.tag == "side" and c.u > 10.5 / 14.0) else "Livery_Primary"


def fender_check(name, mesh, axle_s, x_in, x_out):
    """Avisa se algum ponto da cobertura entra no caminho da roda (cilindro de raio FENDER_CLEAR em
    volta do eixo, na faixa de x que a roda ocupa — mais larga na dianteira, que esterça)."""
    worst, count = 9.0, 0
    for v in mesh[0]:
        x, s, z = abs(v.x), -v.y, v.z
        if x_in <= x <= x_out:
            r = math.hypot(s - axle_s, z - WHEEL_RADIUS)
            if r < FENDER_CLEAR - 0.004:
                count += 1
                worst = min(worst, r)
    if count:
        print("AVISO cobertura %s: %d pontos a menos de %.2f m do eixo (mínimo %.3f)" % (name, count, FENDER_CLEAR, worst))
    return count == 0


# O corpo da frente de cada kit — a cobertura da roda dianteira e o pontão da asa dianteira — é UMA
# superfície só, gerada de uma vez (`front_body`) e cortada em duas peças num plano que passa pelo eixo
# da roda: da ponta até o corte é da asa, do corte para trás é da cobertura. As duas metades usam o
# mesmo contorno, a mesma seção e a mesma pintura, então no corte não há degrau, fresta nem quebra na
# linha da pintura. O contorno (FRONT_LINE): o arco por cima da roda e, do ponto de tangência para a
# frente, uma reta h = c - m * d (h acima do eixo, d à frente dele, em metros) até a ponta; (c, m) e
# o comprimento (tip) vêm da lateral de cada carro de referência.
FRONT_LINE = {"vega": (0.497, 0.47), "sirius": (0.509, 0.58), "antares": (0.500, 0.50), "capella": (0.475, 0.39),
              "rigel": (0.514, 0.55)}
FRONT_BODY = {
    "vega": dict(tip=1.12, e=5.0, rear=[(-0.28, 0.40), (-0.46, 0.25), (-0.47, 0.19)], a1=152),
    "sirius": dict(tip=1.10, e=5.0, rear=[(-0.30, 0.39), (-0.46, 0.24), (-0.48, 0.08)], a1=168, wall=0.765),
    "antares": dict(tip=1.15, e=5.0, rear=[(-0.30, 0.38), (-0.50, 0.22), (-0.74, -0.27)], a1=204, tail=True),
    "capella": dict(tip=1.08, e=7.0, rear=[(-0.10, 0.455), (-0.55, 0.37), (-0.55, 0.26), (-0.47, 0.10)], a1=160),
    "rigel": dict(tip=0.90, e=7.0, rear=[(-0.28, 0.42), (-0.46, 0.26), (-0.48, 0.10)], a1=166),
}
BODY_A0, BODY_STEP = -33.0, 3.0
# A dobra também nos corpos da frente (pontão + cobertura), que não são redondos: nas referências eles são duas
# chapas — a de fora e a de dentro — que se encontram numa crista (bem marcada no Antares e no Sirius). No pontão,
# onde o corpo é alto, a dobra tem o ângulo cheio; por cima da roda, onde ele é fino, fica rasa.
# (graus de fora, graus de dentro, altura da borda)
FRONT_FOLD = {"antares": (30.0, 24.0, 0.018), "sirius": (16.0, 30.0, 0.018), "vega": (32.0, 10.0, 0.018),
              "capella": (30.0, 14.0, 0.018), "rigel": (32.0, 10.0, 0.018)}


def front_line_z(kit, s):
    """Altura (z) da linha comum do kit na posição s."""
    c, m = FRONT_LINE[kit]
    return WHEEL_RADIUS + c - m * (s - FRONT_AXLE_S)


def front_body_poly(kit):
    """Contorno lateral (d, h) do corpo da frente: a base rente ao chão, a ponta, a reta até o ponto
    de tangência, o arco por cima da roda e os pontos de trás, que são de cada kit."""
    c, m = FRONT_LINE[kit]
    tip = FRONT_BODY[kit]["tip"]
    top = c - m * tip
    radius = c / math.sqrt(1.0 + m * m)
    low = max(top - 0.08, -0.285)
    # (a barriga sobe até a ponta: quanto mais alta a ponta, mais comprido o chanfro — uma proa, não um bloco)
    pts = [(0.46, -0.300), (tip - max(0.03, 1.2 * (low + 0.300)), -0.300), (tip, low), (tip, top)]
    a = 90.0 - math.degrees(math.atan(m))
    while a < 89.0:
        pts.append((radius * math.cos(math.radians(a)), radius * math.sin(math.radians(a))))
        a += 8.0
    pts.append((0.0, radius))
    return pts + list(FRONT_BODY[kit]["rear"])


def front_body_split(kit):
    """Ângulo (em volta do eixo) do corte entre a asa e a cobertura: onde a linha passa 44,5 cm à
    frente do eixo, que é até onde a roda esterçada chega."""
    c, m = FRONT_LINE[kit]
    ang = math.degrees(math.atan2(c - m * 0.445, 0.445))
    return BODY_A0 + BODY_STEP * round((ang - BODY_A0) / BODY_STEP)


def front_body(kit, part):
    """Metade do corpo da frente: part = "wing" (da ponta até o corte) ou "cover" (do corte para trás)."""
    p = FRONT_BODY[kit]
    poly, cut = front_body_poly(kit), front_body_split(kit)
    x_in, x_out = 0.660, 1.005
    wall = p.get("wall")
    tuck = (0.62, p["tip"], 0.80 if not wall else 0.86, 0.95)   # a ponta estreita em planta
    if part == "wing":
        return fender_solid(FRONT_AXLE_S, poly, BODY_A0, cut, wall or x_in, x_out, e_out=p["e"], e_in=p["e"], step=BODY_STEP, tuck=tuck,
                            fold=FRONT_FOLD.get(kit))
    tail = (lambda t: max(0.0, (t - 0.75) / 0.25)) if p.get("tail") else (lambda t: 0.0)
    if wall:
        # (à frente a cobertura tem a largura da parede da asa, do lado de fora, e abre para trás)
        x0 = lambda t: x_in + (wall - x_in) * max(0.0, 1.0 - t / 0.22) ** 1.5
    else:
        x0 = lambda t: x_in + 0.07 * tail(t)
    return fender_solid(FRONT_AXLE_S, poly, cut, p["a1"], x0, lambda t: x_out - 0.06 * tail(t), e_out=p["e"], e_in=p["e"], tuck=tuck,
                        fold=FRONT_FOLD.get(kit))


def paint_front_body(kit):
    if kit == "capella":
        # (na referência o dorso do pontão do Capella é escuro; a chapa de fora, na cor do carro)
        return paint_fender(top="Livery_Secondary", wall="Livery_Primary", line="Livery_Accent")
    return paint_fender(top="Livery_Primary", wall="Livery_Primary", line="Livery_Accent")


def front_belt(b, top_s, top_z, x=0.84, mat=("Carbon", "Livery_Primary"), edge="Livery_Accent", th=0.034):
    """Braço da linha de cintura: sai de trás do para-lama dianteiro e volta, para dentro, até o flanco
    do monocoque logo atrás da roda (a linha que depois segue pelo sidepod)."""
    b.add(fin([F((x + 0.04, top_s, top_z), (x - 0.06, top_s - 0.13, top_z - 0.055), th),
               F((0.560, 1.300, 0.635), (0.500, 1.170, 0.605), th * 0.9),
               F((0.310, 1.125, 0.608), (0.290, 1.020, 0.598), th * 0.4)], sub=3),
          paint_fin(mat[0], mat[1], edge=edge), mirror=True)


def front_bridge(b, x0=0.66, s_c=FRONT_AXLE_S, chord=0.26, th=0.032, z=0.793, mat=("Carbon", "Livery_Primary"),
                 edge="Livery_Accent"):
    """Ponte em gaivota: sai do lado de dentro do para-lama dianteiro, por cima do pneu, e desce para
    dentro até o ombro do bico, logo acima do braço da roda (com um bico de kit, os dois formam um
    ombro só). Enquanto está sobre a roda fica acima de z 0,775 (o pneu sobe até 0,755)."""
    h = chord * 0.5
    b.add(fin([F((0.10, 1.93, 0.455), (0.12, 1.63, 0.545), th * 0.9),
               F((0.38, s_c * 0.5 + 0.89 + h * 0.9, 0.700), (0.38, s_c * 0.5 + 0.89 - h * 1.1, 0.705), th),
               F((0.56, s_c + h, z), (0.56, s_c - h, z), th),
               F((x0 + 0.08, s_c + h, z + 0.004), (x0 + 0.08, s_c - h, z + 0.004), th)], sub=3),
          paint_fin(mat[0], mat[1], edge=edge), mirror=True)


def cover_bridge(b, poly, xa, xb, a0, a1, root_le, root_te, x_rise, lift, th, x_end, edge=None, rows=14, cols=8):
    """Faixa de lataria do ombro do bico até uma cobertura dianteira dobrada: uma casca que nasce numa linha junto
    do bico (root_le na frente, root_te atrás), fica na altura dela até x_rise e dali sobe em S; sobre a roda (de x
    0,56 para fora) acompanha o arco da cobertura entre os ângulos a0 e a1, `lift` acima da borda de dentro dela, e
    entra no painel de dentro da cobertura sem degrau (o painel sobe até ela). A face de baixo fica fora do raio
    livre do pneu."""
    xc = (xa + xb) * 0.5

    def arc(u):
        a = math.radians(a0 + (a1 - a0) * u)
        ro = max(ray_radius(poly, a), FENDER_CLEAR + 0.012)
        r = ro - fold_drop(ro - FENDER_CLEAR, xc - xa, FOLD[1], FOLD[2]) + lift
        return FRONT_AXLE_S + r * math.cos(a), WHEEL_RADIUS + r * math.sin(a)

    x0 = root_le[0]
    xs = [x0 + (0.56 - x0) * k / float(rows) for k in range(rows + 1)] + [xa, x_end]
    grid = []
    for x in xs:
        w = min(max((x - x_rise) / (0.56 - x_rise), 0.0), 1.0)
        w = w * w * (3.0 - 2.0 * w)
        row = []
        for j in range(cols + 1):
            u = j / float(cols)
            sa, za = arc(u)
            sn = root_le[1] + (root_te[1] - root_le[1]) * u
            zn = root_le[2] + (root_te[2] - root_le[2]) * u
            row.append((x, sn + (sa - sn) * w, zn + (za - zn) * w))
        grid.append(row)
    b.add(shell(grid, th, toward=(0.60, FRONT_AXLE_S, WHEEL_RADIUS)),
          lambda c: edge if (edge and c.tag == "edge") else "Livery_Primary", mirror=True)


def front_arm(b, s0=2.21, z0=0.625, x0=0.68, mat=("Carbon", "Livery_Primary"), edge="Livery_Accent"):
    """Braço fino da ponta da frente do para-lama dianteiro até o flanco do bico (fica à frente do
    pneu, fora do raio dele)."""
    b.add(fin([F((x0, s0, z0), (x0, s0 - 0.075, z0 + 0.012), 0.024),
               F((0.53, s0 + 0.02, z0 - 0.02), (0.53, s0 - 0.06, z0 - 0.012), 0.022),
               F((0.16, s0 + 0.07, z0 - 0.21), (0.16, s0 - 0.03, z0 - 0.21), 0.010)], sub=3),
          paint_fin(mat[0], mat[1], edge=edge), mirror=True)


def rear_deck(b, z_out=0.775, x_out=0.556, s0=-1.44, s1=-2.12, mat=("Carbon", "Livery_Primary"), edge=None, th=0.030):
    """Convés que liga o para-lama traseiro à cobertura do motor (por cima da suspensão)."""
    b.add(fin([F((0.170, s0 + 0.06, 0.500), (0.150, s1 + 0.08, 0.420), th),
               F((0.380, s0 + 0.02, 0.500 + (z_out - 0.50) * 0.62), (0.380, s1 + 0.03, 0.430 + (z_out - 0.50) * 0.62), th),
               F((x_out, s0, z_out), (x_out, s1, z_out - 0.040), th)], sub=3),
          paint_fin(mat[0], mat[1], edge=edge), mirror=True)


# --- A traseira de cada kit ------------------------------------------------------------------------
# Medido na lateral de cada carro de referência (escala pelo raio do pneu, a partir do eixo de trás): o alto da
# cobertura fica de 6 a 25 cm acima do pneu, e do alto/trás dela nasce uma CAUDA — a placa, o braço ou a lâmina
# lateral da asa — que sobe para trás até a ponta da asa, 1,3 m atrás do eixo. No Speedoru a cauda é gerada a
# partir da superfície da própria cobertura (`rear_tail`): começa rente a ela, com a mesma parede de fora, a mesma
# pintura e o mesmo friso, e é da peça da asa traseira; a cobertura (`REAR_COVER`) é da peça fender_rear.
# Contornos (d, h): d à frente do eixo, h acima dele (o eixo fica a 0,36 m do chão).
def _dome(base, bump, a0, a1, ramp=14):
    return lambda a: ends(a, a0, a1, base + bump * math.exp(-((a - 95.0) / 45.0) ** 2), ramp=ramp)


REAR_COVER = {
    # Vega: painel de quarto traseiro anguloso, de face plana, com a ponta avançando pela lateral
    "petals": dict(poly=[(0.420, -0.250), (1.150, -0.110), (0.400, 0.560), (0.000, 0.595), (-0.330, 0.560), (-0.640, 0.380),
                         (-0.560, 0.100)],
                   a0=-26, a1=166, x0=0.570, x1=1.010, e_out=7.0, e_in=3.0, k=0.62, tuck=(0.42, 1.15, 0.47, 0.70),
                   paint=dict(wall="Livery_Secondary", line="Livery_Accent")),
    # Sirius: meia cúpula redonda
    "sirius": dict(poly=[(0.950, -0.020), (0.950, 0.120)] + arc_pts(20, 196, _dome(0.075, 0.125, -40, 196)),
                   a0=-1, a1=196, x0=0.560, x1=1.045, e_out=2.4, e_in=2.4, k=0.5, tuck=(0.42, 0.95, 0.48, 0.74),
                   fold=FOLD, paint=dict(line=None)),
    # Altair: tambor
    "shell": dict(poly=[(0.900, -0.060), (0.900, 0.060)] + arc_pts(16, 208, _dome(0.065, 0.125, -40, 208)),
                  a0=-3.5, a1=208, x0=0.560, x1=1.045, e_out=2.2, e_in=2.2, k=0.5, tuck=(0.42, 0.90, 0.48, 0.74),
                  fold=FOLD, paint=dict(line=None)),
    # Spica: faixa que abraça o pneu, com a saia pontuda atrás
    "drop": dict(poly=(arc_pts(-40, -4, lambda a: ends(a, -40, 400, 0.050, ramp=14)) + [(0.860, 0.060), (0.860, 0.150)]
                       + arc_pts(30, 170, lambda a: 0.070 + 0.040 * math.exp(-((a - 95.0) / 40.0) ** 2))
                       + [(-0.600, -0.100), (-0.750, -0.300), (-0.300, -0.300)]),
                 a0=-40, a1=222, x0=lambda t: 0.570 + 0.04 * max(0.0, (t - 0.8) / 0.2),
                 x1=lambda t: 1.010 - 0.03 * max(0.0, (t - 0.8) / 0.2), e_out=3.2, e_in=2.6, k=0.5,
                 tuck=(0.42, 0.86, 0.48, 0.72), fold=FOLD, paint=dict(line=None)),
    # Antares: fita estreita
    "ribbon": dict(poly=[(1.000, -0.240), (1.000, -0.170)] + arc_pts(8, 178, lambda a: ends(a, -30, 178, 0.040 + 0.070 * math.exp(-((a - 95.0) / 40.0) ** 2), ramp=18)),
                   a0=-12, a1=178, x0=0.640, x1=0.990, e_out=3.0, e_in=3.0, k=0.5, tuck=(0.42, 1.00, 0.50, 0.64),
                   fold=FOLD, paint=dict(wall="Livery_Primary", line=None)),
    # Capella: painel de borda curva, com a placa de trás descendo até a altura do eixo
    "wave": dict(poly=[(0.400, -0.265), (1.150, -0.250), (0.640, 0.230), (0.220, 0.470), (-0.100, 0.510), (-0.500, 0.450),
                       (-0.640, 0.280), (-0.620, 0.040), (-0.470, -0.030)],
                 a0=-30, a1=182, x0=0.570, x1=1.010, e_out=7.0, e_in=3.5, k=0.6, tuck=(0.42, 1.15, 0.47, 0.70),
                 paint=dict(wall="Livery_Primary", line="Livery_Accent")),
    # Rigel: para-lama grande de faces planas, com uma seta apontada para trás na altura do eixo
    "rigel": dict(poly=[(0.500, -0.300), (1.100, -0.285), (0.800, -0.020), (0.660, 0.240), (0.400, 0.450), (0.000, 0.520),
                        (-0.360, 0.470), (-0.800, 0.140), (-0.660, -0.020), (-0.500, -0.050)],
                  a0=-30, a1=184, x0=0.565, x1=1.030, e_out=7.0, e_in=5.0, k=0.5, tuck=(0.42, 1.10, 0.47, 0.70),
                  paint=dict(wall="Livery_Primary", line="Livery_Accent", inner="Livery_Secondary")),
    # Polaris: arco fino e escuro rente ao pneu
    "polaris": dict(poly=[(0.900, -0.060), (0.900, 0.020)] + arc_pts(14, 172, lambda a: ends(a, -30, 172, 0.040, ramp=16)),
                    a0=2, a1=172, x0=0.600, x1=1.000, e_out=3.0, e_in=3.0, k=0.5, tuck=(0.42, 0.90, 0.50, 0.68),
                    fold=FOLD, paint=dict(top="Carbon", wall="Livery_Primary", line=None)),
}
# A cauda de cada asa traseira de kit: de que cobertura nasce (cover), em que ângulo em volta do eixo ela deixa
# a cobertura (a_s), os pontos da borda de cima (edge), a ponta (tip) e o lado de dentro (xin; o de fora é a
# parede da cobertura). A borda de baixo é o raio que vai do eixo à ponta.
REAR_TAIL = {
    "lowdf": dict(cover="petals", a_s=118, edge=[(-0.520, 0.665)], tip=(-1.300, 0.775), xin=0.945, e_out=7.0, e_in=4.0),
    "dragon": dict(cover="sirius", a_s=104, edge=[(-0.800, 0.615)], tip=(-1.320, 0.655), xin=0.965, e_out=5.0, e_in=3.0),
    "omega": dict(cover="shell", a_s=120, edge=[(-0.620, 0.660), (-1.000, 0.720)], tip=(-1.320, 0.630), xin=0.900, e_out=2.6,
                  e_in=2.6),
    "highdf": dict(cover="drop", a_s=118, edge=[(-0.500, 0.660), (-0.950, 0.730)], tip=(-1.320, 0.660), xin=0.955, e_out=4.0,
                   e_in=3.0),
    "twin": dict(cover="ribbon", a_s=120, edge=[(-0.420, 0.620), (-0.800, 0.760)], tip=(-1.220, 0.740), xin=0.930, e_out=4.0,
                 e_in=3.0),
    "blade": dict(cover="wave", a_s=122, edge=[(-0.600, 0.595), (-1.000, 0.690)], tip=(-1.300, 0.720), xin=0.950, e_out=7.0,
                  e_in=3.5),
    "phoenix": dict(cover="rigel", a_s=110, edge=[(-0.600, 0.555)], tip=(-1.320, 0.630), xin=0.945, e_out=7.0, e_in=4.0),
    "butterfly": dict(cover="polaris", a_s=125, edge=[(-0.600, 0.560)], tip=(-1.100, 0.740), xin=0.930, e_out=4.0, e_in=3.0),
}


def rear_cover_solid(variant):
    c = REAR_COVER[variant]
    return fender_solid(REAR_AXLE_S, c["poly"], c["a0"], c["a1"], c["x0"], c["x1"], e_out=c["e_out"], e_in=c["e_in"],
                        k=c["k"], tuck=c["tuck"], fold=c.get("fold"))


def rear_cover_paint(variant):
    return paint_fender(**REAR_COVER[variant]["paint"])


def rear_cover_r(variant, a_deg, x):
    """Raio (a partir do eixo) da superfície da cobertura no ângulo a_deg, na posição lateral x (entre a crista e
    a parede de fora): a mesma conta da seção de `fender_solid`."""
    c = REAR_COVER[variant]
    t = (a_deg - c["a0"]) / float(c["a1"] - c["a0"])
    ro = max(ray_radius(c["poly"], math.radians(a_deg)), FENDER_CLEAR + 0.012)
    xa, xb = _ev(c["x0"], t), _ev(c["x1"], t)
    xc = xa + (xb - xa) * c["k"]
    if c.get("fold"):
        return ro - fold_drop(ro - FENDER_CLEAR, xb - xc, c["fold"][0], c["fold"][2]) * min(max((x - xc) / (xb - xc), 0.0), 1.0)
    if x <= xc:
        return ro
    cc = min(((x - xc) / (xb - xc)) ** (c["e_out"] / 2.0), 1.0)
    return FENDER_CLEAR + (ro - FENDER_CLEAR) * math.sqrt(max(1.0 - cc * cc, 0.0)) ** (2.0 / c["e_out"])


def rear_tail_parts(wing):
    """(contorno, ângulo final, lado de dentro, lado de fora) da cauda de uma asa traseira de kit."""
    t = REAR_TAIL[wing]
    c = REAR_COVER[t["cover"]]
    tt = (t["a_s"] - c["a0"]) / float(c["a1"] - c["a0"])
    xo = _ev(c["x1"], tt) + 0.003          # (3 mm por fora da parede da cobertura: as duas não disputam a mesma face)
    xin = t["xin"]
    r_s = rear_cover_r(t["cover"], t["a_s"], (xin + xo) * 0.5)
    a = math.radians(t["a_s"])
    poly = [(r_s * math.cos(a), r_s * math.sin(a))] + list(t["edge"]) + [t["tip"], (0.0, 0.0)]
    return poly, math.degrees(math.atan2(t["tip"][1], t["tip"][0])), xin, xo


def rear_tail(wing):
    """Cauda da cobertura da roda de trás, que é da asa: um `fender_solid` do ângulo em que deixa a cobertura até a
    ponta. O primeiro anel fica rente à superfície da cobertura; a borda de baixo é o raio do eixo até a ponta."""
    t = REAR_TAIL[wing]
    poly, a_t, xin, xo = rear_tail_parts(wing)
    return fender_solid(REAR_AXLE_S, poly, t["a_s"], a_t, xin, xo, e_out=t["e_out"], e_in=t["e_in"], k=0.5, step=3.0)


def rear_tail_span(wing, s):
    """(z de baixo, z de cima) da cauda na posição s — para pousar nela os planos e as lâminas da asa."""
    poly, a_t, _xin, _xo = rear_tail_parts(wing)
    d = s - REAR_AXLE_S
    low = WHEEL_RADIUS + abs(d) * math.tan(math.radians(180.0 - a_t))
    top = None
    for (d0, h0), (d1, h1) in zip(poly[:-1], poly[1:-1]):
        if d0 >= d >= d1:
            top = WHEEL_RADIUS + h0 + (h1 - h0) * (d0 - d) / ((d0 - d1) or 1.0)
    return low, top


def fender_add(b, name, mesh, paint, axle, x_in, x_out):
    b.add(mesh, paint, mirror=True)


def build_fender_front_future(col, variant):
    b = Builder("FenderFront_" + variant)
    A = FRONT_AXLE_S
    X0, X1 = 0.660, 1.005
    name = "dianteira " + variant

    def add(mesh, paint):
        fender_add(b, name, mesh, paint, A, 0.56, 1.10)

    # Onde cada cobertura começa e termina foi medido na lateral do carro de referência, na escala do
    # pneu (contornos em metros a partir do eixo: d para a frente, h para cima). O ponto da frente de
    # cada cobertura dos kits com pontão é a metade de trás do corpo da frente (front_body).
    if variant == "petals":
        # Vega: cobre o alto da roda, da linha do escudo da asa (à frente) até a cintura (atrás)
        add(front_body("vega", "cover"), paint_front_body("vega"))
        front_bridge(b, chord=0.22, th=0.028)
    elif variant == "sirius":
        # Sirius: para-lama cheio, na cor do carro, do topo da parede da asa (à frente) até atrás do eixo
        add(front_body("sirius", "cover"), paint_front_body("sirius"))
        front_bridge(b, chord=0.28, mat=("Livery_Secondary", "Livery_Primary"))
    elif variant == "shell":
        # Altair: bulbo — a casca gorda abraça a roda quase inteira, da frente (perto do chão) até atrás
        # (perto do chão), mais grossa na frente, com dois faróis redondos na face da frente. A asa do
        # kit fica toda por baixo dela
        th = lambda a: ends(a, -32, 205, 0.050 + 0.085 * math.exp(-((a - 20.0) / 50.0) ** 2), ramp=16)
        poly = arc_pts(-32, 205, th)
        add(fender_solid(A, poly, -32, 205, 0.645, 1.020, e_out=2.2, e_in=2.2, fold=FOLD),
            paint_fender(line=None))
        for ang in (10.0, -3.0):
            r = FENDER_CLEAR + th(ang) - 0.004
            b.add(lathe_s([(0.0, 0.0), (0.0, 0.036), (0.014, 0.032), (0.020, 0.0)], 0.800, A + r * math.cos(math.radians(ang)),
                          WHEEL_RADIUS + r * math.sin(math.radians(ang)), segments=14), "Screen", mirror=True)
        cover_bridge(b, poly, 0.645, 1.020, 72, 108, (0.12, 2.00, 0.470), (0.12, 1.76, 0.535), x_rise=0.36, lift=0.024,
                     th=0.036, x_end=0.84)
    elif variant == "drop":
        # Spica: uma faixa que abraça o pneu quase inteiro — começa na frente dele, perto do chão, passa
        # por cima (mais grossa no alto, onde chega a ponte) e segue por trás até o limite de baixo do carro,
        # acabando numa saia pontuda rente ao chão. A face da roda fica à mostra; a asa do kit sai de baixo dela
        th = lambda a: ends(a, -40, 400, 0.050 + 0.060 * math.exp(-((a - 100.0) / 40.0) ** 2), ramp=14)
        poly = arc_pts(-40, 170, th) + [(-0.600, -0.100), (-0.700, -0.300), (-0.300, -0.300)]
        add(fender_solid(A, poly, -40, 222, lambda t: 0.660 + 0.04 * max(0.0, (t - 0.8) / 0.2),
                         lambda t: 1.005 - 0.03 * max(0.0, (t - 0.8) / 0.2), e_out=3.2, e_in=2.6, fold=FOLD),
            paint_fender(line=None))
        cover_bridge(b, poly, 0.660, 1.005, 66, 114, (0.11, 1.99, 0.445), (0.12, 1.60, 0.550), x_rise=0.14, lift=0.022,
                     th=0.046, x_end=0.79, edge="Livery_Secondary")
    elif variant == "ribbon":
        # Antares: o corpo cobre a frente e o alto da roda (da linha do pontão, à frente) e desce por trás
        # numa fita até o chão; do alto sai outra fita, para dentro, até a moldura do cockpit
        add(front_body("antares", "cover"), paint_front_body("antares"))
        b.add(fin([F((0.900, A - 0.14, 0.796), (0.780, A - 0.31, 0.770), 0.028),
                   F((0.640, 1.250, 0.790), (0.560, 1.130, 0.770), 0.026),
                   F((0.440, 0.960, 0.672), (0.400, 0.860, 0.668), 0.012)], sub=3),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
    elif variant == "wave":
        # Capella: placa em cunha rente ao pneu — o topo é uma linha reta que sobe da ponta do pontão
        # até logo atrás do eixo e cai num degrau para a cintura; friso na quina
        add(front_body("capella", "cover"), paint_front_body("capella"))
        front_bridge(b, s_c=A - 0.10, chord=0.26, th=0.032)
    elif variant == "rigel":
        # Rigel: para-lama de faces planas rente ao pneu; a linha de cima continua, à frente, no dorso
        # do pontão da asa
        add(front_body("rigel", "cover"), paint_front_body("rigel"))
        front_bridge(b, chord=0.30, th=0.040)
    else:  # polaris
        # Polaris: a roda da frente fica à mostra — só uma saia triangular baixa atrás dela, rente ao
        # chão, presa ao chassi por um braço escuro
        poly = [(-0.44, -0.04), (-0.60, -0.13), (-0.86, -0.295), (-0.40, -0.295)]
        add(fender_solid(A, poly, 187, 214, 0.720, 0.965, e_out=1.8, e_in=1.8, step=3.0),
            paint_fender(line="Livery_Accent", wall_n=1))
        b.add(fin([F((0.22, 1.36, 0.170), (0.22, 1.20, 0.170), 0.016), F((0.74, 1.39, 0.110), (0.74, 1.17, 0.110), 0.020)]),
              paint_fin("Carbon"), mirror=True)
    fender_check(name, (b.verts,), A, 0.56, 1.10)
    return [b.build(col, smooth_angle=FOLD_SHARP if variant in FOLDED_FRONT else 40.0)]


def build_fender_rear_future(col, variant):
    b = Builder("FenderRear_" + variant)
    A = REAR_AXLE_S
    name = "traseira " + variant
    b.add(rear_cover_solid(variant), rear_cover_paint(variant), mirror=True)
    if variant == "petals":
        rear_deck(b, z_out=0.775)
    elif variant == "sirius":
        # a roda fechada: um anel liso sobre a metade de cima da face de fora da roda, de bordas suaves, com a
        # abertura do meio grande (o aro aparece por ela)
        b.add(wheel_dish("sirius", -1.0, 196.0), paint_dish, mirror=True)
        rear_deck(b, z_out=0.775)
    elif variant == "shell":
        # a roda fechada: um anel liso em volta da face de fora da roda (aberto embaixo, onde a base do pneu aparece),
        # de bordas suaves, com a abertura do meio grande (o aro aparece por ela)
        b.add(wheel_dish("shell", -50.0, 230.0), paint_dish, mirror=True)
        rear_deck(b, z_out=0.775)
    elif variant == "drop":
        rear_deck(b, z_out=0.775)
    elif variant == "ribbon":
        # uma lasca na cor 3 saindo para trás, por baixo da cauda da asa, e uma ponte fina até a cobertura do motor
        b.add(fin([F((0.930, A - 0.36, 0.560), (0.930, A - 0.62, 0.360), 0.030),
                   F((0.955, A - 0.60, 0.640), (0.955, A - 0.74, 0.520), 0.012),
                   F((0.960, A - 0.80, 0.690), (0.960, A - 0.86, 0.650), 0.004)]),
              paint_fin("Livery_Accent"), mirror=True)
        b.add(fin([F((0.170, -1.50, 0.500), (0.150, -1.76, 0.470), 0.026), F((0.650, -1.60, 0.790), (0.650, -1.82, 0.780), 0.022)],
                  sub=2), paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
    elif variant == "wave":
        rear_deck(b, z_out=0.775, edge="Livery_Accent")
    elif variant == "rigel":
        rear_deck(b, z_out=0.775, th=0.040)
    else:  # polaris
        # um espigão vermelho apontado para trás, por baixo da cauda da asa, e uma ponte fina até a cobertura do motor
        b.add(fin([F((0.900, A - 0.40, 0.560), (0.900, A - 0.58, 0.420), 0.030),
                   F((0.920, A - 0.70, 0.600), (0.920, A - 0.82, 0.500), 0.012),
                   F((0.925, A - 0.96, 0.620), (0.925, A - 1.00, 0.590), 0.004)]),
              paint_fin("Livery_Primary", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        b.add(fin([F((0.170, -1.50, 0.500), (0.150, -1.76, 0.470), 0.026), F((0.610, -1.60, 0.790), (0.610, -1.82, 0.780), 0.022)],
                  sub=2), paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
    fender_check(name, (b.verts,), A, 0.575, 1.0)
    return [b.build(col, smooth_angle=FOLD_SHARP if REAR_COVER[variant].get("fold") else 40.0)]

# --- Braços das rodas e ancas (no lugar da suspensão de arame) --------------------------
# Nos carros de referência as rodas não ficam presas por arames: o corpo abre em braços e ombros
# até elas. Aqui, todo bico de kit traz os braços dianteiros e toda cobertura do motor de kit traz
# os braços traseiros e as ancas (um convés largo, da espinha até a roda de trás). A suspensão do
# carro base continua onde está (é dela o dano de suspensão): cada braço é uma carenagem montada em
# volta dos arames, com eles por dentro.
STEER_MAX = 0.36  # rad: o esterço máximo padrão do carro (só abaixo de 18 km/h; o acerto deixa subir a 0,45)
SUSP_FRONT = dict(upper=((0.17, 1.98, 0.45), (0.19, 1.55, 0.50), (0.70, 1.80, 0.50)),
                  lower=((0.16, 2.10, 0.25), (0.17, 1.45, 0.24), (0.73, 1.80, 0.20)),
                  push=((0.20, 1.78, 0.52), (0.70, 1.83, 0.22)),
                  track=((0.18, 1.70, 0.36), (0.70, 1.68, 0.33)))
SUSP_REAR = dict(upper=((0.14, -1.55, 0.52), (0.14, -2.05, 0.50), (0.66, -1.80, 0.55)),
                 lower=((0.13, -1.45, 0.18), (0.12, -2.10, 0.20), (0.68, -1.80, 0.16)),
                 pull=((0.15, -1.75, 0.20), (0.66, -1.78, 0.50)),
                 toe=((0.12, -2.00, 0.30), (0.66, -2.00, 0.30)))


def in_wheel(x, s, z, front):
    """O ponto (x, s, z de carro) está no volume que a roda ocupa? Conta o esterço (só na dianteira)
    e a subida da suspensão. O miolo da roda, do lado de dentro, é oco (é onde chegam os braços)."""
    half = (FRONT_TYRE_WIDTH if front else REAR_TYRE_WIDTH) * 0.5
    ax = abs(x) - (FRONT_HALF_TRACK if front else REAR_HALF_TRACK)
    d = s - (FRONT_AXLE_S if front else REAR_AXLE_S)
    if ax < -half - 0.42 or abs(d) > 0.46:
        return False
    angles = [STEER_MAX * k / 6.0 for k in range(-6, 7)] if front else [0.0]
    for th in angles:
        c, sn = math.cos(th), math.sin(th)
        lat = ax * c + d * sn
        if abs(lat) > half:
            continue
        lon = d * c - ax * sn
        for lift in (0.0, 0.035):
            r = math.hypot(lon, z - WHEEL_RADIUS - lift)
            if r <= 0.365 and (r >= 0.205 or lat > -0.06):
                return True
    return False


def wheel_check(name, verts, front):
    """Avisa se a peça (vértices em coordenadas do Blender) entra no volume de uma roda."""
    count = sum(1 for v in verts if in_wheel(v.x, -v.y, v.z, front))
    if count:
        print("AVISO %s: %d pontos dentro da roda %s" % (name, count, "dianteira" if front else "traseira"))
    return count == 0


def _at(p, q, x):
    t = (x - p[0]) / (q[0] - p[0])
    return (x, p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t)


def arm_blade(tri, tip_x, th=(0.055, 0.034), lead=0.0, trail=0.0, paddle=0.0, mid_x=0.555):
    """Estações de uma lâmina que envolve um triângulo de suspensão (dois arames que saem do chassi
    e chegam juntos ao cubo): os arames ficam na parte grossa do perfil, de ponta a ponta. lead e
    trail esticam a raiz para a frente e para trás (asa em delta); paddle > 0 mantém a lâmina larga
    (meia corda = paddle) até mid_x, perto da roda, em vez de afinar em triângulo — é o que dá corpo
    de carroceria ao braço. De mid_x até a ponta ela afina para caber ao lado do pneu esterçado."""
    a, c, out = tri
    chord = (a[1] - c[1]) / 0.66
    pa, pc = _at(a, out, tip_x), _at(c, out, tip_x)
    st = [F((a[0] - 0.03, a[1] + 0.14 * chord + lead, a[2]), (c[0] - 0.03, c[1] - 0.20 * chord - trail, c[2]), th[0])]
    if paddle > 0.0:
        ma, mc = _at(a, out, mid_x), _at(c, out, mid_x)
        mid = (ma[1] + mc[1]) * 0.5
        st.append(F((mid_x, max(ma[1] + 0.05, mid + paddle), ma[2]), (mid_x, min(mc[1] - 0.06, mid - paddle * 1.1), mc[2]),
                    th[1] + (th[0] - th[1]) * 0.45))
    st.append(F((tip_x, pa[1] + 0.045, pa[2]), (tip_x, pc[1] - 0.050, pc[2]), th[1]))
    return st


def rod_fin(rod_pts, tip_x, half=0.05, th=0.030):
    """Estações de uma lâmina fina em volta de um arame só (tirante, barra de direção)."""
    p, q = rod_pts
    e = _at(p, q, tip_x)
    return [F((p[0] - 0.03, p[1] + half, p[2]), (p[0] - 0.03, p[1] - half * 1.2, p[2]), th),
            F((e[0], e[1] + half * 0.8, e[2]), (e[0], e[1] - half, e[2]), th * 0.8)]


# Estilo dos braços dianteiros de cada bico: (avanço da raiz, recuo da raiz, espessuras, face de
# baixo, face de cima, bordo de ataque, bordo de fuga, cor dos tirantes, espessura de baixo, meia
# corda da pá em cima e embaixo)
ARM_STYLE = {
    "pointed": (0.10, 0.02, (0.060, 0.034), "Livery_Secondary", "Livery_Primary", None, "Livery_Accent", "Carbon", (0.050, 0.034), (0.22, 0.16)),
    "hammer": (0.00, 0.00, (0.056, 0.034), "Livery_Secondary", "Livery_Primary", "Screen", None, "Carbon", (0.050, 0.034), (0.14, 0.12)),
    "duckbill": (0.02, 0.02, (0.090, 0.050), "Livery_Primary", "Livery_Primary", None, "Livery_Accent", "Carbon", (0.066, 0.042), (0.20, 0.15)),
    "drill": (0.04, 0.00, (0.056, 0.032), "Livery_Primary", "Livery_Primary", "Livery_Accent", None, "Livery_Primary", (0.046, 0.032), (0.13, 0.11)),
    "tusks": (0.00, 0.06, (0.050, 0.030), "Livery_Accent", "Livery_Primary", None, "Livery_Accent", "Carbon", (0.046, 0.032), (0.15, 0.12)),
    "dragon_snout": (0.06, 0.00, (0.056, 0.034), "Carbon", "Livery_Secondary", "Livery_Accent", "Livery_Accent", "Livery_Secondary", (0.050, 0.034), (0.20, 0.15)),
    "shark": (0.08, 0.04, (0.080, 0.046), "Carbon", "Livery_Primary", None, None, "Carbon", (0.060, 0.040), (0.22, 0.17)),
    "polaris": (0.00, 0.00, (0.052, 0.034), "Carbon", "Carbon", "Livery_Primary", "Livery_Primary", "Carbon", (0.050, 0.034), (0.12, 0.11)),
    "lance": (0.04, 0.00, (0.054, 0.032), "Livery_Secondary", "Livery_Primary", "Livery_Accent", None, "Carbon", (0.048, 0.032), (0.15, 0.12)),
}
FRONT_TIP_X = 0.630  # até onde os braços vão: daí até o cubo o pneu esterçado passa (ver in_wheel)


def front_arms(b, variant):
    """Braços dianteiros de um bico de kit: uma lâmina em volta do triângulo de cima (na cor do carro),
    outra em volta do de baixo (escura), o tirante e a barra de direção carenados, e os detalhes do kit."""
    lead, trail, th, under, over, edge, tr, strut, th_low, pad = ARM_STYLE[variant]
    f = SUSP_FRONT
    b.add(fin(arm_blade(f["upper"], FRONT_TIP_X, th, lead, trail, paddle=pad[0])), paint_fin(under, over, edge=edge, trail=tr), mirror=True)
    b.add(fin(arm_blade(f["lower"], 0.615, th_low, paddle=pad[1])), paint_fin("Carbon", "Carbon", edge=tr or edge), mirror=True)
    b.add(fin(rod_fin(f["push"], 0.660, half=0.045, th=0.034)), paint_fin(strut), mirror=True)
    wide = variant == "dragon_snout"
    b.add(fin(rod_fin(f["track"], 0.590 if wide else 0.600, half=0.075 if wide else 0.045, th=0.036 if wide else 0.030)),
          paint_fin(strut, strut, edge="Livery_Accent" if wide else None), mirror=True)
    if variant == "pointed":
        # Vega: uma dobra de origami por cima do braço, do ombro do bico para fora
        b.add(fin([F((0.13, 2.02, 0.500), (0.14, 1.60, 0.560), 0.022), F((0.50, 1.90, 0.640), (0.50, 1.73, 0.655), 0.014)]),
              paint_fin("Livery_Primary", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        b.add(strip([(0.22, 2.085, 0.492), (0.50, 2.005, 0.514)], 0.012, 0.006), "Screen", mirror=True)
    elif variant == "hammer":
        # Sirius: duas réguas escuras com filete de luz, à frente do braço (a grade entre o bico e a roda)
        for s0, z0 in ((2.20, 0.370), (2.31, 0.300)):
            b.add(fin([F((0.13, s0, z0), (0.13, s0 - 0.10, z0 + 0.004), 0.020), F((0.54, s0 - 0.03, z0 - 0.02), (0.54, s0 - 0.11, z0 - 0.016), 0.014)]),
                  paint_fin("Carbon", "Carbon", edge="Screen"), mirror=True)
    elif variant == "duckbill":
        # Altair: farol redondo embutido na raiz do braço
        b.add(lathe_s([(0.0, 0.0), (0.0, 0.034), (0.012, 0.030), (0.016, 0.0)], 0.27, 2.105, 0.452, segments=14), "Screen", mirror=True)
    elif variant == "drill":
        # Spica: filete de luz por baixo da raiz e um osso fino que desce do braço até a quilha do bico
        b.add(strip([(0.20, 2.02, 0.418), (0.40, 1.955, 0.438)], 0.010, 0.006), "Screen", mirror=True)
        b.add(fin([F((0.42, 1.90, 0.470), (0.42, 1.82, 0.474), 0.022), F((0.26, 2.04, 0.330), (0.26, 1.98, 0.330), 0.020),
                   F((0.12, 2.16, 0.230), (0.12, 2.11, 0.230), 0.014)], sub=3), paint_fin("Livery_Primary"), mirror=True)
    elif variant == "tusks":
        # Antares: a fita do braço continua para dentro e para cima, pelo flanco, até a moldura do cockpit
        b.add(fin([F((0.34, 1.86, 0.492), (0.34, 1.70, 0.496), 0.030), F((0.215, 1.52, 0.585), (0.235, 1.37, 0.590), 0.028),
                   F((0.150, 1.12, 0.672), (0.185, 1.02, 0.668), 0.012)], sub=3),
              paint_fin("Livery_Accent", "Livery_Primary", trail="Livery_Accent"), mirror=True)
    elif variant == "shark":
        # Rigel: faixa na cor 3 por cima do braço, da raiz à roda, e uma coluna de três faróis na raiz
        for k in range(3):
            b.add(box(0.215, 2.205, 0.405 + 0.045 * k, 0.030, 0.006, 0.014), "Screen", mirror=True)
        b.add(strip([(0.20, 1.80, 0.527), (0.44, 1.80, 0.520), (0.615, 1.80, 0.520)], 0.034, 0.008), "Livery_Accent", mirror=True)


REAR_TIP_X = 0.585


def rear_arms(b, edge=None):
    """Braços traseiros de uma cobertura do motor de kit (os de baixo; o triângulo de cima fica dentro
    da anca): lâmina em volta do triângulo de baixo, tirante e braço de convergência carenados e uma
    bota em volta do semieixo. Tudo escuro, à sombra da anca."""
    r = SUSP_REAR
    b.add(fin(arm_blade(r["lower"], REAR_TIP_X, (0.052, 0.036), paddle=0.16, mid_x=0.50)), paint_fin("Carbon", "Carbon", edge=edge), mirror=True)
    b.add(fin(rod_fin(r["pull"], 0.600, half=0.045, th=0.034)), paint_fin("Carbon"), mirror=True)
    b.add(fin(rod_fin(r["toe"], 0.575, half=0.045, th=0.030)), paint_fin("Carbon", "Carbon", edge=edge), mirror=True)
    b.add(cone((0.07, REAR_AXLE_S, WHEEL_RADIUS), (REAR_TIP_X, REAR_AXLE_S, WHEEL_RADIUS), 0.070, 0.044, sides=10), "Carbon", mirror=True)


HAUNCH_KEYS = ("s", "xi", "zib", "zit", "xo", "zob", "zot")


def haunch_st(rise=1.0, tail=0.52):
    """Estações da anca: um convés que nasce sobre a cobertura do motor, abre para fora até a face de
    dentro da roda de trás (x 0,565: a roda começa em 0,5875) e sobe junto com o arco dela; atrás da
    roda, as duas ancas fecham numa cauda só. rise = quanto a borda de fora sobe sobre a roda."""
    def D(s, xi, zib, zit, xo, zob, zot):
        return dict(s=s, xi=xi, zib=zib, zit=zit, xo=xo, zob=zob, zot=0.60 + (zot - 0.60) * rise if zot > 0.60 else zot)
    return [D(-0.85, 0.20, 0.52, 0.62, 0.30, 0.52, 0.60), D(-1.15, 0.16, 0.48, 0.64, 0.42, 0.50, 0.60),
            D(-1.42, 0.14, 0.46, 0.60, 0.555, 0.50, 0.62), D(-1.62, 0.13, 0.45, 0.57, 0.565, 0.50, 0.745),
            D(-1.80, 0.12, 0.44, 0.54, 0.565, 0.50, 0.80), D(-1.98, 0.10, 0.43, 0.50, 0.565, 0.50, 0.745),
            D(-2.18, 0.07, 0.40, 0.46, 0.555, 0.48, 0.62), D(-2.42, 0.05, 0.36, 0.42, 0.40, 0.42, tail)]


def haunch(st, crown=0.02, n_top=6, sub=3):
    """Sólido da anca. crown > 0 abaula o convés (cúpula), 0 deixa plano, < 0 faz um vale."""
    rings = []
    for d in interp_dicts(st, HAUNCH_KEYS, sub):
        ring = [P(d["xo"], d["s"], d["zob"])]
        for j in range(n_top + 1):
            f = 1.0 - j / n_top
            ring.append(P(d["xi"] + (d["xo"] - d["xi"]) * f, d["s"],
                          d["zit"] + (d["zot"] - d["zit"]) * f + crown * math.sin(math.pi * f)))
        ring.append(P(d["xi"], d["s"], d["zib"]))
        rings.append(ring)
    return skin(rings)


def haunch_pt(st, s, f, crown=0.02, off=0.006):
    """Ponto no convés da anca (f = 0 na espinha, 1 na borda de fora), para assentar rasgos e frisos."""
    for a, c in zip(st, st[1:]):
        if a["s"] >= s >= c["s"]:
            t = (a["s"] - s) / (a["s"] - c["s"])
            d = {k: a[k] + (c[k] - a[k]) * t for k in HAUNCH_KEYS}
            return (d["xi"] + (d["xo"] - d["xi"]) * f, s, d["zit"] + (d["zot"] - d["zit"]) * f + crown * math.sin(math.pi * f) + off)
    raise ValueError("s fora da anca: %s" % s)


def paint_haunch(top="Livery_Primary", line=None, wall=None, band=None, vent="Interior", n_top=6):
    """Pintura da anca: convés, um friso na borda de fora, a faixa junto da espinha, a parede ao lado
    da roda, o avesso em carbono e a boca de trás (saída de ar)."""
    n = n_top + 3

    def fn(c):
        if c.tag == "cap1":
            return vent
        if c.tag != "side":
            return top
        i = int(c.u * n)
        if i == 0:
            return wall or top
        if i == 1:
            return line or top
        if i == n_top:
            return band or top
        if i <= n_top + 1:
            return top
        return "Carbon"
    return fn


def paint_spine(top="Livery_Primary", line="Livery_Primary", side="Livery_Primary"):
    def fn(c):
        if c.tag == "cap0":
            return "Interior"
        if c.tag != "side":
            return top
        if c.el > 0.55:
            return top
        if c.el > 0.42:
            return line
        return side if c.el > -0.3 else "Carbon"
    return fn


def paint_hump(c):
    """Pintura das tomadas de ar e conveses dos kits: tudo na cor do carro, com um friso (a carenagem do
    canopy do kit usa as mesmas faixas e continua nelas sem troca de cor)."""
    if c.tag != "side":
        return "Interior"
    if c.el < -0.70:
        return "Carbon"
    return "Livery_Primary"


# --- O dorso atrás da cabine: lombada em sino que nasce do corpo da cobertura -----------------------
_BODY_SECS = []
_SHOULDER_SECS = []
_CHASSIS_SECS = []
# O capô mais alto dos bicos (à frente do monocoque): (s, altura do topo)
NOSE_TOP = [(2.40, 0.360), (2.22, 0.410), (2.15, 0.445), (2.05, 0.482), (1.90, 0.512), (1.62, 0.570)]


def _lin(secs, s):
    """Seção em s numa lista de seções já suavizada (interpolação linear); None fora dela."""
    if s > secs[0]["s"] or s < secs[-1]["s"]:
        return None
    for d0, d1 in zip(secs, secs[1:]):
        if d0["s"] >= s >= d1["s"]:
            t = (d0["s"] - s) / ((d0["s"] - d1["s"]) or 1.0)
            return {k: d0[k] + (d1[k] - d0[k]) * t for k in SEC_KEYS}
    return None


def _top_z(d, x):
    """Altura da face de cima de uma seção em x (a linha do meio dela, fora da largura)."""
    zm = (d["zb"] + d["zt"]) * 0.5
    u = min(abs(abs(x) - d["cx"]) / d["hw"], 1.0)
    return zm + (d["zt"] - zm) * (1.0 - u ** d["nt"]) ** (1.0 / d["nt"])


def body_sec(s):
    """A seção do corpo da cobertura do motor (cover_body, como o loft dele a interpola) em s; à frente e
    atrás dele vale a primeira e a última."""
    if not _BODY_SECS:
        _BODY_SECS.extend(interp_dicts(cover_body(), SEC_KEYS, 4))
    secs = _BODY_SECS
    return _lin(secs, min(max(s, secs[-1]["s"]), secs[0]["s"]))


def body_z(s, x):
    """Altura da superfície de cima do corpo da cobertura em (s, x)."""
    return _top_z(body_sec(s), x)


def cover_top(s):
    return body_sec(s)["zt"]


def chassis_z(s, x):
    """Altura do dorso do carro base em (s, x): o monocoque (as seções de build_chassis) e, à frente
    dele, o topo do capô mais alto dos bicos (plano de um lado ao outro)."""
    if s >= 1.62:
        if s >= NOSE_TOP[0][0]:
            return NOSE_TOP[0][1]
        for (s0, z0), (s1, z1) in zip(NOSE_TOP, NOSE_TOP[1:]):
            if s0 >= s >= s1:
                return z0 + (z1 - z0) * (s0 - s) / (s0 - s1)
    if not _CHASSIS_SECS:
        _CHASSIS_SECS.extend(interp_dicts([
            S(1.65, 0.20, 0.23, 0.56, nt=2.6, nb=3.0), S(1.20, 0.25, 0.17, 0.62, nt=2.6, nb=4.0),
            S(0.80, 0.31, 0.12, 0.66, nt=2.8, nb=5.0), S(0.45, 0.36, 0.08, 0.67, nt=3.0, nb=6.0),
            S(0.00, 0.40, 0.07, 0.665, nt=3.0, nb=6.0), S(-0.30, 0.40, 0.07, 0.67, nt=3.0, nb=6.0),
            S(-0.58, 0.38, 0.07, 0.70, nt=3.0, nb=6.0)], SEC_KEYS, 4))
    secs = _CHASSIS_SECS
    return _top_z(_lin(secs, min(max(s, secs[-1]["s"]), secs[0]["s"])), x)


def shoulder_sec(s):
    """A seção do ombro dos sidepods de kit (pod_shoulder) em s."""
    if not _SHOULDER_SECS:
        _SHOULDER_SECS.extend(interp_dicts(pod_shoulder(), SEC_KEYS, 4))
    secs = _SHOULDER_SECS
    return _lin(secs, min(max(s, secs[-1]["s"]), secs[0]["s"]))


def hump(s, hw, zt, nt=2.4):
    """Seção de um dorso que nasce do corpo da cobertura: a linha mais larga fica na altura do topo do
    corpo (a metade de baixo fica por dentro dele)."""
    return S(s, hw, 2.0 * cover_top(s) - zt, zt, nt=nt, nb=2.4)


SPINE_S = -0.64


def spine_head(hw, zt, nt=2.4, s=SPINE_S):
    """A seção em que a carenagem do canopy entrega para o dorso da cobertura (as duas peças usam esta)."""
    d = hump(s, hw, zt, nt)
    d["fl"] = 1.0
    return d


def spine_flare(s):
    """Quanto a seção do dorso é sino (1) ou superelipse (0), para os dorsos que não dizem: a boca da
    tomada de ar (escondida na carenagem do canopy) é superelipse; daí até a emenda vira sino."""
    t = min(max((-0.34 - s) / 0.26, 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def skirt_weight(s):
    """Quanto a seção é a saia larga, que pousa no ombro do sidepod (1), ou a lombada estreita, pousada
    no corpo da cobertura (0): larga ao lado dos sidepods, estreita daí para trás, onde as ancas da
    cobertura fazem a ligação com as rodas."""
    t = min(max((-0.70 - s) / 0.40, 0.0), 1.0)
    return 1.0 - t * t * (3.0 - 2.0 * t)


def skirt_edge(s):
    """(x, z) da borda da saia: a crista do ombro do sidepod do kit (6 mm por dentro dela, para a saia
    sair de dentro do ombro); à frente da boca do sidepod, o flanco do monocoque. A passagem de um
    para o outro leva 35 cm, para não marcar um vinco na saia."""
    x0, s0, s1 = 0.34, 0.20, -0.15
    if s >= s0:
        return x0, chassis_z(s, x0) - 0.006
    d = shoulder_sec(min(s, s1))
    if s <= s1:
        return d["cx"], d["zt"] - 0.006
    t = (s0 - s) / (s0 - s1)
    t = t * t * (3.0 - 2.0 * t)
    z0 = chassis_z(s, x0) - 0.006
    return x0 + (d["cx"] - x0) * t, z0 + (d["zt"] - 0.006 - z0) * t


def _bell(u):
    return 0.5 * (1.0 + math.cos(math.pi * min(max(u, 0.0), 1.0)))


def flare_pt(d, a, p=1.2, k=1.9):
    """(x, z) da seção d no ângulo a (0 = lado de fora, pi/2 = topo). A superelipse de sempre, misturada
    (d["fl"]) com uma seção em sino, sem parede em pé nem quina:
    - ao lado dos sidepods (skirt_weight 1), a SAIA: a lombada do meio (largura k x meia-largura, topo
      mais ou menos chato conforme p) somada a um sino largo que desce em curva até a crista do ombro
      do sidepod e chega nela deitado — a capa e o sidepod viram uma superfície só;
    - daí para trás (skirt_weight 0), a lombada estreita pousada no corpo da cobertura (as bordas ficam
      8 mm para dentro dele), que as ancas ladeiam."""
    zm = (d["zb"] + d["zt"]) * 0.5
    c, sn = math.cos(a), math.sin(a)
    ex = d["nt"] if sn >= 0 else d["nb"]
    x0 = d["cx"] + d["hw"] * _sgnpow(c, 2.0 / ex)
    z0 = zm + ((d["zt"] - zm) if sn >= 0 else (zm - d["zb"])) * _sgnpow(sn, 2.0 / ex)
    fl = d.get("fl", 0.0)
    if fl <= 0.0:
        return x0, z0
    s = d["s"]
    wn = min(d["hw"] * k, body_sec(s)["hw"] * 0.72)
    x1 = wn * c
    floor = body_z(s, x1) - 0.008
    if sn >= 0:
        z1 = floor + max(d["zt"] - (body_z(s, 0.0) - 0.008), 0.0) * _bell(abs(c) ** p)
    else:
        z1 = floor + 0.05 * sn
    tw = skirt_weight(s)
    if tw > 0.0:
        ww, ze = skirt_edge(s)
        # (os pontos se juntam no meio, onde a lombada precisa de mais faces)
        xw = ww * _sgnpow(c, 1.5)
        if sn >= 0:
            zw = ze + max(d["zt"] - ze, 0.0) * (0.5 * _bell((abs(xw) / (d["hw"] * k)) ** p) + 0.5 * _bell(abs(xw) / ww))
        else:
            zw = ze + 0.05 * sn
        x1 += (xw - x1) * tw
        z1 += (zw - z1) * tw
    z1 -= max(d.get("sink", 0.0), 0.0)
    return x0 + (d["cx"] + x1 - x0) * fl, z0 + (z1 - z0) * fl


def flare_secs(secs, sub):
    keys = SEC_KEYS + tuple(k for k in ("fl", "sink") if k in secs[0])
    out = interp_dicts(secs, keys, sub)
    for d in out:
        d["hw"] = max(d["hw"], 0.003)
        d["zt"] = max(d["zt"], d["zb"] + 0.003)
        d["nt"] = max(d["nt"], 1.2)
        d["nb"] = max(d["nb"], 1.2)
        d["fl"] = min(max(d["fl"], 0.0), 1.0) if "fl" in d else spine_flare(d["s"])
    return out


def flare_loft(secs, n=48, sub=4, p=1.2):
    """Loft de seções em sino (flare_pt). Sem "fl" nas seções, vale o do dorso (spine_flare)."""
    rings = []
    for d in flare_secs(secs, sub):
        ring_pts = []
        for i in range(n):
            x, z = flare_pt(d, 2.0 * math.pi * i / n, p)
            ring_pts.append(P(x, d["s"], z))
        rings.append(ring_pts)
    return skin(rings)


def flare_point(secs, s, a, p=1.2, off=0.0, sub=4):
    """Ponto (x, s, z) na superfície de um flare_loft."""
    fs = flare_secs(secs, sub)
    d = fs[-1]
    for d0, d1 in zip(fs, fs[1:]):
        if d0["s"] >= s >= d1["s"]:
            t = (d0["s"] - s) / ((d0["s"] - d1["s"]) or 1.0)
            d = {k: d0[k] + (d1[k] - d0[k]) * t for k in d0}
            break
    x, z = flare_pt(d, a, p)
    return (x + off * math.cos(a), s, z + off * math.sin(a))


# Dorso de cada kit: (meia-largura e topo na emenda com a carenagem, expoente da seção, p do sino)
SPINE = {"facet": (0.170, 0.915, 3.2, 1.5), "round": (0.184, 0.915, 2.4, 1.2), "slim": (0.139, 0.915, 2.4, 1.0),
         "roof": (0.205, 0.915, 2.4, 1.3), "airbox": (0.150, 0.915, 2.4, 1.2), "deck": (0.170, 0.890, 5.0, 1.8)}
# O dorso de cada cobertura do motor de kit
COVER_KIND = {"twin_airbox": "facet", "sharkfin": "round", "spine": "roof", "twing": "slim", "antares": "round",
              "exhaust": "airbox", "scales": "deck", "horns": "airbox"}


def spine_mouth(zt):
    """A boca da tomada de ar, na frente do dorso (fica dentro da carenagem do canopy)."""
    return [S(-0.30, 0.12, 0.70, zt - 0.012, nt=2.0, nb=2.0), S(-0.34, 0.135, 0.66, zt + 0.008, nt=2.2, nb=2.2)]


def spine_parts(hw, zt, nt, rest, late=False):
    """As duas peças de um dorso: (boca, lombada).
    - boca: a tomada de ar, superelipse fina de s -0,30 a -0,60; fica dentro da carenagem do canopy do
      kit (só aparece com um halo que não seja de kit);
    - lombada: a seção em sino com saia (flare_loft), que começa 2 cm antes da emenda com a carenagem
      (s -0,64), ali 12 mm rebaixada (sink) para nada aflorar na emenda, e segue por `rest` até a cauda.
    late (Spica, cujo vidro cobre o dorso até a emenda): uma peça só (boca None), e a saia abre aos
    poucos atrás do vidro."""
    if late:
        secs = spine_mouth(zt) + [hump(-0.60, hw, zt, nt), hump(SPINE_S, hw, zt, nt)] + rest
        for d in secs:
            d["fl"] = 1.0 if d["s"] < SPINE_S - 0.01 else 0.0
            d["sink"] = 0.0
        return None, secs
    mouth = spine_mouth(zt) + [hump(-0.60, hw * 0.80, zt - 0.020, nt)]
    body = [hump(SPINE_S + 0.02, hw, zt - 0.012, nt), hump(SPINE_S, hw, zt, nt)] + rest
    for d in body:
        d["fl"], d["sink"] = 1.0, 0.0
    body[0]["sink"] = 0.012
    return mouth, body


def add_spine(b, mouth, body, p, paint):
    if mouth:
        b.add(loft(mouth, n=36, sub=4), paint)
    b.add(flare_loft(body, n=48, sub=4, p=p), paint)


def cover_spine(kind):
    """Dorso atrás da cabine (boca, lombada): a boca da tomada de ar e, daí para trás, uma lombada baixa
    que desce aos poucos até a cauda; ao lado dos sidepods ela abre em saia até o ombro deles.
    facet = de topo mais chato; slim = mais estreita."""
    hw, zt, nt, _p = SPINE[kind]
    w = hw / 0.170
    return spine_parts(hw, zt, nt, [hump(-1.00, 0.200 * w, 0.835, nt), hump(-1.50, 0.170 * w, 0.700, nt),
                                    hump(-1.95, 0.110 * w, 0.550, nt), hump(-2.28, 0.050 * w, 0.420, nt)], late=kind == "slim")


def cover_airbox_low():
    """Tomada de ar curta, cortada reta atrás (Capella e Polaris), um pouco mais baixa atrás: (boca, lombada)."""
    hw, zt, nt, _p = SPINE["airbox"]
    return spine_parts(hw, zt, nt, [hump(-0.98, 0.145, 0.830, nt), hump(-1.10, 0.110, 0.775, nt)])


def build_engine_cover_future(col, variant):
    b = Builder("EngineCover_" + variant)
    cover = cover_body()
    b.add(loft(cover, n=44, sub=4), paint_body)
    edge = None
    if variant == "twin_airbox":
        # Vega: espinha facetada que desce reta até a cauda, ancas planas com um vinco (um vale raso),
        # um rasgo de saída de ar em cada uma e uma barbatana curta na cauda
        add_spine(b, *cover_spine("facet"), SPINE["facet"][3], paint_spine())
        st, crown = haunch_st(), -0.014
        b.add(haunch(st, crown), paint_haunch(line="Livery_Accent", wall="Livery_Secondary"), mirror=True)
        b.add(strip([haunch_pt(st, -1.56, 0.50, crown), haunch_pt(st, -1.98, 0.56, crown)], 0.060, 0.008, up=(0.4, 0, 1)),
              "Interior", mirror=True)
        b.add(fin([F((0.0, -1.86, 0.570), (0.0, -2.36, 0.420), 0.016), F((0.0, -2.14, 0.710), (0.0, -2.42, 0.620), 0.006)]),
              paint_fin("Livery_Primary", edge="Livery_Accent"))
        b.add(box(0.225, -2.424, 0.455, 0.150, 0.004, 0.012), "Light_Red", mirror=True)
        edge = "Livery_Accent"
    elif variant == "sharkfin":
        # Sirius: espinha lisa com uma barbatana dorsal alta e fina, e ancas em cúpula, redondas
        add_spine(b, *cover_spine("round"), SPINE["round"][3], paint_spine())
        b.add(fin([F((0.0, -0.72, 0.885), (0.0, -2.14, 0.470), 0.018), F((0.0, -0.98, 0.975), (0.0, -2.24, 0.670), 0.010)]),
              paint_fin("Livery_Primary", edge="Livery_Accent", trail="Livery_Accent"))
        st, crown = haunch_st(rise=1.05), 0.055
        b.add(haunch(st, crown, n_top=8), paint_haunch(band="Livery_Secondary", n_top=8), mirror=True)
        b.add(strip([haunch_pt(st, -2.36, 0.15, crown), haunch_pt(st, -2.36, 0.90, crown)], 0.012, 0.006), "Light_Red", mirror=True)
    elif variant == "spine":
        # Altair: teto largo e redondo que desce até a cauda, crista central, filetes de luz nas
        # quinas, ancas bojudas e duas saídas ovais com luz vermelha atrás
        roof_mouth, roof = spine_parts(0.205, 0.915, 2.4, [hump(-1.00, 0.240, 0.830),
                                                hump(-1.50, 0.210, 0.685), hump(-1.95, 0.150, 0.535), hump(-2.28, 0.080, 0.410)])
        add_spine(b, roof_mouth, roof, SPINE["roof"][3], paint_spine())
        b.add(fin([F((0.0, -0.78, 0.915), (0.0, -2.24, 0.400), 0.020), F((0.0, -0.98, 0.942), (0.0, -2.22, 0.450), 0.008)]),
              paint_fin("Livery_Primary", edge="Livery_Accent"))
        pts = [flare_point(roof, s0, math.radians(64), SPINE["roof"][3], 0.004) for s0 in (-0.66, -1.00, -1.50, -1.95, -2.26)]
        b.add(strip(pts, 0.014, 0.008, up=(1, 0, 0.8)), "Screen", mirror=True)
        st, crown = haunch_st(rise=1.0, tail=0.56), 0.060
        b.add(haunch(st, crown, n_top=8), paint_haunch(line="Livery_Accent", n_top=8), mirror=True)
        b.add(box(0.230, -2.424, 0.470, 0.100, 0.004, 0.014), "Light_Red", mirror=True)
    elif variant == "twing":
        # Spica: espinha fina e lisa com um friso, ancas esguias de curva suave e um rabo de pato
        slim, base_paint = cover_spine("slim")[1], paint_spine()
        b.add(flare_loft(slim, n=48, sub=4, p=SPINE["slim"][3]),
              lambda c: "Interior" if c.tag == "side" and c.s > SPINE_S + 0.004 else base_paint(c))
        b.add(strip([flare_point(slim, s0, math.radians(90), SPINE["slim"][3], 0.001) for s0 in (-0.80, -1.10, -1.40, -1.70, -1.95)],
                    0.014, 0.008), "Livery_Accent")
        st, crown = haunch_st(rise=0.9), 0.036
        b.add(haunch(st, crown, n_top=8), paint_haunch(line="Livery_Secondary", n_top=8), mirror=True)
        b.add(fin([F((0.0, -2.20, 0.470), (0.0, -2.50, 0.580), 0.022), F((0.16, -2.19, 0.470), (0.16, -2.47, 0.560), 0.018),
                   F((0.36, -2.16, 0.500), (0.36, -2.36, 0.560), 0.008)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        edge = "Livery_Accent"
    elif variant == "antares":
        # Antares: corpo bojudo com uma barbatana baixa, dois arcobotantes finos que abrem para trás (a
        # metade de trás do X) e ancas que acabam em duas grandes grades de saída de ar
        add_spine(b, *cover_spine("round"), SPINE["round"][3], paint_spine())
        b.add(fin([F((0.0, -0.90, 0.855), (0.0, -2.20, 0.470), 0.016), F((0.0, -1.20, 0.915), (0.0, -2.26, 0.630), 0.008)]),
              paint_fin("Livery_Primary", edge="Livery_Accent"))
        b.add(fin([F((0.110, -0.46, 0.820), (0.125, -0.70, 0.765), 0.030), F((0.330, -1.06, 0.735), (0.330, -1.28, 0.695), 0.026),
                   F((0.520, -1.58, 0.800), (0.520, -1.74, 0.775), 0.012)], sub=3),
              paint_fin("Livery_Secondary", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        st, crown = haunch_st(rise=1.0, tail=0.64), 0.030
        b.add(haunch(st, crown), paint_haunch(line="Livery_Accent", wall="Livery_Accent"), mirror=True)
        b.add(strip([haunch_pt(st, -2.40, 0.12, crown, 0.0), haunch_pt(st, -2.40, 0.92, crown, 0.0)], 0.012, 0.008), "Livery_Accent", mirror=True)
    elif variant == "exhaust":
        # Capella: tomada de ar curta, duas entradas pequenas nos ombros, uma espinha reta e fina como o
        # dorso de um caça e ancas planas, angulosas, com frisos nas duas bordas
        add_spine(b, *cover_airbox_low(), SPINE["airbox"][3], paint_hump)
        scoop = [S(-0.56, 0.060, 0.640, 0.760, cx=0.225, nt=2.6, nb=2.6), S(-0.80, 0.066, 0.610, 0.770, cx=0.220, nt=2.6, nb=2.6),
                 S(-1.20, 0.050, 0.560, 0.690, cx=0.180, nt=2.4, nb=2.4), S(-1.50, 0.020, 0.540, 0.590, cx=0.140, nt=2.2, nb=2.2)]
        b.add(loft(scoop, n=18, sub=3), lambda c: "Interior" if c.tag == "cap0" else "Livery_Secondary", mirror=True)
        b.add(fin([F((0.0, -1.06, 0.680), (0.0, -2.18, 0.410), 0.020), F((0.0, -1.08, 0.845), (0.0, -2.26, 0.600), 0.008)]),
              paint_fin("Carbon", edge="Livery_Accent", trail="Livery_Accent"))
        b.add(box(0.0, -1.104, 0.72, 0.05, 0.006, 0.05), "Light_Red")
        st, crown = haunch_st(rise=0.95), 0.0
        b.add(haunch(st, crown), paint_haunch(line="Livery_Accent", band="Livery_Accent", wall="Livery_Secondary"), mirror=True)
        b.add(box(0.225, -2.424, 0.455, 0.150, 0.004, 0.010), "Light_Red", mirror=True)
        edge = "Livery_Accent"
    elif variant == "scales":
        # Rigel: convés baixo de topo chato, duas lâminas varridas saindo dos ombros, ancas de faces
        # planas e uma barra de luz larga atravessando a cauda
        deck_mouth, deck = spine_parts(0.170, 0.890, 5.0, [
                                                hump(-1.20, 0.180, 0.805, 5.0), hump(-1.90, 0.110, 0.615, 4.5), hump(-2.28, 0.055, 0.450, 4.0)])
        add_spine(b, deck_mouth, deck, SPINE["deck"][3], paint_hump)
        b.add(fin([F((0.160, -0.90, 0.800), (0.160, -1.34, 0.745), 0.030), F((0.300, -1.72, 0.835), (0.300, -1.98, 0.815), 0.016),
                   F((0.385, -2.32, 0.870), (0.385, -2.42, 0.867), 0.004)]),
              paint_fin("Carbon", "Livery_Primary", edge="Livery_Accent"), mirror=True)
        st, crown = haunch_st(rise=1.1), 0.0
        b.add(haunch(st, crown, n_top=3, sub=1), paint_haunch(line="Livery_Accent", wall="Livery_Secondary", n_top=3), mirror=True)
        b.add(box(0.0, -2.428, 0.468, 0.360, 0.005, 0.016), "Light_Red")
    else:  # horns
        # Polaris: tomada de ar curta, dois lemes em V subindo dos ombros e ancas escuras com uma
        # abertura contornada na cor 1 em cada uma
        add_spine(b, *cover_airbox_low(), SPINE["airbox"][3], paint_hump)
        b.add(box(0.0, -1.104, 0.72, 0.05, 0.006, 0.05), "Light_Red")
        b.add(fin([F((0.11, -0.74, 0.78), (0.13, -1.52, 0.58), 0.040), F((0.33, -1.30, 1.02), (0.33, -1.76, 0.97), 0.020),
                   F((0.45, -1.70, 1.15), (0.45, -1.90, 1.15), 0.005)], sub=3),
              paint_fin("Livery_Primary", "Livery_Secondary", edge="Livery_Accent"), mirror=True)
        b.add(strip([(0.0, -1.14, 0.69), (0.0, -1.50, 0.585), (0.0, -2.10, 0.428)], 0.05, 0.010), "Livery_Accent")
        st, crown = haunch_st(), 0.022
        b.add(haunch(st, crown), paint_haunch(top="Carbon", line="Livery_Primary", wall="Livery_Primary", band="Livery_Primary"), mirror=True)
        a, c = haunch_pt(st, -1.52, 0.46, crown), haunch_pt(st, -2.02, 0.58, crown)
        b.add(strip([a, c], 0.096, 0.006, up=(0.4, 0, 1)), "Livery_Primary", mirror=True)
        b.add(strip([(a[0], a[1] - 0.03, a[2] + 0.004), (c[0], c[1] + 0.03, c[2] + 0.004)], 0.060, 0.008, up=(0.4, 0, 1)), "Interior", mirror=True)
        edge = "Livery_Primary"
    rear_arms(b, edge)
    cover_tail(b)
    cover_tcam(b, SPINE[COVER_KIND[variant]][1] - 0.962)
    wheel_check("cobertura do motor " + variant, b.verts, False)
    return [b.build(col)]


# ---------------------------------------------------------------------------
# Montagem / exportação
# ---------------------------------------------------------------------------
PART_BUILDERS = {
    # slot: {variante: função}
    "chassis": {"standard": build_chassis, "forward": lambda c: build_chassis(c, COCKPIT_SHIFT)},
    "nose": {v: (lambda c, v=v: build_nose(c, v)) for v in (
        "standard", "pointed", "duckbill", "shark", "hammer", "dragon_snout", "drill", "tusks", "polaris", "lance")},
    "front_wing": {v: (lambda c, v=v: build_front_wing(c, v)) for v in (
        "standard", "lowdf", "gull", "biplane", "bat", "ring", "delta", "scales", "polaris")},
    "rear_wing": {v: (lambda c, v=v: build_rear_wing(c, v)) for v in (
        "standard", "lowdf", "highdf", "dragon", "twin", "butterfly", "phoenix", "omega", "blade", "royal")},
    "sidepods": {v: (lambda c, v=v: build_sidepods(c, v)) for v in (
        "downwash", "slim", "gills", "jet", "scales", "vents", "bulge", "periscope", "polaris")},
    "engine_cover": {v: (lambda c, v=v: build_engine_cover(c, v)) for v in (
        "standard", "sharkfin", "spine", "twing", "horns", "scales", "twin_airbox", "exhaust", "antares")},
    "floor": {"standard": build_floor},
    "halo": {v: (lambda c, v=v: build_halo(c, v)) for v in (
        "standard", "winged", "crown", "airfoil", "ribbed", "horned", "antares", "capella", "rigel", "polaris")},
    "mirrors": {v: (lambda c, v=v: build_mirrors(c, v)) for v in (
        "standard", "bullet", "eye", "fin", "spiked", "winglet")},
    # Coberturas das rodas: o padrão ("none") é não ter, então não há modelo para ele
    "fender_front": {v: (lambda c, v=v: build_fender_front_future(c, v)) for v in (
        "drop", "wave", "shell", "ribbon", "petals", "sirius", "rigel", "polaris")},
    "fender_rear": {v: (lambda c, v=v: build_fender_rear_future(c, v)) for v in (
        "drop", "wave", "shell", "ribbon", "petals", "sirius", "rigel", "polaris")},
    "suspension_front": {"standard": build_suspension_front},
    "suspension_rear": {"standard": build_suspension_rear},
    "cockpit": {"standard": build_cockpit},
    "driver": {"standard": build_driver},
}
WHEEL_BUILDERS = {
    "tyre": {"slick": lambda c, axle: build_tyre(c, axle)},
    "rim": {v: (lambda c, axle, v=v: build_rim(c, v, axle)) for v in (
        "covered", "spoked", "turbine", "star", "mesh", "yspoke", "disc", "shuriken")},
}
DEFAULT_VARIANTS = {"nose": "standard", "front_wing": "standard", "rear_wing": "standard",
                    "sidepods": "downwash", "engine_cover": "standard", "tyre": "slick", "rim": "covered",
                    "halo": "standard", "mirrors": "standard", "fender_front": "none", "fender_rear": "none",
                    "chassis": "standard"}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def new_collection(name, parent=None):
    col = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(col)
    return col


def export_glb(objs, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    extra = {}
    if any(o.type == "MESH" and len(o.data.color_attributes) for o in objs):
        # (so o vidro dos cockpits tem cor de vertice: o degrade dele)
        extra["export_vertex_color"] = "ACTIVE"
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_cameras=False, export_lights=False, **extra)
    print("  exportado:", os.path.relpath(path, ROOT))


def mesh_stats(objs):
    tris = 0
    for o in objs:
        if o.type != "MESH":
            continue
        for p in o.data.polygons:
            tris += len(p.vertices) - 2
    return tris


def wants_export(slot, variant):
    if SHEETS or "--hash" in ARGS:
        return False
    if ONLY and slot not in ONLY:
        return False
    if FUTURE:
        return slot != "tyre" and slot in DEFAULT_VARIANTS and variant != DEFAULT_VARIANTS[slot]
    return True


def mesh_hash(objs):
    """Resumo da geometria (para conferir que uma peça não mudou entre duas versões do script)."""
    import hashlib
    h = hashlib.md5()
    for o in objs:
        if o.type != "MESH":
            continue
        h.update(o.name.encode())
        for v in o.data.vertices:
            h.update(("%.5f,%.5f,%.5f;" % tuple(o.matrix_basis @ v.co)).encode())
        for p in o.data.polygons:
            h.update((",".join(str(i) for i in p.vertices) + ":" + o.data.materials[p.material_index].name + ";").encode())
    return h.hexdigest()[:12]


# --- Renders de conferência das variantes (--sheets) ------------------------------
# slot: lista de vistas (posição da câmera, alvo, abertura em graus), em coordenadas do Blender
# (a frente do carro aponta para -Y)
SHEET_VIEWS = {
    "nose": [((2.3, -5.3, 1.5), (0.0, -2.2, 0.25), 24), ((0.0, -2.3, 4.6), (0.0, -2.31, 0.0), 26)],
    "front_wing": [((2.6, -5.4, 1.7), (0.0, -2.2, 0.25), 28), ((5.6, -2.3, 0.6), (0.0, -2.25, 0.32), 22)],
    "rear_wing": [((-3.7, 6.7, 2.4), (0.0, 2.2, 0.6), 30), ((6.2, 2.3, 0.9), (0.0, 2.2, 0.62), 26)],
    "sidepods": [((3.9, -2.6, 1.7), (0.4, 0.5, 0.4), 28), ((0.0, 0.5, 5.0), (0.0, 0.51, 0.0), 30)],
    "engine_cover": [((-3.4, 4.8, 2.7), (0.0, 1.3, 0.5), 30), ((6.6, 1.3, 0.9), (0.0, 1.3, 0.6), 24)],
    "halo": [((2.3, -2.9, 1.7), (0.0, -0.2, 0.75), 28), ((3.6, -0.2, 0.85), (0.0, -0.2, 0.75), 26)],
    "mirrors": [((1.6, -2.0, 1.25), (0.42, -0.50, 0.72), 22), ((1.7, 0.9, 1.1), (0.45, -0.45, 0.72), 22)],
    "rim": [((2.9, -2.6, 0.55), (0.83, -1.8, 0.36), 25)],
    "fender_front": [((3.4, -4.4, 1.5), (0.5, -1.2, 0.5), 26), ((6.0, -1.2, 0.8), (0.0, -1.2, 0.55), 22)],
    "fender_rear": [((3.6, 0.2, 1.6), (0.5, 1.7, 0.5), 26), ((6.0, 1.7, 0.8), (0.0, 1.7, 0.55), 22)],
}
# Conjuntos para ver o carro inteiro
SHEET_SETS = {
    "1_vega": dict(nose="pointed", front_wing="gull", fender_front="petals", sidepods="gills", halo="winged",
                   engine_cover="twin_airbox", fender_rear="petals", rear_wing="lowdf", mirrors="bullet", rim="disc"),
    "2_sirius": dict(nose="hammer", front_wing="biplane", fender_front="sirius", sidepods="bulge", halo="crown",
                     engine_cover="sharkfin", fender_rear="sirius", rear_wing="dragon", mirrors="bullet", rim="disc"),
    "3_altair": dict(nose="duckbill", front_wing="bat", fender_front="shell", sidepods="slim", halo="ribbed",
                     engine_cover="spine", fender_rear="shell", rear_wing="omega", mirrors="bullet", rim="disc"),
    "4_spica": dict(nose="drill", front_wing="ring", fender_front="drop", sidepods="periscope", halo="horned",
                    engine_cover="twing", fender_rear="drop", rear_wing="highdf", mirrors="bullet", rim="disc"),
    "5_antares": dict(nose="tusks", front_wing="scales", fender_front="ribbon", sidepods="jet", halo="antares",
                      engine_cover="antares", fender_rear="ribbon", rear_wing="twin", mirrors="bullet", rim="disc"),
    "6_capella": dict(nose="dragon_snout", front_wing="delta", fender_front="wave", sidepods="vents", halo="capella",
                      engine_cover="exhaust", fender_rear="wave", rear_wing="blade", mirrors="bullet", rim="disc"),
    "7_rigel": dict(nose="shark", front_wing="lowdf", fender_front="rigel", sidepods="scales", halo="rigel",
                    engine_cover="scales", fender_rear="rigel", rear_wing="phoenix", mirrors="bullet", rim="disc"),
    "8_polaris": dict(nose="polaris", front_wing="polaris", fender_front="polaris", sidepods="polaris", halo="polaris",
                      engine_cover="horns", fender_rear="polaris", rear_wing="butterfly", mirrors="bullet", rim="disc"),
}
SET_VIEWS = [((4.6, -6.2, 2.3), (0, -0.2, 0.35), 40), ((10.6, 0.0, 0.9), (0, 0.0, 0.45), 40),
             ((2.7, -5.4, 1.5), (0.25, -1.75, 0.35), 30), ((0.0, -10.5, 1.5), (0, -1.8, 0.45), 26),
             ((7.0, -1.45, 0.75), (0, -1.45, 0.5), 27), ((3.6, -5.8, 0.7), (0.1, -1.9, 0.35), 30),
             ((0.0, -2.19, 8.5), (0, -2.2, 0.0), 26), ((-4.4, 6.0, 2.6), (0, 0.4, 0.4), 40),
             ((10.0, 0.0, 0.6), (0, 0.0, 0.6), 7.2, "ortho"), ((0.0, -12.0, 0.6), (0, 0.0, 0.6), 4.2, "ortho"),
             ((0.0, 12.0, 0.6), (0, 0.0, 0.6), 4.2, "ortho"), ((0.0, 0.001, 12.0), (0, 0.0, 0.0), 7.2, "ortho")]
# As cores de cada kit no preview: as do carro de referência (cor 1, cor 2, cor 3)
SET_COLORS = {"1_vega": ("e97aa2", "fbdcec", "4fd9a3"), "2_sirius": ("3f5fe0", "eef3f8", "f0502a"),
              "3_altair": ("6cbfe2", "1d3a52", "c6ee1a"), "4_spica": ("f3f0e6", "cfcec8", "a7a59d"),
              "5_antares": ("a48bd6", "f1e9f6", "e0458f"), "6_capella": ("3f9a48", "1b1d1c", "ecd24a"),
              "7_rigel": ("3f6b5a", "1c3a31", "8fe3a8"), "8_polaris": ("d5303f", "efece4", "ffd21f")}


def set_livery(colors):
    for name, hexv in zip(("Livery_Primary", "Livery_Secondary", "Livery_Accent"), colors):
        mat = bpy.data.materials.get(name)
        if mat:
            rgb = [int(hexv[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
            mat.diffuse_color = (*[c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb], 1.0)


def render_sheets(built, out_dir, slots):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x = 800
    scene.render.resolution_y = 450
    scene.render.film_transparent = False
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_object_outline = True
    sh.object_outline_color = (0.02, 0.02, 0.05)
    sh.show_shadows = False
    sh.show_cavity = True
    sh.show_backface_culling = True
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.62, 0.66, 0.72)
    cam_data = bpy.data.cameras.new("SheetCam")
    cam = bpy.data.objects.new("SheetCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    os.makedirs(out_dir, exist_ok=True)

    def shoot(name, view):
        loc, target, lens_deg = view[:3]
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        if len(view) > 3:
            # (vista ortográfica: o terceiro valor é a largura da imagem em metros — serve para medir)
            cam_data.type = "ORTHO"
            cam_data.ortho_scale = lens_deg
        else:
            cam_data.type = "PERSP"
            cam_data.angle = math.radians(lens_deg)
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)

    wheel_objs = [o for o in bpy.data.collections["WheelAssembly"].objects]

    def show(slot, variant):
        if slot == "rim":
            for axle in ("front", "rear"):
                src = built[("rim", variant, axle)][0].data
                for o in wheel_objs:
                    if o.name.startswith("Rim_") and ("_" + axle + "_") in o.name:
                        o.data = src
            return
        for (sl, v, _axle), _objs in built.items():
            if sl == slot:
                bpy.data.collections["%s.%s" % (sl, v)].hide_render = v != variant

    for slot, views in SHEET_VIEWS.items():
        if slots and slot not in slots:
            continue
        variants = WHEEL_BUILDERS["rim"].keys() if slot == "rim" else PART_BUILDERS[slot].keys()
        if slot.startswith("fender"):
            # (junto de cada sidepod que mais muda de forma, para ver o encontro)
            show("sidepods", "downwash")
        for variant in variants:
            show(slot, variant)
            for k, view in enumerate(views):
                shoot("%s__%s__%d" % (slot, variant, k), view)
        show(slot, DEFAULT_VARIANTS[slot])
    if not slots or "sets" in slots:
        scene.render.resolution_x = 1600
        scene.render.resolution_y = 900
        for name, parts in SHEET_SETS.items():
            for slot in SHEET_VIEWS:
                show(slot, parts.get(slot, DEFAULT_VARIANTS[slot]))
            if name in SET_COLORS:
                set_livery(SET_COLORS[name])
            for k, view in enumerate(SET_VIEWS):
                shoot("%s__%d" % (name, k), view)
        for slot in SHEET_VIEWS:
            show(slot, DEFAULT_VARIANTS[slot])


def main():
    reset_scene()
    root = new_collection("F1Car")
    built = {}  # (slot, variante, eixo) -> objetos
    total_tris = {}

    for slot, variants in PART_BUILDERS.items():
        slot_col = new_collection(slot, root)
        for variant, fn in variants.items():
            col = new_collection("%s.%s" % (slot, variant), slot_col)
            objs = fn(col)
            built[(slot, variant, None)] = objs
            if wants_export(slot, variant):
                export_glb(objs, os.path.join(PARTS_DIR, slot, variant + ".glb"))
            total_tris["%s/%s" % (slot, variant)] = mesh_stats(objs)

    for slot, variants in WHEEL_BUILDERS.items():
        slot_col = new_collection(slot, root)
        for variant, fn in variants.items():
            for axle in ("front", "rear"):
                col = new_collection("%s.%s.%s" % (slot, variant, axle), slot_col)
                objs = fn(col, axle)
                built[(slot, variant, axle)] = objs
                if wants_export(slot, variant):
                    export_glb(objs, os.path.join(PARTS_DIR, slot, "%s_%s.glb" % (variant, axle)))
                total_tris["%s/%s_%s" % (slot, variant, axle)] = mesh_stats(objs)

    # Visibilidade: só as variantes padrão ficam visíveis no .blend
    def hide_layer(layer_col):
        for child in layer_col.children:
            parts = child.name.split(".")
            if len(parts) >= 2:
                slot, variant = parts[0], parts[1]
                default = DEFAULT_VARIANTS.get(slot)
                child.hide_viewport = default is not None and variant != default
                child.collection.hide_render = child.hide_viewport
            hide_layer(child)

    hide_layer(bpy.context.view_layer.layer_collection)

    # Rodas montadas nas 4 posições (instâncias da mesma malha)
    wheels_col = new_collection("WheelAssembly", root)
    for axle, s, half_track in (("front", FRONT_AXLE_S, FRONT_HALF_TRACK), ("rear", REAR_AXLE_S, REAR_HALF_TRACK)):
        sources = built[("tyre", "slick", axle)] + built[("rim", "covered", axle)]
        for side in (1, -1):
            for src in sources:
                inst = bpy.data.objects.new("%s_%s" % (src.name, "L" if side > 0 else "R"), src.data)
                inst.location = P(side * half_track, s, WHEEL_RADIUS)
                if side < 0:
                    inst.rotation_euler = (0, 0, math.pi)
                wheels_col.objects.link(inst)
    for slot in ("tyre", "rim"):
        bpy.context.view_layer.layer_collection.children["F1Car"].children[slot].hide_viewport = True
        bpy.data.collections[slot].hide_render = True

    print("\nTriângulos por peça:")
    for k, v in total_tris.items():
        print("  %-28s %6d" % (k, v))
    if "--hash" in ARGS:
        for (slot, variant, axle), objs in built.items():
            print("HASH %s/%s%s %s" % (slot, variant, "_" + axle if axle else "", mesh_hash(objs)))
        return

    if SHEETS:
        render_sheets(built, SHEETS, SHEET_SLOTS)
        return

    if DO_RENDER:
        render_previews()

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print("salvo:", BLEND_PATH)


def render_previews():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_object_outline = True
    sh.object_outline_color = (0.02, 0.02, 0.05)
    sh.show_shadows = True
    sh.show_cavity = True
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.55, 0.7, 0.9)

    # Chão para referência
    ground_mesh = bpy.data.meshes.new("Ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=12)
    bm.to_mesh(ground_mesh)
    bm.free()
    ground = bpy.data.objects.new("Ground", ground_mesh)
    gmat = bpy.data.materials.new("GroundPreview")
    gmat.diffuse_color = (0.35, 0.37, 0.4, 1)
    ground_mesh.materials.append(gmat)
    scene.collection.objects.link(ground)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    os.makedirs(RENDER_DIR, exist_ok=True)

    views = {
        "front34": ((4.6, -6.2, 2.3), (0, -0.2, 0.35), 40),
        "side": ((8.5, 0.0, 0.9), (0, 0.0, 0.45), 40),
        "rear34": ((-4.4, 6.0, 2.6), (0, 0.4, 0.4), 40),
        "top": ((0.0, 0.01, 12.5), (0, 0.0, 0.0), 45),
        "front": ((0.0, -8.0, 0.9), (0, 0.0, 0.45), 30),
        "cockpit": ((1.6, -1.2, 2.0), (0, 0.1, 0.6), 35),
        "wheel": ((2.2, -2.6, 0.6), (FRONT_HALF_TRACK, -FRONT_AXLE_S, 0.36), 30),
    }
    for name, (loc, target, lens_deg) in views.items():
        cam.location = Vector(loc)
        direction = Vector(target) - Vector(loc)
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        cam_data.angle = math.radians(lens_deg)
        scene.render.filepath = os.path.join(RENDER_DIR, name + ".png")
        bpy.ops.render.render(write_still=True)
        print("  render:", scene.render.filepath)

    bpy.data.objects.remove(ground)
    bpy.data.objects.remove(cam)


XRAY_PARTS = ("Chassis", "Nose", "SteeringWheel", "Headrest", "Halo")


def driver_preview(out_dir):
    """Prévia do piloto (não altera os assets): monta o carro padrão com o piloto, exporta o piloto
    em <out_dir>/driver_preview.glb e renderiza vistas (sozinho, no carro e em raio-x). O .glb pode
    ser visto no jogo, sem trocar a peça, com tests/capture_driver.gd."""
    reset_scene()
    root = new_collection("F1Car")
    car_col = new_collection("car", root)
    for slot, variants in PART_BUILDERS.items():
        if slot != "driver":
            variants[DEFAULT_VARIANTS.get(slot, "standard")](car_col)
    for axle, s, half_track in (("front", FRONT_AXLE_S, FRONT_HALF_TRACK), ("rear", REAR_AXLE_S, REAR_HALF_TRACK)):
        for side in (1, -1):
            for obj in build_tyre(car_col, axle) + build_rim(car_col, "covered", axle):
                obj.location = P(side * half_track, s, WHEEL_RADIUS)
                if side < 0:
                    obj.rotation_euler = (0, 0, math.pi)
    new_col = new_collection("driver", root)
    new_objs = build_driver(new_col)
    os.makedirs(out_dir, exist_ok=True)
    export_glb(new_objs, os.path.join(out_dir, "driver_preview.glb"))
    print("triângulos do piloto:", mesh_stats(new_objs))

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "MATERIAL"
    sh.show_object_outline = True
    sh.object_outline_color = (0.02, 0.02, 0.05)
    sh.show_shadows = True
    sh.show_cavity = True
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.color = (0.55, 0.7, 0.9)
    ground_mesh = bpy.data.meshes.new("Ground")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=12)
    bm.to_mesh(ground_mesh)
    bm.free()
    ground = bpy.data.objects.new("Ground", ground_mesh)
    gmat = bpy.data.materials.new("GroundPreview")
    gmat.diffuse_color = (0.35, 0.37, 0.4, 1)
    ground_mesh.materials.append(gmat)
    scene.collection.objects.link(ground)
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    cols = {"car": car_col, "new": new_col}
    views = [
        # nome, câmera, alvo, ângulo, coleções visíveis, raio-x
        ("piloto_frente34", (1.7, -1.9, 1.2), (0, -0.3, 0.42), 38, ("new",), False),
        ("piloto_lado", (3.2, -0.38, 0.5), (0, -0.38, 0.45), 32, ("new",), False),
        ("piloto_tras34", (-1.4, 1.5, 1.3), (0, -0.2, 0.42), 38, ("new",), False),
        ("piloto_capacete", (0.62, -0.75, 0.9), (0, 0.1, 0.66), 30, ("new",), False),
        ("piloto_bota", (0.55, -1.5, 0.7), (0.0, -0.9, 0.36), 26, ("new",), False),
        ("piloto_bota_lado", (0.75, -0.95, 0.42), (0.1, -0.92, 0.36), 32, ("new",), False),
        ("piloto_juntas", (0.85, -0.45, 0.8), (0.1, 0.05, 0.42), 34, ("new",), False),
        ("carro_cockpit34", (1.6, -1.2, 2.0), (0, 0.1, 0.6), 35, ("car", "new"), False),
        ("carro_lado_raiox", (3.2, -0.45, 0.5), (0, -0.45, 0.45), 32, ("car", "new"), True),
        ("carro_frente", (0.0, -3.6, 1.25), (0, 0.0, 0.62), 22, ("car", "new"), False),
        ("carro_tras34", (-1.5, 2.1, 1.55), (0, 0.0, 0.6), 35, ("car", "new"), False),
        ("carro_topo", (0.0, 0.1, 3.2), (0, 0.1, 0.4), 30, ("car", "new"), False),
    ]
    for name, loc, target, lens_deg, visible, xray in views:
        for key, c in cols.items():
            c.hide_render = key not in visible
        for obj in car_col.objects:
            # No raio-x só a estrutura do cockpit (monocoque, bico, volante, halo)
            obj.hide_render = xray and not obj.name.startswith(XRAY_PARTS)
        sh.show_xray = xray
        sh.xray_alpha = 0.3
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        cam_data.angle = math.radians(lens_deg)
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        print("  render:", scene.render.filepath)


if __name__ == "__main__":
    if "--driver-preview" in ARGS:
        driver_preview(ARGS[ARGS.index("--driver-preview") + 1])
    else:
        main()
