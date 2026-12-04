class_name CharacterFactory
extends RefCounted
## Personagens não-jogadores usando o mesmo corpo/rig do PlayerAvatar (o Animador anima igual):
##   CharacterFactory.referee(lod)            árbitro (preto e amarelo)
##   CharacterFactory.coach(app, tie_hex)     técnico de terno
##   CharacterFactory.scout(app)              olheiro (roupa casual)
##   CharacterFactory.child(app, shirt_hex)   criança (~1,30 m) para o filme da infância (descalça na terra)
##   CharacterFactory.fan(team_colors, seed)  torcedor simplificado (LOD 1, camisa do time + calça)
## Todos devolvem PlayerAvatar já construído (adicione à árvore você mesmo).


static func _app(base: Dictionary, overrides: Dictionary) -> Dictionary:
	var a: Dictionary = AvatarCatalog.normalized(base)
	for k: Variant in overrides:
		a[k] = overrides[k]
	return a


## Com os modelos do dono presentes, o árbitro usa um deles (o mesmo para todo árbitro, pelo hash de "arbitro" ou
## de `app.id`) com o uniforme preto e amarelo; sem eles, o placeholder abaixo (camisa polo).
static func referee(lod: int = 0, app: Dictionary = {}) -> PlayerAvatar:
	var rid: int = ModelosDono.model_for_player(str(app.get("id", "arbitro")))
	if ModelosDono.has_owner_file(rid) and ModelosDono.using_owner(rid):
		var ra: PlayerAvatar = ModelosDono.build(rid, {"outfit": "referee", "primary": "#151515", "secondary": "#f2d000",
			"accent": "#f2d000", "shorts": "#151515", "socks": "#151515", "number": "", "boots_color": "#111111"}, lod,
			float(app.get("age", 36)))
		ra.name = "Referee"
		return ra
	var av := PlayerAvatar.new()
	av.name = "Referee"
	var a: Dictionary = _app(app, {"age": float(app.get("age", 36)), "hair_style": app.get("hair_style", "raspado"),
		"boots": "classica_preta", "boots_color": "#111111"})
	av.build(a, {"outfit": "referee", "primary": "#151515", "secondary": "#f2d000", "accent": "#f2d000",
		"shorts": "#151515", "socks": "#151515", "number": ""}, lod)
	return av


static func coach(app: Dictionary = {}, tie_hex: String = "#8a1020", lod: int = 0) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	av.name = "Coach"
	var a: Dictionary = _app(app, {"age": float(app.get("age", 52)), "hair_style": app.get("hair_style", "militar"),
		"body_build": app.get("body_build", "forte")})
	av.build(a, {"outfit": "suit", "primary": "#1c2230", "secondary": "#f4f4f4", "accent": tie_hex,
		"shorts": "#1c2230", "shoes_color": "#141414"}, lod)
	return av


## Técnico de agasalho do clube (Carreira de Técnico, Etapa 9C): mesmo placeholder do `coach`, roupa de treino nas
## cores do time (blusa de manga comprida + calça + tênis).
static func coach_tracksuit(app: Dictionary = {}, primary_hex: String = "#1f5fd1", secondary_hex: String = "#ffffff",
		lod: int = 0) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	av.name = "Coach"
	var a: Dictionary = _app(app, {"age": float(app.get("age", 48)), "hair_style": app.get("hair_style", "militar"),
		"body_build": app.get("body_build", "forte")})
	av.build(a, {"outfit": "tracksuit", "primary": primary_hex, "secondary": secondary_hex, "accent": secondary_hex,
		"shorts": Color(primary_hex).darkened(0.45).to_html(false), "shoes_color": "#f0f0f0"}, lod)
	return av


static func scout(app: Dictionary = {}, lod: int = 0) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	av.name = "Scout"
	var a: Dictionary = _app(app, {"age": float(app.get("age", 44)), "hair_style": app.get("hair_style", "ondulado_medio"),
		"beard": app.get("beard", "barba_curta")})
	av.build(a, {"outfit": "casual", "primary": "#5b6f8a", "secondary": "#e8e2d4", "accent": "#2a3442",
		"shorts": "#3a4f73", "shoes_color": "#e9e9e9"}, lod)
	return av


static func child(app: Dictionary = {}, shirt_hex: String = "#f2c200", lod: int = 0, barefoot: bool = true) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	av.name = "Child"
	var a: Dictionary = _app(app, {"age": float(app.get("age", 10)), "height_cm": int(app.get("height_cm", 130)),
		"beard": "nenhuma"})
	av.build(a, {"outfit": "child", "primary": shirt_hex, "secondary": "#ffffff", "accent": "#333333",
		"shorts": "#2d4a8a", "pattern": "simples", "barefoot": barefoot, "shoes_color": "#d8d8d8", "dirt": 0.6}, lod)
	return av


static func fan(team_colors: Array = ["#c8102e", "#ffffff"], seed: int = 0, lod: int = 1) -> PlayerAvatar:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var av := PlayerAvatar.new()
	av.name = "Fan%d" % seed
	var styles: Array = AvatarCatalog.ids("hair_styles")
	var a: Dictionary = _app({}, {"age": float(rng.randi_range(16, 65)), "skin_tone": rng.randi_range(0, 9),
		"hair_style": styles[rng.randi_range(0, styles.size() - 1)],
		"hair_color": AppearanceIds.HAIR_COLORS[rng.randi_range(0, 6)]["hex"],
		"beard": ["nenhuma", "rala", "barba_curta", "bigode"][rng.randi_range(0, 3)],
		"body_build": ["magro", "atletico", "forte"][rng.randi_range(0, 2)], "height_cm": rng.randi_range(160, 190)})
	av.build(a, {"outfit": "casual", "primary": team_colors[0], "secondary": team_colors[1 % team_colors.size()],
		"accent": team_colors[1 % team_colors.size()], "shorts": ["#3a4f73", "#2b2b2b", "#6b5a45"][rng.randi_range(0, 2)],
		"pants": 0.95}, lod)
	return av


## Conjunto para a vitrine: árbitro, técnico, olheiro, criança, dois torcedores.
static func showcase_set(parent: Node) -> Array:
	var list: Array = [referee(), coach(), scout(), child(), fan(["#c8102e", "#ffffff"], 3), fan(["#1f5fd1", "#f2c200"], 8)]
	for n: Node3D in list:
		parent.add_child(n)
	return list
