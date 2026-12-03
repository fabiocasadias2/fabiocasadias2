class_name TrainingPlan
extends RefCounted
## Plano de treino semanal do técnico (Etapa 9A). Estado em `career.training`:
##   {focus, intensity "leve"|"normal"|"intensa", individual:{pid: foco}, last_report:{...}}
## Focos: equilibrado, fisico, finalizacao, passe, defesa, tatico, recuperacao, goleiros (+ individuais por jogador).
##
## Efeitos da semana (apply_week), para cada jogador disponível do elenco (lesionados só recuperam):
##   XP de treino = Progression.training_xp(nota) · intensidade (0,6 | 1 | 1,35) · Personality.training_factor ·
##     (1 + Formador·[≤21 anos]) · estrutura (0,85 + 0,05·prestígio); nota = 5,5 + profissionalismo·0,12 ± ruído.
##     O XP vai para o jogador (`xp`) e é gasto NA HORA nos atributos do foco (Progression.upgrade respeita o teto
##     de potencial/idade) — o treino muda atributos e overall de verdade.
##   condição física: +28 leve | +22 normal | +15 intensa | +35 recuperação (+Preparador), máx. 100.
##   risco de lesão por jogador: 0,2 % | 0,6 % | 1,4 % · Personality.injury_factor · (1 − Preparador·0,2·…); 0 na recuperação.
##   familiaridade tática (world.teams[clube].familiarity): +12 no foco tático, +3 nos demais (+Estrategista).
##   moral: intensa −1 para pouco profissionais; recuperação +1.

const FOCI: Dictionary = {
	"equilibrado": {"name": "Equilibrado", "attrs": []},
	"fisico": {"name": "Físico", "attrs": ["velocidade", "aceleracao", "folego", "forca", "agilidade"]},
	"finalizacao": {"name": "Finalização", "attrs": ["finalizacao", "forca_chute", "chute_longe", "posicionamento"]},
	"passe": {"name": "Passe", "attrs": ["passe_curto", "passe_longo", "visao", "cruzamento", "controle_bola"]},
	"defesa": {"name": "Defesa", "attrs": ["marcacao", "desarme", "interceptacao", "carrinho", "cabeceio"]},
	"tatico": {"name": "Tático", "attrs": ["posicionamento", "visao", "compostura", "reacao"]},
	"recuperacao": {"name": "Recuperação", "attrs": []},
	"goleiros": {"name": "Goleiros", "attrs": ["gol_reflexo", "gol_mergulho", "gol_manejo", "gol_posicionamento", "gol_reposicao"]},
	"bola_parada": {"name": "Bola parada", "attrs": ["cobranca_falta", "curva", "penalti", "cruzamento"]},
	"drible": {"name": "Drible", "attrs": ["drible", "controle_bola", "agilidade", "equilibrio"]},
}
const INTENSITY: Dictionary = {"leve": 0.6, "normal": 1.0, "intensa": 1.35}
const RECOVERY: Dictionary = {"leve": 28.0, "normal": 22.0, "intensa": 15.0}
const INJURY_RISK: Dictionary = {"leve": 0.002, "normal": 0.006, "intensa": 0.014}


static func state(c: Dictionary) -> Dictionary:
	if not c.has("training") or not (c["training"] is Dictionary):
		c["training"] = {}
	var t: Dictionary = c["training"]
	if not t.has("focus"):
		t["focus"] = "equilibrado"
	if not t.has("intensity"):
		t["intensity"] = "normal"
	if not t.has("individual") or not (t["individual"] is Dictionary):
		t["individual"] = {}
	if not t.has("last_report"):
		t["last_report"] = {}
	return t


## Define o plano. {ok, reason}
static func set_plan(c: Dictionary, focus: String, intensity: String) -> Dictionary:
	if not FOCI.has(focus):
		return {"ok": false, "reason": "Foco inválido"}
	if not INTENSITY.has(intensity):
		return {"ok": false, "reason": "Intensidade inválida"}
	var t: Dictionary = state(c)
	t["focus"] = focus
	t["intensity"] = intensity
	return {"ok": true, "reason": ""}


static func set_individual(c: Dictionary, pid: String, focus: String) -> void:
	var ind: Dictionary = state(c)["individual"]
	if focus == "" or not FOCI.has(focus):
		ind.erase(pid)
	else:
		ind[pid] = focus


static func _attrs_for(p: Dictionary, focus: String) -> Array:
	var attrs: Array = (FOCI.get(focus, {}) as Dictionary).get("attrs", [])
	var gk: bool = str(p.get("position", "")) == "GOL"
	if focus == "equilibrado" or attrs.is_empty():
		return Progression.recommended_upgrades(p, 4)
	if gk and focus != "goleiros" and focus != "fisico":
		return ["gol_reflexo", "gol_posicionamento"]
	return attrs


