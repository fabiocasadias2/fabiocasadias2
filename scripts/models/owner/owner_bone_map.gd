class_name OwnerBoneMap
extends RefCounted
## Mapeamento automático dos ossos de um modelo do dono para os 19 ossos do contrato (Agente 3E).
## Reconhece por NOME os padrões Mixamo (`mixamorig:Hips`, `mixamorig_LeftArm`…), Blender/Rigify (`DEF-spine.001`,
## `upper_arm.L`…), Unreal/UE mannequin (`pelvis`, `spine_01`, `clavicle_l`, `calf_r`…), Unity/VRM/Godot humanoide
## (`LeftUpperArm`, `J_Bip_L_UpperArm`…) e o próprio contrato (`UpperArmL`). O que sobrar é completado por
## HIERARQUIA (quadril = osso com duas pernas descendo e a coluna subindo; peito = onde nascem pescoço e braços…).
## Ossos extras (dedos, torção/twist, pontas, IK) não entram no mapa: na adaptação seguem o osso mapeado mais
## próximo acima deles (OwnerModelAdapter).
##
##   OwnerBoneMap.map_skeleton(names, parents, positions) -> {
##       map: {osso_do_contrato: índice_no_modelo (-1 = ausente)}, how: {osso: "nome"|"hierarquia"},
##       convention: "mixamo"|"rigify"|"unreal"|"unity"|"contrato"|"desconhecido", warnings: [String]}
##   OwnerBoneMap.classify(nome) -> {slot, side, extra, order}   (útil para testes/relatórios)

