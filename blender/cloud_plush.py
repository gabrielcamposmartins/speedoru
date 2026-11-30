"""Bichos de pelúcia da Rainbow Raceway (ursinho acenando, ursinho abraçando um coração, ursinho
comemorando com os dois braços para cima, ursinho dormindo de bruços e coelhinho acenando), em
unidades da peça: frente para -Y, z para cima, com a base em z = 0 e ~1 de altura (sentados).

Modelagem com metabolas (o corpo, a cabeça, as bochechas, o focinho, as orelhas, o topete, os braços,
as pernas e os pés gorduchos se fundem num corpo só, macio como o de uma pelúcia), convertidas em
malha; olhos com dois brilhos, nariz de coração, boca, corações nas solas dos pés, laço e o coração
abraçado são peças à parte, presas na superfície por raycast (Surf).

Cor de vértice (atributo "Color", por ponto, RGBA, em float: os valores intermediários chegam ao
shader como estão) para o plush.gdshader:
  R = peso do aceno: 1 no braço que acena (subindo suave desde o ombro), 0 no resto;
  G = parte clara (focinho, barriga, dentro das orelhas, solas dos pés, palmas): o pelo clareado;
  B = 0,5 rosado (bochechas coradas, nariz de coração, corações das solas) e 1 escuro (olhos, boca);
  A = destaque (laço, coração abraçado): a cor de destaque da instância.
A barriga leva um emblema desenhado no shader (arco-íris, coração, estrela, flor, sol ou lua): o UV
é a posição na barriga (BELLY[nome]: centro em z e raio; fora dela o UV vale 9), posto pelo
build_clouds.py depois da redução da malha.
O ombro do braço que acena fica em SHOULDER[nome] (unidades da peça), para o shader girar em volta
dele (no que comemora, o outro ombro é o espelho).
"""
import math

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# Ombro do braço que acena (unidades da peça, Blender: x, y, z)
SHOULDER = {
    "bear_wave": (-0.23, -0.02, 0.52),
    "bear_cheer": (-0.23, -0.02, 0.52),
    "bear_hug": (0.0, -0.05, 0.48),
    "bear_sleep": (0.0, 0.0, 0.2),
    "bunny_wave": (-0.2, -0.02, 0.47),
}
# Emblema da barriga: (z do centro, raio, y máximo da frente); sem a entrada, a peça não tem emblema
BELLY = {
    "bear_wave": (0.3, 0.15, -0.06),
    "bear_cheer": (0.3, 0.15, -0.06),
    "bear_hug": (0.3, 0.15, -0.06),
    "bunny_wave": (0.27, 0.128, -0.05),
}
ROSE = 0.5


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


# Com limiar baixo cada elemento aparece com ~0,88 do raio e os campos se somam até o raio inteiro:
# as partes vizinhas se fundem macias. RADIUS compensa (o raio pedido é o que aparece).
THRESHOLD = 0.1
RADIUS = 1.13


def _quat_to(direction):
    """Rotação que leva o eixo X para `direction` (as cápsulas das metabolas são ao longo de X)."""
    d = Vector(direction).normalized()
    return Vector((1, 0, 0)).rotation_difference(d)


def _capsule(mb, a, b, radius, stiffness=2.0):
    a = Vector(a)
    b = Vector(b)
    el = mb.elements.new(type="CAPSULE")
    el.co = (a + b) * 0.5
    el.radius = radius * RADIUS
    el.size_x = (b - a).length * 0.5
    el.rotation = _quat_to(b - a)
    el.stiffness = stiffness
    return el


def _ball(mb, c, radius, stiffness=2.0):
    el = mb.elements.new(type="BALL")
    el.co = c
    el.radius = radius * RADIUS
    el.stiffness = stiffness
    return el


