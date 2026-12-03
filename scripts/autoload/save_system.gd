extends Node
## SaveSystem — saves de carreira em JSON (autoload "SaveSystem").
## Arquivos: user://saves/slot_N.json (N = 1..MAX_SLOTS). Slot 0 = autosave de emergência
## quando não há slot atual.
##
##   SaveSystem.save_career(1)            -> bool
##   SaveSystem.load_career(1)            -> bool (preenche GameState.mode/career/return_scene)
##   SaveSystem.list_slots()              -> Array[Dictionary] {slot, exists, saved_at, mode, summary, version}
##   SaveSystem.delete_slot(1)
##   SaveSystem.autosave()                (usa current_slot; chamado após cada partida de carreira)
##
## Formato do arquivo: {version, saved_at (unix), saved_at_text, mode, summary, state:{GameState.to_dict()}, world_file}
## v3: o mundo das competições (GameData.world) vai junto, em binário: user://saves/world_N.bin
## (CompetitionRunner.save_world/load_world). `world_file` = "" quando o save não tem mundo.
## Migração: `_migrate(data)` sobe versões antigas passo a passo até SAVE_VERSION.
## v4 (Carreira de Técnico, 9A): o world carregado passa por `ManagerCareer.migrate_world` (personalidade em todos os
## jogadores, listas de livres/empréstimos) e a carreira de técnico por `ManagerCareer.migrate`.
## Para quem estender `career`: coloque um texto curto em career["summary"] (ex.: "João Silva — Alviverde (2027)"),
## ele aparece na lista de slots.

signal saved(slot: int)
signal loaded(slot: int)

const SAVE_VERSION := 4
const MAX_SLOTS := 5
const AUTOSAVE_SLOT := 0

## Pasta dos saves (testes trocam para outra pasta).
var saves_dir: String = "user://saves/"
## Slot em uso pela carreira atual (-1 = nenhum).
var current_slot: int = -1
## Liga/desliga o autosave automático após partidas.
var autosave_enabled: bool = true


func _ready() -> void:
	GameState.match_finished.connect(_on_match_finished)


func slot_path(slot: int) -> String:
	return saves_dir.path_join("slot_%d.json" % slot)


func world_path(slot: int) -> String:
	return saves_dir.path_join("world_%d.bin" % slot)


func save_career(slot: int) -> bool:
	if slot < 0 or slot > MAX_SLOTS:
		push_warning("SaveSystem: slot inválido %d" % slot)
		return false
	var now: int = int(Time.get_unix_time_from_system())
	var career: Dictionary = GameState.career
	var data: Dictionary = {
		"version": SAVE_VERSION,
		"saved_at": now,
		"saved_at_text": Time.get_datetime_string_from_unix_time(now, true),
		"mode": GameState.mode,
		"summary": str(career.get("summary", _default_summary())),
		"state": GameState.to_dict(),
		"world_file": "",
	}
	if GameState.is_career() and GameData.has_world():
		if CompetitionRunner.save_world(GameData.world, world_path(slot)):
			data["world_file"] = world_path(slot).get_file()
	var ok: bool = JsonUtil.save_file(slot_path(slot), data)
	if ok:
		if slot != AUTOSAVE_SLOT:
			current_slot = slot
		saved.emit(slot)
	return ok


func load_career(slot: int) -> bool:
	var data: Variant = read_slot(slot)
	if not (data is Dictionary) or (data as Dictionary).is_empty():
		return false
	var wf: String = str(data.get("world_file", ""))
	if wf != "":
		var w: Dictionary = CompetitionRunner.load_world(saves_dir.path_join(wf))
		if w.is_empty():
			push_warning("SaveSystem: mundo do slot %d não carregou" % slot)
			return false
		ManagerCareer.migrate_world(w)
		GameData.world = w
		GameData.world_changed.emit()
	GameState.from_dict(data.get("state", {}))
	if str(GameState.career.get("kind", "")) == ManagerCareer.KIND:
		GameState.career = ManagerCareer.migrate(GameState.career)
	if slot != AUTOSAVE_SLOT:
		current_slot = slot
	loaded.emit(slot)
	return true


