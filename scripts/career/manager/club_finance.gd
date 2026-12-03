class_name ClubFinance
extends RefCounted
## Finanças dos clubes (Etapa 9A). Fonte única: `GameData.world.teams[tid].finance` (TODOS os clubes; criado sob demanda).
##   {initial, balance, carry, transfer_budget, wage_budget, revenue_base (receita anual de referência),
##    ledger:[{week, kind, amount, text}] (só do clube do técnico, últimos LEDGER_KEEP lançamentos),
##    season:{label, income:{tipo: €}, expense:{tipo: €}}, last_season:{...}}
## Regra de ouro: TODO dinheiro entra/sai por `post()` — então sempre vale
##   balance == initial + carry + Σ ledger.amount   (carry = soma dos lançamentos não guardados/podados)
## e numa transferência o que um clube paga o outro recebe (fee conservada).
##
## Clube do técnico (semanal, `weekly_user`): salários do elenco + do técnico, staff e base (despesas); TV,
## patrocínio e bilheteria dos jogos em casa (receitas; bilheteria = capacidade × ocupação pelo humor da torcida,
## clássico e fase); premiação por posição na liga e por títulos (fim de temporada); transferências.
## Clubes da IA: transferências + resultado operacional anual (receita de referência − folha).

const LEDGER_KEEP := 260
const INCOME_KINDS: Array[String] = ["bilheteria", "tv", "patrocinio", "premiacao", "vendas", "outros"]
const EXPENSE_KINDS: Array[String] = ["salarios", "staff", "base", "compras", "rescisoes", "outros"]
const KIND_NAMES: Dictionary = {"bilheteria": "Bilheteria", "tv": "Direitos de TV", "patrocinio": "Patrocínio",
	"premiacao": "Premiações", "vendas": "Venda de jogadores", "outros": "Outros", "salarios": "Salários",
	"staff": "Comissão e estrutura", "base": "Categorias de base", "compras": "Compra de jogadores", "rescisoes": "Rescisões"}


static func wage_bill(world: Dictionary, tid: String) -> int:
	var total: int = 0
	var t: Dictionary = world["teams"].get(tid, {})
	for pid: Variant in t.get("squad", []):
		total += int((world["players"].get(str(pid), {}) as Dictionary).get("wage", 0))
	return total


## Cria (se faltar) as finanças do clube a partir de teams.json (budget/prestígio) e da folha atual.
static func ensure(world: Dictionary, tid: String) -> Dictionary:
	var t: Dictionary = world["teams"].get(tid, {})
	if t.is_empty():
		return {}
	if t.get("finance", null) is Dictionary and not (t["finance"] as Dictionary).is_empty():
		return t["finance"]
	var team: Dictionary = GameData.get_team(tid)
	var budget: float = float(team.get("budget", 5_000_000))
	var wages_year: float = float(wage_bill(world, tid)) * 52.0
	var revenue: float = wages_year * 1.12 + budget * 0.12
	var bal: int = Ratings.round_money(budget * 0.5)
	var f: Dictionary = {
		"initial": bal, "balance": bal, "carry": 0,
		"transfer_budget": Ratings.round_money(budget * 0.3),
		"wage_budget": Ratings.round_money(float(wage_bill(world, tid)) * 1.1),
		"revenue_base": int(revenue), "ledger": [],
		"season": _empty_season(""), "last_season": {},
	}
	t["finance"] = f
	return f


static func _empty_season(label: String) -> Dictionary:
	var inc: Dictionary = {}
	for k: String in INCOME_KINDS:
		inc[k] = 0
	var exp: Dictionary = {}
	for k2: String in EXPENSE_KINDS:
		exp[k2] = 0
	return {"label": label, "income": inc, "expense": exp}


