class_name AnimLibrary
extends RefCounted
## Biblioteca de animações (Animador): clips de keyframes por osso escritos como DADOS em código e compilados
## uma única vez (estático, compartilhado por todos os personagens) para Quaternions prontos para interpolar.
##
## FORMATO DE AUTORIA (ver scripts/anim/clips_*.gd)
##   "nome": {
##     "dur": 0.9,                 # duração em segundos (tempo do clip)
##     "loop": false,              # repete (ex.: gk_ready, sentado, dancinha)
##     "layer": "full"|"upper",    # corpo inteiro ou só tronco/braços/cabeça (mesclado com a locomoção)
##     "base": "stand",            # pose base para ossos nunca animados no clip (BASE_POSES)
##     "contact": [0.36],          # momentos de toque na bola (sinal contact)
##     "cbones": ["FootR"],        # osso que toca a bola em cada contato (FootR, FootL, Head, Chest, HandR...)
##     "ball": [0.12, 0.11, -0.35],# posição esperada da bola no 1º contato (espaço do personagem, m) — IK
##     "ground": true,             # prende o ponto mais baixo do corpo no chão (ajoelhar, deitar, agachar)
##     "hold": false,              # mantém a pose final até a próxima ação (queda, mergulho, sentado)
##     "look": 1.0,                # peso do olhar (look_at_target) durante o clip
##     "bin": 0.12, "bout": 0.2,   # tempos de mistura de entrada/saída
##     "prop": {"bone": "HandR", "kind": "card"},   # objeto na mão durante o clip
##     "mirror_of": "outro",       # clip espelhado (L<->R) de outro
##     "keys": [ [t, {"Osso": [rx, ry, rz(, "ease")], "hips": [x, y, z], "_e": "ease"}], ... ]
##   }
## Ângulos em GRAUS, ordem de Euler YXZ (padrão Godot), rotação local relativa ao repouso (base identidade):
##   +rx coxa = coxa à frente; −rx canela = dobra o joelho; +rx pé = ponta para cima;
##   +rx braço = braço à frente; rz braço: L negativo / R positivo = abrir/levantar de lado;
##   +rx antebraço = dobra o cotovelo; −rx tronco/cabeça = inclinar à frente/olhar para baixo;
##   +ry = virar para a esquerda; +rz tronco = inclinar para a esquerda.
## Cada osso tem sua própria trilha (só nas chaves em que aparece) com interpolação cúbica suave; o "ease"
## (smooth, lin, in, out, inout, snap) define como se chega àquela chave. "hips" = deslocamento da raiz:
## y = "ar" (somado ao ajuste de chão), x/z = deslocamento horizontal (root motion).

