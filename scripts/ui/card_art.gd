extends RefCounted
## Arte dos cards de jogador (ícones e banners). Vem das sprite sheets geradas por
## tools/build_icons.py (IconAtlas: folhas "perfil_icones" e "perfil_banners"); sem a folha ou sem o
## id nela, o desenho em código abaixo. Os ids são os campos "art" dos itens dos tipos "icon" e
## "banner" do ShopCatalog.
##
## * icon(ci, art, rect, alpha): o desenho centrado no retângulo.
## * banner(ci, art, rect, alpha, t): o fundo preenchendo o retângulo (recortado nele); `t` (s)
##   anima de leve os banners que se mexem.
##
## Sem class_name: quem usa carrega com preload.

const DEFAULT_ICON := "helmet"
const DEFAULT_BANNER := "grid"
const IconAtlas := preload("res://scripts/ui/icon_atlas.gd")


# ---------------------------------------------------------------------------
# Ícones
# ---------------------------------------------------------------------------
static func icon(ci: CanvasItem, art: String, rect: Rect2, alpha := 1.0) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	if IconAtlas.draw_fit(ci, "perfil_icones", art, rect, Color(1, 1, 1, alpha)):
		return
	var c := rect.get_center()
	var r := minf(rect.size.x, rect.size.y) * 0.5 * 0.82
	match art:
		"star":
			ci.draw_colored_polygon(_star(c, r, r * 0.44, 5, -PI / 2.0), Color("ffd84d", alpha))
			ci.draw_colored_polygon(_star(c + Vector2(0, r * 0.04), r * 0.5, r * 0.22, 5, -PI / 2.0), Color("fff6c9", alpha))
		"bolt":
			ci.draw_colored_polygon(_pts(c, r, [[0.25, -1.0], [-0.6, 0.12], [-0.05, 0.12], [-0.3, 1.0], [0.62, -0.25], [0.08, -0.25]]),
				Color("38f2ff", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[0.12, -0.62], [-0.3, 0.02], [0.02, 0.02], [0.0, 0.2], [0.3, -0.16], [0.04, -0.16]]),
				Color("d9fbff", alpha))
		"moon":
			ci.draw_circle(c, r * 0.92, Color("ffe9a8", alpha))
			ci.draw_circle(c + Vector2(r * 0.42, -r * 0.2), r * 0.78, _bg(alpha))
			ci.draw_colored_polygon(_star(c + Vector2(r * 0.45, -r * 0.35), r * 0.26, r * 0.11, 4, 0.0), Color("ffffff", alpha))
		"cat":
			var fur := Color("ff9ecf", alpha)
			ci.draw_colored_polygon(_pts(c, r, [[-0.88, -0.2], [-0.72, -1.0], [-0.2, -0.55]]), fur)
			ci.draw_colored_polygon(_pts(c, r, [[0.88, -0.2], [0.72, -1.0], [0.2, -0.55]]), fur)
			ci.draw_circle(c + Vector2(0, r * 0.12), r * 0.8, fur)
			for sx: float in [-1.0, 1.0]:
				ci.draw_circle(c + Vector2(sx * r * 0.32, 0.0), r * 0.13, Color("2a1030", alpha))
				ci.draw_line(c + Vector2(sx * r * 0.3, r * 0.34), c + Vector2(sx * r * 0.95, r * 0.24), Color("2a1030", alpha * 0.8), maxf(r * 0.05, 1.0))
				ci.draw_line(c + Vector2(sx * r * 0.3, r * 0.42), c + Vector2(sx * r * 0.95, r * 0.5), Color("2a1030", alpha * 0.8), maxf(r * 0.05, 1.0))
			ci.draw_colored_polygon(_pts(c, r, [[-0.1, 0.24], [0.1, 0.24], [0.0, 0.36]]), Color("ff4f9a", alpha))
		"sakura":
			for k in 5:
				var a := -PI / 2.0 + TAU * k / 5.0
				var p := c + Vector2(cos(a), sin(a)) * r * 0.5
				ci.draw_circle(p, r * 0.42, Color("ffb7d5", alpha))
			for k in 5:
				var a := -PI / 2.0 + TAU * k / 5.0
				ci.draw_line(c, c + Vector2(cos(a), sin(a)) * r * 0.42, Color("ff4f9a", alpha), maxf(r * 0.06, 1.0))
			ci.draw_circle(c, r * 0.16, Color("ffe066", alpha))
		"comet":
			ci.draw_colored_polygon(_pts(c, r, [[0.2, -0.05], [-1.0, 0.95], [-0.2, 0.5]]), Color("7df9ff", alpha * 0.55))
			ci.draw_colored_polygon(_pts(c, r, [[0.45, 0.2], [-1.0, 0.95], [-0.05, 0.62]]), Color("b14dff", alpha * 0.6))
			ci.draw_circle(c + Vector2(r * 0.32, -r * 0.3), r * 0.46, Color("f0f8ff", alpha))
			ci.draw_circle(c + Vector2(r * 0.4, -r * 0.38), r * 0.2, Color("7df9ff", alpha))
		"ghost":
			var body := Color("e8f0ff", alpha)
			ci.draw_circle(c + Vector2(0, -r * 0.2), r * 0.68, body)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.68, -r * 0.2), Vector2(r * 1.36, r * 0.85)), body)
			for k in 3:
				ci.draw_circle(c + Vector2((k - 1) * r * 0.455, r * 0.66), r * 0.228, body)
			for sx: float in [-1.0, 1.0]:
				ci.draw_circle(c + Vector2(sx * r * 0.26, -r * 0.22), r * 0.14, Color("3a2a6b", alpha))
			ci.draw_circle(c + Vector2(0, r * 0.14), r * 0.11, Color("3a2a6b", alpha))
		"gem":
			var top := _pts(c, r, [[-0.55, -0.7], [0.55, -0.7], [0.95, -0.2], [-0.95, -0.2]])
			ci.draw_colored_polygon(top, Color("9ff0ff", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[-0.95, -0.2], [0.95, -0.2], [0.0, 0.95]]), Color("38c8ff", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[-0.3, -0.2], [0.3, -0.2], [0.0, 0.95]]), Color("d9fbff", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[-0.2, -0.7], [0.2, -0.7], [0.3, -0.2], [-0.3, -0.2]]), Color("ffffff", alpha))
			ci.draw_polyline(_pts(c, r, [[-0.55, -0.7], [0.55, -0.7], [0.95, -0.2], [0.0, 0.95], [-0.95, -0.2], [-0.55, -0.7]]),
				Color("ffffff", alpha * 0.8), maxf(r * 0.05, 1.0))
		"tyre":
			ci.draw_circle(c, r * 0.95, Color("15161b", alpha))
			ci.draw_arc(c, r * 0.8, 0, TAU, 40, Color("ffcc00", alpha), maxf(r * 0.09, 1.5))
			ci.draw_circle(c, r * 0.5, Color("8a93a3", alpha))
			for k in 5:
				var a := TAU * k / 5.0
				ci.draw_line(c, c + Vector2(cos(a), sin(a)) * r * 0.48, Color("2b2d33", alpha), maxf(r * 0.1, 1.5))
			ci.draw_circle(c, r * 0.14, Color("e8ecf2", alpha))
		"flag":
			var pole := Color("e8ecf2", alpha)
			ci.draw_line(c + Vector2(-r * 0.75, -r * 0.9), c + Vector2(-r * 0.75, r * 0.95), pole, maxf(r * 0.1, 1.5))
			var o := c + Vector2(-r * 0.7, -r * 0.82)
			var cell := r * 0.37
			for iy in 3:
				for ix in 4:
					ci.draw_rect(Rect2(o + Vector2(ix * cell, iy * cell), Vector2(cell, cell)),
						Color("f5f5f5" if (ix + iy) % 2 == 0 else "15161b", alpha))
		"wrench":
			var steel := Color("c9d2e0", alpha)
			ci.draw_line(c + Vector2(-r * 0.55, r * 0.55), c + Vector2(r * 0.35, -r * 0.35), steel, maxf(r * 0.3, 2.0))
			ci.draw_circle(c + Vector2(r * 0.48, -r * 0.48), r * 0.42, steel)
			ci.draw_colored_polygon(_pts(c, r, [[0.42, -0.72], [0.95, -1.0], [0.72, -0.42]]), _bg(alpha))
			ci.draw_circle(c + Vector2(-r * 0.6, r * 0.6), r * 0.26, steel)
			ci.draw_circle(c + Vector2(-r * 0.6, r * 0.6), r * 0.1, _bg(alpha))
		"flame":
			ci.draw_colored_polygon(_pts(c, r, [[0.0, -1.0], [0.3, -0.45], [0.75, -0.25], [0.7, 0.45], [0.35, 0.9], [-0.35, 0.9],
				[-0.72, 0.45], [-0.6, -0.1], [-0.3, -0.3]]), Color("ff4d2d", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[0.05, -0.35], [0.4, 0.2], [0.3, 0.72], [-0.25, 0.72], [-0.4, 0.3], [-0.1, 0.05]]),
				Color("ffb000", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[0.05, 0.2], [0.2, 0.5], [0.05, 0.75], [-0.15, 0.5]]), Color("fff3b0", alpha))
		"trophy":
			var gold := Color("ffcc33", alpha)
			ci.draw_colored_polygon(_pts(c, r, [[-0.55, -0.85], [0.55, -0.85], [0.42, 0.0], [0.12, 0.3], [-0.12, 0.3], [-0.42, 0.0]]), gold)
			ci.draw_arc(c + Vector2(-r * 0.55, -r * 0.45), r * 0.3, PI * 0.5, PI * 1.5, 12, gold, maxf(r * 0.1, 1.5))
			ci.draw_arc(c + Vector2(r * 0.55, -r * 0.45), r * 0.3, -PI * 0.5, PI * 0.5, 12, gold, maxf(r * 0.1, 1.5))
			ci.draw_rect(Rect2(c + Vector2(-r * 0.1, r * 0.3), Vector2(r * 0.2, r * 0.3)), gold)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.45, r * 0.6), Vector2(r * 0.9, r * 0.25)), Color("b8860b", alpha))
			ci.draw_colored_polygon(_star(c + Vector2(0, -r * 0.4), r * 0.26, r * 0.11, 5, -PI / 2.0), Color("fff6c9", alpha))
		"skull":
			var bone := Color("f1ece0", alpha)
			ci.draw_circle(c + Vector2(0, -r * 0.18), r * 0.74, bone)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.42, r * 0.2), Vector2(r * 0.84, r * 0.6)), bone)
			for sx: float in [-1.0, 1.0]:
				ci.draw_circle(c + Vector2(sx * r * 0.3, -r * 0.16), r * 0.2, Color("1a1014", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[0.0, 0.05], [0.1, 0.3], [-0.1, 0.3]]), Color("1a1014", alpha))
			for k in 3:
				var x := (k - 1) * r * 0.24
				ci.draw_line(c + Vector2(x, r * 0.5), c + Vector2(x, r * 0.8), Color("1a1014", alpha), maxf(r * 0.06, 1.0))
		"crown":
			var gold := Color("ffcc33", alpha)
			ci.draw_colored_polygon(_pts(c, r, [[-0.9, 0.55], [-0.9, -0.45], [-0.45, 0.05], [0.0, -0.8], [0.45, 0.05], [0.9, -0.45], [0.9, 0.55]]), gold)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.9, r * 0.4), Vector2(r * 1.8, r * 0.3)), Color("b8860b", alpha))
			for p: Array in [[-0.9, -0.45, "ff3b5c"], [0.0, -0.8, "38f2ff"], [0.9, -0.45, "ff3b5c"]]:
				ci.draw_circle(c + Vector2(float(p[0]), float(p[1])) * r, r * 0.13, Color(str(p[2]), alpha))
			ci.draw_circle(c + Vector2(0, r * 0.55), r * 0.1, Color("ff3b5c", alpha))
		"dragon_eye":
			var lid := PackedVector2Array()
			for k in 25:
				var a := PI * k / 24.0
				lid.append(c + Vector2(-cos(a) * r, -sin(a) * r * 0.62))
			for k in 25:
				var a := PI * k / 24.0
				lid.append(c + Vector2(cos(a) * r, sin(a) * r * 0.62))
			ci.draw_colored_polygon(lid, Color("ff7a00", alpha))
			ci.draw_circle(c, r * 0.56, Color("ffcf33", alpha))
			ci.draw_colored_polygon(_pts(c, r, [[0.0, -0.58], [0.14, 0.0], [0.0, 0.58], [-0.14, 0.0]]), Color("160a04", alpha))
			ci.draw_circle(c + Vector2(-r * 0.22, -r * 0.2), r * 0.09, Color("ffffff", alpha * 0.9))
			ci.draw_polyline(lid + PackedVector2Array([lid[0]]), Color("8b0000", alpha), maxf(r * 0.08, 1.5))
		_:
			# Capacete (o ícone que vem com a conta)
			var shell := Color("ffd21f", alpha)
			ci.draw_circle(c + Vector2(0, -r * 0.05), r * 0.86, shell)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.86, -r * 0.05), Vector2(r * 1.72, r * 0.55)), shell)
			ci.draw_colored_polygon(_pts(c, r, [[-0.05, -0.3], [0.95, -0.3], [0.95, 0.18], [0.05, 0.18]]), Color("12202e", alpha))
			ci.draw_line(c + Vector2(r * 0.1, -r * 0.2), c + Vector2(r * 0.6, -r * 0.2), Color("7df9ff", alpha * 0.8), maxf(r * 0.06, 1.0))
			ci.draw_rect(Rect2(c + Vector2(-r * 0.86, r * 0.5), Vector2(r * 1.72, r * 0.2)), Color("d81e2c", alpha))