## Lança um valor (positivo = receita, negativo = despesa) no clube. `keep` = guardar no extrato (clube do técnico).
static func post(world: Dictionary, tid: String, kind: String, amount: int, text: String, keep: bool = false) -> void:
	var f: Dictionary = ensure(world, tid)
	if f.is_empty() or amount == 0:
		return
	f["balance"] = int(f["balance"]) + amount
	var season: Dictionary = f["season"]
	if amount > 0:
		var inc: Dictionary = season["income"]
		inc[kind] = int(inc.get(kind, 0)) + amount
	else:
		var exp: Dictionary = season["expense"]
		exp[kind] = int(exp.get(kind, 0)) - amount
	if keep:
		var led: Array = f["ledger"]
		led.append({"week": int(world.get("abs_week", 0)), "kind": kind, "amount": amount, "text": text})
		while led.size() > LEDGER_KEEP:
			f["carry"] = int(f["carry"]) + int((led[0] as Dictionary)["amount"])
			led.remove_at(0)
	else:
		f["carry"] = int(f["carry"]) + amount


## Verifica a regra de ouro (testes): balance == initial + carry + Σ ledger.
static func consistent(world: Dictionary, tid: String) -> bool:
	var f: Dictionary = ensure(world, tid)
	var s: int = int(f["initial"]) + int(f["carry"])
	for e: Variant in f["ledger"]:
		s += int((e as Dictionary)["amount"])
	return s == int(f["balance"])


## Pagamento de transferência entre dois clubes (atômico do ponto de vista do dinheiro).
static func transfer_fee(world: Dictionary, buyer: String, seller: String, fee: int, text: String, user_team: String) -> void:
	if fee <= 0:
		return
	post(world, buyer, "compras", -fee, text, buyer == user_team)
	var fb: Dictionary = ensure(world, buyer)
	if not fb.is_empty():
		fb["transfer_budget"] = maxi(int(fb["transfer_budget"]) - fee, 0)
	if world["teams"].has(seller):
		post(world, seller, "vendas", fee, text, seller == user_team)
		var fs: Dictionary = ensure(world, seller)
		# parte da venda volta para o orçamento de contratações
		fs["transfer_budget"] = int(fs["transfer_budget"]) + int(float(fee) * 0.5)


## Uma semana do clube do técnico. `home_games` = [{ref, rival, ko_slots, comp_kind}] dos jogos em casa da semana.
## `manager_wage` = salário semanal do técnico; `fans` = humor da torcida (0..100).
static func weekly_user(world: Dictionary, tid: String, home_games: Array, manager_wage: int, fans: float) -> Dictionary:
	var f: Dictionary = ensure(world, tid)
	var rev: float = float(f["revenue_base"])
	var report: Dictionary = {"income": 0, "expense": 0}
	var wages: int = wage_bill(world, tid) + manager_wage
	var items: Array = [
		["salarios", -wages, "Folha salarial da semana"],
		["staff", -int(rev * 0.07 / 52.0), "Comissão técnica e estrutura"],
		["base", -int(rev * 0.025 / 52.0), "Categorias de base"],
		["tv", int(rev * 0.42 / 52.0), "Cota semanal de TV"],
		["patrocinio", int(rev * 0.22 / 52.0), "Patrocínio"],
	]
	var cap: int = int(GameData.get_team(tid).get("stadium", {}).get("capacity", 20000))
	for g: Variant in home_games:
		var gd: Dictionary = g
		var occ: float = clampf(0.45 + fans * 0.005 + (0.15 if bool(gd.get("rival", false)) else 0.0)
			+ (0.1 if int(gd.get("ko_slots", 0)) in [2, 4] else 0.0), 0.3, 1.0)
		var per_game: float = rev * 0.36 / 25.0
		var ticket: int = int(per_game * occ / 0.75)
		items.append(["bilheteria", ticket, "Bilheteria (%d%% de %d lugares)" % [roundi(occ * 100.0), cap]])
	for it: Array in items:
		var amount: int = int(it[1])
		post(world, tid, str(it[0]), amount, str(it[2]), true)
		if amount > 0:
			report["income"] = int(report["income"]) + amount
		else:
			report["expense"] = int(report["expense"]) - amount
	return report


