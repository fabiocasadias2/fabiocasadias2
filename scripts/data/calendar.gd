class_name SeasonCalendar
extends RefCounted
## Calendário unificado por SEMANAS.
##
## Linha do tempo: `abs_week` (inteiro) conta semanas desde a semana 0 de `base_year` (= start_year - 1 do mundo).
## Cada ano tem 52 semanas: semana 0 começa na primeira segunda-feira de janeiro. Dia 0 = segunda ... 6 = domingo.
##   year = base_year + abs_week / 52 ; week_of_year = abs_week % 52
##
## Dois calendários de clubes convivem na mesma linha do tempo:
##   - "anual"   (Brasil, Argentina, Uruguai, Colômbia, Chile, EUA, Japão, Coreia): edição = ano civil (ex.: "2027").
##   - "europeu" (Europa, México, Arábia, Marrocos, Nigéria): edição começa em agosto do ano Y e termina em maio de
##     Y+1 (ex.: "2026/27"). As datas das competições são semanas RELATIVAS ao início do ano Y (podem passar de 52).
## Seleções ("selecoes"): datas FIFA nas semanas 11 (mar), 23 (jun), 36 (set), 41 (out) e 46 (nov), com jogos na
## quinta (dia 3) e no domingo (dia 6). Copa do Mundo nos anos Y % 4 == 2 (2026, 2030...) nas semanas 23–28 (todas
## as ligas param). Eurocopa e Copa América nos anos Y % 4 == 0 nas semanas 24–27 (ligas da CONMEBOL/CONCACAF param).
## Virada de temporada (evolução/aposentadoria/novos jovens): fim da semana 27 (início de julho).
## Dias usados: liga no domingo (6) e, se precisar, quarta (2) ou sexta (4); copas nacionais e continental principal
## na quarta (2); segunda continental na quinta (3); finais no sábado (5).

const WEEKS_PER_YEAR := 52
const FIFA_WEEKS: Array[int] = [11, 23, 36, 41, 46]
const WORLD_CUP_WEEKS: Array[int] = [23, 24, 25, 26, 27, 28]
const NATIONS_CUP_WEEKS: Array[int] = [24, 25, 26, 27]
const YEARLY_UPDATE_WEEK := 27
const DAY_NAMES: Array[String] = ["seg", "ter", "qua", "qui", "sex", "sáb", "dom"]
const DAY_NAMES_LONG: Array[String] = ["segunda-feira", "terça-feira", "quarta-feira", "quinta-feira", "sexta-feira", "sábado", "domingo"]
const MONTH_NAMES: Array[String] = ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro",
	"outubro", "novembro", "dezembro"]
const LEAGUE_DAY := 6
const MIDWEEK_DAY := 2
const FALLBACK_DAY := 4


static func year_of(base_year: int, abs_week: int) -> int:
	return base_year + floori(float(abs_week) / float(WEEKS_PER_YEAR))


static func week_of_year(abs_week: int) -> int:
	return posmod(abs_week, WEEKS_PER_YEAR)


static func to_abs(base_year: int, year: int, week: int) -> int:
	return (year - base_year) * WEEKS_PER_YEAR + week


static func is_world_cup_year(year: int) -> bool:
	return posmod(year, 4) == 2


static func is_nations_cup_year(year: int) -> bool:
	return posmod(year, 4) == 0


static func is_fifa_week(week: int) -> bool:
	return week in FIFA_WEEKS


## true se a competição (def com `years`) tem edição começando no ano `year`.
static func runs_in_year(def: Dictionary, year: int) -> bool:
	var y: Dictionary = def.get("years", {"every": 1})
	if y.has("mod"):
		return posmod(year, int(y["mod"])) == int(y.get("rem", 0))
	return posmod(year, int(y.get("every", 1))) == 0


## Rótulo da temporada: "2026/27" (europeu) ou "2026".
static func season_label(calendar: String, year: int) -> String:
	if calendar == "europeu":
		return "%d/%02d" % [year, posmod(year + 1, 100)]
	return str(year)


## Data real {year, month, day, weekday} da (ano, semana, dia 0=segunda).
static func date_of(year: int, week: int, day: int = 0) -> Dictionary:
	var jan1: int = Time.get_unix_time_from_datetime_dict({"year": year, "month": 1, "day": 1, "hour": 12, "minute": 0, "second": 0})
	var wd: int = int(Time.get_datetime_dict_from_unix_time(jan1)["weekday"])  # 0 = domingo
	var to_monday: int = posmod(1 - wd, 7)
	var t: int = jan1 + (to_monday + week * 7 + day) * 86400
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(t)
	return {"year": int(d["year"]), "month": int(d["month"]), "day": int(d["day"]), "weekday": day}