# ---------------------------------------------------------------------------
# Banners
# ---------------------------------------------------------------------------
static func banner(ci: CanvasItem, art: String, rect: Rect2, alpha := 1.0, t := 0.0, mirror := false) -> void:
	# (controle ainda sem tamanho: nada a desenhar)
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	if mirror:
		# Versão espelhada (o card com o ícone à direita): a arte vira de lado em torno do meio do retângulo,
		# e o lado com mais detalhe vai para a esquerda, longe do texto. Vale para as imagens e para os
		# banners desenhados aqui.
		ci.draw_set_transform(Vector2(rect.position.x * 2.0 + rect.size.x, 0.0), 0.0, Vector2(-1.0, 1.0))
		banner(ci, art, rect, alpha, t, false)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	# Imagem: os que "se mexem" passeiam devagar pela largura da arte
	var pan := 0.5 + 0.5 * sin(t * 0.22) if animated(art) else 0.5
	if IconAtlas.draw_cover(ci, "perfil_banners", art, rect, Color(1, 1, 1, alpha), pan):
		return
	var w := rect.size.x
	var h := rect.size.y
	var o := rect.position
	match art:
		"stripes":
			_grad(ci, rect, Color("1a1446", alpha), Color("3a0ca3", alpha))
			var k := 0
			var x := -h
			while x < w:
				_poly(ci, rect, [o + Vector2(x, h), o + Vector2(x + h, 0), o + Vector2(x + h + h * 0.45, 0), o + Vector2(x + h * 0.45, h)],
					Color("ff3dd8" if k % 2 == 0 else "05d9e8", alpha * 0.55))
				x += h * 1.1
				k += 1
		"waves":
			_grad(ci, rect, Color("062a4a", alpha), Color("0b6fa8", alpha))
			for k in 3:
				var pts := PackedVector2Array([o + Vector2(0, h)])
				var steps := 24
				for s in steps + 1:
					var fx := float(s) / steps
					pts.append(o + Vector2(fx * w, h * (0.42 + k * 0.2) + sin(fx * TAU * 2.0 + k * 1.3 + t * 0.8) * h * 0.1))
				pts.append(o + Vector2(w, h))
				_poly(ci, rect, pts, Color(["5ff3ff", "1ec8ff", "0a4f8a"][k], alpha * (0.5 + k * 0.15)))
		"city":
			_grad(ci, rect, Color("1a0b3a", alpha), Color("ff2a6d", alpha * 0.9), true)
			var rng := RandomNumberGenerator.new()
			rng.seed = 77
			var x := 0.0
			while x < w:
				var bw := h * rng.randf_range(0.18, 0.4)
				var bh := h * rng.randf_range(0.3, 0.8)
				_rect(ci, rect, Rect2(o + Vector2(x, h - bh), Vector2(bw - 2.0, bh)), Color("0d0620", alpha))
				for iy in int(bh / (h * 0.12)):
					if rng.randf() < 0.7:
						_rect(ci, rect, Rect2(o + Vector2(x + bw * 0.25, h - bh + iy * h * 0.12 + h * 0.04), Vector2(bw * 0.4, h * 0.035)),
							Color("05d9e8" if rng.randf() < 0.5 else "ffd84d", alpha * 0.85))
				x += bw
		"stars":
			_grad(ci, rect, Color("05061a", alpha), Color("1d2b64", alpha), true)
			var rng := RandomNumberGenerator.new()
			rng.seed = 41
			for k in int(clampf(w / 9.0, 12, 60)):
				var p := o + Vector2(rng.randf() * w, rng.randf() * h)
				var tw := 0.6 + 0.4 * sin(t * 2.0 + k * 1.7)
				ci.draw_circle(p, rng.randf_range(0.6, 1.6), Color("ffffff", alpha * tw))
			ci.draw_colored_polygon(_star(o + Vector2(w * 0.82, h * 0.3), h * 0.16, h * 0.06, 4, 0.0), Color("fff6c9", alpha))
		"sakura":
			_grad(ci, rect, Color("ffd6e8", alpha), Color("ff8fc7", alpha))
			var rng := RandomNumberGenerator.new()
			rng.seed = 9
			for k in int(clampf(w / 16.0, 8, 30)):
				var p := Vector2(rng.randf() * w, fposmod(rng.randf() * h + t * 6.0 * rng.randf_range(0.5, 1.2), h))
				var a := rng.randf() * TAU
				var s := h * rng.randf_range(0.05, 0.1)
				if p.x > s * 2 and p.x < w - s * 2 and p.y > s * 2 and p.y < h - s * 2:
					ci.draw_colored_polygon(PackedVector2Array([o + p + Vector2(cos(a), sin(a)) * s * 1.6, o + p + Vector2(cos(a + 1.7), sin(a + 1.7)) * s,
						o + p - Vector2(cos(a), sin(a)) * s * 1.6, o + p + Vector2(cos(a - 1.7), sin(a - 1.7)) * s]), Color("ffffff", alpha * 0.85))
		"aurora":
			_grad(ci, rect, Color("03101f", alpha), Color("0b2a4a", alpha), true)
			for k in 4:
				var pts := PackedVector2Array()
				var steps := 28
				for s in steps + 1:
					var fx := float(s) / steps
					pts.append(o + Vector2(fx * w, h * (0.18 + k * 0.1) + sin(fx * TAU * 1.5 + k * 0.9 + t * 0.6) * h * 0.16))
				for s in range(steps, -1, -1):
					var fx := float(s) / steps
					pts.append(o + Vector2(fx * w, h * (0.62 + k * 0.1) + sin(fx * TAU * 1.2 + k * 1.4 + t * 0.4) * h * 0.14))
				_poly(ci, rect, pts, Color(["3dffb5", "38f2ff", "b14dff", "ff3dd8"][k], alpha * 0.26))
		"checker":
			var cell := h / 4.0
			var cols := int(ceil(w / cell))
			for ix in cols:
				for iy in 4:
					_rect(ci, rect, Rect2(o + Vector2(ix * cell, iy * cell), Vector2(cell, cell)),
						Color("e8ecf2" if (ix + iy) % 2 == 0 else "15161b", alpha))
			_grad(ci, rect, Color("15161b", alpha * 0.2), Color("15161b", alpha * 0.9))
		"speed":
			_grad(ci, rect, Color("2b0a0a", alpha), Color("c1121f", alpha))
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			for k in 14:
				var y := rng.randf() * h
				var x := fposmod(rng.randf() * w + t * 60.0 * rng.randf_range(0.5, 1.5), w)
				var len := w * rng.randf_range(0.12, 0.4)
				_rect(ci, rect, Rect2(o + Vector2(x, y), Vector2(len, maxf(h * 0.03, 1.0))), Color("ffd166", alpha * rng.randf_range(0.3, 0.8)))
		"carbon":
			ci.draw_rect(rect, Color("121317", alpha))
			var cell := maxf(h / 6.0, 3.0)
			var cols := int(ceil(w / cell))
			for ix in cols:
				for iy in 6:
					if (ix + iy) % 2 == 0:
						_rect(ci, rect, Rect2(o + Vector2(ix * cell, iy * cell), Vector2(cell, cell)), Color("2a2c33", alpha))
			_poly(ci, rect, [o + Vector2(w * 0.55, 0), o + Vector2(w * 0.7, 0), o + Vector2(w * 0.5, h), o + Vector2(w * 0.35, h)], Color("ffffff", alpha * 0.06))
		"sunset":
			_grad(ci, rect, Color("ffb000", alpha), Color("ff2a6d", alpha), true)
			var sun := o + Vector2(w * 0.72, h * 0.78)
			var sr := h * 0.55
			var disc := PackedVector2Array()
			for k in 33:
				var a := PI + PI * k / 32.0
				disc.append(sun + Vector2(cos(a), sin(a)) * sr)
			_poly(ci, rect, disc, Color("fff3b0", alpha))
			for k in 3:
				_rect(ci, rect, Rect2(Vector2(sun.x - sr, o.y + h * (0.42 + k * 0.13)), Vector2(sr * 2.0, h * 0.04)), Color("ff2a6d", alpha * 0.9))
			_rect(ci, rect, Rect2(o + Vector2(0, h * 0.78), Vector2(w, h * 0.22)), Color("3a0ca3", alpha))
		"scales":
			_grad(ci, rect, Color("3d0a0a", alpha), Color("8b0000", alpha))
			var sr := h / 3.2
			var rows := int(ceil(h / (sr * 0.8))) + 1
			for iy in rows:
				var cols := int(ceil(w / (sr * 2.0))) + 1
				for ix in cols:
					var p := o + Vector2(ix * sr * 2.0 + (sr if iy % 2 == 1 else 0.0), iy * sr * 0.8)
					if p.x - sr >= o.x and p.x + sr <= o.x + w and p.y + sr <= o.y + h and p.y >= o.y:
						ci.draw_arc(p, sr, 0.0, PI, 14, Color("ffb000", alpha * 0.55), maxf(sr * 0.1, 1.0))
		"flames":
			_grad(ci, rect, Color("1a0500", alpha), Color("7a1023", alpha), true)
			for k in 2:
				var pts := PackedVector2Array([o + Vector2(0, h)])
				var steps := 26
				for s in steps + 1:
					var fx := float(s) / steps
					var peak := absf(sin(fx * TAU * (2.5 + k) + k * 1.1 + t * 1.5))
					pts.append(o + Vector2(fx * w, h * (0.95 - (0.6 - k * 0.22) * peak)))
				pts.append(o + Vector2(w, h))
				_poly(ci, rect, pts, Color("ff4d2d" if k == 0 else "ffb000", alpha * 0.9))
		"magma":
			ci.draw_rect(rect, Color("140402", alpha))
			var rng := RandomNumberGenerator.new()
			rng.seed = 23
			var glow := 0.75 + 0.25 * sin(t * 1.4)
			var x := 0.0
			var prev := Vector2(0, h * 0.5)
			while x < w:
				x += h * rng.randf_range(0.25, 0.6)
				var p := Vector2(minf(x, w), h * rng.randf_range(0.15, 0.85))
				_seg(ci, rect, o + prev, o + p, Color("ff3300", alpha * 0.5 * glow), maxf(h * 0.16, 2.0))
				_seg(ci, rect, o + prev, o + p, Color("ffb000", alpha * glow), maxf(h * 0.06, 1.0))
				# Racha para cima ou para baixo
				var q := Vector2(p.x - h * 0.1, h * (0.02 if rng.randf() < 0.5 else 0.98))
				_seg(ci, rect, o + p, o + q, Color("ff6a00", alpha * 0.8 * glow), maxf(h * 0.04, 1.0))
				prev = p
		_:
			# Grade neon (o banner que vem com a conta)
			_grad(ci, rect, Color("0b0b24", alpha), Color("241b5e", alpha), true)
			var horizon := h * 0.45
			for k in 6:
				var y := horizon + (h - horizon) * pow(float(k + 1) / 6.0, 1.8)
				_rect(ci, rect, Rect2(o + Vector2(0, y), Vector2(w, 1.0)), Color("ff2a6d", alpha * 0.7))
			var lines := int(clampf(w / 26.0, 6, 26))
			for k in lines + 1:
				var fx := float(k) / lines
				_seg(ci, rect, o + Vector2(w * 0.5 + (fx - 0.5) * w * 0.35, horizon), o + Vector2(w * 0.5 + (fx - 0.5) * w * 2.2, h),
					Color("05d9e8", alpha * 0.55), 1.0)
			_rect(ci, rect, Rect2(o + Vector2(0, horizon - 1.0), Vector2(w, 2.0)), Color("ff2a6d", alpha))