## Premiação de fim de temporada pela posição na liga (1º leva tudo, último quase nada) e por título.
static func season_prize(world: Dictionary, tid: String, position: int, teams: int, trophies: int, user_team: String) -> int:
	var f: Dictionary = ensure(world, tid)
	if f.is_empty():
		return 0
	var rev: float = float(f["revenue_base"])
	var share: float = 1.0 - float(clampi(position, 1, maxi(teams, 2)) - 1) / float(maxi(teams - 1, 1))
	var prize: int = int(rev * (0.04 + 0.16 * share)) + int(rev * 0.12) * trophies
	post(world, tid, "premiacao", prize, "Premiação da temporada (%dº lugar%s)" % [position, ", %d título(s)" % trophies if trophies > 0 else ""],
		tid == user_team)
	return prize


## Novo orçamento da temporada (decidido pela diretoria): parte do saldo + reinvestimento; folha com folga de 8–15 %.
static func new_season_budget(world: Dictionary, tid: String, board_confidence: float, label: String) -> Dictionary:
	var f: Dictionary = ensure(world, tid)
	var team: Dictionary = GameData.get_team(tid)
	var budget: float = float(team.get("budget", 5_000_000))
	var bal: float = float(f["balance"])
	var tb: float = budget * 0.22 + maxf(bal - budget * 0.25, 0.0) * 0.35
	tb *= 0.8 + clampf(board_confidence, 0.0, 100.0) * 0.004
	if bal < 0.0:
		tb = maxf(tb + bal * 0.5, 0.0)
	f["transfer_budget"] = Ratings.round_money(maxf(tb, 0.0))
	var bill: float = float(wage_bill(world, tid))
	f["wage_budget"] = Ratings.round_money(maxf(bill * (1.08 + clampf(board_confidence, 0.0, 100.0) * 0.0007), float(f["revenue_base"]) / 52.0 * 0.6))
	f["last_season"] = (f["season"] as Dictionary).duplicate(true)
	f["season"] = _empty_season(label)
	return {"transfer_budget": int(f["transfer_budget"]), "wage_budget": int(f["wage_budget"])}


## Clubes da IA: resultado operacional anual (receita − folha, com ruído) e orçamento para as janelas.
static func ai_yearly(world: Dictionary, tid: String, rng: RandomNumberGenerator) -> void:
	var f: Dictionary = ensure(world, tid)
	if f.is_empty():
		return
	var result: float = float(f["revenue_base"]) - float(wage_bill(world, tid)) * 52.0
	result *= rng.randf_range(0.6, 1.2)
	post(world, tid, "outros" if result >= 0.0 else "salarios", int(result), "Resultado operacional anual")
	var budget: float = float(GameData.get_team(tid).get("budget", 5_000_000))
	var bal: float = float(f["balance"])
	f["transfer_budget"] = Ratings.round_money(maxf(budget * 0.25 + maxf(bal - budget * 0.3, 0.0) * 0.4, 0.0))
	f["wage_budget"] = Ratings.round_money(float(wage_bill(world, tid)) * 1.1)
	f["last_season"] = (f["season"] as Dictionary).duplicate(true)
	f["season"] = _empty_season(str(CompetitionRunner.current_year(world)))


## Resumo para a UI: {balance, transfer_budget, wage_budget, wage_bill, season:{income, expense, totals}, ledger(últimos n)}.
static func summary(world: Dictionary, tid: String, n: int = 20) -> Dictionary:
	var f: Dictionary = ensure(world, tid)
	if f.is_empty():
		return {}
	var season: Dictionary = f["season"]
	var ti: int = 0
	var te: int = 0
	for k: Variant in season["income"]:
		ti += int(season["income"][k])
	for k2: Variant in season["expense"]:
		te += int(season["expense"][k2])
	var led: Array = f["ledger"]
	return {"balance": int(f["balance"]), "transfer_budget": int(f["transfer_budget"]), "wage_budget": int(f["wage_budget"]),
		"wage_bill": wage_bill(world, tid), "revenue_base": int(f["revenue_base"]), "season": season.duplicate(true),
		"season_income": ti, "season_expense": te, "season_result": ti - te,
		"ledger": led.slice(maxi(led.size() - n, 0)).duplicate(true)}
