class_name ManagerUI
extends RefCounted
## Utilitários das telas do Modo Treinador (Etapa 9B). Só montam elementos com o tema/componentes centrais do Agente 7
## (UITheme/UIKit/TeamCrest/PlayerCard...) — nada de estilo solto por tela, para a Etapa 12 trocar a identidade num
## lugar só. Também: carreira de exemplo (capturas/smoke) e conversão prancheta ↔ TacticsData.
##
## Coordenadas: TacticsData guarda as posições no frame de quem ataca +X, campo próprio x ∈ [−51, −1], z ∈ [−32, 32]
## (z > 0 = lado direito). A prancheta (TacticalBoard) usa 0..1 com o ataque para cima: bx = 0,5 + z/68,
## by = 0,92 − (x + 50)·K. K faz o centroavante (x ≈ −4) ficar perto de 0,2 (igual às formações da prancheta).

const K := 0.72 / 46.0
const POS_GROUP_COLORS: Dictionary = {"GK": Color("#d9a21b"), "DEF": Color("#2f7de1"), "MID": Color("#28a35a"), "ATT": Color("#e8173f")}
const INSTRUCTIONS: Dictionary = {
	"get_forward": "Apoiar o ataque", "stay_back": "Ficar atrás", "press_more": "Pressionar mais",
	"hold_position": "Segurar a posição", "roam": "Movimentar-se livre", "dribble_more": "Driblar mais",
	"stay_wide": "Abrir pelo lado", "cross_more": "Cruzar mais", "cut_inside": "Cortar para dentro",
	"shoot_more": "Chutar mais",
}


static func board_from_xz(v: Variant) -> Vector2:
	var x: float = 0.0
	var z: float = 0.0
	if v is Array and (v as Array).size() >= 2:
		x = float(v[0])
		z = float(v[1])
	elif v is Vector2:
		x = (v as Vector2).x
		z = (v as Vector2).y
	return Vector2(clampf(0.5 + z / 68.0, 0.03, 0.97), clampf(0.92 - (x + 50.0) * K, 0.03, 0.97))


static func xz_from_board(b: Vector2) -> Array:
	var x: float = -50.0 - (b.y - 0.92) / K
	var z: float = (b.x - 0.5) * 68.0
	return [snappedf(clampf(x, -51.0, -1.0), 0.1), snappedf(clampf(z, -32.0, 32.0), 0.1)]


static func money(v: Variant) -> String:
	return Ratings.format_money(int(v))


static func group_color(pos: String) -> Color:
	return POS_GROUP_COLORS.get(Ratings.position_group(pos), UITheme.BLUE_2)


## Chip colorido (posição, status...).
static func chip(text: String, col: Color, dark_text: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.panel(col, 3, Color(0, 0, 0, 0), 0, Vector4(8, 0, 8, 0)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = UIKit.label(text, "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_color", UITheme.INK if dark_text else UITheme.WHITE)
	p.add_child(l)
	return p


## Painel escuro com título de seção. Retorna [painel, vbox de conteúdo].
static func section(title: String, min_size: Vector2 = Vector2.ZERO, accent: Color = UITheme.BLUE_2) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.92), 4, Color(accent, 0.55), 2,
		Vector4(16, 10, 16, 12)))
	p.custom_minimum_size = min_size
	var v: VBoxContainer = UIKit.vbox(8)
	p.add_child(v)
	if title != "":
		var l: Label = UIKit.label(UIKit.tr_ui(title).to_upper(), "HeaderLabel")
		l.add_theme_font_override("font", UITheme.font_title())
		l.add_theme_font_size_override("font_size", 24)
		v.add_child(l)
	return [p, v]