def _ellipsoid(mb, c, radius, size, stiffness=2.0, rot=None):
    el = mb.elements.new(type="ELLIPSOID")
    el.co = c
    el.radius = radius * RADIUS
    el.size_x, el.size_y, el.size_z = size
    el.stiffness = stiffness
    if rot is not None:
        el.rotation = rot
    return el


def _meta_to_mesh(name, build, resolution=0.012):
    data = bpy.data.metaballs.new(name + "_meta")
    data.resolution = resolution
    data.render_resolution = resolution
    data.threshold = THRESHOLD
    build(data)
    obj = bpy.data.objects.new(name + "_meta", data)
    bpy.context.scene.collection.objects.link(obj)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    bpy.data.objects.remove(obj)
    out = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(out)
    return out


class Surf:
    """Superfície do corpo, para prender olhos, nariz e boca: o ponto que um raio acerta."""

    def __init__(self, obj):
        self.bm = bmesh.new()
        self.bm.from_mesh(obj.data)
        self.tree = BVHTree.FromBMesh(self.bm)

    def hit(self, origin, direction):
        co, normal, _i, _d = self.tree.ray_cast(Vector(origin), Vector(direction).normalized())
        if co is None:
            return Vector(origin), -Vector(direction).normalized()
        return co, normal

    def front(self, x, z):
        """Ponto da frente (lado -Y) em (x, z) e a normal ali."""
        return self.hit((x, -3.0, z), (0, 1, 0))

    def y(self, x, z):
        return self.front(x, z)[0].y