## Aplica a semana de treino ao elenco do técnico. Retorna o relatório {gains:{pid:[attrs]}, injuries:[pid],
## fitness_avg, familiarity, xp_total}.
static func apply_week(world: Dictionary, c: Dictionary, tid: String, rng: RandomNumberGenerator) -> Dictionary:
	var st: Dictionary = state(c)
	var focus: String = str(st["focus"])
	var inten: String = str(st["intensity"])
	var recovering: bool = focus == "recuperacao"
	var mult: float = float(INTENSITY.get(inten, 1.0))
	var prestige: int = int(GameData.get_team(tid).get("prestige", 2))
	var facility: float = 0.85 + 0.05 * float(prestige)
	var youth_b: float = ManagerProgression.bonus(c, "youth")
	var fit_b: float = ManagerProgression.bonus(c, "fitness")
	var report: Dictionary = {"gains": {}, "injuries": [], "fitness_avg": 0.0, "familiarity": 0.0, "xp_total": 0,
		"focus": focus, "intensity": inten, "week": int(world["abs_week"])}
	var squad: Array[Dictionary] = CompetitionRunner.team_squad(world, tid)
	var fsum: float = 0.0
	for p: Dictionary in squad:
		var pid: String = str(p["id"])
		var rec: float = 35.0 if recovering else float(RECOVERY.get(inten, 22.0))
		p["fitness"] = clampi(roundi(float(p.get("fitness", 100)) + rec + fit_b), 20, 100)
		fsum += float(p["fitness"])
		if int(p.get("injury_weeks", 0)) > 0:
			continue
		if recovering:
			p["morale"] = clampi(int(p.get("morale", 70)) + 1, 5, 100)
			continue
		var prof: int = Personality.value(p, "professionalism")
		var score: float = clampf(5.5 + float(prof) * 0.12 + rng.randfn(0.0, 0.8), 2.0, 10.0)
		var xp: float = float(Progression.training_xp(score, p)) * mult * Personality.training_factor(p) * facility
		if int(p.get("age", 25)) <= 21:
			xp *= 1.0 + youth_b * 0.4
		var pf: String = str((st["individual"] as Dictionary).get(pid, focus))
		Progression.add_xp(p, roundi(xp))
		report["xp_total"] = int(report["xp_total"]) + roundi(xp)
		var gained: Array = []
		var attrs: Array = _attrs_for(p, pf)
		var guard: int = 0
		while guard < 6 and not attrs.is_empty():
			guard += 1
			# atributo do foco mais barato que ainda pode subir
			var best: String = ""
			var bc: int = 1 << 30
			for a: Variant in attrs:
				var chk: Dictionary = Progression.can_upgrade(p, str(a))
				if bool(chk["ok"]) and int(chk["cost"]) < bc:
					bc = int(chk["cost"])
					best = str(a)
			if best == "" or not Progression.upgrade(p, best):
				break
			gained.append(best)
		if not gained.is_empty():
			(report["gains"] as Dictionary)[pid] = gained
		if inten == "intensa" and prof <= 7:
			p["morale"] = clampi(int(p.get("morale", 70)) - 1, 5, 100)
		var risk: float = float(INJURY_RISK.get(inten, 0.006)) * Personality.injury_factor(p) * (1.0 - fit_b / 3.0 * 0.2) \
			* Traits.modifier(p, "injury_risk")
		if rng.randf() < risk:
			var wks: int = int(RngUtil.weighted_pick(rng, [1, 2, 3, 5], [45, 30, 15, 10]))
			p["injury_weeks"] = wks
			world["injured"][pid] = true
			world["teams"][tid]["dirty"] = true
			(report["injuries"] as Array).append(pid)
			CareerEvents.record(c, "injury", {"pid": pid, "name": p["display_name"], "team": tid, "weeks": wks, "cause": "treino"},
				[tid], [pid])
	report["fitness_avg"] = snappedf(fsum / maxf(float(squad.size()), 1.0), 0.1)
	var t: Dictionary = world["teams"][tid]
	var fam_gain: float = (12.0 if focus == "tatico" else 3.0) * (1.0 + ManagerProgression.bonus(c, "tactics"))
	t["familiarity"] = clampf(float(t.get("familiarity", 60.0)) + fam_gain, 0.0, 100.0)
	report["familiarity"] = t["familiarity"]
	st["last_report"] = report
	return report
