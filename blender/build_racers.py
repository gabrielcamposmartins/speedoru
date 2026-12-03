"""Pilotos padronizados (racer-guy e racer-girl) a partir dos modelos baixados.

    blender -b -P blender/build_racers.py                       # tudo (modelos, peças do carro, equipe de box)
    blender -b -P blender/build_racers.py -- --renders <pasta>  # + renders de conferência
    blender -b -P blender/build_racers.py -- --stage=rig        # para depois de uma etapa (rig, mesh, uv)

Fontes (blender/racers_src): racer-guy/driver.blend (peças rígidas soltas, sem esqueleto, ~1,4 mil
triângulos) e racer-girl/Racer_girl.fbx (malha única de 21 mil triângulos, esqueleto Biped).

O que sai igual nos dois:
* TAMANHO: STD_HEIGHT até o topo do capacete, pés no chão, de frente para -Y (no Godot, +Z).
* ESQUELETO: os mesmos 21 ossos (nomes do SkeletonProfileHumanoid do Godot), a mesma hierarquia e
  a mesma regra de orientação; as juntas ficam onde estão em cada modelo (as proporções de cada
  um são mantidas). Como as animações do glTF guardam a rotação local de cada osso, a mesma
  animação serve nos dois.
* MALHA: as mesmas peças, com os mesmos nomes e o mesmo orçamento de triângulos por peça (BUDGET).
* UV: o mesmo atlas (CHARTS), por projeção anatômica: a mesma skin veste os dois.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(HERE, "racers_src")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg_value(name, default=None):
    for a in ARGS:
        if a.startswith(name + "="):
            return a.split("=", 1)[1]
    if name in ARGS and ARGS.index(name) + 1 < len(ARGS):
        return ARGS[ARGS.index(name) + 1]
    return default


RENDERS = arg_value("--renders")
# --root <pasta>: escreve os assets noutra cópia do projeto (para testar com o editor aberto)
OUT_ROOT = arg_value("--root") or ROOT
STAGE = arg_value("--stage", "all")

# Altura até o topo do capacete (m).
STD_HEIGHT = 1.78
# Peças (nó da malha -> triângulos). Os nomes começam com "Driver": o carro trata essas malhas
# como peças que se mexem; "DriverHelmet*" e "DriverHead" somem na câmera do piloto.
PARTS = ["DriverHelmet", "DriverHelmetVisor", "DriverHelmetOrnaments", "DriverHead", "DriverSuit",
         "DriverGloves", "DriverBoots", "DriverHans"]
BUDGET = {"DriverHelmet": 900, "DriverHelmetVisor": 150, "DriverHelmetOrnaments": 350, "DriverHead": 300,
          "DriverSuit": 2800, "DriverGloves": 800, "DriverBoots": 500, "DriverHans": 200}

SIDES = (("Left", 1.0), ("Right", -1.0))
CENTER_BONES = ["Hips", "Spine", "Chest", "Neck", "Head"]
SIDE_BONES = ["Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "Toes"]
BONES = CENTER_BONES + [s + b for s, _ in SIDES for b in SIDE_BONES]
FWD = Vector((0.0, -1.0, 0.0))
UP = Vector((0.0, 0.0, 1.0))


def log(*a):
    print("[racers]", *a)
    sys.stdout.flush()


# ---------------------------------------------------------------------------
# Utilidades de cena e malha
# ---------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def activate(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def new_object(name, bm, col=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    ob = bpy.data.objects.new(name, me)
    (col or bpy.context.scene.collection).objects.link(ob)
    return ob


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def world_points(ob):
    return [ob.matrix_world @ v.co for v in ob.data.vertices]


def bbox(points):
    mn = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    mx = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return mn, mx


def centroid(points):
    return sum(points, Vector()) / len(points)


def pca_axis(points):
    """Eixos de uma nuvem de pontos: (o de maior variação, o de menor). Iteração de potência
    (o eigh do numpy que vem no Blender não converge depois de importar FBX)."""
    c = centroid(points)
    cov = Matrix(((0.0,) * 3,) * 3)
    for p in points:
        d = p - c
        for i in range(3):
            for k in range(3):
                cov[i][k] += d[i] * d[k]

    def dominant(m):
        v = Vector((0.577, 0.577, 0.577))
        for _ in range(200):
            w = m @ v
            if w.length < 1e-20:
                break
            v = w.normalized()
        return v

    major = dominant(cov)
    trace = cov[0][0] + cov[1][1] + cov[2][2]
    minor = dominant(Matrix.Identity(3) * trace - cov)
    return major, minor


def ends(points, axis, frac=0.12):
    """Centros das duas pontas da nuvem ao longo do eixo: (ponta de menor projeção, de maior)."""
    proj = sorted(((p.dot(axis), p) for p in points), key=lambda t: t[0])
    n = max(3, int(len(proj) * frac))
    return centroid([p for _, p in proj[:n]]), centroid([p for _, p in proj[-n:]])


def components(bm):
    """Componentes conexos (listas de faces) de um bmesh."""
    seen = set()
    out = []
    for f in bm.faces:
        if f.index in seen:
            continue
        seen.add(f.index)
        stack = [f]
        comp = []
        while stack:
            a = stack.pop()
            comp.append(a)
            for v in a.verts:
                for o in v.link_faces:
                    if o.index not in seen:
                        seen.add(o.index)
                        stack.append(o)
        out.append(comp)
    return out


def split_faces(ob, groups):
    """Divide a malha em novos objetos: groups = {nome: [índices de face]}. Mantém pesos e UV."""
    out = {}
    for name, idx in groups.items():
        if not idx:
            continue
        keep = set(idx)
        dup = ob.copy()
        dup.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(dup)
        bm = bmesh.new()
        bm.from_mesh(dup.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
        bm.to_mesh(dup.data)
        bm.free()
        dup.name = name
        out[name] = dup
    return out


def join(objs, name):
    """Junta os objetos (pesos preservados) num só."""
    objs = [o for o in objs if o is not None]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def apply_transform(ob):
    # (matrix_basis: o matrix_world de um objeto recém-ligado à cena ainda não foi calculado)
    ob.data.transform(ob.matrix_basis)
    ob.matrix_basis = Matrix.Identity(4)


def set_weights(ob, weights):
    """weights: lista (por vértice) de {osso: peso}."""
    ob.vertex_groups.clear()
    groups = {}
    for i, w in enumerate(weights):
        # (no máximo 4 ossos por vértice, como no glTF)
        w = dict(sorted(w.items(), key=lambda t: -t[1])[:4])
        total = sum(w.values()) or 1.0
        for bone, value in w.items():
            if value / total < 0.01:
                continue
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([i], value / total, "REPLACE")


def segment_distance(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-12)))
    return (p - (a + ab * t)).length


def chain_weights(points, rig, allowed, power=6.0):
    """Pesos por distância aos ossos permitidos (os dois mais próximos): rígido no meio de cada
    osso e meio a meio na junta, para as peças soltas dobrarem juntas."""
    out = []
    for p in points:
        raw = sorted(((1.0 / (segment_distance(p, *rig[b]) ** power + 1e-12), b) for b in allowed), reverse=True)[:2]
        total = sum(w for w, _ in raw)
        out.append({b: w / total for w, b in raw})
    return out


# ---------------------------------------------------------------------------
# Esqueleto padrão
# ---------------------------------------------------------------------------
def bone_table(j):
    """Juntas (dict de Vector) -> {osso: (cabeça, cauda)} do esqueleto padrão. As juntas dos dois
    lados são espelhadas (média) e as do centro ficam em x = 0."""
    def c(name):
        v = j[name]
        return Vector((0.0, v.y, v.z))

    def s(name, sign):
        a, b = j[name + "_L"], j[name + "_R"]
        return Vector((sign * (abs(a.x) + abs(b.x)) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2))

    t = {"Hips": (c("hips"), c("spine")), "Spine": (c("spine"), c("chest")), "Chest": (c("chest"), c("neck")),
         "Neck": (c("neck"), c("head")), "Head": (c("head"), c("head_top"))}
    for side, sign in SIDES:
        t[side + "Shoulder"] = (s("clav", sign), s("shoulder", sign))
        t[side + "UpperArm"] = (s("shoulder", sign), s("elbow", sign))
        t[side + "LowerArm"] = (s("elbow", sign), s("wrist", sign))
        t[side + "Hand"] = (s("wrist", sign), s("knuckle", sign))
        t[side + "UpperLeg"] = (s("hip", sign), s("knee", sign))
        t[side + "LowerLeg"] = (s("knee", sign), s("ankle", sign))
        t[side + "Foot"] = (s("ankle", sign), s("ball", sign))
        t[side + "Toes"] = (s("ball", sign), s("toe", sign))
    return t


def bone_parent(name):
    if name in CENTER_BONES:
        k = CENTER_BONES.index(name)
        return CENTER_BONES[k - 1] if k else None
    side = "Left" if name.startswith("Left") else "Right"
    part = name[len(side):]
    return {"Shoulder": "Chest", "UpperArm": side + "Shoulder", "LowerArm": side + "UpperArm",
            "Hand": side + "LowerArm", "UpperLeg": "Hips", "LowerLeg": side + "UpperLeg",
            "Foot": side + "LowerLeg", "Toes": side + "Foot"}[part]


def roll_reference(name):
    """Para onde aponta o eixo Z de cada osso (a mesma regra nos dois modelos)."""
    return UP if name.endswith(("Foot", "Toes")) else FWD


# Para onde olha a palma de cada mão em repouso (por modelo: {"L": Vector, "R": Vector}). O osso
# da mão é orientado por ela: a palma é sempre +X do osso na mão esquerda e -X na direita, seja
# qual for o jeito das mãos no modelo de origem (poses e IK do volante contam com isso).
PALMS = {}
PALM_NOW = {}


def default_palms():
    """Palmas viradas para o corpo (como no racer-guy)."""
    return {"L": Vector((-1.0, 0.0, 0.0)), "R": Vector((1.0, 0.0, 0.0))}


def hand_roll(name, direction):
    """Eixo Z do osso da mão para a palma ficar em ±X."""
    key = "L" if name.startswith("Left") else "R"
    palm = perp(PALM_NOW[key], direction)
    return palm.cross(direction) if key == "L" else direction.cross(palm)


def perp(v, axis):
    axis = Vector(axis).normalized()
    v = Vector(v) - axis * Vector(v).dot(axis)
    return v.normalized()


def make_rig(table, name="DriverRig"):
    data = bpy.data.armatures.new(name)
    rig = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(rig)
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in BONES:
        head, tail = table[bone]
        eb = data.edit_bones.new(bone)
        eb.head = head
        eb.tail = tail
        parent = bone_parent(bone)
        if parent:
            eb.parent = data.edit_bones[parent]
            eb.use_connect = (eb.parent.tail - eb.head).length < 1e-5
    for bone in BONES:
        eb = data.edit_bones[bone]
        if bone.endswith("Hand") and PALM_NOW:
            eb.align_roll(hand_roll(bone, eb.tail - eb.head))
        else:
            eb.align_roll(roll_reference(bone))
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def bind(ob, rig):
    ob.parent = rig
    ob.matrix_parent_inverse = Matrix.Identity(4)
    for m in list(ob.modifiers):
        if m.type == "ARMATURE":
            ob.modifiers.remove(m)
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig


# ---------------------------------------------------------------------------
# racer-guy: peças rígidas -> peças padrão + juntas + pesos
# ---------------------------------------------------------------------------
# Onde fica o pulso do racer-guy ao longo da luva do modelo (0 = boca do cano, 1 = ponta do punho)
# e quanto a mão emprestada da racer-girl cresce para virar a mão enluvada dele.
WRIST_AT = 0.76
HAND_SCALE = 1.18

GUY_PIECES = {
    "COLLARE_HANS1": "hans", "Driver_Body": "thigh", "Driver_Body1": "thigh", "head": "head",
    "HELMET_GLASS_SUB0": "visor", "HELMET_GLASS_SUB1": "visor", "HELMET_SUB0": "helmet",
    "HELMET_SUB1": "ornament", "polymsh_detached1": "upper_arm", "polymsh_detached5": "upper_arm",
    "polymsh_detached2": "waist", "polymsh_detached3": "pelvis", "polymsh_detached4": "chest",
    "polymsh_extracted": "forearm", "polymsh_extracted4": "forearm", "polymsh_extracted3": "glove",
    "polymsh_extracted5": "glove", "polymsh_extracted6": "shin", "polymsh_extracted8": "shin",
    "polymsh_extracted7": "boot", "polymsh_extracted9": "boot",
}


def load_guy():
    path = os.path.join(SRC, "racer-guy", "driver.blend")
    with bpy.data.libraries.load(path) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("DRIVER:")]
    pieces = {}
    for ob in dst.objects:
        bpy.context.scene.collection.objects.link(ob)
        ob.data = ob.data.copy()
        apply_transform(ob)
        ob.data.materials.clear()
        while ob.data.color_attributes:
            ob.data.color_attributes.remove(ob.data.color_attributes[0])
        kind = GUY_PIECES[ob.name.split(":", 1)[1]]
        side = ""
        if kind in ("thigh", "upper_arm", "forearm", "glove", "shin", "boot"):
            side = "_L" if centroid(world_points(ob)).x > 0 else "_R"
        pieces[kind + side] = pieces.get(kind + side, []) + [ob]
    pieces = {k: join(v, "guy_" + k) for k, v in pieces.items()}

    # Capacete: o maior componente é o casco; o forro (dentro da abertura da viseira) vai com a
    # cabeça; o resto (respiros, pivôs da viseira, presilhas) são os enfeites.
    helmet = pieces["helmet"]
    bm = bmesh.new()
    bm.from_mesh(helmet.data)
    bm.faces.ensure_lookup_table()
    comps = sorted(components(bm), key=len, reverse=True)
    shell_mx = bbox([v.co for f in comps[0] for v in f.verts])[1]
    groups = {"shell": [f.index for f in comps[0]], "liner": [], "orn": []}
    for comp in comps[1:]:
        mn, mx = bbox([v.co for f in comp for v in f.verts])
        inside = max(abs(mn.x), abs(mx.x)) < shell_mx.x - 0.015 and (mx.y - mn.y) > 0.4 and len(comp) >= 10
        groups["liner" if inside else "orn"] += [f.index for f in comp]
    bm.free()
    parts = split_faces(helmet, groups)
    bpy.data.objects.remove(helmet)
    pieces["helmet"] = parts["shell"]
    pieces["ornament"] = join([pieces["ornament"], parts.get("orn")], "guy_ornament")
    pieces["head"] = join([pieces["head"], parts.get("liner")], "guy_head")

    # --- Juntas, a partir das pontas das peças
    j = {}
    P = {k: world_points(o) for k, o in pieces.items()}
    for sfx, sign in (("_L", 1.0), ("_R", -1.0)):
        def limb(kind):
            pts = P[kind + sfx]
            axis, _ = pca_axis(pts)
            return pts, axis
        # Braço: a ponta de dentro (menor |x|) é a de cima
        pts, axis = limb("upper_arm")
        a, b = ends(pts, axis)
        top, low = (a, b) if abs(a.x) < abs(b.x) else (b, a)
        j["shoulder" + sfx] = top + (low - top) * 0.06
        pts, axis = limb("forearm")
        a, b = ends(pts, axis)
        f_top, f_low = (a, b) if abs(a.x) < abs(b.x) else (b, a)
        j["elbow" + sfx] = (low + f_top) / 2
        # A luva tem cano longo sobre o antebraço: o pulso fica dentro dela
        g_axis, _ = pca_axis(P["glove" + sfx])
        a, b = ends(P["glove" + sfx], g_axis, 0.05)
        cuff, tip = (a, b) if (a - f_low).length < (b - f_low).length else (b, a)
        # O punho do modelo é uma bola e o cano da luva cobre meio antebraço. Do modelo fica só o
        # cano, cortado no pulso e preso ao antebraço; a mão vem da racer-girl (borrowed_hands),
        # que tem palma e dedos de verdade. O pulso (a dobra) fica na boca do cano.
        g_dir = tip - cuff
        g_len = g_dir.length
        g_dir = g_dir / g_len
        wrist = cuff + g_dir * g_len * WRIST_AT
        glove = pieces["glove" + sfx]
        bm = bmesh.new()
        bm.from_mesh(glove.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                               plane_co=wrist - g_dir * g_len * 0.015, plane_no=g_dir, clear_outer=True)
        bm.to_mesh(glove.data)
        bm.free()
        P["glove" + sfx] = world_points(glove)
        j["wrist" + sfx] = wrist
        j["knuckle" + sfx] = wrist + g_dir * 0.24
        j["clav" + sfx] = Vector((sign * 0.3 * abs(top.x), top.y, top.z + 0.1 * abs(top.x)))
        # Perna
        a, b = ends(P["thigh" + sfx], UP)
        j["hip" + sfx] = b + (a - b) * 0.08
        c, d = ends(P["shin" + sfx], UP)
        j["knee" + sfx] = (a + d) / 2
        mn, mx = bbox(P["boot" + sfx])
        cx = (mn.x + mx.x) / 2
        j["ankle" + sfx] = Vector((cx, c.y, (c.z + mx.z) / 2))
        j["ball" + sfx] = Vector((cx, mn.y + (mx.y - mn.y) * 0.28, mn.z + (mx.z - mn.z) * 0.12))
        j["toe" + sfx] = Vector((cx, mn.y, mn.z + (mx.z - mn.z) * 0.12))
    pel_mn, pel_mx = bbox(P["pelvis"])
    wai_mn, wai_mx = bbox(P["waist"])
    che_mn, che_mx = bbox(P["chest"])
    hel_mn, hel_mx = bbox(P["helmet"])
    hip_z = (j["hip_L"].z + j["hip_R"].z) / 2
    sh_z = (j["shoulder_L"].z + j["shoulder_R"].z) / 2
    y_low = (pel_mn.y + pel_mx.y) / 2
    y_high = (che_mn.y + che_mx.y) / 2
    j["hips"] = Vector((0, y_low, hip_z + (pel_mx.z - hip_z) * 0.3))
    j["spine"] = Vector((0, (y_low + y_high) / 2, (pel_mx.z + wai_mn.z) / 2))
    j["chest"] = Vector((0, y_high, (wai_mx.z + che_mn.z) / 2))
    j["neck"] = Vector((0, y_high, sh_z + (che_mx.z - sh_z) * 0.55))
    j["head"] = Vector((0, y_high, hel_mn.z + (hel_mx.z - hel_mn.z) * 0.22))
    j["head_top"] = Vector((0, y_high, hel_mx.z - (hel_mx.z - hel_mn.z) * 0.08))
    # Joelho um pouco para a frente e cotovelo um pouco para trás do eixo do membro: ao dobrar, o
    # lado de fora da junta (rótula, ponta do cotovelo) mantém o volume em vez de afinar
    for sfx in ("_L", "_R"):
        j["knee" + sfx] = j["knee" + sfx] + Vector((0.0, -0.035, 0.0))
        j["elbow" + sfx] = j["elbow" + sfx] + Vector((0.0, 0.028, 0.0))
    table = bone_table(j)

    # --- Pesos
    allowed = {"pelvis": ["Hips", "Spine"], "waist": ["Hips", "Spine", "Chest"],
               "chest": ["Spine", "Chest", "LeftShoulder", "RightShoulder"], "head": ["Neck", "Head"],
               "helmet": ["Head"], "visor": ["Head"], "ornament": ["Head"], "hans": ["Chest"]}
    for sfx, side in (("_L", "Left"), ("_R", "Right")):
        allowed["upper_arm" + sfx] = [side + "Shoulder", side + "UpperArm", side + "LowerArm"]
        allowed["forearm" + sfx] = [side + "UpperArm", side + "LowerArm"]
        allowed["glove" + sfx] = [side + "LowerArm"]
        allowed["thigh" + sfx] = ["Hips", side + "UpperLeg", side + "LowerLeg"]
        allowed["shin" + sfx] = [side + "UpperLeg", side + "LowerLeg", side + "Foot"]
        allowed["boot" + sfx] = [side + "Foot", side + "Toes"]
    for kind, ob in pieces.items():
        # (luva: transição curta, bem no pulso; o cano acompanha o antebraço inteiro)
        power = 14.0 if kind.startswith("glove") else 6.0
        set_weights(ob, chain_weights(P[kind] if kind in P else world_points(ob), table, allowed[kind], power))
    for kind in ("head", "ornament"):
        set_weights(pieces[kind], chain_weights(world_points(pieces[kind]), table, allowed[kind]))

    def grab(*kinds):
        return [pieces[k + s] if k + s in pieces else None for k in kinds for s in ("", "_L", "_R")]

    parts = {
        "DriverHelmet": join(grab("helmet"), "DriverHelmet"),
        "DriverHelmetVisor": join(grab("visor"), "DriverHelmetVisor"),
        "DriverHelmetOrnaments": join(grab("ornament"), "DriverHelmetOrnaments"),
        "DriverHead": join(grab("head"), "DriverHead"),
        "DriverSuit": join(grab("pelvis", "waist", "chest", "upper_arm", "forearm", "thigh", "shin"), "DriverSuit"),
        "DriverGloves": join(grab("glove"), "DriverGloves"),
        "DriverBoots": join(grab("boot"), "DriverBoots"),
        "DriverHans": join(grab("hans"), "DriverHans"),
    }
    return parts, table


# ---------------------------------------------------------------------------
# racer-girl: malha única com Biped -> peças padrão + juntas + pesos
# ---------------------------------------------------------------------------
GIRL_BONES = {"Pelvis": "Hips", "Spine": "Hips", "Spine1": "Spine", "Spine2": "Chest", "Neck": "Neck",
              "Head": "Head", "Clavicle": "Shoulder", "UpperArm": "UpperArm", "Forearm": "LowerArm",
              "Hand": "Hand", "Thigh": "UpperLeg", "Calf": "LowerLeg", "Foot": "Foot", "Toe0": "Toes"}
# Dedos fechados numa pegada relaxada (graus por falange) antes de os pesos irem para a mão.
FINGER_CURL = {"0": (12, 18, 14), "1": (38, 48, 36), "2": (40, 50, 38), "3": (42, 52, 38), "4": (44, 52, 38)}
# Polegar no volante (só no piloto sentado): em vez de fechado junto dos outros dedos, ele passa
# por cima da manopla, do lado do piloto, e deita na frente do volante apontando para dentro.
# Direção de cada falange em (palma, ao longo da mão, lado do polegar).
THUMB_WHEEL = ((0.55, 0.55, 0.45), (0.95, 0.30, 0.05), (0.85, 0.50, -0.10))


def girl_bone_name(name):
    """'Bip001 L Forearm' -> 'LeftLowerArm' (dedos vão para a mão)."""
    short = name.replace("Bip001", "").strip()
    side = ""
    if short.startswith("L "):
        side, short = "Left", short[2:]
    elif short.startswith("R "):
        side, short = "Right", short[2:]
    if short.startswith("Finger"):
        short = "Hand"
    if short == "":
        return "Hips"
    return side + GIRL_BONES[short]


def load_girl(thumb="closed"):
    """thumb: "closed" (pegada fechada: em pé e equipe de box) ou "wheel" (polegar por cima da
    manopla do volante: piloto sentado)."""
    bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, "racer-girl", "Racer_girl.fbx"))
    arm = bpy.data.objects["Armature"]
    ob = bpy.data.objects["racer_girl"]
    img = bpy.data.images.load(os.path.join(SRC, "racer-girl", "woman_racer_tex_ready_color2.jpeg"))
    iw, ih = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(ih, iw, 4)

    def head(name):
        return arm.matrix_world @ arm.data.bones["Bip001 " + name].head_local

    # --- Dedos fechados: gira cada falange em torno do eixo de flexão (no mundo), da ponta do
    # dedo para o lado da palma, e aplica a deformação na malha.
    hand_pts = {}
    names = {g.index: g.name for g in ob.vertex_groups}
    for v in ob.data.vertices:
        if not v.groups:
            continue
        n = names[max(v.groups, key=lambda g: g.weight).group]
        if "Hand" in n or "Finger" in n:
            hand_pts.setdefault("L" if " L " in n else "R", []).append(ob.matrix_world @ v.co)
    # O FBX chega com uma pose aplicada (escala e deslocamento na raiz): volta ao repouso
    arm.animation_data_clear()
    activate(arm)
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    for side in ("L", "R"):
        _, thin = pca_axis(hand_pts[side])
        inward = Vector((-1.0 if side == "L" else 1.0, 0.25, 0.0))
        palm = thin if thin.dot(inward) > 0 else -thin
        PALMS.setdefault("girl", {})[side] = palm.copy()
        along = (head(side + " Finger2") - head(side + " Hand")).normalized()
        radial = perp(head(side + " Finger1") - head(side + " Finger4"), along)
        for finger, angles in FINGER_CURL.items():
            for k, deg in enumerate(angles):
                name = "Bip001 %s Finger%s%s" % (side, finger, "" if k == 0 else str(k))
                pb = arm.pose.bones[name]
                bpy.context.view_layer.update()
                world = arm.matrix_world @ pb.matrix
                origin = world.translation.copy()
                child = pb.children[0] if pb.children else None
                tip = (arm.matrix_world @ child.matrix).translation if child else origin + world.to_3x3() @ Vector((0, 1, 0)) * 0.05
                direction = (tip - origin).normalized()
                if finger == "0" and thumb == "wheel":
                    a, b, c = THUMB_WHEEL[k]
                    target = (palm * a + along * b + radial * c).normalized()
                    axis = direction.cross(target)
                    if axis.length > 1e-6:
                        rot = Matrix.Translation(origin) @ Matrix.Rotation(direction.angle(target), 4, axis.normalized()) \
                            @ Matrix.Translation(-origin)
                        pb.matrix = arm.matrix_world.inverted() @ rot @ world
                    continue
                if finger == "0":
                    direction = (direction + Vector((0, 0, -0.3))).normalized()
                axis = direction.cross(palm).normalized()
                rot = Matrix.Translation(origin) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-origin)
                pb.matrix = arm.matrix_world.inverted() @ rot @ world
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    posed = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    posed.transform(ob.matrix_world)
    weights = []
    for v in ob.data.vertices:
        w = {}
        for g in v.groups:
            b = girl_bone_name(names[g.group])
            w[b] = w.get(b, 0.0) + g.weight
        weights.append(w)
    j = {"hips": head("Pelvis"), "spine": head("Spine1"), "chest": head("Spine2"), "neck": head("Neck"), "head": head("Head")}
    for sfx in ("L", "R"):
        j["clav_" + sfx] = head(sfx + " Clavicle")
        j["shoulder_" + sfx] = head(sfx + " UpperArm")
        j["elbow_" + sfx] = head(sfx + " Forearm")
        j["wrist_" + sfx] = head(sfx + " Hand")
        j["knuckle_" + sfx] = head(sfx + " Finger2")
        j["hip_" + sfx] = head(sfx + " Thigh")
        j["knee_" + sfx] = head(sfx + " Calf")
        j["ankle_" + sfx] = head(sfx + " Foot")
        j["ball_" + sfx] = head(sfx + " Toe0")
    bpy.data.objects.remove(arm)
    for m in list(ob.modifiers):
        ob.modifiers.remove(m)
    ob.parent = None
    ob.data = posed
    ob.matrix_world = Matrix.Identity(4)
    ob.data.materials.clear()
    set_weights(ob, weights)

    # --- Peças: pelo componente (capacete) e pelas ilhas de UV (viseira, luvas, tênis, pele)
    me = ob.data
    dom = []
    for v in me.vertices:
        best = max(v.groups, key=lambda g: g.weight) if v.groups else None
        dom.append(ob.vertex_groups[best.group].name if best else "Hips")
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    uvl = bm.loops.layers.uv.active
    comp_of = {}
    comps = sorted(components(bm), key=len, reverse=True)
    for k, comp in enumerate(comps):
        for f in comp:
            comp_of[f.index] = k
    seen = set()
    groups = {p: [] for p in PARTS}
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        seen.add(f0.index)
        stack = [f0]
        isl = []
        while stack:
            a = stack.pop()
            isl.append(a)
            for l in a.loops:
                for l2 in l.link_loops:
                    o = l2.face
                    if o.index in seen:
                        continue
                    if (l[uvl].uv - l2.link_loop_next[uvl].uv).length < 1e-5 and \
                            (l.link_loop_next[uvl].uv - l2[uvl].uv).length < 1e-5:
                        seen.add(o.index)
                        stack.append(o)
        tris = sum(len(f.verts) - 2 for f in isl)
        col = np.zeros(3)
        for f in isl:
            u = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
            col += px[min(int(u.y * ih), ih - 1), min(int(u.x * iw), iw - 1), :3]
        col /= len(isl)
        count = {}
        for f in isl:
            for v in f.verts:
                count[dom[v.index]] = count.get(dom[v.index], 0) + 1
        top = max(count.items(), key=lambda t: t[1])[0]
        red = col[0] > 0.35 and col[1] < 0.15
        if comp_of[isl[0].index] != 0:
            # Capacete: casco vermelho, viseira escura grande, o resto (parafusos, pivôs, respiros)
            if tris > 500 and not red:
                part = "DriverHelmetVisor"
            elif red and tris >= 25:
                part = "DriverHelmet"
            else:
                part = "DriverHelmetOrnaments"
        elif top.endswith("Hand"):
            part = "DriverGloves"
        elif top.endswith(("Foot", "Toes")):
            part = "DriverBoots"
        elif top in ("Neck", "Head") or (col[1] > 0.2 and tris < 400):
            part = "DriverHead"
        else:
            part = "DriverSuit"
        groups[part] += [f.index for f in isl]
    # Bico do tênis: a ponta mais à frente na altura da sola
    for sfx in ("L", "R"):
        sign = 1.0 if sfx == "L" else -1.0
        ys = [v.co.y for v in bm.verts if v.co.x * sign > 0 and v.co.z < j["ball_" + sfx].z + 0.1]
        j["toe_" + sfx] = Vector((j["ball_" + sfx].x, min(ys), j["ball_" + sfx].z))
    top_z = max(v.co.z for v in bm.verts)
    j["head_top"] = Vector((0, j["head"].y, top_z - (top_z - j["head"].z) * 0.1))
    bm.free()
    parts = split_faces(ob, groups)
    bpy.data.objects.remove(ob)
    parts["DriverHans"] = None
    return parts, bone_table(j)


# ---------------------------------------------------------------------------
# Tamanho padrão
# ---------------------------------------------------------------------------
def normalize(parts, table):
    """Pés no chão, centro em x/y = 0 (quadril) e STD_HEIGHT até o topo do capacete."""
    pts = [p for o in parts.values() if o for p in world_points(o)]
    mn, mx = bbox(pts)
    scale = STD_HEIGHT / (mx.z - mn.z)
    origin = Vector((0.0, table["Hips"][0].y, mn.z))
    xf = Matrix.Scale(scale, 4) @ Matrix.Translation(-origin)
    for o in parts.values():
        if o:
            o.data.transform(xf)
            o.data.update()
    return {b: (xf @ h, xf @ t) for b, (h, t) in table.items()}, scale


# ---------------------------------------------------------------------------
# Malha: o mesmo orçamento de triângulos por peça
# ---------------------------------------------------------------------------
def apply_modifier(ob, kind, **props):
    activate(ob)
    mod = ob.modifiers.new(kind, kind)
    for k, v in props.items():
        setattr(mod, k, v)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def remesh(ob, target, soft=True, keep=None):
    """Leva a peça ao orçamento: subdivide até passar do alvo e depois simplifica até ele. Pesos
    e UV acompanham. soft: Catmull-Clark (arredonda: capacete, luvas, botas); sem ele a forma do
    low poly fica como é (as peças soltas do macacão viram salsichas se arredondadas) e só as
    quinas são amaciadas, com o volume preservado."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    if tri_count(ob) < target:
        bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=math.radians(40),
                                 angle_shape_threshold=math.radians(60))
    bm.to_mesh(ob.data)
    bm.free()
    levels = 0
    n = tri_count(ob)
    while n * (4 ** levels) < target:
        levels += 1
    if levels and soft:
        apply_modifier(ob, "SUBSURF", levels=levels, boundary_smooth="PRESERVE_CORNERS")
    elif levels:
        apply_modifier(ob, "SUBSURF", levels=levels, subdivision_type="SIMPLE")
        apply_modifier(ob, "LAPLACIANSMOOTH", iterations=2, lambda_factor=1.2, lambda_border=0.0,
                       use_volume_preserve=True, use_normalized=True)
    extra = {}
    if keep:
        # keep: pontos (juntas) em volta dos quais a simplificação tira menos triângulos, para a
        # roupa dobrar com mais malha no cotovelo, no joelho, no ombro e no quadril
        group = ob.vertex_groups.new(name="_density")
        for v in ob.data.vertices:
            near = min((v.co - k).length for k in keep)
            group.add([v.index], 0.15 + 0.85 * max(0.0, min(1.0, (near - 0.05) / 0.10)), "REPLACE")
        extra = dict(vertex_group="_density", vertex_group_factor=1.0)
    for _ in range(4):
        n = tri_count(ob)
        if n <= target * 1.01:
            break
        apply_modifier(ob, "DECIMATE", decimate_type="COLLAPSE", ratio=target / n, use_collapse_triangulate=True, **extra)
    if keep:
        ob.vertex_groups.remove(ob.vertex_groups["_density"])
    apply_modifier(ob, "TRIANGULATE")
    # Sombreamento suave, com quina viva onde o ângulo passa de 55°
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = not (len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(55))
    bm.to_mesh(ob.data)
    bm.free()