const BONES: PackedStringArray = ["Hips", "Spine", "Chest", "Neck", "Head",
	"ShoulderL", "UpperArmL", "ForearmL", "HandL", "ShoulderR", "UpperArmR", "ForearmR", "HandR",
	"ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]
const BONE_COUNT := 19
const UPPER_MASK: Array[float] = [0.0, 0.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
	0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

enum Ease { SMOOTH, LINEAR, IN, OUT, INOUT, SNAP }
const EASE_NAMES: Dictionary = {"smooth": Ease.SMOOTH, "lin": Ease.LINEAR, "in": Ease.IN, "out": Ease.OUT,
	"inout": Ease.INOUT, "snap": Ease.SNAP}

## Poses base (graus). Braços em repouso no rig estão em "A" (25° abertos) — "stand" os traz para junto do corpo.
const BASE_POSES: Dictionary = {
	"rest": {},
	"stand": {"Spine": [1, 0, 0], "Chest": [2, 0, 0], "Neck": [-2, 0, 0], "Head": [-3, 0, 0],
		"UpperArmL": [3, 0, 16], "ForearmL": [12, 0, 0], "HandL": [0, 0, 0],
		"UpperArmR": [3, 0, -16], "ForearmR": [12, 0, 0], "HandR": [0, 0, 0],
		"ThighL": [2, 0, 5], "ShinL": [-4, 0, 0], "FootL": [2, 0, -4],
		"ThighR": [2, 0, -5], "ShinR": [-4, 0, 0], "FootR": [2, 0, 4]},
	"athletic": {"Hips": [-6, 0, 0], "Spine": [-6, 0, 0], "Chest": [-4, 0, 0], "Neck": [4, 0, 0], "Head": [6, 0, 0],
		"UpperArmL": [8, 0, 10], "ForearmL": [35, 0, 0], "UpperArmR": [8, 0, -10], "ForearmR": [35, 0, 0],
		"ThighL": [24, 6, 6], "ShinL": [-38, 0, 0], "FootL": [16, -6, -6],
		"ThighR": [24, -6, -6], "ShinR": [-38, 0, 0], "FootR": [16, 6, 6]},
	"gk_ready": {"Hips": [-14, 0, 0], "Spine": [-10, 0, 0], "Chest": [-6, 0, 0], "Neck": [10, 0, 0], "Head": [14, 0, 0],
		"UpperArmL": [38, 0, -12], "ForearmL": [40, 0, 0], "HandL": [-10, 0, 0],
		"UpperArmR": [38, 0, 12], "ForearmR": [40, 0, 0], "HandR": [-10, 0, 0],
		"ThighL": [44, 8, 2], "ShinL": [-62, 0, 0], "FootL": [30, -8, -2],
		"ThighR": [44, -8, -2], "ShinR": [-62, 0, 0], "FootR": [30, 8, 2]},
	"sit": {"Hips": [0, 0, 0], "Spine": [-6, 0, 0], "Chest": [-4, 0, 0], "Head": [2, 0, 0],
		"UpperArmL": [22, 0, 14], "ForearmL": [55, 0, 0], "UpperArmR": [22, 0, -14], "ForearmR": [55, 0, 0],
		"ThighL": [88, 4, 6], "ShinL": [-84, 0, 0], "FootL": [-4, -4, -4],
		"ThighR": [88, -4, -6], "ShinR": [-84, 0, 0], "FootR": [-4, 4, 4]},
}

## Clip compilado (dados imutáveis compartilhados).
class Clip:
	extends RefCounted
	var name: String = ""
	var duration: float = 1.0
	var loop: bool = false
	var upper: bool = false
	var mask: PackedFloat32Array = PackedFloat32Array()
	var times: Array[PackedFloat32Array] = []
	var rots: Array = []                    # por osso: Array[Quaternion]
	var eases: Array[PackedInt32Array] = []
	var hips_t: PackedFloat32Array = PackedFloat32Array()
	var hips_p: PackedVector3Array = PackedVector3Array()
	var hips_e: PackedInt32Array = PackedInt32Array()
	var contacts: PackedFloat32Array = PackedFloat32Array()
	var contact_bones: PackedStringArray = PackedStringArray()
	var ball: Vector3 = Vector3.INF
	var ground: bool = true
	var hold: bool = false
	var look: float = 1.0
	var blend_in: float = 0.12
	var blend_out: float = 0.2
	var prop_bone: String = ""
	var prop_kind: String = ""
	var prop_release: bool = false          # some no 1º contato (bola solta/arremessada)
	var category: String = ""
	var loco_speed: float = 0.0             # dica de velocidade de locomoção (vitrine) p/ clips "upper"
	var side: String = "R"                  # lado/pé autorado (R) ou espelhado (L)

	## Rotação do osso b no tempo t (tempo do clip). Sem alocação.
	func sample_bone(b: int, t: float) -> Quaternion:
		var tt: PackedFloat32Array = times[b]
		var rr: Array = rots[b]
		var n: int = tt.size()
		if n == 1 or t <= tt[0]:
			return rr[0]
		if t >= tt[n - 1]:
			return rr[n - 1]
		var i: int = 0
		while i < n - 2 and t >= tt[i + 1]:
			i += 1
		var span: float = tt[i + 1] - tt[i]
		var w: float = (t - tt[i]) / span if span > 0.0001 else 1.0
		var e: int = eases[b][i + 1]
		w = AnimLibrary.ease_weight(w, e)
		var qa: Quaternion = rr[i]
		var qb: Quaternion = rr[i + 1]
		if e == Ease.LINEAR or e == Ease.INOUT or e == Ease.SNAP:
			return qa.slerp(qb, w)
		var pre: Quaternion = rr[i - 1] if i > 0 else (rr[n - 2] if loop and n > 2 else qa)
		var post: Quaternion = rr[i + 2] if i + 2 < n else (rr[1] if loop and n > 2 else qb)
		return qa.spherical_cubic_interpolate(qb, pre, post, w)

	func sample_hips(t: float) -> Vector3:
		var n: int = hips_t.size()
		if n == 0:
			return Vector3.ZERO
		if n == 1 or t <= hips_t[0]:
			return hips_p[0]
		if t >= hips_t[n - 1]:
			return hips_p[n - 1]
		var i: int = 0
		while i < n - 2 and t >= hips_t[i + 1]:
			i += 1
		var span: float = hips_t[i + 1] - hips_t[i]
		var w: float = (t - hips_t[i]) / span if span > 0.0001 else 1.0
		var e: int = hips_e[i + 1]
		w = AnimLibrary.ease_weight(w, e)
		if e == Ease.LINEAR or e == Ease.INOUT or e == Ease.SNAP:
			return hips_p[i].lerp(hips_p[i + 1], w)
		var pre: Vector3 = hips_p[i - 1] if i > 0 else hips_p[i]
		var post: Vector3 = hips_p[i + 2] if i + 2 < n else hips_p[i + 1]
		return hips_p[i].cubic_interpolate(hips_p[i + 1], pre, post, w)

	func has_ball_contact() -> bool:
		return contacts.size() > 0


static var _defs: Dictionary = {}
static var _clips: Dictionary = {}
static var _mirrors: Dictionary = {}
static var _aliases: Dictionary = {}
static var _bone_index: Dictionary = {}


static func ease_weight(w: float, e: int) -> float:
	match e:
		Ease.IN:
			return w * w
		Ease.OUT:
			return 1.0 - (1.0 - w) * (1.0 - w)
		Ease.INOUT:
			return w * w * (3.0 - 2.0 * w)
		Ease.SNAP:
			var k: float = 1.0 - w
			return 1.0 - k * k * k
	return w


static func bone_index(bone: String) -> int:
	if _bone_index.is_empty():
		for i: int in BONES.size():
			_bone_index[BONES[i]] = i
	return int(_bone_index.get(bone, -1))


static func euler_quat(v: Array) -> Quaternion:
	var e := Vector3(deg_to_rad(float(v[0])), deg_to_rad(float(v[1])), deg_to_rad(float(v[2])))
	return Basis.from_euler(e).get_rotation_quaternion()


static func _ensure_defs() -> void:
	if not _defs.is_empty():
		return
	for src: Dictionary in [ClipsPlayer.defs(), ClipsKeeper.defs(), ClipsSkills.defs(), ClipsCelebrations.defs(),
			ClipsNpc.defs()]:
		for k: Variant in src:
			_defs[str(k)] = src[k]
	_aliases = ClipsCelebrations.aliases()
	for k: Variant in ClipsSkills.aliases():
		_aliases[k] = ClipsSkills.aliases()[k]
	for k: Variant in ClipsNpc.aliases():
		_aliases[k] = ClipsNpc.aliases()[k]


## Todos os nomes de ação disponíveis (sem aliases).
static func names() -> PackedStringArray:
	_ensure_defs()
	var out := PackedStringArray()
	for k: Variant in _defs:
		out.append(str(k))
	out.sort()
	return out


static func names_in(category: String) -> PackedStringArray:
	_ensure_defs()
	var out := PackedStringArray()
	for k: Variant in _defs:
		if str((_defs[k] as Dictionary).get("cat", "")) == category:
			out.append(str(k))
	out.sort()
	return out


static func categories() -> PackedStringArray:
	_ensure_defs()
	var out := PackedStringArray()
	for k: Variant in _defs:
		var c: String = str((_defs[k] as Dictionary).get("cat", ""))
		if not out.has(c):
			out.append(c)
	out.sort()
	return out


## Normaliza nomes vindos do motor: "skill:pedalada", "celebrate:aviãozinho", acentos, maiúsculas.
static func resolve(action: String) -> String:
	_ensure_defs()
	var a: String = action.strip_edges().to_lower()
	a = a.replace("skill:", "").replace("skill_", "").replace("celebrate:", "celebrate_").replace(" ", "_")
	a = strip_accents(a)
	if _defs.has(a):
		return a
	if _aliases.has(a):
		return str(_aliases[a])
	if _defs.has("celebrate_" + a):
		return "celebrate_" + a
	return ""


static func strip_accents(s: String) -> String:
	const FROM := "áàâãäéèêëíìîïóòôõöúùûüçñ"
	const TO := "aaaaaeeeeiiiiooooouuuucn"
	var out: String = s
	for i: int in FROM.length():
		out = out.replace(FROM[i], TO[i])
	return out


static func has(action: String) -> bool:
	return not resolve(action).is_empty()


## Clip compilado (lado "R" = como autorado; "L" = espelhado). null se não existir.
static func get_clip(action: String, side: String = "R") -> Clip:
	var n: String = resolve(action)
	if n.is_empty():
		return null
	if not _clips.has(n):
		_clips[n] = _compile(n)
	if side == "L":
		if not _mirrors.has(n):
			_mirrors[n] = _mirror(_clips[n])
		return _mirrors[n]
	return _clips[n]


static func definition(action: String) -> Dictionary:
	var n: String = resolve(action)
	return _defs.get(n, {}) if not n.is_empty() else {}


static func _compile(n: String) -> Clip:
	var d: Dictionary = _defs[n]
	if d.has("mirror_of"):
		var src: Clip = get_clip(str(d["mirror_of"]))
		var m: Clip = _mirror(src)
		m.name = n
		m.side = "R"
		m.category = str(d.get("cat", src.category))
		return m
	var c := Clip.new()
	c.name = n
	c.duration = float(d.get("dur", 1.0))
	c.loop = bool(d.get("loop", false))
	c.upper = str(d.get("layer", "full")) == "upper"
	c.ground = bool(d.get("ground", true))
	c.hold = bool(d.get("hold", false))
	c.look = float(d.get("look", 0.0 if not c.upper else 0.5))
	c.blend_in = float(d.get("bin", 0.12))
	c.blend_out = float(d.get("bout", 0.2))
	c.category = str(d.get("cat", ""))
	c.loco_speed = float(d.get("loco", 0.0))
	for ct: Variant in d.get("contact", []):
		c.contacts.append(float(ct))
	for cb: Variant in d.get("cbones", []):
		c.contact_bones.append(str(cb))
	while c.contact_bones.size() < c.contacts.size():
		c.contact_bones.append("FootR")
	if d.has("ball"):
		var b: Array = d["ball"]
		c.ball = Vector3(float(b[0]), float(b[1]), float(b[2]))
	var prop: Dictionary = d.get("prop", {})
	c.prop_bone = str(prop.get("bone", ""))
	c.prop_kind = str(prop.get("kind", ""))
	c.prop_release = bool(prop.get("release", false))
	var base: Dictionary = BASE_POSES.get(str(d.get("base", "stand")), {})
	var keys: Array = d.get("keys", [])
	var used: Array[bool] = []
	used.resize(BONE_COUNT)
	used.fill(false)
	var bt: Array = []
	var bq: Array = []
	var be: Array = []
	for i: int in BONE_COUNT:
		bt.append([])
		bq.append([])
		be.append([])
	for key: Array in keys:
		var t: float = float(key[0])
		var pose: Dictionary = expand_pose(key[1])
		var key_ease: int = int(EASE_NAMES.get(str(pose.get("_e", "smooth")), Ease.SMOOTH))
		for bn: Variant in pose:
			var bname: String = str(bn)
			if bname == "_e":
				continue
			var v: Array = pose[bn]
			var e: int = key_ease
			if v.size() > 3:
				e = int(EASE_NAMES.get(str(v[3]), key_ease))
			if bname == "hips":
				c.hips_t.append(t)
				c.hips_p.append(Vector3(float(v[0]), float(v[1]), float(v[2])))
				c.hips_e.append(e)
				continue
			var bi: int = bone_index(bname)
			if bi < 0:
				push_warning("AnimLibrary: osso desconhecido '%s' no clip %s" % [bname, n])
				continue
			used[bi] = true
			(bt[bi] as Array).append(t)
			(bq[bi] as Array).append(euler_quat(v))
			(be[bi] as Array).append(e)
	for i: int in BONE_COUNT:
		if not used[i]:
			bt[i] = [0.0]
			bq[i] = [euler_quat(base.get(BONES[i], [0, 0, 0]))]
			be[i] = [Ease.SMOOTH]
		elif c.loop and float((bt[i] as Array)[-1]) < c.duration - 0.0001:
			# fecha o laço: a última chave volta ao valor da primeira
			(bt[i] as Array).append(c.duration)
			(bq[i] as Array).append((bq[i] as Array)[0])
			(be[i] as Array).append(Ease.SMOOTH)
		_fix_hemisphere(bq[i])
		c.times.append(PackedFloat32Array(bt[i]))
		var arr: Array[Quaternion] = []
		for q: Quaternion in bq[i]:
			arr.append(q)
		c.rots.append(arr)
		c.eases.append(PackedInt32Array(be[i]))
	if c.loop and c.hips_t.size() > 0 and c.hips_t[-1] < c.duration - 0.0001:
		c.hips_t.append(c.duration)
		c.hips_p.append(c.hips_p[0])
		c.hips_e.append(Ease.SMOOTH)
	c.mask.resize(BONE_COUNT)
	for i: int in BONE_COUNT:
		if c.upper:
			c.mask[i] = UPPER_MASK[i] if used[i] else 0.0
		else:
			c.mask[i] = 1.0
	return c


## Chave: Dictionary de ossos, ou nome de pose base ("stand"), ou {"_base": "stand", ...overrides}.
static func expand_pose(v: Variant) -> Dictionary:
	if v is String:
		var d: Dictionary = (BASE_POSES.get(str(v), {}) as Dictionary).duplicate()
		d["hips"] = [0, 0, 0]
		return d
	var src: Dictionary = v
	if not src.has("_base"):
		return src
	var out: Dictionary = (BASE_POSES.get(str(src["_base"]), {}) as Dictionary).duplicate()
	if not src.has("hips"):
		out["hips"] = [0, 0, 0]
	for k: Variant in src:
		if str(k) != "_base":
			out[k] = src[k]
	return out


static func _fix_hemisphere(arr: Array) -> void:
	for i: int in range(1, arr.size()):
		var a: Quaternion = arr[i - 1]
		var b: Quaternion = arr[i]
		if a.dot(b) < 0.0:
			arr[i] = -b


static func mirror_quat(q: Quaternion) -> Quaternion:
	return Quaternion(q.x, -q.y, -q.z, q.w)


static func mirror_bone_name(n: String) -> String:
	if n.ends_with("L"):
		return n.substr(0, n.length() - 1) + "R"
	if n.ends_with("R"):
		return n.substr(0, n.length() - 1) + "L"
	return n


static func _mirror(src: Clip) -> Clip:
	var m := Clip.new()
	m.name = src.name
	m.duration = src.duration
	m.loop = src.loop
	m.upper = src.upper
	m.ground = src.ground
	m.hold = src.hold
	m.look = src.look
	m.blend_in = src.blend_in
	m.blend_out = src.blend_out
	m.category = src.category
	m.loco_speed = src.loco_speed
	m.side = "L" if src.side == "R" else "R"
	m.contacts = src.contacts.duplicate()
	for cb: String in src.contact_bones:
		m.contact_bones.append(mirror_bone_name(cb))
	m.ball = Vector3(-src.ball.x, src.ball.y, src.ball.z) if src.ball != Vector3.INF else Vector3.INF
	m.prop_bone = mirror_bone_name(src.prop_bone) if not src.prop_bone.is_empty() else ""
	m.prop_kind = src.prop_kind
	m.prop_release = src.prop_release
	m.mask.resize(BONE_COUNT)
	m.times.resize(BONE_COUNT)
	m.rots.resize(BONE_COUNT)
	m.eases.resize(BONE_COUNT)
	for i: int in BONE_COUNT:
		var j: int = bone_index(mirror_bone_name(BONES[i]))
		m.mask[i] = src.mask[j]
		m.times[i] = src.times[j]
		m.eases[i] = src.eases[j]
		var arr: Array[Quaternion] = []
		for q: Quaternion in src.rots[j]:
			arr.append(mirror_quat(q))
		m.rots[i] = arr
	m.hips_t = src.hips_t
	m.hips_e = src.hips_e
	for p: Vector3 in src.hips_p:
		m.hips_p.append(Vector3(-p.x, p.y, p.z))
	return m