def _sphere(name, center, radius, scale=(1, 1, 1), segs=20, rings=12, facing=None):
    """Esfera achatada; com `facing`, o eixo -Y da peça (o achatado) vira para essa direção."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    rot = Vector((0, -1, 0)).rotation_difference(Vector(facing).normalized()) if facing is not None else None
    for v in bm.verts:
        co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
        if rot is not None:
            co = rot @ co
        v.co = co + Vector(center)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _heart(name, center, size, depth, facing=(0, -1, 0)):
    """Coração com volume (prisma arredondado nas bordas) de pé, virado para `facing`."""
    pts = []
    n = 48
    for k in range(n):
        t = 2 * math.pi * k / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 32.0 * size, (y + 2.5) / 32.0 * size))
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = 5
    layers = []
    for r in range(rings + 1):
        a = math.pi * r / rings - math.pi * 0.5
        z = math.sin(a) * depth * 0.5
        s = 0.55 + 0.45 * math.cos(a)
        layers.append([bm.verts.new((x * s, z, y * s)) for x, y in pts])
    for r in range(rings):
        for k in range(n):
            k1 = (k + 1) % n
            bm.faces.new((layers[r][k], layers[r][k1], layers[r + 1][k1], layers[r + 1][k]))
    bm.faces.new(layers[0])
    bm.faces.new(list(reversed(layers[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    rot = Vector((0, -1, 0)).rotation_difference(Vector(facing).normalized())
    for v in bm.verts:
        v.co = rot @ v.co + Vector(center)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _tube(name, points, radius, sides=6):
    """Tubo fino pelos pontos (boca, olhos fechados)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rows = []
    for k, c in enumerate(points):
        c = Vector(c)
        a = Vector(points[min(k + 1, len(points) - 1)]) - Vector(points[max(k - 1, 0)])
        a.normalize()
        u = a.cross(Vector((0, 1, 0)))
        if u.length < 1e-4:
            u = Vector((1, 0, 0))
        u.normalize()
        w = a.cross(u)
        taper = 0.55 + 0.45 * math.sin(math.pi * k / (len(points) - 1))
        rows.append([bm.verts.new(c + (u * math.cos(2 * math.pi * q / sides) + w * math.sin(2 * math.pi * q / sides)) * radius * taper)
                     for q in range(sides)])
    for k in range(len(rows) - 1):
        for q in range(sides):
            q1 = (q + 1) % sides
            bm.faces.new((rows[k][q], rows[k][q1], rows[k + 1][q1], rows[k + 1][q]))
    bm.faces.new(rows[0])
    bm.faces.new(list(reversed(rows[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _arm_weight(co, shoulder, hand, reach=0.16):
    """Peso do aceno: sobe do ombro para a mão, só perto do braço (distância ao segmento < reach)."""
    a = Vector(shoulder)
    b = Vector(hand)
    ab = b - a
    t = max(0.0, min(1.0, (Vector(co) - a).dot(ab) / ab.length_squared))
    d = (Vector(co) - (a + ab * t)).length
    return smooth(0.0, 0.45, t) * (1.0 - smooth(reach * 0.8, reach * 1.15, d))


def _paint(obj, fn):
    me = obj.data
    col = me.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
    rgba = []
    for v in me.vertices:
        rgba.extend(fn(v.co))
    col.data.foreach_set("color", rgba)
    me.color_attributes.active_color = col


def _solid(obj, r=0.0, g=0.0, b=0.0, a=0.0):
    _paint(obj, lambda co: (r, g, b, a))


def _disc(co, center, r0, r1):
    return 1.0 - smooth(r0, r1, (Vector(co) - Vector(center)).length)


# ---------------------------------------------------------------------------
# Rosto e detalhes presos na superfície
# ---------------------------------------------------------------------------
def _eyes(surf, prefix, eye_x, eye_z, radius=0.043):
    parts = []
    for s in (-1, 1):
        co, n = surf.front(eye_x * s, eye_z)
        eye = _sphere(prefix + "_eye%d" % s, co - n * radius * 0.12, radius, (1.0, 0.5, 1.22), facing=n)
        _solid(eye, b=1.0)
        out = co + n * radius * 0.46
        hl = _sphere(prefix + "_hl%d" % s, out + Vector((0.014, 0, 0.018)), radius * 0.33, (1, 0.6, 1), segs=10, rings=8, facing=n)
        _solid(hl, g=1.0)
        hl2 = _sphere(prefix + "_hm%d" % s, out + Vector((-0.012, 0, -0.016)), radius * 0.17, (1, 0.6, 1), segs=8, rings=6, facing=n)
        _solid(hl2, g=1.0)
        parts += [eye, hl, hl2]
    return parts


def _closed_eyes(surf, prefix, eye_x, eye_z, width=0.05):
    """Olhos fechados: um arco para baixo (dormindo sorrindo)."""
    parts = []
    for s in (-1, 1):
        pts = []
        for k in range(9):
            t = k / 8.0 - 0.5
            x = eye_x * s + t * width * 2.0
            z = eye_z - 0.022 * math.cos(t * math.pi)
            co, n = surf.front(x, z)
            pts.append(co + n * 0.004)
        o = _tube(prefix + "_lid%d" % s, pts, 0.0075)
        _solid(o, b=1.0)
        parts.append(o)
    return parts


def _heart_nose(surf, prefix, z, size=0.085):
    co, n = surf.front(0.0, z)
    nose = _heart(prefix + "_nose", co - n * 0.004, size, size * 0.5, facing=n)
    _solid(nose, b=ROSE)
    hl = _sphere(prefix + "_nhl", co + n * size * 0.2 + Vector((0.012, 0, 0.014)), size * 0.11, (1, 0.6, 1), segs=8, rings=6, facing=n)
    _solid(hl, g=1.0)
    return [nose, hl]


def _mouth(surf, prefix, z, half=0.03, drop=0.024):
    """Boquinha em "w": dois arcos debaixo do nariz, mais o tracinho que desce dele."""
    parts = []
    for s in (-1, 1):
        pts = []
        for k in range(9):
            t = k / 8.0
            a = math.pi * (1.0 + t)
            x = s * (half * 0.5 + half * 0.5 * math.cos(a))
            zz = z + drop * math.sin(a)
            co, n = surf.front(x, zz)
            pts.append(co + n * 0.003)
        o = _tube(prefix + "_mouth%d" % s, pts, 0.0062)
        _solid(o, b=1.0)
        parts.append(o)
    return parts


def _sole_hearts(prefix, feet, size=0.11):
    """Coração rosado na sola de cada pé (`feet`: pontos da sola e a direção para onde ela olha)."""
    parts = []
    for k, (co, n) in enumerate(feet):
        h = _heart(prefix + "_sole%d" % k, Vector(co), size, 0.02, facing=n)
        _solid(h, b=ROSE)
        parts.append(h)
    return parts


def _bow(prefix, center, size=0.07, wave_weight=0.0):
    parts = []
    cx, cy, cz = center
    for s in (-1, 1):
        lobe = _sphere(prefix + "_bow%d" % s, (cx + s * size * 0.85, cy, cz), size, (1.0, 0.55, 0.7))
        _solid(lobe, r=wave_weight, a=1.0)
        parts.append(lobe)
    knot = _sphere(prefix + "_knot", (cx, cy - 0.01, cz), size * 0.42)
    _solid(knot, r=wave_weight, a=1.0)
    parts.append(knot)
    return parts


# ---------------------------------------------------------------------------
# Ursinho (sentado)
# ---------------------------------------------------------------------------
WAVE_HAND = (-0.4, -0.075, 0.815)
FEET = ((0.175, -0.395, 0.135), (-0.175, -0.395, 0.135))


def _bear_head(mb, c=(0.0, -0.02, 0.745)):
    cx, cy, cz = c
    _ellipsoid(mb, c, 0.265, (1.08, 0.97, 0.95))
    for s in (-1, 1):
        _ball(mb, (cx + 0.135 * s, cy - 0.105, cz - 0.08), 0.118, 1.6)
    _ellipsoid(mb, (cx, cy - 0.205, cz - 0.09), 0.105, (1.3, 0.85, 0.82))
    # Orelhas redondas
    for s in (-1, 1):
        _ellipsoid(mb, (cx + 0.215 * s, cy + 0.025, cz + 0.21), 0.1, (1.0, 0.6, 1.0), 2.4)
    # Topete: uma mecha gordinha enrolada para a frente
    _capsule(mb, (cx, cy - 0.05, cz + 0.235), (cx + 0.03, cy - 0.115, cz + 0.268), 0.042, 2.2)
    _ball(mb, (cx + 0.045, cy - 0.15, cz + 0.248), 0.037, 2.2)


def _bear_body(mb, pose):
    # Tronco (sentado), barriga gorducha e quadril
    _ellipsoid(mb, (0, 0.0, 0.31), 0.27, (1.05, 0.95, 1.1))
    _ball(mb, (0, -0.085, 0.27), 0.205)
    _ellipsoid(mb, (0, 0.02, 0.15), 0.235, (1.2, 1.0, 0.62))
    _bear_head(mb)
    # Pernas para a frente e os pés grandes de sola virada para a frente
    for s in (-1, 1):
        _capsule(mb, (0.14 * s, -0.08, 0.125), (0.17 * s, -0.33, 0.115), 0.112)
        _ellipsoid(mb, (FEET[0][0] * s, FEET[0][1], FEET[0][2]), 0.125, (0.95, 0.7, 1.12))
    # Rabinho
    _ball(mb, (0, 0.285, 0.14), 0.065, 1.6)
    # Braços roliços com a pata
    if pose == "wave":
        _capsule(mb, (0.24, -0.02, 0.5), (0.265, -0.2, 0.31), 0.098)
        _ball(mb, (0.265, -0.225, 0.285), 0.108)
    if pose in ("wave", "cheer"):
        for s in ((-1,) if pose == "wave" else (-1, 1)):
            _capsule(mb, (0.235 * s, -0.02, 0.52), (0.385 * s, -0.07, 0.775), 0.098)
            _ball(mb, (-WAVE_HAND[0] * s, WAVE_HAND[1], WAVE_HAND[2]), 0.112)
    if pose == "hug":  # os dois braços para a frente, em volta do coração
        for s in (-1, 1):
            _capsule(mb, (0.235 * s, -0.04, 0.5), (0.16 * s, -0.28, 0.43), 0.096)
            _ball(mb, (0.125 * s, -0.305, 0.43), 0.102)


def _bear_paint(pose):
    shoulder = Vector(SHOULDER["bear_wave"])

    def fn(co):
        x, y, z = co
        light = 0.0
        # Focinho
        light = max(light, _disc(co, (0, -0.255, 0.652), 0.09, 0.118))
        # Barriga (oval na frente)
        if y < -0.05:
            e = math.hypot(x / 0.175, (z - 0.295) / 0.19)
            light = max(light, 1.0 - smooth(0.88, 1.04, e))
        # Dentro das orelhas (face da frente)
        for s in (-1, 1):
            if y < 0.0:
                light = max(light, 1.0 - smooth(0.046, 0.064, math.hypot(x - 0.215 * s, z - 0.955)))
        # Solas dos pés (face da frente)
        for s in (-1, 1):
            if y < -0.44:
                light = max(light, 1.0 - smooth(0.075, 0.095, math.hypot((x - 0.175 * s) / 0.85, z - 0.135)))
        # Bochechas coradas
        blush = 0.0
        for s in (-1, 1):
            blush = max(blush, _disc(co, (0.185 * s, -0.215, 0.652), 0.022, 0.062))
        blush *= 1.0 - light
        # Braço(s) que acenam e a palma
        wave = 0.0
        if pose in ("wave", "cheer"):
            for s in ((1,) if pose == "wave" else (1, -1)):
                mirrored = (x * s, y, z)
                wave = max(wave, _arm_weight(mirrored, shoulder, WAVE_HAND))
                light = max(light, _disc(mirrored, (WAVE_HAND[0] - 0.005, WAVE_HAND[1] - 0.09, WAVE_HAND[2] + 0.01), 0.055, 0.072))
        return (wave, light, blush * ROSE * 0.9, 0.0)
    return fn


def _bear_face(body, prefix):
    surf = Surf(body)
    parts = _eyes(surf, prefix, 0.1, 0.775)
    parts += _heart_nose(surf, prefix, 0.672)
    parts += _mouth(surf, prefix, 0.622)
    feet = []
    for f in FEET:
        co, n = surf.hit((f[0], -3.0, f[2]), (0, 1, 0))
        feet.append((co + n * 0.004, n))
    parts += _sole_hearts(prefix, feet)
    return parts


def bear_wave():
    body = _meta_to_mesh("bear_wave", lambda mb: _bear_body(mb, "wave"))
    _paint(body, _bear_paint("wave"))
    return [body] + _bear_face(body, "bw")


def bear_cheer():
    body = _meta_to_mesh("bear_cheer", lambda mb: _bear_body(mb, "cheer"))
    _paint(body, _bear_paint("cheer"))
    return [body] + _bear_face(body, "bc")


def bear_hug():
    body = _meta_to_mesh("bear_hug", lambda mb: _bear_body(mb, "hug"))
    _paint(body, _bear_paint("hug"))
    heart = _heart("bh_heart", (0, -0.32, 0.37), 0.38, 0.12)
    _solid(heart, a=1.0)
    return [body] + _bear_face(body, "bh") + [heart]


# ---------------------------------------------------------------------------
# Ursinho dormindo (de bruços, a cabeça apoiada nas patas)
# ---------------------------------------------------------------------------
SLEEP_HEAD = (0.0, -0.3, 0.3)


def _sleep_body(mb):
    _ellipsoid(mb, (0, 0.14, 0.2), 0.25, (1.05, 1.45, 0.8))
    _ball(mb, (0, 0.3, 0.24), 0.2)
    _bear_head(mb, SLEEP_HEAD)
    # Patas da frente dobradas sob o queixo
    for s in (-1, 1):
        _capsule(mb, (0.21 * s, -0.12, 0.1), (0.13 * s, -0.47, 0.085), 0.08)
        _ball(mb, (0.1 * s, -0.5, 0.085), 0.088)
    # Pernas para trás com as solas para cima
    for s in (-1, 1):
        _capsule(mb, (0.16 * s, 0.38, 0.12), (0.21 * s, 0.6, 0.11), 0.1)
        _ellipsoid(mb, (0.215 * s, 0.66, 0.13), 0.115, (0.95, 1.1, 0.72))
    _ball(mb, (0, 0.52, 0.34), 0.065, 1.6)


def _sleep_paint(co):
    x, y, z = co
    hx, hy, hz = SLEEP_HEAD
    light = _disc(co, (hx, hy - 0.235, hz - 0.093), 0.09, 0.118)
    for s in (-1, 1):
        if y < hy + 0.02:
            light = max(light, 1.0 - smooth(0.046, 0.064, math.hypot(x - 0.215 * s, z - (hz + 0.21))))
        # Solas (viradas para cima e para trás)
        if z > 0.16 and y > 0.56:
            light = max(light, 1.0 - smooth(0.07, 0.09, math.hypot(x - 0.215 * s, (y - 0.67) / 1.1)))
    blush = 0.0
    for s in (-1, 1):
        blush = max(blush, _disc(co, (0.185 * s, hy - 0.195, hz - 0.093), 0.022, 0.062))
    return (0.0, light, blush * (1.0 - light) * ROSE * 0.9, 0.0)


def bear_sleep():
    body = _meta_to_mesh("bear_sleep", _sleep_body)
    _paint(body, _sleep_paint)
    surf = Surf(body)
    hz = SLEEP_HEAD[2]
    parts = _closed_eyes(surf, "bs", 0.1, hz + 0.03)
    parts += _heart_nose(surf, "bs", hz - 0.073)
    parts += _mouth(surf, "bs", hz - 0.123)
    feet = []
    for s in (-1, 1):
        co, n = surf.hit((0.215 * s, 0.67, 3.0), (0, 0, -1))
        feet.append((co + n * 0.004, n))
    parts += _sole_hearts("bs", feet, 0.1)
    return [body] + parts


# ---------------------------------------------------------------------------
# Coelhinho
# ---------------------------------------------------------------------------
BUNNY_HAND = (-0.36, -0.07, 0.74)
BUNNY_FEET = ((0.145, -0.385, 0.1), (-0.145, -0.385, 0.1))


def _bunny_body(mb):
    _ellipsoid(mb, (0, 0.0, 0.28), 0.245, (1.03, 0.94, 1.1))
    _ball(mb, (0, -0.075, 0.24), 0.185)
    _ellipsoid(mb, (0, 0.02, 0.13), 0.215, (1.18, 1.0, 0.62))
    # Cabeça, bochechas fofas e focinho curto
    _ellipsoid(mb, (0, -0.02, 0.67), 0.24, (1.06, 0.97, 0.94))
    for s in (-1, 1):
        _ball(mb, (0.115 * s, -0.125, 0.6), 0.112, 1.6)
    _ellipsoid(mb, (0, -0.2, 0.6), 0.08, (1.2, 0.8, 0.75))
    # Orelhas compridas (uma dobradinha na ponta)
    _capsule(mb, (0.085, 0.0, 0.84), (0.12, 0.02, 1.12), 0.06, 2.2)
    _capsule(mb, (-0.085, 0.0, 0.84), (-0.15, 0.02, 1.04), 0.06, 2.2)
    _capsule(mb, (-0.15, 0.02, 1.04), (-0.245, 0.04, 1.075), 0.054, 2.2)
    for s in (-1, 1):
        _capsule(mb, (0.12 * s, -0.08, 0.105), (0.14 * s, -0.31, 0.09), 0.095)
        _ellipsoid(mb, (BUNNY_FEET[0][0] * s, BUNNY_FEET[0][1], BUNNY_FEET[0][2]), 0.1, (0.9, 0.75, 1.25))
    # Rabinho de algodão
    _ball(mb, (0, 0.26, 0.13), 0.09, 1.6)
    _capsule(mb, (0.205, -0.02, 0.45), (0.215, -0.18, 0.28), 0.082)
    _ball(mb, (0.215, -0.2, 0.26), 0.09)
    _capsule(mb, (-0.205, -0.02, 0.47), (-0.345, -0.065, 0.705), 0.082)
    _ball(mb, BUNNY_HAND, 0.095)


def _bunny_paint():
    shoulder = Vector(SHOULDER["bunny_wave"])

    def fn(co):
        x, y, z = co
        light = _disc(co, (0, -0.225, 0.595), 0.07, 0.095)
        if y < -0.05:
            e = math.hypot(x / 0.15, (z - 0.265) / 0.165)
            light = max(light, 1.0 - smooth(0.88, 1.04, e))
        # Dentro das orelhas (frente): uma faixa ao longo de cada uma
        if y < -0.015 and z > 0.86:
            light = max(light, 0.9)
        # Rabinho de algodão e as solas
        if y > 0.27:
            light = max(light, 1.0)
        for s in (-1, 1):
            if y < -0.42:
                light = max(light, 1.0 - smooth(0.06, 0.078, math.hypot((x - 0.145 * s) / 0.8, (z - 0.1) / 1.2)))
        blush = 0.0
        for s in (-1, 1):
            blush = max(blush, _disc(co, (0.165 * s, -0.2, 0.588), 0.02, 0.056))
        wave = _arm_weight(co, shoulder, BUNNY_HAND, 0.135)
        light = max(light, _disc(co, (BUNNY_HAND[0] - 0.004, BUNNY_HAND[1] - 0.064, BUNNY_HAND[2] + 0.008), 0.04, 0.054))
        return (wave, light, blush * (1.0 - light) * ROSE * 0.9, 0.0)
    return fn


def bunny_wave():
    body = _meta_to_mesh("bunny_wave", _bunny_body)
    _paint(body, _bunny_paint())
    surf = Surf(body)
    parts = _eyes(surf, "bn", 0.088, 0.69, 0.04)
    parts += _heart_nose(surf, "bn", 0.615, 0.055)
    parts += _mouth(surf, "bn", 0.578, 0.024, 0.018)
    # Dentinhos
    for s in (-1, 1):
        co, n = surf.front(0.012 * s, 0.556)
        t = _sphere("bn_tooth%d" % s, co + n * 0.002, 0.013, (0.9, 0.5, 1.4), segs=8, rings=6, facing=n)
        _solid(t, g=1.0)
        parts.append(t)
    feet = []
    for f in BUNNY_FEET:
        co, n = surf.hit((f[0], -3.0, f[2]), (0, 1, 0))
        feet.append((co + n * 0.004, n))
    parts += _sole_hearts("bn", feet, 0.085)
    return [body] + parts + _bow("bn", (0.11, -0.03, 0.86), 0.055)


MODELS = {
    "bear_wave": {"build": bear_wave, "size": 1.0, "tris": 10000, "base": True},
    "bear_cheer": {"build": bear_cheer, "size": 1.0, "tris": 10000, "base": True},
    "bear_hug": {"build": bear_hug, "size": 1.0, "tris": 10000, "base": True},
    "bear_sleep": {"build": bear_sleep, "size": 1.0, "tris": 9000, "base": True},
    "bunny_wave": {"build": bunny_wave, "size": 1.0, "tris": 9000, "base": True},
}
