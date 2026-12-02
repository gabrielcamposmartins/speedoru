class_name RoyalWorld
extends RefCounted
## O mundo em volta do Circuito Vale Real (pista medieval), lido de TrackLayout.world (gerado por
## tools/build_vale_real.py, em coordenadas do Godot): o rio que vem da cachoeira, passa sob a Ponte da
## Cascata e deságua no lago; o morro do castelo e o platô da cachoeira; e o s de cada lugar da volta
## (ponte, portão, túnel, vila, relógio, estátuas, moinho) e de cada trecho (spans, pelo nome).
##
## Também molda o terreno (TrackTerrain chama shape_terrain em cada nó da grade): os morros sobem até
## a altura pedida (nunca em cima da pista) e a água cava a calha do rio e do lago — fundo abaixo do
## nível, margens que sobem com a distância (a ponte passa por cima do barranco).

## Margem (m) da caixa em volta da água em que o terreno é conferido.
const WATER_REACH := 70.0
## Inclinação máxima da margem (m de altura por m de distância da água).
const BANK_SLOPE := 0.75
## Atrás do poço da cachoeira o paredão de rocha é uma malha (RoyalRiver): o terreno fica no leito
## até FALL_LEDGE m da água (debaixo do pé do paredão) e daí sobe livre (o paredão cobre a rampa).
const FALL_LEDGE := 4.0
## Quanto cada lugar ocupa além da barreira (m): o terreno fica plano e sem árvores até lá.
const VILLAGE_DEPTH := 30.0
const TUNNEL_DEPTH := 30.0
const GATE_DEPTH := 30.0
const STATUE_DEPTH := 12.0
const BED_MIN := 0.7
const BED_MAX := 2.6

static var _cache := {}

var data := {}
var water_level := 0.0
var river := PackedVector2Array()
var river_half := 8.0
var pool_center := Vector2.ZERO
var pool_radius := 20.0
## Sentido de onde a água vem (do poço para o paredão da cachoeira), no plano XZ.
var upstream := Vector2.RIGHT
var lake_center := Vector2.ZERO
var lake_rx := 60.0
var lake_rz := 45.0
var lake_rot := 0.0
## Morros: [centro (XZ), raio do topo plano, raio do pé, altura].
var stamps: Array = []
var castle_center := Vector2.ZERO
var castle_base := 0.0

var _water_rect := Rect2()


## Dados do mundo da pista (nulo fora da pista medieval).
static func of(track: RaceTrack) -> RoyalWorld:
	if track == null or track.layout == null or not track.layout.medieval or track.layout.world == "":
		return null
	var key := track.layout.world
	if not _cache.has(key):
		var w := RoyalWorld.new()
		_cache[key] = w if w._load(key) else null
	return _cache[key]


func _load(path: String) -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("RoyalWorld: dados inválidos em %s" % path)
		return false
	data = parsed
	water_level = float(data["water_level"])
	river_half = float(data["river"]["half_width"])
	for pt: Array in data["river"]["points"]:
		river.append(Vector2(pt[0], pt[1]))
	pool_center = _v2(data["pool"]["center"])
	pool_radius = float(data["pool"]["radius"])
	upstream = _v2(data["pool"]["upstream"]).normalized()
	lake_center = _v2(data["lake"]["center"])
	lake_rx = float(data["lake"]["rx"])
	lake_rz = float(data["lake"]["rz"])
	lake_rot = float(data["lake"]["rot"])
	for st: Dictionary in data["stamps"]:
		stamps.append([Vector2(st["x"], st["z"]), float(st["r_in"]), float(st["r_out"]), float(st["h"])])
	castle_center = _v2(data["castle"]["center"])
	castle_base = float(data["castle"]["base"])
	var rect := Rect2(pool_center, Vector2.ZERO)
	for pt in river:
		rect = rect.expand(pt)
	var reach := maxf(lake_rx, lake_rz) * 1.2
	rect = rect.expand(lake_center - Vector2(reach, reach)).expand(lake_center + Vector2(reach, reach))
	_water_rect = rect.grow(maxf(WATER_REACH, pool_radius + 10.0))
	return true