const BONES: PackedStringArray = ["Hips", "Spine", "Chest", "Neck", "Head",
	"ShoulderL", "UpperArmL", "ForearmL", "HandL", "ShoulderR", "UpperArmR", "ForearmR", "HandR",
	"ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]

## Núcleo do nome (sem lado, sem prefixo, minúsculo, só letras/números) → parte do corpo.
const SYNONYMS: Dictionary = {
	"hips": ["hips", "hip", "pelvis", "pelvic", "cog", "centerofgravity"],
	"neck": ["neck", "neck01", "neck1", "nek"],
	"head": ["head", "head01", "skull"],
	"shoulder": ["shoulder", "clavicle", "clav", "collar", "collarbone", "scapula"],
	"upperarm": ["arm", "upperarm", "uparm", "humerus", "armupper", "upperarm01"],
	"forearm": ["forearm", "lowerarm", "loarm", "elbow", "armlower", "lowarm"],
	"hand": ["hand", "wrist"],
	"thigh": ["upleg", "upperleg", "thigh", "uleg", "legupper", "femur", "hipjoint"],
	"shin": ["leg", "lowerleg", "loleg", "shin", "calf", "knee", "leglower", "tibia", "lowleg"],
	"foot": ["foot", "ankle"],
}
## Coluna (vários níveis): spine, spine1, spine01, spine_02, chest, upperchest, torso, abdomen, waist…
const SPINE_WORDS: Array[String] = ["spine", "chest", "upperchest", "torso", "abdomen", "waist", "back", "stomach", "ribcage"]
## Palavras que marcam osso extra (não mapeado: segue o pai).
const EXTRA_WORDS: Array[String] = ["twist", "roll", "finger", "thumb", "index", "middle", "ring", "pinky", "little",
	"toe", "ball", "bend", "helper", "corrective", "jiggle", "breast", "weapon", "prop", "pole", "target", "ctrl",
	"control", "eye", "jaw", "tongue", "teeth", "brow", "lid", "lip", "cheek", "hair", "cloth", "cape", "skirt",
	"tail", "wing", "attach", "socket", "dummy", "camera", "light"]
const EXTRA_TOKENS: Array[String] = ["end", "nub", "top", "ik", "tip", "null", "fk"]
const PREFIXES: Array[String] = ["mixamorig", "mixamo", "def", "org", "mch", "cc_base", "ccbase", "bip001", "bip01",
	"bip", "j", "c", "sec", "armature", "rig", "skeleton", "character", "valvebiped", "bone", "b"]

## Contrato: posição relativa (0 = quadril, 1 = pescoço) do peito — usada para escolher o osso de coluna "Chest".
const CHEST_RATIO := 0.54


static func _strip(name: String) -> String:
	var s: String = name
	var cut: int = maxi(s.rfind(":"), s.rfind("|"))
	if cut >= 0:
		s = s.substr(cut + 1)
	return s


## Separa o nome em palavras (bordas de maiúsculas, dígitos e separadores), minúsculas.
static func tokens(name: String) -> PackedStringArray:
	var s: String = _strip(name)
	var out := PackedStringArray()
	var cur: String = ""
	var prev: String = ""
	for i: int in s.length():
		var c: String = s[i]
		var sep: bool = c in ["_", ".", "-", " ", ":", "|", "/"]
		if sep:
			if cur != "":
				out.append(cur.to_lower())
			cur = ""
		else:
			var up: bool = c == c.to_upper() and c != c.to_lower()
			var dig: bool = c.is_valid_int()
			var pdig: bool = prev.is_valid_int() if prev != "" else false
			var plow: bool = prev != "" and prev == prev.to_lower() and prev != prev.to_upper()
			if cur != "" and ((up and plow) or (dig != pdig)):
				out.append(cur.to_lower())
				cur = ""
			cur += c
		prev = "" if sep else c
	if cur != "":
		out.append(cur.to_lower())
	return out


## Classifica um nome: {slot (hips/spine/neck/head/shoulder/upperarm/forearm/hand/thigh/shin/foot/""),
## side ("L"/"R"/""), extra (bool), order (nº do nível na coluna/pescoço, ou -1), core (núcleo)}.
static func classify(name: String) -> Dictionary:
	var raw: String = _strip(name)
	var toks: PackedStringArray = tokens(name)
	# lado
	var side: String = ""
	var keep := PackedStringArray()
	for i: int in toks.size():
		var t: String = toks[i]
		if t in ["left", "l", "lft", "lt"]:
			side = "L"
			continue
		if t in ["right", "r", "rgt", "rt"]:
			side = "R"
			continue
		if t.begins_with("left") and t.length() > 4:
			side = "L"
			t = t.substr(4)
		elif t.begins_with("right") and t.length() > 5:
			side = "R"
			t = t.substr(5)
		keep.append(t)
	# sufixo de lado colado em CamelCase do contrato: "UpperArmL", "ThighR"
	if side == "" and raw.length() > 2:
		var last: String = raw[raw.length() - 1]
		var before: String = raw[raw.length() - 2]
		if (last == "L" or last == "R") and before == before.to_lower() and before != before.to_upper():
			side = last
			if keep.size() > 0 and (keep[keep.size() - 1] == "l" or keep[keep.size() - 1] == "r"):
				keep.remove_at(keep.size() - 1)
	# prefixos conhecidos (só no começo)
	while keep.size() > 1:
		var t0: String = keep[0]
		var cut: bool = false
		for p: String in PREFIXES:
			var pp: String = p.replace("_", "")
			if t0 == pp or (t0.begins_with("mixamorig") and pp == "mixamorig"):
				cut = true
				break
		if cut:
			keep.remove_at(0)
		else:
			break
	# número no fim (ordem/segmento): spine 01, spine.001, neck 2
	var order: int = -1
	var words := PackedStringArray()
	for t: String in keep:
		if t.is_valid_int():
			order = int(t)
		else:
			words.append(t)
	var core: String = "".join(words)
	var out: Dictionary = {"slot": "", "side": side, "extra": false, "order": order, "core": core}
	for w: String in words:
		for e: String in EXTRA_WORDS:
			if w.find(e) >= 0:
				out["extra"] = true
		if w in EXTRA_TOKENS:
			out["extra"] = true
	if core.find("twist") >= 0 or core.find("headtop") >= 0:
		out["extra"] = true
	if out["extra"]:
		return out
	for sw: String in SPINE_WORDS:
		if core == sw or (core.begins_with(sw) and core.substr(sw.length()).is_valid_int()):
			out["slot"] = "spine"
			if core.begins_with("upperchest"):
				out["order"] = maxi(order, 0) + 20
			elif core.begins_with("chest"):
				out["order"] = maxi(order, 0) + 10
			elif core.substr(sw.length()).is_valid_int():
				out["order"] = int(core.substr(sw.length()))
			return out
	for slot: String in SYNONYMS:
		if core in SYNONYMS[slot]:
			out["slot"] = slot
			return out
	# Unity/VRM: "upperarm" etc. já cobertos; "neck" com número
	if core.begins_with("neck"):
		out["slot"] = "neck"
	return out


## Convenção provável (só para o relatório).
static func detect_convention(names: PackedStringArray) -> String:
	var joined: String = " ".join(names).to_lower()
	if joined.find("mixamorig") >= 0:
		return "mixamo"
	if joined.find("def-") >= 0 or joined.find("org-") >= 0 or joined.find("spine.001") >= 0 \
			or joined.find("upper_arm.l") >= 0:
		return "rigify"
	if joined.find("pelvis") >= 0 and joined.find("clavicle") >= 0 and joined.find("calf") >= 0:
		return "unreal"
	if joined.find("leftupperarm") >= 0 or joined.find("j_bip") >= 0:
		return "unity"
	var contract: int = 0
	for b: String in BONES:
		if b in names:
			contract += 1
	if contract >= 15:
		return "contrato"
	return "desconhecido"


static func _is_ancestor(parents: PackedInt32Array, a: int, b: int) -> bool:
	var p: int = parents[b]
	while p >= 0:
		if p == a:
			return true
		p = parents[p]
	return false


static func _depth(parents: PackedInt32Array, i: int) -> int:
	var d: int = 0
	var p: int = parents[i]
	while p >= 0:
		d += 1
		p = parents[p]
	return d


## Mapeia o esqueleto. `positions` = posição GLOBAL de repouso de cada osso (qualquer escala/orientação).
## `deform` (opcional, 1 por osso) = osso com peso na malha: entre dois candidatos ao mesmo osso do contrato, o que
## deforma a malha vence (ex.: DEF-upper_arm.L do Rigify em vez de ORG-upper_arm.L).
static func map_skeleton(names: PackedStringArray, parents: PackedInt32Array, positions: PackedVector3Array,
		deform: PackedByteArray = PackedByteArray()) -> Dictionary:
	var n: int = names.size()
	var conv: String = detect_convention(names)
	var warnings: Array[String] = []
	var map: Dictionary = {}
	var how: Dictionary = {}
	for b: String in BONES:
		map[b] = -1
	var cls: Array[Dictionary] = []
	for i: int in n:
		cls.append(classify(names[i]))
	# Rigify: "spine" (sem número) é o QUADRIL; spine.001 coluna, .002/.003 peito, .004/.005 pescoço, .006 cabeça
	# (só quando o arquivo não tem quadril/pescoço/cabeça com nome próprio: um metarig com "Hips"+"Spine"+"upper_arm.L"
	# usa "Spine" como coluna mesmo)
	var named_slots: Dictionary = {}
	for c: Dictionary in cls:
		named_slots[str(c["slot"])] = true
	if conv == "rigify" and not named_slots.has("hips"):
		for i: int in n:
			var c: Dictionary = cls[i]
			if c["slot"] == "spine" and str(c["core"]) == "spine":
				var o: int = int(c["order"])
				if o < 0:
					c["slot"] = "hips"
				elif o >= 4 and o <= 5:
					c["slot"] = "neck"
				elif o >= 6:
					c["slot"] = "head"
	# --- por nome: escolhe, entre os candidatos de cada parte, o mais alto na hierarquia (ex.: upper_arm.L e não
	# upper_arm.L.001)
	var slot_of: Dictionary = {"hips": "Hips", "neck": "Neck", "head": "Head", "shoulder": "Shoulder",
		"upperarm": "UpperArm", "forearm": "Forearm", "hand": "Hand", "thigh": "Thigh", "shin": "Shin", "foot": "Foot"}
	for i: int in n:
		var c: Dictionary = cls[i]
		var slot: String = str(c["slot"])
		if slot == "" or slot == "spine" or not slot_of.has(slot):
			continue
		var bn: String = slot_of[slot]
		if slot in ["shoulder", "upperarm", "forearm", "hand", "thigh", "shin", "foot"]:
			if str(c["side"]) == "":
				continue
			bn += str(c["side"])
		var cur: int = int(map[bn])
		if cur >= 0 and deform.size() == n and deform[i] != deform[cur]:
			if deform[i] > deform[cur]:
				map[bn] = i
				how[bn] = "nome"
			continue
		if cur < 0 or _depth(parents, i) < _depth(parents, cur) or \
				(slot in ["neck", "head"] and _depth(parents, i) == _depth(parents, cur) and int(c["order"]) < int(cls[cur]["order"])):
			if slot == "head" and cur >= 0 and _is_ancestor(parents, cur, i):
				continue
			map[bn] = i
			how[bn] = "nome"
	# pescoço com vários níveis (neck_01, neck_02): o primeiro; a cabeça precisa estar abaixo do pescoço
	# --- hierarquia (preenche o que faltou)
	_fill_by_hierarchy(names, parents, positions, cls, map, how, warnings)
	# --- coluna: ossos "spine*" entre o quadril e o pescoço/ombros
	_map_spine(parents, positions, cls, map, how)
	# lados trocados? (nomes "Left" do lado direito do personagem) — só aviso; a orientação usa os nomes
	for b: String in BONES:
		if int(map[b]) < 0:
			how[b] = "ausente"
	return {"map": map, "how": how, "convention": conv, "warnings": warnings}


static func _children(parents: PackedInt32Array, i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k: int in parents.size():
		if parents[k] == i:
			out.append(k)
	return out


static func _subtree_size(parents: PackedInt32Array, i: int) -> int:
	var s: int = 1
	for c: int in _children(parents, i):
		s += _subtree_size(parents, c)
	return s


## Altura mínima (x) e máxima (y) ao longo de `up` de toda a subárvore de `i`.
static func _extent(parents: PackedInt32Array, pos: PackedVector3Array, i: int, up: Vector3) -> Vector2:
	var h: float = pos[i].dot(up)
	var e := Vector2(h, h)
	for c: int in _children(parents, i):
		var ce: Vector2 = _extent(parents, pos, c, up)
		e = Vector2(minf(e.x, ce.x), maxf(e.y, ce.y))
	return e


## Desce pela cadeia principal (filho com a maior subárvore) a partir de `start`.
static func _chain(parents: PackedInt32Array, start: int, max_len: int = 12) -> PackedInt32Array:
	var out := PackedInt32Array([start])
	var cur: int = start
	while out.size() < max_len:
		var ch: PackedInt32Array = _children(parents, cur)
		if ch.is_empty():
			break
		var best: int = ch[0]
		for c: int in ch:
			if _subtree_size(parents, c) > _subtree_size(parents, best):
				best = c
		out.append(best)
		cur = best
	return out


static func _fill_by_hierarchy(names: PackedStringArray, parents: PackedInt32Array, pos: PackedVector3Array,
		cls: Array[Dictionary], map: Dictionary, how: Dictionary, warnings: Array[String]) -> void:
	var need: bool = false
	for b: String in BONES:
		if int(map[b]) < 0 and b != "Spine" and b != "Chest":
			need = true
	if not need:
		return
	var n: int = names.size()
	# "cima" aproximado: da média dos pés (ossos mais baixos) para o osso mais alto
	var lo: Vector3 = pos[0]
	var hi: Vector3 = pos[0]
	var up := Vector3.UP
	if n > 2:
		var miny: int = 0
		var maxd: float = -1.0
		for i: int in n:
			if pos[i].y < pos[miny].y:
				miny = i
		lo = pos[miny]
		for i: int in n:
			var d: float = pos[i].distance_to(lo)
			if d > maxd:
				maxd = d
				hi = pos[i]
		# a maioria dos arquivos já tem +Y para cima; só usa o eixo medido se for muito diferente
		var u: Vector3 = (hi - lo).normalized()
		if u.dot(Vector3.UP) < 0.5:
			up = u
	var height: float = maxf((hi - lo).dot(up), 0.001)
	# quadril: osso com >= 3 filhos, dois descendo (pernas) e um subindo (coluna)
	var hips: int = int(map["Hips"])
	if hips < 0:
		var best_score: float = -1.0
		for i: int in n:
			var ch: PackedInt32Array = _children(parents, i)
			if ch.size() < 3:
				continue
			var downs: int = 0
			var ups: int = 0
			for c: int in ch:
				var ext: Vector2 = _extent(parents, pos, c, up)
				if ext.y < 0.15 * height + pos[i].dot(up) and ext.x < pos[i].dot(up) - 0.25 * height:
					downs += 1
				elif ext.y > pos[i].dot(up) + 0.15 * height:
					ups += 1
			if downs >= 2 and ups >= 1:
				var score: float = float(_subtree_size(parents, i))
				if score > best_score:
					best_score = score
					hips = i
		if hips >= 0:
			map["Hips"] = hips
			how["Hips"] = "hierarquia"
	if hips < 0:
		warnings.append("não achei o quadril (nem por nome nem por hierarquia)")
		return
	var hch: PackedInt32Array = _children(parents, hips)
	var legs: Array[PackedInt32Array] = []
	var spine_root: int = -1
	for c: int in hch:
		var chn: PackedInt32Array = _chain(parents, c)
		var ext: Vector2 = _extent(parents, pos, c, up) - Vector2.ONE * pos[hips].dot(up)
		if ext.y < 0.15 * height and ext.x < -0.25 * height:
			legs.append(chn)
		elif ext.y > 0.15 * height and (spine_root < 0 or _subtree_size(parents, c) > _subtree_size(parents, spine_root)):
			spine_root = c
	# frente: dedo do pé (último osso da perna) − tornozelo; lado direito = frente × cima
	var fwd := Vector3(0, 0, 1)
	if legs.size() >= 2 and legs[0].size() >= 4:
		var f: Vector3 = pos[legs[0][3]] - pos[legs[0][2]]
		f -= up * f.dot(up)
		if f.length() > 0.001:
			fwd = f.normalized()
	var right: Vector3 = fwd.cross(up).normalized()
	for leg: PackedInt32Array in legs:
		if leg.size() < 3:
			continue
		var side: String = "R" if (pos[leg[0]] - pos[hips]).dot(right) > 0.0 else "L"
		var keys: Array[String] = ["Thigh" + side, "Shin" + side, "Foot" + side]
		for k: int in 3:
			if int(map[keys[k]]) < 0 and not cls[leg[k]]["extra"]:
				map[keys[k]] = leg[k]
				how[keys[k]] = "hierarquia"
	if spine_root < 0:
		return
	# peito: primeiro osso da coluna com >= 3 filhos (pescoço + 2 braços)
	var sp: PackedInt32Array = _chain(parents, spine_root, 16)
	var chest: int = -1
	for b: int in sp:
		if _children(parents, b).size() >= 3:
			chest = b
			break
	if chest < 0:
		return
	var cch: PackedInt32Array = _children(parents, chest)
	var neck_root: int = -1
	var best_up: float = -1e9
	for c: int in cch:
		var lateral: float = absf((pos[c] - pos[chest]).dot(right))
		var score: float = (pos[_chain(parents, c)[-1]] - pos[chest]).dot(up) - 2.0 * lateral
		if score > best_up:
			best_up = score
			neck_root = c
	if neck_root >= 0:
		var nc: PackedInt32Array = _chain(parents, neck_root)
		if int(map["Neck"]) < 0 and nc.size() >= 2:
			map["Neck"] = nc[0]
			how["Neck"] = "hierarquia"
		if int(map["Head"]) < 0:
			map["Head"] = nc[1] if nc.size() >= 2 else nc[0]
			how["Head"] = "hierarquia"
	for c: int in cch:
		if c == neck_root:
			continue
		var arm: PackedInt32Array = _chain(parents, c)
		var side: String = "R" if (pos[arm[-1]] - pos[chest]).dot(right) > 0.0 else "L"
		# mão = primeiro osso da cadeia com >= 3 filhos (dedos); sem dedos, o 4º (ou o 3º sem clavícula)
		var hand_k: int = -1
		for k: int in arm.size():
			if _children(parents, arm[k]).size() >= 3:
				hand_k = k
				break
		if hand_k < 0:
			hand_k = mini(3, arm.size() - 1)
		if hand_k < 2:
			continue
		var keys: Array[String] = ["Hand" + side, "Forearm" + side, "UpperArm" + side]
		for k: int in 3:
			if int(map[keys[k]]) < 0:
				map[keys[k]] = arm[hand_k - k]
				how[keys[k]] = "hierarquia"
		if hand_k >= 3 and int(map["Shoulder" + side]) < 0:
			map["Shoulder" + side] = arm[hand_k - 3]
			how["Shoulder" + side] = "hierarquia"


## Spine = 1º osso de coluna depois do quadril; Chest = o osso de coluna (depois do 1º) cuja altura relativa entre
## quadril e pescoço fica mais perto de CHEST_RATIO (contrato: 0,54) e que é ancestral do pescoço/ombros.
static func _map_spine(parents: PackedInt32Array, pos: PackedVector3Array, cls: Array[Dictionary], map: Dictionary,
		how: Dictionary) -> void:
	var hips: int = int(map["Hips"])
	if hips < 0:
		return
	var top: int = int(map["Neck"])
	if top < 0:
		top = int(map["Head"])
	if top < 0:
		top = maxi(int(map["UpperArmL"]), int(map["UpperArmR"]))
	if top < 0:
		return
	# caminho do topo até o quadril
	var path := PackedInt32Array()
	var p: int = parents[top]
	while p >= 0 and p != hips:
		path.insert(0, p)
		p = parents[p]
	if p != hips:
		return
	# todos os ossos do caminho contam como coluna (com nome de coluna ou não); ignora os que são "ombro"
	var cand := PackedInt32Array()
	for b: int in path:
		if str(cls[b]["slot"]) in ["", "spine"] and not bool(cls[b]["extra"]):
			cand.append(b)
	if cand.is_empty():
		return
	var y0: float = pos[hips].y
	var y1: float = pos[top].y
	var named: bool = int(map["Spine"]) >= 0
	if not named:
		map["Spine"] = cand[0]
		how["Spine"] = "nome" if str(cls[cand[0]]["slot"]) == "spine" else "hierarquia"
	if int(map["Chest"]) < 0 and cand.size() >= 2:
		var best: int = cand[1]
		var bd: float = 1e9
		for k: int in range(1, cand.size()):
			var r: float = (pos[cand[k]].y - y0) / maxf(y1 - y0, 0.001)
			var d: float = absf(r - CHEST_RATIO)
			if d < bd:
				bd = d
				best = cand[k]
		map["Chest"] = best
		how["Chest"] = "nome" if str(cls[best]["slot"]) == "spine" else "hierarquia"