## "qua, 14/01/2027"
static func date_label(year: int, week: int, day: int = 0) -> String:
	var d: Dictionary = date_of(year, week, day)
	return "%s, %02d/%02d/%d" % [DAY_NAMES[clampi(day, 0, 6)], d["day"], d["month"], d["year"]]


## "Semana 3 · janeiro de 2027"
static func week_label(year: int, week: int) -> String:
	var d: Dictionary = date_of(year, week, 2)
	return "Semana %d · %s de %d" % [week + 1, MONTH_NAMES[int(d["month"]) - 1], int(d["year"])]


static func month_of_week(year: int, week: int) -> int:
	return int(date_of(year, week, 2)["month"])


## Semanas absolutas bloqueadas para ligas do país (datas FIFA + torneios de seleções), no intervalo [from, to].
static func league_blocked(base_year: int, confederation: String, from_abs: int, to_abs: int) -> Dictionary:
	var out: Dictionary = {}
	for w: int in range(from_abs, to_abs + 1):
		var y: int = year_of(base_year, w)
		var wk: int = week_of_year(w)
		if wk in FIFA_WEEKS:
			out[w] = true
		elif is_world_cup_year(y) and wk in WORLD_CUP_WEEKS:
			out[w] = true
		elif is_nations_cup_year(y) and wk in NATIONS_CUP_WEEKS and (confederation == "CONMEBOL" or confederation == "CONCACAF"):
			out[w] = true
	return out


## Escolhe `n` itens espaçados uniformemente de `items` (mantém a ordem).
static func spread(items: Array, n: int) -> Array:
	if n <= 0:
		return []
	if n >= items.size():
		return items.duplicate()
	var out: Array = []
	if n == 1:
		out.append(items[items.size() / 2])
		return out
	for i: int in n:
		out.append(items[roundi(float(i) * float(items.size() - 1) / float(n - 1))])
	return out


## Aloca `count` datas [abs_week, dia] para rodadas de liga/fase automática.
##   window/limit: [ini, fim] em semanas absolutas (limit = até onde pode estender se faltar data).
##   blocked: {abs_week: true} (sem jogo de clube), reserved: {abs_week: true} (meio de semana ocupado por copas).
##   after: só datas com (abs_week*10 + dia) > after.
## Prioridade: domingos espalhados na janela; depois quartas livres; depois janela estendida; por fim sextas.
static func allocate(count: int, window: Array, limit: Array, blocked: Dictionary, reserved: Dictionary, after: int = -1) -> Array:
	var a: int = int(window[0])
	var b: int = int(window[1])
	var la: int = mini(int(limit[0]), a)
	var lb: int = maxi(int(limit[1]), b)
	var used: Dictionary = {}
	var chosen: Array = []
	var weekends: Array = []
	for w: int in range(a, b + 1):
		if not blocked.has(w) and w * 10 + LEAGUE_DAY > after:
			weekends.append([w, LEAGUE_DAY])
	if weekends.size() >= count:
		chosen = spread(weekends, count)
		return chosen
	chosen = weekends.duplicate()
	for s: Array in chosen:
		used[int(s[0]) * 10 + int(s[1])] = true
	var need: int = count - chosen.size()
	var mids: Array = []
	for w: int in range(a, b + 1):
		if not blocked.has(w) and not reserved.has(w) and w * 10 + MIDWEEK_DAY > after:
			mids.append([w, MIDWEEK_DAY])
	if mids.size() >= need:
		chosen.append_array(spread(mids, need))
		return _sorted_slots(chosen)
	chosen.append_array(mids)
	need = count - chosen.size()
	# estende a janela (primeiro depois do fim, depois antes do início)
	var ext: Array = []
	for w: int in range(b + 1, lb + 1):
		if not blocked.has(w):
			ext.append([w, LEAGUE_DAY])
	for w: int in range(b + 1, lb + 1):
		if not blocked.has(w) and not reserved.has(w):
			ext.append([w, MIDWEEK_DAY])
	for w: int in range(la, a):
		if not blocked.has(w) and w * 10 + LEAGUE_DAY > after:
			ext.append([w, LEAGUE_DAY])
	for s: Array in ext:
		if need <= 0:
			break
		chosen.append(s)
		need -= 1
	if need > 0:
		var fri: Array = []
		for w: int in range(la, lb + 1):
			if not blocked.has(w) and w * 10 + FALLBACK_DAY > after:
				fri.append([w, FALLBACK_DAY])
		var picked: Array = spread(fri, need)
		chosen.append_array(picked)
		need -= picked.size()
	var w2: int = lb + 1
	while need > 0:
		if not blocked.has(w2):
			chosen.append([w2, LEAGUE_DAY])
			need -= 1
		w2 += 1
	return _sorted_slots(chosen)


static func _sorted_slots(slots: Array) -> Array:
	var out: Array = slots.duplicate()
	out.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) * 10 + int(x[1]) < int(y[0]) * 10 + int(y[1]))
	return out