def inflate(ob, original_points, table):
    """Devolve o volume que a subdivisão tirou do low poly: escala cada vértice em torno do osso
    de maior peso até a distância média ao osso voltar a ser a da malha original."""
    def bone_of(i):
        v = ob.data.vertices[i]
        g = max(v.groups, key=lambda g: g.weight)
        return ob.vertex_groups[g.group].name

    def radius(points, bone):
        a, b = table[bone]
        return sum(segment_distance(p, a, b) for p in points) / max(len(points), 1)

    by_bone = {}
    for i, v in enumerate(ob.data.vertices):
        by_bone.setdefault(bone_of(i), []).append(i)
    for bone, idx in by_bone.items():
        orig = [p for p, b in original_points if b == bone]
        if len(orig) < 4:
            continue
        r0 = radius(orig, bone)
        r1 = radius([ob.data.vertices[i].co for i in idx], bone)
        if r1 < 1e-6:
            continue
        k = min(max(r0 / r1, 1.0), 1.25)
        a, b = table[bone]
        ab = b - a
        for i in idx:
            v = ob.data.vertices[i]
            t = max(0.0, min(1.0, (v.co - a).dot(ab) / max(ab.length_squared, 1e-12)))
            foot = a + ab * t
            v.co = foot + (v.co - foot) * k


