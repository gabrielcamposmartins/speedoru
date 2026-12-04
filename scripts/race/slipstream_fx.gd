class_name SlipstreamFx
extends MeshInstance3D
## Pista visual do vácuo, mostrada só no carro da FRENTE (o que dá o vácuo ao carro seguido pela
## câmera): fitas de ar que contornam a carroceria dele, um pouco para fora da silhueta, e se
## soltam para trás abrindo de leve, com dois vórtices em espiral saindo das pontas da asa
## traseira. Nada corre até o carro de trás: a cauda tem no máximo TAIL metros e encolhe (e some)
## quando o carro de trás chega perto, para nunca encostar no bico dele. Mais forte e com mais
## fitas quanto maior o vácuo.
##
## A malha é feita uma vez, no espaço do carro (frente = +Z); o shader
## (shaders/track/slipstream_wind.gdshader) vira cada fita para a câmera, encolhe a cauda e anima os
## traços. Por quadro só se copia a posição do carro da frente e se atualizam dois uniforms.
## (A versão antiga, SlipstreamFxCore em native/src/fx.rs, refazia a malha a cada quadro até o
## carro de trás; ela continua no código nativo, sem uso.)

const SHADER := preload("res://shaders/track/slipstream_wind.gdshader")
## Filetes da esteira e segmentos de cada fita.
const RIBBONS := 18
const SEGMENTS := 30
## Traseira do carro no eixo Z local (m) e comprimento máximo da cauda atrás dela.
const REAR := -2.5
const TAIL := 4.2
## Comprimento do carro (centro a centro encostados) e a folga que a cauda deixa até o bico do
## carro de trás.
const CAR_LENGTH := 5.2
const TAIL_MARGIN := 0.8
## Envelope da carroceria em volta do eixo da esteira: meia-largura, meia-altura e altura do eixo.
const BODY := Vector2(1.14, 0.62)
const AXIS_Y := 0.52
## Quanto a esteira abre atrás do carro (fração do envelope no fim da cauda) e o giro (rad).
const FLARE := 0.3
const SWIRL := 0.45
## Meia-largura das fitas (m) e a dos vórtices da asa em relação a elas.
const WIDTH := 0.095
const VORTEX_WIDTH := 0.7

## Carro do jogador (usado quando a câmera não segue outro carro).
var car: F1Car
var _mat := ShaderMaterial.new()
var _shown := 0.0
var _source: F1Car
var _tail := 1.0
var _strength_set := -1.0
var _tail_set := -1.0


func _ready() -> void:
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shader = SHADER
	_mat.set_shader_parameter("rear", REAR)
	_mat.set_shader_parameter("width", WIDTH)
	material_override = _mat
	mesh = _build_mesh()
	# As fitas são alargadas no shader: caixa com folga, para não sumirem na borda da tela
	custom_aabb = AABB(Vector3(-1.6, -0.2, REAR - TAIL - 0.5), Vector3(3.2, 2.0, TAIL + 4.5))


func _process(delta: float) -> void:
	var target := car
	var cam := get_viewport().get_camera_3d() as RaceCamera
	if cam and cam.target:
		target = cam.target
	var src: F1Car = null
	if target and is_instance_valid(target):
		src = target.slipstream_source
		if src and not is_instance_valid(src):
			src = null
	if src:
		_source = src
	var want := clampf(target.slipstream, 0.0, 1.0) if src else 0.0
	_shown = move_toward(_shown, want, delta * 3.0)
	if _shown <= 0.01 or _source == null or not is_instance_valid(_source):
		visible = false
		return
	visible = true
	global_transform = _source.global_transform
	# A cauda nunca chega ao bico do carro de trás
	if src:
		var behind := -(target.global_position - src.global_position).dot(src.global_basis.z)
		var room := clampf(behind - CAR_LENGTH - TAIL_MARGIN, 0.0, TAIL) / TAIL
		_tail = lerpf(_tail, room, clampf(delta * 8.0, 0.0, 1.0))
	if absf(_shown - _strength_set) > 0.002:
		_strength_set = _shown
		_mat.set_shader_parameter("strength", _shown)
	if absf(_tail - _tail_set) > 0.002:
		_tail_set = _tail
		_mat.set_shader_parameter("tail", _tail)


