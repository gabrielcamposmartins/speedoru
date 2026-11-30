"""Letreiro "RAINBOW RACEWAY" da Rainbow Raceway em letras 3D estufadas (fonte Bungee, de
assets/fonts/neon): duas linhas centradas, cada letra extrudada com a borda bem arredondada (um
balão), cor-de-rosa forte com a parte de cima mais clara, sobre uma silhueta branca mais larga atrás
(o contorno) e um coração estufado de cada lado.

Unidades da peça: a altura de uma letra é 1; o texto fica de pé (z para cima), de frente para -Y,
centrado em x e em z. A cor de vértice é a cor final (o candy.gdshader lê como sRGB).
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(os.path.dirname(HERE), "assets", "fonts", "neon", "Bungee-Regular.ttf")
LINES = (("RAINBOW", 0.63), ("RACEWAY", -0.63))
# Tamanho da fonte em que a altura das maiúsculas da Bungee dá 1 (no Blender ela sai com 0,294 no tamanho 1)
FONT_SIZE = 1.0 / 0.294
PINK_TOP = (1.0, 0.62, 0.8)
PINK = (1.0, 0.33, 0.62)
PINK_LOW = (0.92, 0.2, 0.52)
WHITE = (1.0, 0.97, 0.99)


def _text_mesh(name, body, extrude, bevel, offset, resolution=3):
    """Malha de uma linha de texto (plano XY, frente +Z), centrada em x, a base das letras em y = 0."""
    cu = bpy.data.curves.new(name + "_cu", "FONT")
    cu.body = body
    cu.font = bpy.data.fonts.load(FONT, check_existing=True)
    cu.align_x = "CENTER"
    cu.size = FONT_SIZE
    cu.extrude = extrude
    cu.bevel_depth = bevel
    cu.bevel_resolution = resolution
    cu.offset = offset
    cu.resolution_u = 6
    cu.space_character = 1.04
    obj = bpy.data.objects.new(name + "_txt", cu)
    bpy.context.scene.collection.objects.link(obj)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    bpy.data.objects.remove(obj)
    out = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(out)
    return out


def _paint(obj, fn):
    me = obj.data
    col = me.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
    rgba = []
    for v in me.vertices:
        rgba.extend(fn(v.co))
    col.data.foreach_set("color", rgba)
    me.color_attributes.active_color = col


def _mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[k] + (b[k] - a[k]) * t for k in range(3))


def _heart(name, center, size, depth):
    """Coração estufado no plano XY (frente +Z)."""
    pts = []
    n = 40
    for k in range(n):
        t = 2 * math.pi * k / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 32.0 * size, (y + 2.5) / 32.0 * size))
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = 6
    layers = []
    for r in range(rings + 1):
        a = math.pi * r / rings - math.pi * 0.5
        s = 0.5 + 0.5 * math.cos(a)
        layers.append([bm.verts.new((x * s + center[0], y * s + center[1], math.sin(a) * depth * 0.5 + center[2])) for x, y in pts])
    for r in range(rings):
        for k in range(n):
            k1 = (k + 1) % n
            bm.faces.new((layers[r][k], layers[r][k1], layers[r + 1][k1], layers[r + 1][k]))
    bm.faces.new(layers[0])
    bm.faces.new(list(reversed(layers[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def title():
    parts = []
    for body, y in LINES:
        # Letras estufadas: a frente quase toda em curva
        front = _text_mesh("t_" + body, body, 0.11, 0.075, 0.0)
        lo = min(v.co.y for v in front.data.vertices)
        hi = max(v.co.y for v in front.data.vertices)
        _paint(front, lambda co, lo=lo, hi=hi: (*(_mix(PINK_LOW, PINK, (co.y - lo) / (hi - lo) * 2.0) if (co.y - lo) / (hi - lo) < 0.5
                                                 else _mix(PINK, PINK_TOP, ((co.y - lo) / (hi - lo) - 0.5) * 2.0 * max(co.z / 0.185, 0.0))), 1.0))
        front.data.transform(Matrix.Translation((0, y - (lo + hi) * 0.5, 0.06)))
        # Silhueta branca mais larga, atrás (o contorno)
        back = _text_mesh("o_" + body, body, 0.05, 0.05, 0.07, 2)
        _paint(back, lambda co: (*WHITE, 1.0))
        back.data.transform(Matrix.Translation((0, y - (lo + hi) * 0.5, -0.1)))
        parts += [front, back]
    # Corações dos lados
    for s in (-1, 1):
        c = (s * 4.35, 0.25 + 0.3 * s, 0.02)
        h = _heart("heart%d" % s, c, 0.95, 0.42)
        _paint(h, lambda co: (*_mix(PINK, PINK_TOP, (co.z - 0.02) / 0.21), 1.0))
        h.data.transform(Matrix.Translation(c) @ Matrix.Rotation(-s * 0.3, 4, "Z") @ Matrix.Translation((-c[0], -c[1], -c[2])))
        parts.append(h)
    # De pé, de frente para -Y
    rot = Matrix.Rotation(math.radians(90.0), 4, "X")
    for o in parts:
        o.data.transform(rot)
    return parts


MODELS = {
    "title": {"build": title, "size": 1.0, "tris": 60000, "sharp": 38.0},
}