def bake_cavity(ob, strength=2.4):
    """Sombra das dobras na cor de vértice (cinza): escurece as reentrâncias da malha (virilha,
    axila, vincos da roupa, encontro das peças). O shader multiplica a cor por ela."""
    me = ob.data
    me.calc_loop_triangles()
    normals = [v.normal.copy() for v in me.vertices]
    neigh = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        neigh[a].append(b)
        neigh[b].append(a)
    shade = []
    for i, v in enumerate(me.vertices):
        if not neigh[i]:
            shade.append(1.0)
            continue
        c = 0.0
        for n in neigh[i]:
            d = me.vertices[n].co - v.co
            if d.length > 1e-9:
                c += normals[i].dot(d.normalized())
        c /= len(neigh[i])
        shade.append(max(0.4, min(1.0, 1.0 - strength * max(c, 0.0))))
    for _ in range(2):
        shade = [(shade[i] + sum(shade[n] for n in neigh[i])) / (len(neigh[i]) + 1) for i in range(len(shade))]
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for loop in me.loops:
        g = shade[loop.vertex_index]
        attr.data[loop.index].color = (g, g, g, 1.0)
    me.color_attributes.active_color = attr
    me.color_attributes.render_color_index = 0


def fuse(ob, voxel=0.006, smooth=14):
    """Funde as peças soltas numa superfície só: fecha as pontas abertas de cada peça, une tudo
    por voxels e alisa as emendas. Os pesos vêm das peças originais (pelo ponto mais próximo)."""
    src = ob.copy()
    src.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(src)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    apply_modifier(ob, "REMESH", mode="VOXEL", voxel_size=voxel)
    apply_modifier(ob, "SMOOTH", factor=0.5, iterations=smooth)
    ob.vertex_groups.clear()
    for g in src.vertex_groups:
        ob.vertex_groups.new(name=g.name)
    apply_modifier(ob, "DATA_TRANSFER", object=src, use_vert_data=True, data_types_verts={"VGROUP_WEIGHTS"},
                   vert_mapping="POLYINTERP_NEAREST", layers_vgroup_select_src="ALL",
                   layers_vgroup_select_dst="NAME")
    bpy.data.objects.remove(src)


def smooth_weights(ob, iterations=3):
    """Média dos pesos com os vizinhos (as emendas entre as peças fundidas dobram sem vinco)."""
    me = ob.data
    names = {g.index: g.name for g in ob.vertex_groups}
    weights = [{names[g.group]: g.weight for g in v.groups} for v in me.vertices]
    neigh = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        neigh[a].append(b)
        neigh[b].append(a)
    for _ in range(iterations):
        new = []
        for i, w in enumerate(weights):
            acc = dict(w)
            for n in neigh[i]:
                for bone, value in weights[n].items():
                    acc[bone] = acc.get(bone, 0.0) + value
            k = 1.0 / (len(neigh[i]) + 1)
            new.append({bone: value * k for bone, value in acc.items()})
        weights = new
    set_weights(ob, weights)


def make_boots(table, shin_radius):
    """Botas de piloto do racer-guy (as do modelo eram cunhas pontudas): pé com calcanhar, peito
    do pé e bico arredondados, sola reta e cano até acima do tornozelo, fundidos e alisados."""
    bm = bmesh.new()
    for side, sign in SIDES:
        ankle = table[side + "Foot"][0]
        toe = table[side + "Toes"][1]
        heel_y = ankle.y + 0.062
        toe_y = toe.y + 0.012
        x0 = ankle.x
        # (posição do calcanhar ao bico, meia largura, altura)
        sections = [(0.0, 0.026, 0.060), (0.07, 0.038, 0.098), (0.24, 0.043, 0.118), (0.42, 0.045, 0.100),
                    (0.60, 0.048, 0.076), (0.78, 0.050, 0.060), (0.92, 0.043, 0.047), (1.0, 0.026, 0.030)]
        rings = []
        n = 16
        for sp, w, h in sections:
            y = heel_y + (toe_y - heel_y) * sp
            ring = []
            for k in range(n):
                a = 2 * math.pi * k / n
                cx, cz = math.cos(a), math.sin(a)
                ex = 2.0 / 3.2
                px = w * (abs(cx) ** ex) * (1 if cx >= 0 else -1)
                # sola reta: a metade de baixo é mais quadrada
                ez = ex if cz >= 0 else 2.0 / 6.0
                pz = h / 2 + (h / 2) * (abs(cz) ** ez) * (1 if cz >= 0 else -1)
                # o bico abre um pouco para fora
                ring.append(bm.verts.new((x0 + px + sign * 0.006 * sp, y, pz)))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for k in range(n):
                bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
        # cano
        r = shin_radius + 0.008
        levels = [(0.05, r * 1.05, 0.006), (0.11, r, 0.0), (0.16, r * 0.97, -0.004), (0.195, r * 1.0, -0.006)]
        rings = []
        for z, rad, dy in levels:
            rings.append([bm.verts.new((x0 + rad * 0.95 * math.cos(2 * math.pi * k / n),
                                        ankle.y + dy + rad * 1.08 * math.sin(2 * math.pi * k / n), z)) for k in range(n)])
        for a, b in zip(rings, rings[1:]):
            for k in range(n):
                bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_object("DriverBoots", bm)
    bm.free()
    apply_modifier(ob, "REMESH", mode="VOXEL", voxel_size=0.004)
    apply_modifier(ob, "SMOOTH", factor=0.5, iterations=6)
    # a sola volta a ser reta, no chão
    for v in ob.data.vertices:
        if v.co.z < 0.010:
            v.co.z = 0.0
    weights = []
    for v in ob.data.vertices:
        side = "Left" if v.co.x > 0 else "Right"
        weights.append(chain_weights([v.co], table, [side + "LowerLeg", side + "Foot", side + "Toes"])[0])
    set_weights(ob, weights)
    return ob


# Mãos da racer-girl (guardadas antes de montar o racer-guy): a luva do modelo dele é um punho
# em bola; as mãos dela têm palma, dedos (fechados em pegada) e pulso de verdade.
GIRL_HANDS = {}


def hand_frame(table, side, palm):
    """Eixos do osso da mão (origem no pulso, Y ao longo da mão, palma em ±X)."""
    head, tail = table[side + "Hand"]
    y = (tail - head).normalized()
    pn = perp(palm, y)
    x = pn if side == "Left" else -pn
    m = Matrix((x, y, x.cross(y))).transposed().to_4x4()
    m.translation = head
    return m


# Polegar no volante: para cada vértice da mão da racer-girl (pose fechada, no espaço do osso da
# mão), quanto ele anda até a pose com o polegar por cima da manopla.
THUMB_DELTA = {}


def collect_girl_hands():
    poses = {}
    for thumb in ("closed", "wheel"):
        reset_scene()
        parts, table = load_girl(thumb)
        table, _ = normalize(parts, table)
        ob = parts["DriverGloves"]
        names = {g.index: g.name for g in ob.vertex_groups}
        data = {}
        for side, key, sign in (("Left", "L", 1.0), ("Right", "R", -1.0)):
            inv = hand_frame(table, side, PALMS["girl"][key]).inverted()
            index, verts, hand = {}, [], []
            for v in ob.data.vertices:
                if v.co.x * sign <= 0.0:
                    continue
                index[v.index] = len(verts)
                verts.append(inv @ v.co)
                total = sum(g.weight for g in v.groups) or 1.0
                hand.append(sum(g.weight for g in v.groups if names[g.group].endswith("Hand")) / total)
            faces = [tuple(index[i] for i in poly.vertices) for poly in ob.data.polygons
                     if all(i in index for i in poly.vertices)]
            data[key] = {"verts": verts, "faces": faces, "hand": hand}
        poses[thumb] = data
    GIRL_HANDS.update(poses["closed"])
    for key in "LR":
        closed, wheel = poses["closed"][key]["verts"], poses["wheel"][key]["verts"]
        assert len(closed) == len(wheel), "as duas poses da mão têm de ter os mesmos vértices"
        deltas = [q - p for p, q in zip(closed, wheel)]
        THUMB_DELTA[key] = (closed, deltas, wheel)
        log("  polegar %s: %d de %d vértices mudam de lugar (até %.0f mm)" % (
            key, sum(1 for d in deltas if d.length > 0.001), len(deltas), max(d.length for d in deltas) * 1000))
    log("mãos da racer-girl guardadas:", {k: len(v["verts"]) for k, v in GIRL_HANDS.items()}, "vértices")


def thumb_on_wheel(gloves, rig, scale):
    """Leva o polegar das luvas (já no orçamento de triângulos) para a pose do volante: cada
    vértice anda o mesmo que o vértice mais próximo da mão original. `scale`: tamanho da mão em
    relação à da racer-girl."""
    from mathutils import kdtree
    moved = 0
    for side, key, sign in (("Left", "L", 1.0), ("Right", "R", -1.0)):
        closed, deltas, _ = THUMB_DELTA[key]
        tree = kdtree.KDTree(len(closed))
        for i, co in enumerate(closed):
            tree.insert(co, i)
        tree.balance()
        bone = rig.data.bones[side + "Hand"]
        frame = hand_frame({side + "Hand": (bone.head_local.copy(), bone.tail_local.copy())}, side, PALM_NOW[key])
        inv = frame.inverted()
        rot = frame.to_3x3()
        for v in gloves.data.vertices:
            if v.co.x * sign <= 0.0:
                continue
            local = (inv @ v.co) / scale
            hits = tree.find_n(local, 3)
            if not hits or hits[0][2] > 0.012:
                continue
            total = 0.0
            delta = Vector((0.0, 0.0, 0.0))
            for _, index, dist in hits:
                w = 1.0 / (dist + 2e-4) ** 4
                delta += deltas[index] * w
                total += w
            delta /= total
            if delta.length < 1e-5:
                continue
            v.co = v.co + rot @ (delta * scale)
            moved += 1
    gloves.data.update()
    log("  polegar no volante: %d vértices das luvas" % moved)


# Onde acaba a manga do racer-guy (m ao longo do antebraço, 0 = pulso) e o raio dela ali.
SLEEVE_END = -0.06
SLEEVE_END_RADIUS = 0.036


def extend_sleeves(suit, table):
    """Manga do racer-guy até o pulso. No modelo ela acaba 12 cm abaixo do cotovelo (o resto do
    antebraço era o cano da luva): com um punho de luva que subia até quase o cotovelo, a dobra do
    braço caía bem na boca do punho e marcava um degrau. A manga ganha um tubo que afina até o
    pulso (a fusão por voxels junta as duas) e o punho da luva fica curto, por cima dele."""
    bm = bmesh.new()
    bm.from_mesh(suit.data)
    layer = bm.verts.layers.deform.verify()
    n = 14
    for side, _ in SIDES:
        group = suit.vertex_groups[side + "LowerArm"].index
        elbow, wrist = table[side + "LowerArm"]
        axis = (wrist - elbow).normalized()
        near = []
        for v in bm.verts:
            w = v[layer]
            if len(w) and max(w.items(), key=lambda t: t[1])[0] == group:
                near.append(((v.co - wrist).dot(axis), v.co.copy()))
        end = max(d for d, _ in near)
        # Centro e raio da manga perto da ponta dela (o braço não é centrado no osso: o cotovelo
        # do esqueleto fica um pouco para trás do eixo do membro)
        band = [co for d, co in near if d > end - 0.07]
        lo = Vector([min(co[i] for co in band) for i in range(3)])
        hi = Vector([max(co[i] for co in band) for i in range(3)])
        middle = (lo + hi) / 2
        d0 = end - 0.05
        off = (middle - wrist) - axis * (middle - wrist).dot(axis)
        radii = sorted(((co - wrist) - axis * (co - wrist).dot(axis) - off).length for co in band)
        r0 = radii[int(len(radii) * 0.75)]
        log("    ponta da manga %s: %d vértices, raio de %.0f a %.0f mm, fora do eixo do osso %.0f mm" % (
            side, len(band), radii[0] * 1000, radii[-1] * 1000, off.length * 1000))
        ex = perp(Vector((0.0, 0.0, 1.0)), axis)
        ez = axis.cross(ex)
        # (acaba 6 cm antes do pulso, dentro do punho da luva e fora da faixa em que o punho passa a
        # acompanhar a mão: ali manga e punho são rígidos com o antebraço e um não fura o outro)
        d1 = SLEEVE_END
        steps = max(2, int(round((d1 - d0) / 0.025)))
        rings = []
        for k in range(steps + 1):
            t = k / steps
            d = d0 + (d1 - d0) * t
            r = r0 + (SLEEVE_END_RADIUS - r0) * t
            center = wrist + axis * d + off * (1.0 - t)
            verts = []
            for i in range(n):
                a = 2 * math.pi * i / n
                v = bm.verts.new(center + ex * (r * math.cos(a)) + ez * (r * math.sin(a)))
                v[layer][group] = 1.0
                verts.append(v)
            rings.append(verts)
        for ra, rb in zip(rings, rings[1:]):
            for i in range(n):
                bm.faces.new((ra[i], ra[(i + 1) % n], rb[(i + 1) % n], rb[i]))
        log("  manga %s: acabava a %.0f mm do pulso (raio %.0f mm); agora vai até o pulso" % (side, -end * 1000, r0 * 1000))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(suit.data)
    bm.free()