static func _v2(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## Trecho [s inicial, s final] de um lugar (bridge, tunnel, village, statues) ou de um trecho pelo nome.
func span(key: String) -> Vector2:
	var v: Variant = data.get(key, null)
	if v == null:
		v = (data["spans"] as Dictionary).get(key, [0.0, 0.0])
	return Vector2(v[0], v[1])


## s de um lugar pontual (gate, clock, mill).
func at(key: String) -> float:
	return float(data.get(key, 0.0))


# ---------------------------------------------------------------------------
# Água
# ---------------------------------------------------------------------------
## Raio (fração dos raios da elipse) da margem do lago no ângulo th: borda ondulada.
static func lake_edge(th: float) -> float:
	return 1.0 + 0.10 * sin(3.0 * th + 0.7) + 0.06 * sin(5.0 * th + 2.1)


## Ponto da margem do lago no ângulo th (em volta do centro), com `scale` (1 = na margem).
func lake_point(th: float, scale := 1.0) -> Vector2:
	var e := lake_edge(th) * scale
	return lake_center + Vector2(cos(th) * lake_rx * e, sin(th) * lake_rz * e).rotated(lake_rot)


## Distância com sinal (m, negativa dentro) até a margem do lago.
func lake_sd(x: float, z: float) -> float:
	var d := (Vector2(x, z) - lake_center).rotated(-lake_rot)
	var u := d.x / lake_rx
	var v := d.y / lake_rz
	return (Vector2(u, v).length() - lake_edge(atan2(v, u))) * minf(lake_rx, lake_rz)


## Distância com sinal até a margem do rio (polilinha com meia-largura).
func river_sd(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for k in river.size() - 1:
		var a := river[k]
		var ab := river[k + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		best = minf(best, p.distance_squared_to(a + ab * t))
	return sqrt(best) - river_half


## Distância com sinal até a água mais próxima (rio, lago ou poço da cachoeira).
func water_sd(x: float, z: float) -> float:
	var d := minf(river_sd(x, z), lake_sd(x, z))
	return minf(d, Vector2(x, z).distance_to(pool_center) - pool_radius)


func near_water(x: float, z: float) -> bool:
	return _water_rect.has_point(Vector2(x, z))


## Se o ponto fica atrás do poço da cachoeira (do lado de onde a água cai).
func behind_fall(x: float, z: float) -> bool:
	var d := Vector2(x, z) - pool_center
	return d.dot(upstream) > pool_radius * 0.35 and d.length() < pool_radius + 150.0


# ---------------------------------------------------------------------------
# Terreno
# ---------------------------------------------------------------------------
## Altura do terreno em (x, z) depois dos morros e da água. h = altura sem eles; f = distância até a
## área ocupada pela pista (TrackTerrain.clearance).
func shape_terrain(x: float, z: float, h: float, f: float) -> float:
	var p := Vector2(x, z)
	for st: Array in stamps:
		var d := p.distance_to(st[0])
		if d >= st[2]:
			continue
		# Topo plano até r_in, encosta até r_out; some perto da pista (nunca cobre o asfalto)
		var w := (1.0 - smoothstep(st[1], st[2], d)) * smoothstep(8.0, 60.0, f)
		h = lerpf(h, maxf(h, st[3]), w)
	if _water_rect.has_point(p):
		var sd := water_sd(x, z)
		if sd < 0.0:
			return water_level - minf(BED_MAX, BED_MIN + (-sd) * 0.35)
		if behind_fall(x, z):
			return water_level - BED_MIN if sd < FALL_LEDGE else h
		h = minf(h, water_level + 0.3 + sd * BANK_SLOPE)
	return h


# ---------------------------------------------------------------------------
# Lugares ao longo da pista
# ---------------------------------------------------------------------------
## Quanto as construções do reino ocupam além da barreira em s, do lado `side` (0 = nada): o
## RaceTrack.structure_extent soma isso (terreno plano, sem morros nem árvores até lá).
static func extent(track: RaceTrack, s: float, _side: int) -> float:
	var w := of(track)
	if w == null:
		return 0.0
	var e := 0.0
	var v := w.span("village")
	if track.in_span(s, v.x - 10.0, v.y + 10.0):
		e = VILLAGE_DEPTH
	var t := w.span("tunnel")
	if track.in_span(s, t.x - 24.0, t.y + 24.0):
		e = maxf(e, TUNNEL_DEPTH)
	var g := w.at("gate")
	if track.in_span(s, g - 26.0, g + 26.0):
		e = maxf(e, GATE_DEPTH)
	var st := w.span("statues")
	if track.in_span(s, st.x - 10.0, st.y + 10.0):
		e = maxf(e, STATUE_DEPTH)
	return e


## Corredor dos pedestres atrás da barreira em s: (0, 0) = o de sempre; (-1, -1) = nenhum (túnel,
## ponte, portão, estátuas, arco); senão (mín, máx) em m além de RaceTrack.outer_distance — na vila, a
## rua entre as barracas e as casas.
static func walk_lane(track: RaceTrack, s: float, _side: int) -> Vector2:
	var w := of(track)
	if w == null:
		return Vector2.ZERO
	var t := w.span("tunnel")
	var b := w.span("bridge")
	var g := w.at("gate")
	var st := w.span("statues")
	if track.in_span(s, t.x - 60.0, t.y + 60.0) or track.in_span(s, b.x - 50.0, b.y + 50.0) or track.in_span(s, g - 50.0, g + 50.0) \
			or track.in_span(s, st.x - 30.0, st.y + 30.0) or track.in_span(s, -40.0, 40.0):
		return Vector2(-1.0, -1.0)
	var v := w.span("village")
	if track.in_span(s, v.x - 30.0, v.y + 30.0):
		return Vector2(5.9, 8.0)
	return Vector2.ZERO


## Lugares em que um poste de lanterna não cabe: a ponte (não há chão além do parapeito), o Portão do
## Castelo e o Arco da Largada (as torres ficam ali) e o túnel.
static func blocks_lamp(track: RaceTrack, s: float) -> bool:
	var w := of(track)
	if w == null:
		return false
	var b := w.span("bridge")
	var g := w.at("gate")
	return track.in_span(s, b.x - 8.0, b.y + 8.0) or track.in_span(s, g - 18.0, g + 18.0) or track.in_span(s, -9.0, 9.0)