## Banner que se mexe (o card redesenha a cada quadro só para esses).
static func animated(art: String) -> bool:
	return art in ["waves", "stars", "sakura", "aurora", "speed", "flames", "magma"]


# ---------------------------------------------------------------------------
static func _bg(alpha: float) -> Color:
	return Color(Retro.c("bg"), alpha)


static func _pts(c: Vector2, r: float, list: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in list:
		out.append(c + Vector2(float(p[0]), float(p[1])) * r)
	return out


static func _star(c: Vector2, outer: float, inner: float, points: int, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in points * 2:
		var a := rot + PI * k / points
		out.append(c + Vector2(cos(a), sin(a)) * (outer if k % 2 == 0 else inner))
	return out


## Degradê de duas cores (horizontal; `vertical` de cima para baixo).
static func _grad(ci: CanvasItem, rect: Rect2, a: Color, b: Color, vertical := false) -> void:
	var p := PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0), rect.end, rect.position + Vector2(0, rect.size.y)])
	var cols := PackedColorArray([a, a, b, b]) if vertical else PackedColorArray([a, b, b, a])
	ci.draw_polygon(p, cols)


## Polígono recortado no retângulo.
static func _poly(ci: CanvasItem, rect: Rect2, pts: Variant, color: Color) -> void:
	var clip := PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0), rect.end, rect.position + Vector2(0, rect.size.y)])
	for piece: PackedVector2Array in Geometry2D.intersect_polygons(PackedVector2Array(pts), clip):
		if piece.size() >= 3 and not Geometry2D.triangulate_polygon(piece).is_empty():
			ci.draw_colored_polygon(piece, color)


static func _rect(ci: CanvasItem, rect: Rect2, r: Rect2, color: Color) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	var cut := r.intersection(rect)
	if cut.size.x > 0.0 and cut.size.y > 0.0:
		ci.draw_rect(cut, color)


## Segmento recortado no retângulo (Liang–Barsky).
static func _seg(ci: CanvasItem, rect: Rect2, a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for side in 4:
		var p := [-d.x, d.x, -d.y, d.y][side] as float
		var q := [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y][side] as float
		if is_zero_approx(p):
			if q < 0.0:
				return
			continue
		var r := q / p
		if p < 0.0:
			t0 = maxf(t0, r)
		else:
			t1 = minf(t1, r)
	if t0 < t1:
		ci.draw_line(a + d * t0, a + d * t1, color, width)