## Ponto de uma fita em s = 0..1: nasce na lateral ou em cima da carroceria, corre para trás em
## volta dela e, depois da asa, solta-se abrindo de leve, com um giro e uma ondulação suaves.
static func ribbon_point(angle: float, z0: float, tail: float, wave: float, s: float) -> Vector3:
	var z := lerpf(z0, REAR - tail, s)
	var on_body := clampf((z0 - z) / maxf(z0 - REAR, 0.01), 0.0, 1.0)
	var wake := clampf((REAR - z) / maxf(tail, 0.01), 0.0, 1.0)
	var radius := 0.86 + 0.14 * smoothstep(0.0, 1.0, on_body) + FLARE * wake + 0.045 * sin(wake * TAU * 1.3 + wave) * wake
	var turn := signf(cos(angle)) if absf(cos(angle)) > 0.05 else 1.0
	var a := angle + turn * SWIRL * wake
	return Vector3(BODY.x * cos(a) * radius, maxf(AXIS_Y + BODY.y * sin(a) * radius, 0.08), z)


## Ponto de um vórtice da ponta da asa (lado -1 ou +1) em s = 0..1: um rastro fino que sai da
## ponta da asa traseira e se torce uma vez enquanto abre (com mais voltas, visto de trás, virava
## um anel em volta da roda).
static func vortex_point(side: float, s: float) -> Vector3:
	var z := lerpf(REAR + 0.2, REAR - TAIL * 0.92, s)
	var centre := Vector3(side * lerpf(0.8, 0.92, s), lerpf(0.97, 1.08, s), z)
	var r := lerpf(0.02, 0.16, s)
	var a := side * (0.6 + s * TAU * 1.1)
	return centre + Vector3(cos(a) * r, sin(a) * r, 0.0)


func _build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	# Ordem em que os filetes aparecem com o vácuo crescendo: espalhada pelos dois lados
	var order := range(RIBBONS)
	for k in RIBBONS:
		var j := rng.randi_range(k, RIBBONS - 1)
		var swap: int = order[k]
		order[k] = order[j]
		order[j] = swap
	for k in RIBBONS:
		# Em volta do carro: das laterais (pouco acima do chão) passando por cima
		var angle := lerpf(-0.3, PI + 0.3, (k + rng.randf_range(0.2, 0.8)) / RIBBONS)
		var z0 := rng.randf_range(-1.2, 0.9)
		var tail := TAIL * rng.randf_range(0.7, 1.0)
		var wave := rng.randf_range(0.0, TAU)
		var entry := (float(order[k]) + 0.5) / RIBBONS
		var points := PackedVector3Array()
		for i in SEGMENTS + 1:
			points.append(ribbon_point(angle, z0, tail, wave, float(i) / SEGMENTS))
		_add_ribbon(verts, normals, uvs, colors, indices, points, Color(entry, 0.0, 1.0, rng.randf()))
	for side: float in [-1.0, 1.0]:
		var points := PackedVector3Array()
		var steps := SEGMENTS * 2
		for i in steps + 1:
			points.append(vortex_point(side, float(i) / steps))
		_add_ribbon(verts, normals, uvs, colors, indices, points, Color(0.0, 1.0, VORTEX_WIDTH, 0.25 + 0.5 * (side * 0.5 + 0.5)))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Uma fita: dois vértices por ponto, no mesmo lugar (o shader os afasta para os lados, virados
## para a câmera). NORMAL leva a direção da fita; UV = (posição ao longo, lado); COLOR = (ordem de
## entrada, tipo: 0 filete / 1 vórtice, largura, fase dos traços).
static func _add_ribbon(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray,
		indices: PackedInt32Array, points: PackedVector3Array, data: Color) -> void:
	var first := verts.size()
	var last := points.size() - 1
	for i in points.size():
		var tangent := (points[mini(i + 1, last)] - points[maxi(i - 1, 0)]).normalized()
		for side in 2:
			verts.append(points[i])
			normals.append(tangent)
			uvs.append(Vector2(float(i) / last, float(side)))
			colors.append(data)
	for i in last:
		var a := first + i * 2
		indices.append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))