# Punho da luva do racer-guy: quanto sobe pelo antebraço a partir do pulso (cobre a ponta da manga)
# e a faixa, em volta do pulso, em que o peso passa do antebraço para a mão.
CUFF_LENGTH = 0.095
WRIST_BLEND = (-0.045, 0.03)


def wrist_weight(point, table, side):
    """Peso da mão num ponto da luva, pela posição ao longo do antebraço: o punho e a mão usam a
    mesma conta, então dobram juntos no pulso (um não atravessa o outro)."""
    wrist = table[side + "Hand"][0]
    axis = (wrist - table[side + "LowerArm"][0]).normalized()
    d = (point - wrist).dot(axis)
    t = max(0.0, min(1.0, (d - WRIST_BLEND[0]) / (WRIST_BLEND[1] - WRIST_BLEND[0])))
    w = t * t * (3 - 2 * t)
    return {side + "Hand": w, side + "LowerArm": 1.0 - w}


# Cotovelo: meia largura (m) da faixa, ao longo do braço, em que o peso passa do braço para o
# antebraço. Com a faixa curta que saía da distância aos ossos o braço dobrava como uma
# dobradiça, com vinco por dentro e quina por fora; com ela larga a dobra vira um arco.
ELBOW_BLEND = 0.075


def elbow_blend(ob, table, half=ELBOW_BLEND):
    """Refaz a divisão do peso entre braço e antebraço pela posição ao longo do braço (planos
    perpendiculares ao eixo ombro-pulso, passagem suave centrada no cotovelo). Os pesos dos
    outros ossos (ombro, mão) ficam como estão. Vale para a manga e para o punho da luva, que
    assim dobram juntos."""
    names = {g.index: g.name for g in ob.vertex_groups}
    weights = [{names[g.group]: g.weight for g in v.groups} for v in ob.data.vertices]
    changed = 0
    for side, _ in SIDES:
        upper, lower = side + "UpperArm", side + "LowerArm"
        elbow = table[lower][0]
        axis = (table[lower][1] - table[upper][0]).normalized()
        for v, w in zip(ob.data.vertices, weights):
            total = w.get(upper, 0.0) + w.get(lower, 0.0)
            if total < 1e-4:
                continue
            t = max(0.0, min(1.0, ((v.co - elbow).dot(axis) + half) / (2.0 * half)))
            k = t * t * t * (t * (6.0 * t - 15.0) + 10.0)
            w[lower] = total * k
            w[upper] = total * (1.0 - k)
            changed += 1
    set_weights(ob, weights)
    return changed


# Perfil do punho de cada luva (pulso, eixo do antebraço, eixos da seção, [(distância, raio, raio)]):
# a ponta da manga é ajustada para ficar por dentro dele.
CUFF_PROFILE = {}


def tuck_sleeves(suit):
    """Aperta a ponta das mangas do macacão para dentro do punho das luvas: a manga não é redonda
    e, onde era mais larga que o punho, atravessava a luva (um serrilhado escuro no pulso)."""
    margin = 0.012
    for side, (wrist, axis, ex, ez, profile) in CUFF_PROFILE.items():
        for v in suit.data.vertices:
            if not v.groups:
                continue
            bone = suit.vertex_groups[max(v.groups, key=lambda g: g.weight).group].name
            if bone not in (side + "LowerArm", side + "Hand"):
                continue
            rel = v.co - wrist
            d = rel.dot(axis)
            if d < -CUFF_LENGTH - 0.03:
                continue
            a, b = profile[0][1], profile[0][2]
            for (d0, a0, b0), (d1, a1, b1) in zip(profile, profile[1:]):
                if d >= d0:
                    k = min((d - d0) / (d1 - d0), 1.0)
                    a, b = a0 + (a1 - a0) * k, b0 + (b1 - b0) * k
            x, z = rel.dot(ex), rel.dot(ez)
            q = math.sqrt((x / (a - margin)) ** 2 + (z / (b - margin)) ** 2)
            if q <= 1.0:
                continue
            # (a manga entra no punho aos poucos, nos 3 cm antes da boca dele)
            t = max(0.0, min(1.0, (d + CUFF_LENGTH + 0.03) / 0.03))
            k = 1.0 + (1.0 / q - 1.0) * t * t * (3 - 2 * t)
            v.co = wrist + axis * d + ex * (x * k) + ez * (z * k)