## Lê e migra um slot sem aplicar ao GameState. {} se não existir/for inválido.
func read_slot(slot: int) -> Dictionary:
	var raw: Variant = JsonUtil.load_file(slot_path(slot), null)
	if not (raw is Dictionary):
		return {}
	var data: Dictionary = JsonUtil.normalize_numbers(raw)
	return _migrate(data)


func has_slot(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func list_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: int in range(1, MAX_SLOTS + 1):
		var info: Dictionary = {"slot": slot, "exists": false, "saved_at": 0, "saved_at_text": "", "mode": "", "summary": "Vazio", "version": 0}
		if has_slot(slot):
			var data: Dictionary = read_slot(slot)
			if not data.is_empty():
				info["exists"] = true
				info["saved_at"] = int(data.get("saved_at", 0))
				info["saved_at_text"] = str(data.get("saved_at_text", ""))
				info["mode"] = str(data.get("mode", ""))
				info["summary"] = str(data.get("summary", ""))
				info["version"] = int(data.get("version", 0))
			else:
				info["summary"] = "Save corrompido"
		out.append(info)
	return out


func delete_slot(slot: int) -> bool:
	var p: String = slot_path(slot)
	if not FileAccess.file_exists(p):
		return false
	if current_slot == slot:
		current_slot = -1
	if FileAccess.file_exists(world_path(slot)):
		DirAccess.remove_absolute(world_path(slot))
	return DirAccess.remove_absolute(p) == OK


## Salva no slot atual (ou no slot 0 de emergência). Só salva em modos de carreira.
func autosave() -> bool:
	if not GameState.is_career():
		return false
	return save_career(current_slot if current_slot > 0 else AUTOSAVE_SLOT)


## Primeiro slot vazio (1..MAX_SLOTS) ou -1.
func first_free_slot() -> int:
	for slot: int in range(1, MAX_SLOTS + 1):
		if not has_slot(slot):
			return slot
	return -1


func _on_match_finished(_result: Dictionary) -> void:
	if autosave_enabled and GameState.is_career():
		# A carreira normalmente atualiza `career` ao processar o resultado; adia 1 frame.
		autosave.call_deferred()


func _default_summary() -> String:
	match GameState.mode:
		"career_player": return "Carreira de Jogador"
		"career_manager": return "Carreira de Técnico"
	return "Jogo salvo"


# ------------------------------------------------------------------------------------ Migração

func _migrate(data: Dictionary) -> Dictionary:
	var v: int = int(data.get("version", 1))
	if v > SAVE_VERSION:
		push_warning("SaveSystem: save de versão mais nova (%d > %d); tentando ler assim mesmo" % [v, SAVE_VERSION])
		return data
	while v < SAVE_VERSION:
		match v:
			1:
				data = _migrate_v1_to_v2(data)
			2:
				data = _migrate_v2_to_v3(data)
			3:
				data = _migrate_v3_to_v4(data)
		v += 1
		data["version"] = v
	return data


## v1 guardava {version, mode, career} sem "state"/"summary".
func _migrate_v1_to_v2(data: Dictionary) -> Dictionary:
	if not data.has("state"):
		data["state"] = {
			"mode": data.get("mode", "none"),
			"career": data.get("career", {}),
			"return_scene": GameState.MAIN_MENU,
		}
	data.erase("career")
	if not data.has("summary"):
		data["summary"] = "Jogo salvo"
	if not data.has("saved_at"):
		data["saved_at"] = 0
	return data


## v2 não guardava o mundo das competições: o save segue válido, sem `world_file` (a carreira recria/segue sem).
func _migrate_v2_to_v3(data: Dictionary) -> Dictionary:
	if not data.has("world_file"):
		data["world_file"] = ""
	return data


## v3 → v4: nada muda no JSON além da carreira de técnico (chaves novas); o world é migrado ao carregar.
func _migrate_v3_to_v4(data: Dictionary) -> Dictionary:
	var st: Dictionary = data.get("state", {}) if data.get("state", {}) is Dictionary else {}
	var c: Variant = st.get("career", {})
	if c is Dictionary and str((c as Dictionary).get("kind", "")) == ManagerCareer.KIND:
		st["career"] = ManagerCareer.migrate(c)
	return data