## Barra de medidor (moral, condição, confiança...). 0..max_v.
static func meter(title: String, value: float, max_v: float = 100.0, col: Color = UITheme.GREEN, width: float = 0.0) -> VBoxContainer:
	var v: VBoxContainer = UIKit.vbox(2)
	var h: HBoxContainer = UIKit.hbox(6)
	v.add_child(h)
	var tl: Label = UIKit.label(UIKit.tr_ui(title), "SmallLabel")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tl)
	h.add_child(UIKit.label("%d" % roundi(value), "SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = max_v
	bar.value = clampf(value, 0.0, max_v)
	bar.custom_minimum_size = Vector2(width, 12)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UITheme.panel(Color(1, 1, 1, 0.12), 6, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	bar.add_theme_stylebox_override("fill", UITheme.panel(col, 6, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	v.add_child(bar)
	return v


## Cor de um valor 0..100 (vermelho → laranja → verde).
static func level_color(v: float) -> Color:
	if v >= 70.0:
		return UITheme.GREEN
	if v >= 45.0:
		return UITheme.ORANGE
	return UITheme.RED


static func crest(team_id: String, sz: Vector2 = Vector2(44, 50), text: bool = true) -> TeamCrest:
	var cr := TeamCrest.new()
	cr.custom_minimum_size = sz
	cr.show_text = text
	cr.set_team(team_id)
	return cr


## Linha "escudo  Casa  2 x 1  Fora  escudo" de um fixture_info.
static func fixture_line(info: Dictionary, big: bool = false) -> HBoxContainer:
	var h: HBoxContainer = UIKit.hbox(10)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	var cs: Vector2 = Vector2(56, 64) if big else Vector2(36, 42)
	h.add_child(crest(str(info.get("home", "")), cs))
	var mid: String = " x "
	if bool(info.get("played", false)):
		mid = "  %d x %d  " % [int(info["home_goals"]), int(info["away_goals"])]
	var l: Label = UIKit.label("%s%s%s" % [str(info.get("home_name", "")), mid, str(info.get("away_name", ""))],
		"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(crest(str(info.get("away", "")), cs))
	return h


## Texto quebrando linha.
static func para(text: String, variation: String = "SmallLabel") -> Label:
	var l: Label = UIKit.label(UIKit.tr_ui(text), variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Lista rolável vertical (preenche o espaço). Retorna [scroll, vbox].
static func scroll_list(sep: int = 8) -> Array:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = UIKit.vbox(sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	return [sc, v]


## Cartão do jogador (PlayerCard + radar) a partir de ManagerCareer.player_detail.
static func player_card(d: Dictionary) -> PlayerCard:
	var attrs: Dictionary = {}
	for i: int in (d.get("radar_labels", []) as Array).size():
		attrs[str(d["radar_labels"][i])] = int(d["radar_values"][i])
	var pc := PlayerCard.new()
	pc.setup({"name": d.get("name", ""), "position": d.get("position", ""), "overall": d.get("overall", 0),
		"country_id": d.get("nationality", ""), "age": d.get("age", 0), "attrs": attrs, "team_id": d.get("team_id", "")})
	return pc


## Linha clicável estilo lista (texto à esquerda, valor à direita), com o tema de linhas lilases.
static func row_button(left: String, right: String = "", icon_name: String = "", h: float = 60.0) -> Button:
	var b: Button = UIKit.button("", "", "", Vector2(0, h))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.text = UIKit.tr_ui(left) + (("   ·   " + right) if right != "" else "")
	if icon_name != "":
		b.icon = UIKit.icon_texture(icon_name, 28)
	return b


## Carreira de exemplo para capturas, smoke e desenvolvimento (world reduzido BRA_1 + BRA_2). Não salva.
## stage: "start" (recém-contratado) | "season" (8 semanas jogadas: resultados, notícias, finanças, propostas).
static func demo_career(stage: String = "season") -> Dictionary:
	var c: Dictionary = ManagerCareer.create({"name": "Carlos Moura", "nationality": "BRA", "club_id": "BRA_PXE",
		"seed": "demo-treinador", "start_year": 2027}, {"autosave": false}, {"leagues": ["BRA_1", "BRA_2"]})
	if stage == "start":
		return c
	for i: int in 8:
		ManagerCareer.auto_week(c, true)
		if not ManagerCareer.employed(c):
			break
	# deixa algumas decisões pendentes para as telas (coletiva da semana, notícias)
	return c


## Troca de escalação (pura): põe `pid` no slot `slot` do XI. Quem sai do slot vai para o lugar de `pid` no banco
## (ou para o banco, se houver vaga; senão fica fora). slot = −1 → manda `pid` para o banco; −2 → tira de tudo.
## Retorna [xi, banco] para `ManagerCareer.set_lineup` (que valida).
static func lineup_swap(xi_in: Array, bench_in: Array, pid: String, slot: int, bench_max: int = 9) -> Array:
	var xi: Array = xi_in.duplicate()
	var bench: Array = bench_in.duplicate()
	var in_xi: int = xi.find(pid)
	var in_bench: int = bench.find(pid)
	if slot >= 0 and slot < xi.size():
		var out_id: String = str(xi[slot])
		if out_id == pid:
			return [xi, bench]
		if in_xi >= 0:
			xi[in_xi] = out_id        # troca de posição entre dois titulares
			xi[slot] = pid
			return [xi, bench]
		xi[slot] = pid
		if in_bench >= 0:
			bench[in_bench] = out_id
		elif bench.size() < bench_max:
			bench.append(out_id)
		return [xi, bench]
	if slot == -1:
		if in_xi >= 0 or in_bench >= 0 or bench.size() >= bench_max:
			return [xi, bench]
		bench.append(pid)
		return [xi, bench]
	if in_bench >= 0:
		bench.remove_at(in_bench)
	return [xi, bench]