def borrowed_hands(table, sleeve):
    """Luvas do racer-guy: as mãos da racer-girl no pulso dele (maiores: mão de homem com luva) e
    um punho novo, que sai justo do pulso e alarga até cobrir a ponta da manga (o do modelo era
    um cano reto e largo: a mão parecia um espaguete saindo dele). sleeve: raio da manga."""
    bm = bmesh.new()
    weights = []
    n = 16
    for side, key in (("Left", "L"), ("Right", "R")):
        frame = hand_frame(table, side, PALM_NOW[key])
        data = GIRL_HANDS[key]
        points = [frame @ (v * HAND_SCALE) for v in data["verts"]]
        verts = [bm.verts.new(pt) for pt in points]
        for f in data["faces"]:
            try:
                bm.faces.new([verts[i] for i in f])
            except ValueError:
                pass
        weights += [wrist_weight(pt, table, side) for pt in points]
        # Punho: seção do pulso da mão (um pouco mais larga que ele) alargando até o raio da manga
        wrist = table[side + "Hand"][0]
        axis = (wrist - table[side + "LowerArm"][0]).normalized()
        ex = perp(frame.to_3x3() @ Vector((1, 0, 0)), axis)
        ez = axis.cross(ex)
        near = [pt - wrist for pt in points if abs((pt - wrist).dot(axis)) < 0.02]
        rx = max(abs(v.dot(ex)) for v in near) + 0.005
        rz = max(abs(v.dot(ez)) for v in near) + 0.005
        r0 = sleeve + 0.009
        rings = []
        steps = ((0.014, 0.0), (0.0, 0.0), (-0.02, 0.1), (-0.045, 0.5), (-0.07, 0.88), (-0.085, 1.0), (-CUFF_LENGTH, 1.05))
        CUFF_PROFILE[side] = (wrist.copy(), axis.copy(), ex.copy(), ez.copy(),
                              [(d, rx + (r0 - rx) * k, rz + (r0 - rz) * k) for d, k in reversed(steps)])
        for d, k in steps:
            a, b = rx + (r0 - rx) * k, rz + (r0 - rz) * k
            ring = []
            for i in range(n):
                ang = 2 * math.pi * i / n
                pt = wrist + axis * d + ex * (a * math.cos(ang)) + ez * (b * math.sin(ang))
                ring.append(bm.verts.new(pt))
                weights.append(wrist_weight(pt, table, side))
            rings.append(ring)
        for ra, rb in zip(rings, rings[1:]):
            for i in range(n):
                bm.faces.new((ra[i], ra[(i + 1) % n], rb[(i + 1) % n], rb[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_object("guy_gloves", bm)
    bm.free()
    set_weights(ob, weights)
    return ob


# HANS do racer-guy (guardado entre as duas montagens: a racer-girl não tem HANS e usa o dele,
# ajustado ao pescoço e à largura dos ombros dela).
HANS_SHARED = {}


def store_hans(ob, table):
    me = ob.data
    HANS_SHARED["verts"] = [v.co.copy() for v in me.vertices]
    HANS_SHARED["faces"] = [tuple(p.vertices) for p in me.polygons]
    HANS_SHARED["neck"] = table["Neck"][0].copy()
    HANS_SHARED["width"] = table["LeftUpperArm"][0].x


def borrowed_hans(table):
    neck = table["Neck"][0]
    k = table["LeftUpperArm"][0].x / HANS_SHARED["width"]
    bm = bmesh.new()
    verts = [bm.verts.new(neck + Vector(((v.x - HANS_SHARED["neck"].x) * k, (v.y - HANS_SHARED["neck"].y) * 0.92 + 0.012,
                                         v.z - HANS_SHARED["neck"].z + 0.012)))
             for v in HANS_SHARED["verts"]]
    for f in HANS_SHARED["faces"]:
        bm.faces.new([verts[i] for i in f])
    ob = new_object("DriverHans", bm)
    bm.free()
    for poly in ob.data.polygons:
        poly.use_smooth = True
    set_weights(ob, [{"Chest": 1.0}] * len(ob.data.vertices))
    return ob


# ---------------------------------------------------------------------------
# UV: um atlas só, igual nos dois modelos, por projeção anatômica
# ---------------------------------------------------------------------------
# Retângulos do atlas (u0, v0, u1, v1), v para cima. Cada região é uma peça de roupa vista de um
# jeito fácil de pintar; tools/generate_driver_skin.py desenha o gabarito e a skin padrão.
#   helmet       casco "aberto como mapa-múndi": frente no meio, nuca nas bordas, topo em cima
#   ornaments    enfeites do capacete (respiros, pivôs, presilhas) no mesmo mapa do casco
#   torso_*      meio cilindro de frente e meio de costas (lado esquerdo do piloto à direita na
#                frente; de costas, como visto por trás)
#   arm_* leg_*  cilindro aberto: braço com o ombro à esquerda e o lado de cima no meio; perna
#                com o quadril em cima, a frente no meio e a costura atrás
#   glove_*      dorso e palma;  boot_*  lado de fora e lado de dentro
#   free_*       livres (enfeites novos do capacete, emblemas)
CHARTS = {
    "helmet": (0.0, 0.625, 0.75, 1.0), "visor": (0.75, 0.875, 1.0, 1.0),
    "ornaments": (0.75, 0.75, 1.0, 0.875), "head": (0.75, 0.625, 1.0, 0.75),
    "torso_front": (0.0, 0.25, 0.25, 0.625), "torso_back": (0.25, 0.25, 0.5, 0.625),
    "leg_L": (0.5, 0.25, 0.6875, 0.625), "leg_R": (0.6875, 0.25, 0.875, 0.625),
    "hans": (0.875, 0.5, 1.0, 0.625), "free_a": (0.875, 0.25, 1.0, 0.5),
    "arm_L": (0.0, 0.125, 0.28125, 0.25), "arm_R": (0.0, 0.0, 0.28125, 0.125),
    "glove_L_back": (0.28125, 0.125, 0.40625, 0.25), "glove_L_palm": (0.40625, 0.125, 0.53125, 0.25),
    "glove_R_back": (0.28125, 0.0, 0.40625, 0.125), "glove_R_palm": (0.40625, 0.0, 0.53125, 0.125),
    "boot_L_out": (0.53125, 0.125, 0.703125, 0.25), "boot_L_in": (0.703125, 0.125, 0.875, 0.25),
    "boot_R_out": (0.53125, 0.0, 0.703125, 0.125), "boot_R_in": (0.703125, 0.0, 0.875, 0.125),
    "free_b": (0.875, 0.0, 1.0, 0.25),
}
UV_PAD = 0.004


def wrap(angle, around):
    """O ângulo equivalente mais perto de `around` (as faces não atravessam a costura)."""
    while angle - around > math.pi:
        angle -= 2 * math.pi
    while angle - around < -math.pi:
        angle += 2 * math.pi
    return angle


def cut(bm, faces, co, normal):
    """Corta as faces dadas pelo plano (a costura passa a ser uma aresta)."""
    faces = [f for f in faces if f.is_valid]
    if not faces:
        return
    geom = set(faces)
    for f in faces:
        geom.update(f.edges)
        geom.update(f.verts)
    bmesh.ops.bisect_plane(bm, geom=list(geom), plane_co=co, plane_no=normal, dist=1e-6)


def face_bone(f, dvert):
    acc = {}
    for v in f.verts:
        for g, w in v[dvert].items():
            acc[g] = acc.get(g, 0.0) + w
    return max(acc.items(), key=lambda t: t[1])[0] if acc else -1


def perpendicular(v, axis):
    v = Vector(v) - axis * Vector(v).dot(axis)
    return v.normalized()


# Luvas no UV: altura do retângulo em que fica o pulso (abaixo, a mão; acima, o punho) e o
# comprimento a que a luva inteira é levada (m), para a largura manter a proporção.
GLOVE_WRIST_V = 0.62
GLOVE_CHART_LENGTH = 0.30


def unwrap_part(ob, part, table):
    """Cria o UV 'UVMap' da peça. Devolve {região: nº de faces}."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    dvert = bm.verts.layers.deform.verify()
    while bm.loops.layers.uv:
        bm.loops.layers.uv.remove(bm.loops.layers.uv[0])
    uvl = bm.loops.layers.uv.new("UVMap")
    names = {g.index: g.name for g in ob.vertex_groups}
    pts = [v.co.copy() for v in bm.verts]
    mn, mx = bbox(pts)
    center = (mn + mx) / 2

    def bone_name(f):
        return names.get(face_bone(f, dvert), "Hips")

    def side_of(f):
        return "L" if f.calc_center_median().x > 0 else "R"

    # ---- região de cada face (e os cortes de costura)
    def classify():
        out = {}
        for f in bm.faces:
            c = f.calc_center_median()
            n = f.normal
            if part == "DriverHelmet":
                out[f] = "helmet"
            elif part == "DriverHelmetVisor":
                out[f] = "visor"
            elif part == "DriverHelmetOrnaments":
                out[f] = "ornaments"
            elif part == "DriverHead":
                out[f] = "head"
            elif part == "DriverHans":
                out[f] = "hans"
            elif part == "DriverSuit":
                b = bone_name(f)
                if b.endswith(("UpperArm", "LowerArm", "Hand")):
                    out[f] = "arm_" + b[0]
                elif b.endswith(("UpperLeg", "LowerLeg", "Foot", "Toes")):
                    out[f] = "leg_" + b[0]
                else:
                    out[f] = "torso_front" if c.y < torso_y else "torso_back"
            elif part == "DriverGloves":
                sd = side_of(f)
                out[f] = "glove_%s_%s" % (sd, "palm" if n.dot(palm[sd]) > 0 else "back")
            elif part == "DriverBoots":
                sd = side_of(f)
                outward = n.x * (1.0 if sd == "L" else -1.0)
                out[f] = "boot_%s_%s" % (sd, "out" if outward > 0 else "in")
        return out

    torso_y = (table["Hips"][0].y + table["Chest"][1].y) / 2
    palm = {}
    if part == "DriverGloves":
        for sd, side in (("L", "Left"), ("R", "Right")):
            palm[sd] = perp(PALM_NOW[sd], table[side + "Hand"][1] - table[side + "Hand"][0])
    bm.faces.ensure_lookup_table()
    regions = classify()
    if part in ("DriverHelmet", "DriverHelmetOrnaments", "DriverHead"):
        # costura na nuca
        cut(bm, [f for f in bm.faces if f.calc_center_median().y > center.y], center, Vector((1, 0, 0)))
    elif part == "DriverSuit":
        cut(bm, [f for f, r in regions.items() if r.startswith("torso")], Vector((0, torso_y, 0)), Vector((0, 1, 0)))
        for sd, side in (("L", "Left"), ("R", "Right")):
            # perna: costura atrás; braço: costura embaixo
            a, b = table[side + "UpperLeg"][0], table[side + "LowerLeg"][1]
            axis = (b - a).normalized()
            back = perpendicular((0, 1, 0), axis)
            regions = classify()
            cut(bm, [f for f, r in regions.items() if r == "leg_" + sd and (f.calc_center_median() - a).dot(back) > 0],
                a, axis.cross(back))
            a, b = table[side + "UpperArm"][0], table[side + "LowerArm"][1]
            axis = (b - a).normalized()
            down = perpendicular((0, 0, -1), axis)
            regions = classify()
            cut(bm, [f for f, r in regions.items() if r == "arm_" + sd and (f.calc_center_median() - a).dot(down) > 0],
                a, axis.cross(down))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table()
    regions = classify()

    glove_span = {}
    # ---- coordenadas (a, b) em 0..1 dentro da região
    raw = {}

    def sphere(f, c0):
        ctr = f.calc_center_median() - c0
        az0 = math.atan2(ctr.x, -ctr.y)
        res = []
        for l in f.loops:
            d = l.vert.co - c0
            az = wrap(math.atan2(d.x, -d.y), az0) if (d.x * d.x + d.y * d.y) > 1e-10 else az0
            el = math.asin(max(-1.0, min(1.0, d.z / max(d.length, 1e-9))))
            res.append((0.5 + az / (2 * math.pi), 0.5 + el / math.pi))
        return res

    def tube(f, a, b, ref, t0, t1, mirror=False):
        axis = (b - a)
        length = axis.length
        axis = axis / length
        ref = perpendicular(ref, axis)
        other = axis.cross(ref)
        ctr = f.calc_center_median() - a
        az0 = math.atan2(ctr.dot(other), ctr.dot(ref))
        res = []
        for l in f.loops:
            d = l.vert.co - a
            az = wrap(math.atan2(d.dot(other), d.dot(ref)), az0)
            if mirror:
                az = -az
            t = d.dot(axis) / length
            res.append(((t - t0) / (t1 - t0), 0.5 + az / (2 * math.pi)))
        return res

    for f in bm.faces:
        r = regions[f]
        if r in ("helmet", "ornaments"):
            raw[f] = sphere(f, shell_center.get(ob_key, center))
        elif r in ("visor", "head"):
            raw[f] = sphere(f, shell_center.get(ob_key, center))
        elif r in ("torso_front", "torso_back"):
            res = []
            for l in f.loops:
                d = l.vert.co
                if r == "torso_front":
                    az = math.atan2(d.x, max(-(d.y - torso_y), 0.0))
                    res.append((0.5 + az / math.pi, d.z))
                else:
                    az = math.atan2(d.x, max(d.y - torso_y, 0.0))
                    res.append((0.5 - az / math.pi, d.z))
            raw[f] = res
        elif r.startswith("leg_"):
            side = "Left" if r.endswith("L") else "Right"
            a, b = table[side + "UpperLeg"][0], table[side + "LowerLeg"][1]
            res = tube(f, a, b, (0, -1, 0), -0.14, 1.06, mirror=True)
            raw[f] = [(v, 1.0 - u) for u, v in res]
        elif r.startswith("arm_"):
            side = "Left" if r.endswith("L") else "Right"
            a, b = table[side + "UpperArm"][0], table[side + "LowerArm"][1]
            raw[f] = tube(f, a, b, (0, 0, 1), -0.2, 1.08, mirror=(side == "Right"))
        elif r.startswith("glove_"):
            sd = r[6]
            side = "Left" if sd == "L" else "Right"
            along = (table[side + "Hand"][1] - table[side + "Hand"][0]).normalized()
            n = palm[sd]
            along = perpendicular(along, n)
            across = n.cross(along) * (1.0 if r.endswith("back") else -1.0)
            # Ao longo da luva o UV é anatômico: o pulso cai sempre em GLOVE_WRIST_V da altura do
            # retângulo, nos dois pilotos (mão de um lado, punho do outro), para a mesma pintura
            # servir a luvas de proporções diferentes.
            wrist = table[side + "Hand"][0]
            if sd not in glove_span:
                # (só os vértices das faces desta luva: a malha pode ter vértices soltos)
                ts = [(l.vert.co - wrist).dot(along) for g, name in regions.items() if name[:7] == r[:7] for l in g.loops]
                glove_span[sd] = (max(max(ts), 0.01), max(-min(ts), 0.01))
                log("  luva %s: mão %.3f m, punho %.3f m" % (sd, glove_span[sd][0], glove_span[sd][1]))
            hand_len, cuff_len = glove_span[sd]
            res = []
            for l in f.loops:
                t = (l.vert.co - wrist).dot(along)
                v = -GLOVE_WRIST_V * t / hand_len if t > 0 else (1.0 - GLOVE_WRIST_V) * -t / cuff_len
                res.append((l.vert.co.dot(across), v * GLOVE_CHART_LENGTH))
            raw[f] = res
        elif r.startswith("boot_"):
            flip = 1.0 if (r[5] == "L") == r.endswith("out") else -1.0
            raw[f] = [(l.vert.co.y * flip, l.vert.co.z) for l in f.loops]
        elif r == "hans":
            raw[f] = [(l.vert.co.x, l.vert.co.z - l.vert.co.y * 0.35) for l in f.loops]

    # regiões "ajustadas": cabem inteiras no retângulo, sem deformar
    fitted = ("visor", "head", "hans", "glove_", "boot_")
    bounds = {}
    for f, coords in raw.items():
        r = regions[f]
        if r.startswith(fitted) or r.startswith("torso"):
            bb = bounds.setdefault(r, [1e9, 1e9, -1e9, -1e9])
            for u, v in coords:
                bb[0], bb[1], bb[2], bb[3] = min(bb[0], u), min(bb[1], v), max(bb[2], u), max(bb[3], v)
    # frente e costas do tronco usam a mesma escala de altura; os dois lados também
    for pair in (("torso_front", "torso_back"), ("glove_L_back", "glove_L_palm", "glove_R_back", "glove_R_palm"),
                 ("boot_L_out", "boot_L_in", "boot_R_out", "boot_R_in")):
        got = [bounds[r] for r in pair if r in bounds]
        if not got:
            continue
        if pair[0].startswith("torso"):
            lo, hi = min(b[1] for b in got), max(b[3] for b in got)
            for b in got:
                b[1], b[3] = lo, hi
        else:
            w = max(b[2] - b[0] for b in got)
            h = max(b[3] - b[1] for b in got)
            for b in got:
                cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
                b[0], b[1], b[2], b[3] = cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2
    count = {}
    for f, coords in raw.items():
        r = regions[f]
        count[r] = count.get(r, 0) + 1
        u0, v0, u1, v1 = CHARTS[r]
        rw, rh = u1 - u0 - 2 * UV_PAD, v1 - v0 - 2 * UV_PAD
        for l, (a, b) in zip(f.loops, coords):
            if r.startswith("torso"):
                bb = bounds[r]
                b = (b - bb[1]) / (bb[3] - bb[1])
            elif r in bounds:
                bb = bounds[r]
                # mesma escala nos dois eixos (sem deformar), centrado no retângulo (em pixels)
                k = min(rw / (bb[2] - bb[0]), rh / (bb[3] - bb[1]))
                a = 0.5 + (a - (bb[0] + bb[2]) / 2) * k / rw
                b = 0.5 + (b - (bb[1] + bb[3]) / 2) * k / rh
            a = max(0.0, min(1.0, a))
            b = max(0.0, min(1.0, b))
            l[uvl].uv = (u0 + UV_PAD + a * rw, v0 + UV_PAD + b * rh)
    bm.to_mesh(ob.data)
    bm.free()
    return count


# Centro do casco de cada modelo (viseira, enfeites e cabeça usam o mesmo mapa do casco).
shell_center = {}
ob_key = ""


def unwrap_all(parts, table, who):
    global ob_key
    ob_key = who
    mn, mx = bbox([v.co for v in parts["DriverHelmet"].data.vertices])
    shell_center[who] = (mn + mx) / 2
    total = {}
    for name in PARTS:
        for r, n in unwrap_part(parts[name], name, table).items():
            total[r] = total.get(r, 0) + n
    return total


def uv_triangles(parts):
    """Triângulos do UV de cada peça (para o gabarito): {peça: [[u, v] * 3, ...]}."""
    out = {}
    for name in PARTS:
        me = parts[name].data
        uv = me.uv_layers["UVMap"].data
        out[name] = [[[round(uv[l].uv.x, 5), round(uv[l].uv.y, 5)] for l in p.loop_indices] for p in me.polygons]
    return out


# ---------------------------------------------------------------------------
# Poses: direção dos ossos e IK de dois ossos, tudo no espaço do personagem
# ---------------------------------------------------------------------------
class Poser:
    """Põe o esqueleto em pose por alvos no espaço do personagem (m): direção de cada osso, mãos
    e pés por IK de dois ossos. Os ossos são resolvidos da raiz para as pontas."""

    def __init__(self, rig):
        self.rig = rig
        self.rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
        self.length = {b.name: b.length for b in rig.data.bones}
        self.world = {}
        self.reset()

    def reset(self):
        self.local = {}
        self.hips_offset = Vector()
        self.world = {}

    def _rest_world(self, bone):
        """Matriz do osso se ele ficasse em repouso em relação ao pai (já posado)."""
        parent = bone_parent(bone)
        if parent is None:
            m = self.rest[bone].copy()
            m.translation = m.translation + self.hips_offset
            return m
        return self.matrix(parent) @ (self.rest[parent].inverted() @ self.rest[bone])

    def matrix(self, bone):
        if bone not in self.world:
            base = self._rest_world(bone)
            rot = self.local.get(bone)
            if rot is not None:
                m = rot.to_4x4()
                m.translation = base.translation
                base = m
            self.world[bone] = base
        return self.world[bone]

    def head(self, bone):
        return self.matrix(bone).translation.copy()

    def tail(self, bone):
        m = self.matrix(bone)
        return m.translation + m.to_3x3() @ Vector((0, self.length[bone], 0))

    def _invalidate(self, bone):
        for b in BONES:
            k = b
            while k is not None:
                if k == bone:
                    self.world.pop(b, None)
                    break
                k = bone_parent(k)

    def move_hips(self, offset):
        self.hips_offset = Vector(offset)
        self.world = {}

    def aim(self, bone, direction, z_ref=None, twist=0.0):
        """Aponta o osso (eixo Y) para a direção. z_ref: para onde o eixo Z deve apontar (sem ele,
        a menor rotação a partir do repouso em relação ao pai)."""
        self._invalidate(bone)
        base = self._rest_world(bone).to_3x3().normalized()
        d = Vector(direction).normalized()
        if z_ref is None:
            y = base @ Vector((0, 1, 0))
            rot = y.rotation_difference(d).to_matrix() @ base
        else:
            z = Vector(z_ref) - d * Vector(z_ref).dot(d)
            z = z.normalized() if z.length > 1e-6 else base @ Vector((0, 0, 1))
            x = d.cross(z).normalized()
            rot = Matrix((x, d, z)).transposed()
        if twist:
            rot = Matrix.Rotation(math.radians(twist), 3, d) @ rot
        self.local[bone] = rot
        self._invalidate(bone)

    def turn(self, bone, axis, degrees):
        """Gira o osso em torno de um eixo do personagem, a partir de onde ele está."""
        cur = self.matrix(bone).to_3x3()
        self.local[bone] = Matrix.Rotation(math.radians(degrees), 3, Vector(axis)) @ cur
        self._invalidate(bone)

    def ik(self, upper, lower, target, pole):
        """IK de dois ossos: a ponta de `lower` vai para `target`; a junta do meio dobra para `pole`."""
        root = self.head(upper)
        l1, l2 = self.length[upper], self.length[lower]
        to = Vector(target) - root
        dist = max(min(to.length, (l1 + l2) * 0.999), abs(l1 - l2) + 1e-4)
        axis = to.normalized()
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
        h = math.sqrt(max(l1 * l1 - a * a, 0.0))
        pv = Vector(pole) - axis * Vector(pole).dot(axis)
        pv = pv.normalized() if pv.length > 1e-6 else Vector((0, 1, 0))
        mid = root + axis * a + pv * h
        # Pernas: o joelho aponta para +Z do osso. Braços: o cotovelo aponta para -Z (em repouso
        # o Z do braço olha para a frente e o cotovelo dobra para trás); com o sinal trocado o
        # braço inteiro girava meia volta e torcia o ombro e o pulso.
        zr = -pv if upper.endswith("Arm") else pv
        self.aim(upper, mid - root, z_ref=zr)
        self.aim(lower, root + axis * dist - mid, z_ref=zr)

    def apply(self, frame=None):
        """Passa a pose para o Blender (e grava o quadro-chave, se pedido)."""
        rig = self.rig
        for bone in BONES:
            pb = rig.pose.bones[bone]
            parent = bone_parent(bone)
            m = self.matrix(bone)
            if parent is None:
                basis = self.rest[bone].inverted() @ m
            else:
                rest_local = self.rest[parent].inverted() @ self.rest[bone]
                basis = rest_local.inverted() @ (self.matrix(parent).inverted() @ m)
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = basis.to_quaternion()
            pb.location = basis.translation if parent is None else Vector()
            if frame is not None:
                pb.keyframe_insert("rotation_quaternion", frame=frame)
                if parent is None:
                    pb.keyframe_insert("location", frame=frame)
        bpy.context.view_layer.update()


def test_pose(poser):
    """Pose de teste dos pesos: cotovelos dobrados, um joelho levantado, tronco e cabeça virados."""
    poser.reset()
    poser.turn("Spine", (0, 0, 1), 12)
    poser.turn("Head", (0, 0, 1), -30)
    sh = poser.head("LeftUpperArm")
    poser.ik("LeftUpperArm", "LeftLowerArm", sh + Vector((0.1, -0.38, -0.1)), (0.5, 0.3, -1.0))
    poser.aim("LeftHand", (-0.3, -1.0, 0.2), z_ref=(0, 0, 1))
    sh = poser.head("RightUpperArm")
    poser.ik("RightUpperArm", "RightLowerArm", sh + Vector((-0.25, -0.2, 0.3)), (-0.6, 0.4, -0.6))
    hip = poser.head("LeftUpperLeg")
    poser.ik("LeftUpperLeg", "LeftLowerLeg", hip + Vector((0.0, -0.3, -0.45)), (0, -1, 0.2))
    poser.aim("LeftFoot", (0, -0.6, -0.8), z_ref=(0, -0.8, 0.6))
    poser.apply()


# ---------------------------------------------------------------------------
# Pose sentada no cockpit (peça "driver" do carro)
# ---------------------------------------------------------------------------
# Coordenadas do Blender do carro: x, y = -avanço, z (as mesmas de blender/build_f1_car.py).
HELMET_CENTER = Vector((0.0, 0.115, 0.715))
STEERING_PIVOT = Vector((0.0, -0.36, 0.585))
STEERING_TILT = math.radians(20)
GRIP_LOCAL = Vector((0.128, 0.012, -0.01))
# Centro da pegada (onde a manopla passa dentro do punho): ao longo do osso da mão e para o lado
# da palma. O DriverRig do jogo usa os mesmos valores (palm_distance e palm_depth).
HAND_PALM_OFFSET = {"guy": 0.07 * HAND_SCALE, "girl": 0.07}
HAND_PALM_DEPTH = 0.028
# Inclinação para trás (graus) de quadril, coluna, peito, pescoço e cabeça: deitado como num F1,
# com o quadril à frente do capacete, debaixo do volante.
SEAT_RECLINE = {"Hips": 64.0, "Spine": 52.0, "Chest": 28.0, "Neck": 8.0, "Head": 0.0}


def hand_axes(side, direction, palm):
    """z_ref do osso da mão para a palma olhar para `palm`."""
    d = Vector(direction).normalized()
    pn = perp(palm, d)
    return pn.cross(d) if side == "Left" else d.cross(pn)


def seated_pose(poser, helmet_offset, palm_offset):
    """helmet_offset: do início do osso Head ao centro do capacete, em repouso."""
    poser.reset()
    for bone in CENTER_BONES:
        a = math.radians(SEAT_RECLINE[bone])
        poser.aim(bone, (0, math.sin(a), math.cos(a)), z_ref=FWD)
    # leva o centro do capacete ao lugar dele no carro
    head = poser.matrix("Head")
    now = head.translation + head.to_3x3() @ (poser.rest["Head"].to_3x3().inverted() @ helmet_offset)
    poser.move_hips(HELMET_CENTER - now)
    for bone in CENTER_BONES:
        a = math.radians(SEAT_RECLINE[bone])
        poser.aim(bone, (0, math.sin(a), math.cos(a)), z_ref=FWD)
    steer = Matrix.Translation(STEERING_PIVOT) @ Matrix.Rotation(STEERING_TILT, 4, "X")
    for side, sign in SIDES:
        grip = steer @ Vector((sign * GRIP_LOCAL.x, GRIP_LOCAL.y, GRIP_LOCAL.z))
        shoulder = poser.head(side + "UpperArm")
        reach = (grip - shoulder).normalized()
        # A mão aponta para a frente do volante (a manopla, de pé, atravessa o punho) e a palma
        # olha para dentro, um pouco para a frente: a mão fica por fora da manopla, abraçando-a.
        wheel_fwd = (steer.to_3x3() @ Vector((0, -1, 0))).normalized()
        hand_dir = (wheel_fwd * 0.75 + reach * 0.25).normalized()
        palm = perp(Vector((-sign, -0.25, 0.0)), hand_dir)
        wrist = grip - hand_dir * palm_offset - palm * HAND_PALM_DEPTH
        poser.ik(side + "UpperArm", side + "LowerArm", wrist, (sign * 0.6, 0.25, -1.0))
        poser.aim(side + "Hand", hand_dir, z_ref=hand_axes(side, hand_dir, palm))
        hip = poser.head(side + "UpperLeg")
        leg = poser.length[side + "UpperLeg"] + poser.length[side + "LowerLeg"]
        ankle = Vector((sign * 0.095, hip.y - leg * 0.93, 0.27))
        poser.ik(side + "UpperLeg", side + "LowerLeg", ankle, (0, 0, 1))
        poser.aim(side + "Foot", (0, -0.42, 0.91), z_ref=(0, 0.9, 0.42))
    poser.apply()


def apply_pose_as_rest(rig, meshes):
    """A pose atual passa a ser o repouso (malhas e esqueleto). A malha é dobrada com o volume
    preservado (quatérnios duais): o cotovelo e o joelho dobrados não afinam nem fazem quina,
    como fariam na mistura linear que o jogo usa em tempo real."""
    for ob in meshes:
        activate(ob)
        for m in list(ob.modifiers):
            if m.type == "ARMATURE":
                m.use_deform_preserve_volume = True
                bpy.ops.object.modifier_apply(modifier=m.name)
    activate(rig)
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob in meshes:
        bind(ob, rig)


# ---------------------------------------------------------------------------
# Animações da equipe de box (no esqueleto padrão: servem nos dois modelos)
# ---------------------------------------------------------------------------
FPS = 30
# Tempos (s) iguais em todas as animações. O jogo toca:
#   0                   pronto, esperando o carro (a equipe já está no box)
#   0 .. WORK_END       o trabalho, na velocidade que couber no tempo da parada. O serviço acaba
#                       em WORK_DONE; daí até WORK_END quem está na frente do carro sai do caminho
#   WORK_END..CLEAR_END a liberação (placa levantada, todos olhando o carro sair)
#   CLEAR_END..RESET_END a volta à posição de pronto (a pose final é igual à do tempo 0)
WORK_DONE = 2.0
WORK_END = 3.0
CLEAR_END = 4.0
RESET_END = 6.3
# Pneu (blender/build_f1_car.py: WHEEL_RADIUS) e onde a palma encosta nele: as mãos seguram o
# pneu pela banda, uma de cada lado, com o pneu de frente para quem segura.
TYRE_RADIUS = 0.36
HUB_HEIGHT = 0.36
# Da linha do osso da mão até a pele da palma (m).
PALM_SKIN = 0.028


def lerp(a, b, t):
    if isinstance(a, (int, float)):
        return a + (b - a) * t
    return tuple(lerp(x, y, t) for x, y in zip(a, b))


def flatten(value):
    if isinstance(value, (int, float)):
        return [float(value)]
    out = []
    for v in value:
        out += flatten(v)
    return out


def unflatten(like, values):
    """Devolve `values` com a forma de `like` (número ou tuplas aninhadas)."""
    it = iter(values)

    def build(x):
        if isinstance(x, (int, float)):
            return next(it)
        return tuple(build(v) for v in x)
    return build(like)


def pchip(ts, ys, t):
    """Interpolação cúbica monótona (Fritsch-Carlson): passa pelas chaves com velocidade
    contínua, não passa do ponto e deixa parado o que tem o mesmo valor em chaves seguidas."""
    n = len(ts)
    if t <= ts[0]:
        return ys[0]
    if t >= ts[-1]:
        return ys[-1]
    k = 0
    while k + 2 < n and ts[k + 1] <= t:
        k += 1

    def secant(i):
        return (ys[i + 1] - ys[i]) / (ts[i + 1] - ts[i])

    def tangent(i):
        if i == 0 or i == n - 1:
            return 0.0
        a, b = secant(i - 1), secant(i)
        if a * b <= 0.0:
            return 0.0
        return 2 * a * b / (a + b)

    h = ts[k + 1] - ts[k]
    u = (t - ts[k]) / h
    m0, m1 = tangent(k), tangent(k + 1)
    u2, u3 = u * u, u * u * u
    return ((2 * u3 - 3 * u2 + 1) * ys[k] + (u3 - 2 * u2 + u) * h * m0
            + (-2 * u3 + 3 * u2) * ys[k + 1] + (u3 - u2) * h * m1)


def mirror(spec):
    """A mesma pose espelhada (esquerda ↔ direita)."""
    def mv(v):
        return (-v[0], v[1], v[2])

    def mh(h):
        return tuple(mv(v) for v in h)

    out = dict(spec)
    hx, hy, hz = spec["hips"]
    out["hips"] = (-hx, hy, hz)
    out["yaw"] = -spec["yaw"]
    out["head"] = (spec["head"][0], -spec["head"][1])
    out["hand_L"], out["hand_R"] = mh(spec["hand_R"]), mh(spec["hand_L"])
    out["knee_L"], out["knee_R"] = mv(spec["knee_R"]), mv(spec["knee_L"])
    if "stance" in spec:
        left, right = spec["stance"]
        out["stance"] = ((-right[0], right[1]), (-left[0], left[1]))
    else:
        for a, b in (("foot_L", "foot_R"), ("foot_R", "foot_L")):
            fx, fy, lift, yaw, pitch = spec[b]
            out[a] = (-fx, fy, lift, -yaw, pitch)
    return out


class Crew:
    """Pose por alvos (m). O quadril anda no espaço do personagem (frente = -Y, esquerda = +X,
    chão em z = 0); as mãos são dadas em relação ao corpo (ao quadril, já virado) e os pés ou
    são dados no chão (poses ajoelhadas) ou saem do andador de passos (`stance`)."""

    def __init__(self, poser):
        self.p = poser
        self.rest_hips = poser.rest["Hips"].translation.copy()
        self.ankle_z = poser.rest["LeftFoot"].translation.z
        self.miss = 0.0
        self.sunk = ("", 0.0, 0.0)

    def solve(self, spec, frame):
        p = self.p
        p.reset()
        hx, hy, hz = spec["hips"]
        p.move_hips((hx, hy, hz))
        yaw = math.radians(spec["yaw"])
        rz = Matrix.Rotation(yaw, 3, "Z")
        origin = Vector((self.rest_hips.x + hx, self.rest_hips.y + hy, 0.0))

        def body(v):
            return origin + rz @ Vector((v[0], v[1], 0.0)) + Vector((0.0, 0.0, v[2]))

        lean = spec["lean"]
        fwd = rz @ FWD
        for bone, k in (("Hips", 0.35), ("Spine", 0.7), ("Chest", 1.0)):
            a = math.radians(lean * k)
            p.aim(bone, rz @ Vector((0, -math.sin(a), math.cos(a))), z_ref=fwd)
        pitch, turn = spec["head"]
        a = math.radians(lean * 0.6 + pitch)
        rh = Matrix.Rotation(yaw + math.radians(turn), 3, "Z")
        p.aim("Neck", rh @ Vector((0, -math.sin(a * 0.6), math.cos(a * 0.6))), z_ref=rh @ FWD)
        p.aim("Head", rh @ Vector((0, -math.sin(a), math.cos(a))), z_ref=rh @ FWD)
        for side, key in (("Left", "L"), ("Right", "R")):
            pos, pole, direction, palm = spec["hand_" + key]
            target = body(pos)
            p.ik(side + "UpperArm", side + "LowerArm", target, rz @ Vector(pole))
            # (quanto a mão ficou longe do alvo: braço curto para a pose pedida)
            self.miss = max(self.miss, (p.tail(side + "LowerArm") - target).length)
            d = rz @ Vector(direction)
            p.aim(side + "Hand", d, z_ref=hand_axes(side, d, rz @ Vector(palm)))
            fx, fy, lift, toe_yaw, pitch_f = spec["foot_" + key]
            ankle = Vector((fx, fy, self.ankle_z + lift))
            p.ik(side + "UpperLeg", side + "LowerLeg", ankle, rz @ Vector(spec["knee_" + key]))
            ry = Matrix.Rotation(math.radians(toe_yaw), 3, "Z")
            rest_dir = (p.rest[side + "Foot"].to_3x3() @ Vector((0, 1, 0)))
            pf = Matrix.Rotation(math.radians(-pitch_f), 3, "X")
            p.aim(side + "Foot", ry @ (pf @ rest_dir), z_ref=ry @ (pf @ Vector((0, -0.55, 0.83))))
            # (ajoelhado, com o pé em ponta, os dedos dobram e ficam deitados no chão)
            toes = Vector((0, -1, 0.0)) if pitch_f > 35.0 else pf @ Vector((0, -1, 0.0))
            p.aim(side + "Toes", ry @ toes, z_ref=UP)
            # Nada abaixo do chão: altura mínima de cada junta (o raio do corpo ali)
            for label, z, low in (("joelho", p.head(side + "LowerLeg").z, 0.065), ("tornozelo", p.head(side + "Foot").z, 0.08),
                                  ("planta do pé", p.head(side + "Toes").z, 0.012), ("bico do pé", p.tail(side + "Toes").z, 0.016),
                                  ("pulso", p.head(side + "Hand").z, 0.045), ("mão", p.tail(side + "Hand").z, 0.03)):
                if low - z > self.sunk[1]:
                    self.sunk = (side + " " + label, low - z, frame / FPS)
        p.apply(frame)

    def steps(self, specs):
        """Andador: põe os pés por passos alternados (um pé de cada vez, com arco) atrás do
        quadril. Cada pé fica plantado até se afastar demais do lugar dele em relação ao corpo;
        aí dá um passo até onde esse lugar vai estar quando ele pousar. Devolve, por quadro,
        ((x, y, altura, giro) do pé esquerdo, o mesmo do direito, altura extra do quadril)."""
        n = len(specs)
        homes, yaws = [], []
        for spec in specs:
            hx, hy, _ = spec["hips"]
            yaw = math.radians(spec["yaw"])
            rz = Matrix.Rotation(yaw, 3, "Z")
            origin = Vector((self.rest_hips.x + hx, self.rest_hips.y + hy, 0.0))
            homes.append([origin + rz @ Vector((sx, sy, 0.0)) for sx, sy in spec["stance"]])
            yaws.append(yaw)
        dur = int(round(0.25 * FPS))
        feet = [{"pos": homes[0][i].copy(), "yaw": yaws[0], "step": None, "landed": -99 - i} for i in (0, 1)]
        out = []
        for f in range(n):
            bob = 0.0
            for ft in feet:
                st = ft["step"]
                if st and f - st["f0"] >= dur:
                    ft["pos"], ft["yaw"], ft["step"], ft["landed"] = st["to"], st["yaw"], None, f
            if not any(ft["step"] for ft in feet):
                ahead = min(f + dur, n - 1)
                # no fim todos os pés voltam exatamente ao lugar (a animação fecha com a pose do início)
                threshold = 0.085 if f < n - int(0.8 * FPS) else 0.006
                errs = [(homes[ahead][i] - feet[i]["pos"]).length for i in (0, 1)]
                turn = [abs(yaws[ahead] - feet[i]["yaw"]) for i in (0, 1)]
                need = [errs[i] > threshold or turn[i] > 0.35 for i in (0, 1)]
                if any(need):
                    i = 0 if errs[0] >= errs[1] else 1
                    if need[1 - i] and feet[i]["landed"] > feet[1 - i]["landed"]:
                        i = 1 - i
                    further = min(f + 2 * dur, n - 1)
                    target = homes[ahead][i] + (homes[further][i] - homes[ahead][i]) * 0.35
                    feet[i]["step"] = {"f0": f, "from": feet[i]["pos"].copy(), "to": target,
                                       "yaw0": feet[i]["yaw"], "yaw": yaws[ahead]}
            row = []
            for ft in feet:
                st = ft["step"]
                if st:
                    u = (f - st["f0"]) / dur
                    e = u * u * (3 - 2 * u)
                    pos = st["from"].lerp(st["to"], e)
                    dist = (st["to"] - st["from"]).length
                    lift = max(0.035, min(0.10, 0.03 + 0.2 * dist)) * math.sin(math.pi * u)
                    yaw = st["yaw0"] + (st["yaw"] - st["yaw0"]) * e
                    bob += 0.012 * math.sin(math.pi * u)
                else:
                    pos, lift, yaw = ft["pos"], 0.0, ft["yaw"]
                row.append((pos.x, pos.y, lift, math.degrees(yaw)))
            out.append((row[0], row[1], bob))
        return out

    def bake(self, name, keys, mirrored=False):
        """keys: [(tempo em s, spec)]. Resolve o IK em todos os quadros, com os alvos interpolados
        por uma curva suave que passa pelas chaves sem parar nelas e sem passar do ponto. A
        cabeça e o tronco chegam um pouco depois das mãos e do quadril, uma respiração leve fica
        por cima de tudo e, nas animações com `stance`, os pés andam por passos. mirrored: grava
        também a versão espelhada (`nome_m`), para quem trabalha do outro lado."""
        if mirrored:
            self.bake(name + "_m", [(t, mirror(spec)) for t, spec in keys])
        rig = self.p.rig
        rig.animation_data_create()
        action = bpy.data.actions.new(name)
        rig.animation_data.action = action
        times = [t for t, _ in keys]
        fields = list(keys[0][1].keys())
        flat = {f: [flatten(spec[f]) for _, spec in keys] for f in fields}
        delay = {"head": 0.07, "lean": 0.035}
        last = int(round(times[-1] * FPS))
        specs = []
        for frame in range(0, last + 1):
            t = frame / FPS
            spec = {}
            for f in fields:
                tt = t - delay.get(f, 0.0)
                cols = flat[f]
                values = [pchip(times, [row[i] for row in cols], tt) for i in range(len(cols[0]))]
                spec[f] = unflatten(keys[0][1][f], values)
            specs.append(spec)
        walk = self.steps(specs) if "stance" in fields else None
        self.miss = 0.0
        self.sunk = ("", 0.0, 0.0)
        for frame, spec in enumerate(specs):
            t = frame / FPS
            breath = math.sin(2 * math.pi * 0.45 * t + 0.6)
            # (a respiração some no fim: a última pose tem de ser igual à primeira)
            fade = min(1.0, t / 0.3, (times[-1] - t) / 0.3)
            hx, hy, hz = spec["hips"]
            hz += 0.004 * breath * fade
            spec["lean"] = spec["lean"] + 0.8 * breath * fade
            if walk:
                left, right, bob = walk[frame]
                spec["foot_L"] = (left[0], left[1], left[2], left[3] + 8.0, 0.0)
                spec["foot_R"] = (right[0], right[1], right[2], right[3] - 8.0, 0.0)
                hz += bob
            else:
                for key in ("foot_L", "foot_R"):
                    fx, fy, lift, yaw_f, pitch_f = spec[key]
                    spec[key] = (fx, fy, max(lift, 0.0), yaw_f, pitch_f)
            spec["hips"] = (hx, hy, hz)
            self.solve(spec, frame)
        if self.miss > 0.012:
            log("  AVISO: em '%s' a mão fica a até %.0f mm do alvo (braço curto para a pose)" % (name, self.miss * 1000))
        if self.sunk[1] > 0.004:
            log("  AVISO: em '%s' (%.2f s) %s fica %.0f mm abaixo do chão" % (name, self.sunk[2], self.sunk[0], self.sunk[1] * 1000))
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action)
        rig.animation_data.action = None
        return action


def crew_animations(rig, palm_offset):
    """Uma animação por função. O alvo de trabalho (cubo da roda, bico, lateral do carro) fica
    à frente do personagem; onde cada um fica em volta do carro está em scripts/race/pit_crew.gd.
    Nas chaves, `back` é quanto o quadril está atrás da posição de trabalho e `side` para o lado
    (esquerda do personagem). palm_offset: do pulso ao centro da palma, ao longo da mão."""
    c = Crew(Poser(rig))
    D, W, E, R = WORK_DONE, WORK_END, CLEAR_END, RESET_END

    def hands(l, r, pole_l=(0.6, 0.5, -0.4), pole_r=(-0.6, 0.5, -0.4), dl=(0, -1, 0), dr=(0, -1, 0),
              pl=(-1, 0, 0), pr=(1, 0, 0)):
        return {"hand_L": (l, pole_l, dl, pl), "hand_R": (r, pole_r, dr, pr)}

    def grip(point, direction, palm):
        """Pulso para a palma (o centro dela) ficar em `point`, com a mão apontando para
        `direction` e a palma olhando para `palm`."""
        d = Vector(direction).normalized()
        n = Vector(palm).normalized()
        return tuple(Vector(point) - d * palm_offset - n * PALM_SKIN)

    relaxed = hands((0.25, -0.03, 0.88), (-0.25, -0.03, 0.88), (0.3, 1.0, 0.0), (-0.3, 1.0, 0.0),
                    (0.05, -0.25, -1.0), (-0.05, -0.25, -1.0))

    def stand(back=0.0, side=0.0, yaw=0.0, lean=4.0, dz=0.0, hd=None, wide=0.0, head=(0.0, 0.0)):
        """Em pé (ou curvado/agachado: dz baixa o quadril, wide abre e escalona os pés)."""
        spec = {"hips": (side, back, dz), "yaw": yaw, "lean": lean, "head": head,
                "stance": ((0.14 + wide, -0.02 - wide * 0.5), (-0.14 - wide, 0.06 + wide * 0.7)),
                "knee_L": (0.15 + wide * 2, -1.0, 0.1), "knee_R": (-0.15 - wide * 2, -1.0, 0.1)}
        spec.update(hd or relaxed)
        return spec

    def mix(a, b, t):
        return {k: lerp(a[k], b[k], t) for k in a}

    # --- reserva: em pé, de prontidão (troca o peso de perna)
    a = stand()
    c.bake("spare", [(0.0, a), (2.0, stand(side=0.015, lean=5.5, dz=-0.01, head=(0.0, 8.0))),
                     (4.0, stand(side=-0.01, head=(0.0, -6.0))), (5.4, a), (R, a)])

    # --- pistoleiro: ajoelhado no joelho direito, pistola nas duas mãos na altura do cubo. Solta
    # a porca, recua enquanto os pneus são trocados, aperta e levanta o braço
    def gun(reach, lean, arm_up=0.0, look=0.0, rock=0.0):
        # (recuado, com o tronco mais em pé, as mãos sobem um pouco: o braço não alcança o cubo)
        up = max(0.0, (30.0 - lean) * 0.007)
        # (as mãos ficam um palmo acima do cubo: a haste da parafusadeira desce inclinada até a porca)
        left = lerp((0.07, -0.31 - reach, HUB_HEIGHT + 0.18 + up), (0.30, -0.15, 1.12), arm_up)
        spec = {"hips": (0.0, 0.12 + rock, -0.42 + 0.14 * rock), "yaw": 0.0, "lean": lean, "head": (8.0 - look, 0.0),
                "foot_L": (0.16, -0.26, 0.0, 6.0, 0.0), "knee_L": (0.3, -1.0, 0.6),
                "foot_R": (-0.14, 0.62, 0.07, -4.0, 56.0), "knee_R": (-0.05, -0.2, -1.0)}
        spec.update(hands(left, (-0.05, -0.32 - reach, HUB_HEIGHT + 0.14 + up), lerp((0.7, 0.3, -0.5), (0.8, 0.2, 0.2), arm_up),
                          (-0.7, 0.4, -0.5), lerp((0, -1, -0.1), (0.1, -0.2, 1.0), arm_up), (0, -1, -0.24)))
        return spec
    c.bake("gun", [(0.0, gun(0.0, 22)), (0.07, gun(-0.03, 19)), (0.19, gun(0.15, 54)), (0.29, gun(0.135, 52)),
                   (0.40, gun(0.15, 54)), (0.50, gun(0.14, 53)), (0.62, gun(0.0, 24, rock=0.08)),
                   (0.80, gun(-0.10, 14, rock=0.2)), (1.52, gun(-0.10, 15, rock=0.2)),
                   (1.62, gun(-0.02, 20, rock=0.08)), (1.72, gun(0.15, 54)), (1.80, gun(0.135, 52)), (1.88, gun(0.15, 54)),
                   (2.00, gun(0.03, 22)), (2.18, gun(0.0, 15, 0.9, 10)), (2.34, gun(0.0, 13, 1.0, 12)),
                   (W, gun(0.0, 14, 1.0, 10)), (E, gun(0.0, 15, 0.7, 6)), (E + 0.7, gun(0.0, 19, 0.0)),
                   (E + 1.3, gun(0.0, 22)), (R, gun(0.0, 22))])

    # --- pneus: as palmas encostam na banda do pneu, uma de cada lado (o pneu fica de frente para
    # quem segura, com o centro a `dist` do quadril e a `h` do chão). Para alcançar o pneu no cubo
    # é preciso agachar fundo (dz) e curvar o tronco.
    def tyre(back, dist, h, lean, dz=0.0, side=0.0, yaw=0.0):
        r = TYRE_RADIUS
        deep = max(0.0, min(1.0, -dz / 0.4))
        return stand(back, side, yaw, lean, dz, wide=0.10 * deep, head=(4.0, -yaw * 0.4),
                     hd=hands(grip((r, -dist, h), (0, -1, 0), (-1, 0, 0)), grip((-r, -dist, h), (0, -1, 0), (1, 0, 0)),
                              (1.0, 0.5, -0.3), (-1.0, 0.5, -0.3)))

    HUB = 0.58  # do quadril ao plano da roda, agachado junto dela
    on_hub = tyre(0.0, HUB, HUB_HEIGHT, 66, -0.47)
    carry = tyre(0.0, 0.42, 0.95, 12, -0.05)

    def carried(back, side=0.0, yaw=0.0, lean=12):
        return tyre(back, 0.42, 0.95, lean, -0.05, side, yaw)

    # tira-pneu: agachado junto da roda, com as mãos prontas; agarra o pneu, puxa-o para fora do
    # cubo, levanta e sai de lado (para a esquerda dele) com o pneu velho, abrindo a vaga para
    # quem traz o novo. Depois da saída do carro, deixa o pneu no chão e volta
    ready = tyre(0.18, 0.46, 0.50, 60, -0.43)
    away = carried(0.95, 0.66, 30)
    put = tyre(0.95, 0.50, 0.40, 62, -0.46, 0.66, 30)
    c.bake("tyre_off", [(0.0, ready), (0.25, tyre(0.14, 0.50, 0.46, 62, -0.45)), (0.48, on_hub), (0.60, on_hub),
                        (0.80, tyre(0.30, HUB, 0.40, 64, -0.46)), (1.04, tyre(0.36, 0.50, 0.66, 46, -0.30, 0.66, 26)),
                        (1.34, carried(0.74, 0.66, 32)), (1.70, away), (W, away), (E, away),
                        (E + 0.5, put), (E + 0.62, put), (E + 1.0, mix(put, stand(0.95, 0.66, 28, 20, -0.1), 0.8)),
                        (E + 1.7, mix(ready, stand(0.35, 0.3, 14, 30, -0.2), 0.6)), (E + 2.0, ready), (R, ready)],
           mirrored=True)
    # põe-pneu: espera atrás com o pneu novo; quando a vaga abre, entra em dois passos agachando,
    # alinha o pneu com o cubo, encaixa, segura enquanto a pistola aperta, solta e recua
    wait = carried(1.25)
    c.bake("tyre_on", [(0.0, wait), (0.84, carried(1.25, lean=13)), (1.06, carried(1.08, lean=16)),
                       (1.24, tyre(0.78, 0.46, 0.80, 26, -0.14)), (1.38, tyre(0.42, 0.54, 0.56, 46, -0.32)),
                       (1.49, tyre(0.14, HUB, 0.39, 64, -0.46)), (1.56, on_hub), (1.94, on_hub),
                       (2.12, mix(tyre(0.12, 0.5, 0.5, 48, -0.36), stand(0.2, lean=40, dz=-0.3), 0.5)),
                       (2.40, stand(0.62, lean=14, dz=-0.06)), (2.74, stand(0.95, lean=7)),
                       (W, stand(1.1, yaw=8, lean=5, head=(0, 14))), (E, stand(1.25, yaw=12, lean=4, head=(0, 20))),
                       (E + 0.9, stand(1.25, lean=5)), (E + 1.6, mix(stand(1.25, lean=9), wait, 0.7)),
                       (E + 1.9, wait), (R, wait)])

    # --- macacos: as duas mãos na travessa do cabo; desce o cabo (o carro sobe), segura até o
    # serviço acabar, solta (o carro desce) e sai do caminho levando o macaco
    def jack(handle, back, lean, side=0.0, yaw=0.0):
        return stand(back, side, yaw, lean + (0.86 - handle) * 30.0, -0.06 - (0.86 - handle) * 0.75, wide=0.06, head=(6.0, 0.0),
                     hd=hands(grip((0.17, -0.42, handle), (-1, 0, 0), (0, 0, -1)),
                              grip((-0.17, -0.42, handle), (1, 0, 0), (0, 0, -1)),
                              (0.8, 0.5, 0.1), (-0.8, 0.5, 0.1), (-1, 0, 0), (1, 0, 0), (0, 0, -1), (0, 0, -1)))
    # dianteiro: fica na frente do bico; quando o serviço acaba sai de lado (1,75 m, para a
    # esquerda dele) antes de o carro ser liberado e, depois que ele passa, volta
    out = jack(0.86, 0.35, 9, 1.75, -55)
    c.bake("jack_front", [(0.0, jack(0.86, 0.0, 14)), (0.08, jack(0.88, 0.0, 12)), (0.40, jack(0.43, 0.0, 40)),
                          (0.58, jack(0.40, 0.0, 42)), (D - 0.06, jack(0.40, 0.0, 42)), (D + 0.1, jack(0.84, 0.0, 16)),
                          (D + 0.2, jack(0.86, 0.04, 14)), (D + 0.45, jack(0.86, 0.14, 12, 0.55, -25)),
                          (D + 0.7, jack(0.86, 0.26, 10, 1.2, -46)), (W - 0.05, out), (E, out),
                          (E + 0.7, jack(0.86, 0.33, 9, 1.6, -45)), (E + 1.3, jack(0.86, 0.14, 12, 0.6, -20)),
                          (E + 1.8, jack(0.86, 0.0, 14)), (R, jack(0.86, 0.0, 14))], mirrored=True)
    # traseiro: espera de lado (o carro entra por trás), entra atrás do carro quando ele para e,
    # depois da saída, volta para o lado
    side_wait = jack(0.86, 0.25, 10, 1.3, -28)
    c.bake("jack_rear", [(0.0, side_wait), (0.2, jack(0.86, 0.18, 12, 0.8, -18)), (0.42, jack(0.85, 0.03, 16, 0.1, -3)),
                         (0.5, jack(0.84, 0.0, 17)), (0.72, jack(0.43, 0.0, 40)), (0.88, jack(0.40, 0.0, 42)),
                         (D - 0.06, jack(0.40, 0.0, 42)), (D + 0.1, jack(0.84, 0.0, 16)), (D + 0.25, jack(0.86, 0.04, 14)),
                         (W - 0.1, jack(0.86, 0.5, 10)), (E, jack(0.86, 0.55, 9)), (E + 0.8, jack(0.86, 0.45, 10, 0.5, -12)),
                         (E + 1.7, side_wait), (R, side_wait)], mirrored=True)

    # --- estabilizador: um passo atrás; entra e apoia as mãos espalmadas na lateral do carro
    def steady(reach, lean, up=0.0, back=0.0):
        """Palmas para baixo, em cima da lateral do carro (0,60 m do chão, 0,5 m à frente do
        quadril: o jogo acerta a posição exata das mãos na carroceria de cada carro)."""
        z = 0.60 + 0.55 * up
        y = -0.20 - reach + 0.18 * up
        return stand(back, 0.0, 0.0, lean, -0.22 * (1.0 - up), wide=0.05,
                     hd=hands(grip((0.2 + 0.1 * up, y, z), (0, -1, 0), (0, 0, -1)),
                              grip((-0.2 - 0.1 * up, y, z), (0, -1, 0), (0, 0, -1)),
                              (0.8, 0.5, 0.0), (-0.8, 0.5, 0.0), (0, -1, 0), (0, -1, 0), (0, 0, -1), (0, 0, -1)))
    idle = stand(0.3, lean=6)
    c.bake("steady", [(0.0, idle), (0.22, mix(idle, steady(0.1, 22, 0.0, 0.18), 0.6)), (0.42, steady(0.3, 53)),
                      (0.6, steady(0.3, 55)), (D, steady(0.3, 54)), (D + 0.2, steady(0.08, 24, 0.5)),
                      (D + 0.42, steady(0.0, 8, 1.0, 0.2)), (W - 0.1, mix(steady(0.0, 6, 0.5, 0.4), stand(0.45, lean=5), 0.8)),
                      (E, stand(0.5, lean=5)), (E + 1.0, stand(0.42, lean=6)), (E + 1.7, idle), (R, idle)])

    # --- asa dianteira: agachado na ponta da asa, girando a ferramenta de ajuste
    def wing(turn_a, up=0.0, back=0.1):
        r = 0.035
        spec = {"hips": (0.0, back, -0.50), "yaw": 0.0, "lean": 52.0 - 30 * up, "head": (10.0, 0.0),
                "foot_L": (0.2, -0.12, 0.0, 12.0, 0.0), "knee_L": (0.5, -1.0, 0.4),
                "foot_R": (-0.2, 0.06, 0.02, -12.0, 30.0), "knee_R": (-0.5, -1.0, 0.4)}
        spec.update(hands((0.14, -0.46, 0.40), (-0.12 + r * math.cos(turn_a), -0.50, 0.38 + r * math.sin(turn_a) + 0.7 * up),
                          (0.8, 0.2, -0.3), (-0.8, 0.2, -0.3), (0, -1, -0.2), lerp((0, -1, -0.2), (0, -0.2, 1), up),
                          (0, 0, -1), (1, 0, 0)))
        return spec
    keys = [(0.0, wing(0.0)), (0.2, wing(0.0))]
    for k in range(1, 17):
        keys.append((0.2 + k * 0.095, wing(k * math.pi / 4)))
    keys += [(D - 0.08, wing(0.0)), (D + 0.12, wing(0.0, 0.85)), (D + 0.3, wing(0.0, 1.0)), (W, wing(0.0, 0.95, 0.16)),
             (E, wing(0.0, 0.7, 0.18)), (E + 0.9, wing(0.0, 0.0, 0.12)), (E + 1.6, wing(0.0)), (R, wing(0.0))]
    c.bake("wing", keys)

    # --- placa (pirulito): de lado para o carro, segura a haste na horizontal com as duas mãos
    # (a de trás junto do corpo, a da frente adiante), a placa na frente do piloto. Na liberação
    # levanta a haste; depois abaixa de novo. A haste passa pelas duas palmas (o jogo a desenha
    # por elas): rear = mão de trás, front = mão da frente
    def sign(up, back=0.0, lean=8.0):
        rear = lerp((-0.02, -0.18, 1.03), (-0.02, -0.12, 0.98), up)
        front = lerp((-0.02, -0.46, 1.02), (-0.02, -0.40, 1.50), up)
        return stand(back, 0.0, 0.0, lean - 5 * up, wide=0.04, head=(4.0 - 14 * up, 0.0),
                     hd=hands(grip(front, (-1, 0, 0), (0, 0, -1)), grip(rear, (1, 0, 0), (0, 0, -1)),
                              (0.9, 0.3, -0.2), (-0.8, 0.6, -0.2), (-1, 0, 0), (1, 0, 0), (0, 0, -1), (0, 0, -1)))
    c.bake("lollipop", [(0.0, sign(0.0)), (1.2, sign(0.0, lean=9)), (W - 0.34, sign(0.0)), (W - 0.26, sign(0.3)),
                        (W - 0.1, sign(1.0, 0.03)), (W, sign(1.0, 0.06)), (W + 0.6, sign(1.0, 0.25)), (E, sign(1.0, 0.3)),
                        (E + 0.9, sign(1.0, 0.25)), (E + 1.5, sign(0.4, 0.08)), (E + 1.9, sign(0.0)), (R, sign(0.0))])
    Poser(rig).apply()
    return ["spare", "gun", "tyre_off", "tyre_off_m", "tyre_on", "jack_front", "jack_front_m", "jack_rear",
            "jack_rear_m", "steady", "wing", "lollipop"]


# ---------------------------------------------------------------------------
# Exportação
# ---------------------------------------------------------------------------
def skin_materials(parts):
    """Um material só para todas as peças (a skin); a viseira usa o material "Visor" do carro."""
    skin = bpy.data.materials.new("RacerSkin")
    skin.diffuse_color = (0.8, 0.8, 0.8, 1.0)
    visor = bpy.data.materials.new("Visor")
    visor.diffuse_color = (0.05, 0.07, 0.15, 1.0)
    for name, ob in parts.items():
        ob.data.materials.clear()
        ob.data.materials.append(visor if name == "DriverHelmetVisor" else skin)


def export_glb(objs, path, animations=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.hide_render = False
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    kwargs = {}
    if animations:
        kwargs = dict(export_animation_mode="NLA_TRACKS", export_frame_range=False, export_force_sampling=True,
                      export_optimize_animation_size=False, export_anim_single_armature=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                              export_yup=True, export_cameras=False, export_lights=False,
                              export_animations=animations, export_skins=True, export_materials="EXPORT",
                              export_vertex_color="ACTIVE", **kwargs)
    log("exportado:", os.path.relpath(path, OUT_ROOT), "%.0f KB" % (os.path.getsize(path) / 1024))


def copy_model(parts, rig, names, suffix):
    """Cópia independente do esqueleto e das peças pedidas."""
    rig2 = rig.copy()
    rig2.data = rig.data.copy()
    rig2.animation_data_clear()
    bpy.context.scene.collection.objects.link(rig2)
    out = []
    for name in names:
        ob = parts[name].copy()
        ob.data = parts[name].data.copy()
        bpy.context.scene.collection.objects.link(ob)
        bind(ob, rig2)
        out.append(ob)
    bpy.context.view_layer.update()
    return rig2, out


def export_all(who, parts, rig):
    skin_materials(parts)
    name = "racer_" + who
    names = list(PARTS)
    # 1) Modelo padrão em pé (todas as peças)
    rig.name = "DriverRig"
    export_glb([rig] + [parts[n] for n in names], os.path.join(OUT_ROOT, "assets", "driver", name + ".glb"))

    # 2) Peça do carro: sentado no cockpit, com as mãos nas manoplas, como pose de repouso
    rig2, meshes = copy_model(parts, rig, names, "seat")
    # (as mãos do piloto sentado seguram o volante com o polegar por cima da manopla)
    thumb_on_wheel(meshes[names.index("DriverGloves")], rig, HAND_SCALE if who == "guy" else 1.0)
    mn, mx = bbox([v.co for v in parts["DriverHelmet"].data.vertices])
    offset = (mn + mx) / 2 - rig.data.bones["Head"].head_local
    poser = Poser(rig2)
    seated_pose(poser, offset, HAND_PALM_OFFSET[who])
    hip = poser.head("LeftUpperLeg")
    log("  sentado: quadril (avanço %.3f, altura %.3f), ombro (avanço %.3f, altura %.3f)" % (
        -hip.y, hip.z, -poser.head("LeftUpperArm").y, poser.head("LeftUpperArm").z))
    apply_pose_as_rest(rig2, meshes)
    for ob, n in zip(meshes, names):
        ob.name = n
    rig2.name = "DriverRig"
    if RENDERS:
        render_views(who + "_seat", meshes, views=("lado", "34", "frente", "cima"), color="MATERIAL")
    export_glb([rig2] + meshes, os.path.join(OUT_ROOT, "assets", "car", "parts", "driver", name + ".glb"))
    for ob in meshes + [rig2]:
        bpy.data.objects.remove(ob)

    # 3) Equipe de box: racer-guy numa malha só (sem HANS), com as animações
    if who == "guy":
        crew_names = [n for n in names if n != "DriverHans"]
        rig3, meshes = copy_model(parts, rig, crew_names, "crew")
        body = join(meshes, "CrewBody")
        body.data.materials.clear()
        body.data.materials.append(bpy.data.materials["RacerSkin"])
        rig3.name = "CrewRig"
        # As chaves são gravadas a FPS quadros por segundo; a cena tem de exportar no mesmo ritmo
        # (com os 24 de fábrica do Blender, tudo tocava 25% mais devagar que o planejado: o pneu
        # chegava ao cubo 0,4 s depois do instante em que o jogo o passava para o carro).
        bpy.context.scene.render.fps = FPS
        bpy.context.scene.render.fps_base = 1.0
        clips = crew_animations(rig3, HAND_PALM_OFFSET["guy"])
        if RENDERS:
            scene = bpy.context.scene
            for clip in clips:
                rig3.animation_data.action = bpy.data.actions[clip]
                for t in (0.0, 0.5, 0.7, 1.1, 1.4, 2.3, WORK_END, 4.5):
                    scene.frame_set(int(round(t * FPS)))
                    render_views("crew_%s_%02d" % (clip, int(t * 10)), [body], views=("34", "lado"), size=420)
                rig3.animation_data.action = None
            scene.frame_set(0)
        export_glb([rig3, body], os.path.join(OUT_ROOT, "assets", "driver", "pit_crew.glb"), animations=True)
        log("  animações da equipe:", ", ".join(clips), "| serviço até %.1f s, trabalho até %.1f s, saída até %.1f s, volta até %.1f s" % (
            WORK_DONE, WORK_END, CLEAR_END, RESET_END))


# ---------------------------------------------------------------------------
# Renders de conferência
# ---------------------------------------------------------------------------
def render_views(prefix, objs, views=("frente", "lado", "costas", "34"), xray=False, size=700, color="MATERIAL"):
    if not RENDERS:
        return
    os.makedirs(RENDERS, exist_ok=True)
    scene = bpy.context.scene
    hidden = [o for o in scene.objects if o not in objs and not o.hide_render]
    for o in hidden:
        o.hide_render = True
    pts = [o.matrix_world @ Vector(c) for o in objs if o.type == "MESH" for c in o.bound_box]
    mn, mx = bbox(pts)
    center = (mn + mx) / 2
    span = max(mx.x - mn.x, mx.y - mn.y, mx.z - mn.z)
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = color
    scene.display.shading.show_cavity = True
    scene.display.shading.show_xray = xray
    scene.display.shading.xray_alpha = 0.35
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    scene.world.color = (0.32, 0.34, 0.38)
    cam = bpy.data.objects.get("check_cam")
    if cam is None:
        cam_data = bpy.data.cameras.new("check_cam")
        cam_data.type = "ORTHO"
        cam = bpy.data.objects.new("check_cam", cam_data)
        scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.ortho_scale = span * 1.1
    dirs = {"frente": (0, -1, 0), "lado": (1, 0, 0), "costas": (0, 1, 0), "34": (0.7, -0.7, 0.35),
            "cima": (0, -0.001, 1), "34costas": (-0.7, 0.7, 0.35)}
    for name in views:
        d = Vector(dirs[name]).normalized()
        cam.location = center + d * span * 3
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(RENDERS, "%s_%s.png" % (prefix, name))
        bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False


def stick_figure(table, name, radius=0.012):
    """Ossos como bastões (para conferir o esqueleto por cima da malha em raio-x)."""
    bm = bmesh.new()
    for head, tail in table.values():
        d = tail - head
        if d.length < 1e-6:
            continue
        mat = Matrix.Translation((head + tail) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=radius, radius2=radius * 0.3,
                              depth=d.length, matrix=mat)
    ob = new_object(name, bm)
    bm.free()
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (1.0, 0.9, 0.1, 1.0)
    ob.data.materials.append(mat)
    return ob


def tint(ob, rgb):
    mat = bpy.data.materials.new(ob.name + "_tint")
    mat.diffuse_color = (*rgb, 1.0)
    ob.data.materials.clear()
    ob.data.materials.append(mat)


PART_TINT = {"DriverHelmet": (0.9, 0.75, 0.1), "DriverHelmetVisor": (0.05, 0.07, 0.15),
             "DriverHelmetOrnaments": (0.2, 0.8, 0.9), "DriverHead": (0.8, 0.6, 0.5),
             "DriverSuit": (0.8, 0.12, 0.15), "DriverGloves": (0.15, 0.3, 0.8),
             "DriverBoots": (0.1, 0.6, 0.2), "DriverHans": (0.6, 0.2, 0.7)}


# ---------------------------------------------------------------------------
LAYOUT = {}


def checker_material(path):
    """Material com a textura do gabarito (para ver o UV no modelo)."""
    mat = bpy.data.materials.new("gabarito")
    mat.use_nodes = True
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(path)
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.nodes.active = tex
    return mat


def build(who):
    reset_scene()
    parts, table = load_guy() if who == "guy" else load_girl()
    PALM_NOW.clear()
    PALM_NOW.update(PALMS.get(who) or default_palms())
    table, scale = normalize(parts, table)
    log(who, "escala", round(scale, 4))
    if who == "girl":
        parts["DriverHans"] = borrowed_hans(table)
    else:
        # Luvas novas (mão + punho); o cano de luva do modelo sai. Raio da manga perto da ponta dela
        suit = parts["DriverSuit"]
        extend_sleeves(suit, table)
        radii = []
        for v in suit.data.vertices:
            bone = suit.vertex_groups[max(v.groups, key=lambda g: g.weight).group].name
            if bone.endswith("LowerArm"):
                head, tail = table[bone]
                if (v.co - tail).dot((tail - head).normalized()) > -CUFF_LENGTH - 0.02:
                    radii.append(segment_distance(v.co, head, tail + (tail - head)))
        bpy.data.objects.remove(parts["DriverGloves"])
        gloves = borrowed_hands(table, sum(radii) / len(radii) if radii else 0.045)
        gloves.name = "DriverGloves"
        gloves.data.name = "DriverGloves"
        parts["DriverGloves"] = gloves
    fused = []
    if who == "guy" and STAGE != "rig":
        # Botas novas (o cano por fora da canela do macacão)
        suit = parts["DriverSuit"]
        low = []
        for v in suit.data.vertices:
            bone = suit.vertex_groups[max(v.groups, key=lambda g: g.weight).group].name
            if bone.endswith("LowerLeg") and v.co.z < 0.3:
                low.append(segment_distance(v.co, *table[bone]))
        bpy.data.objects.remove(parts["DriverBoots"])
        parts["DriverBoots"] = make_boots(table, sum(low) / max(len(low), 1))
        fused = ["DriverSuit", "DriverBoots"]
    before = {name: tri_count(parts[name]) for name in PARTS}
    global ob_key
    ob_key = who
    mn, mx = bbox([v.co for v in parts["DriverHelmet"].data.vertices])
    shell_center[who] = (mn + mx) / 2
    regions = {}
    if STAGE != "rig":
        for name in PARTS:
            ob = parts[name]
            original = None
            if who == "guy" and name not in ("DriverHelmetOrnaments", "DriverHans"):
                def top_bone(v):
                    return ob.vertex_groups[max(v.groups, key=lambda g: g.weight).group].name
                original = [(v.co.copy(), top_bone(v)) for v in ob.data.vertices]
            soft = not (who == "guy" and name in ("DriverSuit", "DriverHans", "DriverHead"))
            if name == "DriverSuit" and name in fused:
                # As peças soltas do macacão viram uma superfície só, sem degraus nas juntas
                fuse(ob)
            if name == "DriverBoots" and name in fused:
                original = None
            # As costuras do UV cortam faces (mais triângulos): repete com um alvo menor até a
            # peça, já com o UV, fechar no orçamento.
            source = ob.data.copy()
            target = BUDGET[name]
            for attempt in range(5):
                if attempt:
                    ob.data = source.copy()
                keep = None
                if name == "DriverSuit" and name in fused:
                    keep = [table[sd + b][0] for sd, _ in SIDES for b in ("UpperArm", "LowerArm", "UpperLeg", "LowerLeg")]
                remesh(ob, target, soft, keep)
                if name == "DriverSuit" and name in fused:
                    smooth_weights(ob, 3)
                if original and (soft or name in fused):
                    inflate(ob, original, table)
                if STAGE == "mesh":
                    break
                got = unwrap_part(ob, name, table)
                n = tri_count(ob)
                if BUDGET[name] * 0.985 <= n <= BUDGET[name] * 1.005:
                    break
                target = max(int(target * BUDGET[name] / n), 16)
            if STAGE != "mesh":
                regions.update(got)
            if who == "guy" and name == "DriverHans":
                store_hans(ob, table)
    if STAGE != "rig":
        for name in ("DriverSuit", "DriverGloves"):
            elbow_blend(parts[name], table)
        if who == "guy":
            tuck_sleeves(parts["DriverSuit"])
        for name in PARTS:
            bake_cavity(parts[name])
    if regions:
        log("  regiões do UV:", ", ".join("%s %d" % (r, regions.get(r, 0)) for r in CHARTS if r in regions))
        LAYOUT[who] = uv_triangles(parts)
    total = 0
    for name in PARTS:
        total += tri_count(parts[name])
        log("  %-22s %5d -> %5d tri, %5d vértices" % (name, before[name], tri_count(parts[name]), len(parts[name].data.vertices)))
    log("  total", total, "triângulos")
    for bone in BONES:
        h, t = table[bone]
        if not bone.startswith("Right"):
            log("  osso %-14s (%.3f %.3f %.3f) -> (%.3f %.3f %.3f)" % (bone, *h, *t))
    rig = make_rig(table)
    for name, ob in parts.items():
        if ob:
            tint(ob, PART_TINT[name])
            bind(ob, rig)
    if RENDERS:
        sticks = stick_figure(table, "sticks")
        meshes = [o for o in parts.values() if o]
        render_views(who + "_rig", meshes + [sticks], xray=True)
        bpy.data.objects.remove(sticks)
        render_views(who + "_parts", meshes)
        test_pose(Poser(rig))
        render_views(who + "_pose", meshes, views=("frente", "34", "lado", "34costas"))
        Poser(rig).apply()
        check = arg_value("--checker")
        if check and STAGE not in ("rig", "mesh"):
            mat = checker_material(check)
            for ob in meshes:
                ob.data.materials.clear()
                ob.data.materials.append(mat)
            render_views(who + "_uv", meshes, views=("frente", "34", "lado", "costas", "34costas", "cima"), color="TEXTURE")
    if STAGE == "all":
        export_all(who, parts, rig)
    return parts, table, rig


def main():
    collect_girl_hands()
    for who in ("guy", "girl"):
        if arg_value("--only") in (None, who):
            build(who)
            if RENDERS:
                bpy.ops.wm.save_as_mainfile(filepath=os.path.join(RENDERS, who + "_stage.blend"))
    if LAYOUT:
        out = os.path.join(OUT_ROOT, "tools", "data", "driver_uv_layout.json")
        with open(out, "w", encoding="utf-8") as f:
            json.dump({"charts": CHARTS, "pad": UV_PAD, "models": LAYOUT}, f, separators=(",", ":"))
        log("layout do UV:", os.path.relpath(out, OUT_ROOT))


if __name__ == "__main__":
    main()
