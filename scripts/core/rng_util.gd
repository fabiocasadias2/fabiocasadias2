class_name RngUtil
extends RefCounted
## RNG determinístico a partir de seeds em texto (ex.: "flamengo_2026").
## O hash é um FNV-1a próprio (estável entre versões do Godot e plataformas),
## então o mesmo texto SEMPRE gera a mesma sequência.
##
##   var rng := RngUtil.make("team_br_01:2026")
##   var nome: String = RngUtil.pick(rng, nomes)
##   if RngUtil.chance(rng, 0.25): ...

const FNV_OFFSET := 2166136261
const FNV_PRIME := 16777619
const MASK32 := 0xFFFFFFFF


## Hash FNV-1a 32 bits de uma string (UTF-8).
static func hash32(text: String) -> int:
	var h: int = FNV_OFFSET
	for b: int in text.to_utf8_buffer():
		h = ((h ^ b) * FNV_PRIME) & MASK32
	return h


## Seed de 64 bits (duas passadas FNV com sal diferente) — boa dispersão para RandomNumberGenerator.
static func hash_seed(text: String) -> int:
	var a: int = hash32(text)
	var b: int = hash32("#" + text + "@rae")
	return (a << 32) | b


## Cria um RandomNumberGenerator já semeado pelo texto.
static func make(seed_text: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash_seed(seed_text)
	return rng


## Deriva um RNG filho (ex.: um por jogador) sem consumir o estado do pai.
static func derive(seed_text: String, sub_key: String) -> RandomNumberGenerator:
	return make(seed_text + "/" + sub_key)


static func chance(rng: RandomNumberGenerator, probability: float) -> bool:
	return rng.randf() < probability


static func pick(rng: RandomNumberGenerator, items: Array) -> Variant:
	if items.is_empty():
		return null
	return items[rng.randi_range(0, items.size() - 1)]


## Escolha ponderada. `weights` com o mesmo tamanho de `items`. Retorna null se vazio.
static func weighted_pick(rng: RandomNumberGenerator, items: Array, weights: Array) -> Variant:
	if items.is_empty() or items.size() != weights.size():
		return null
	var total: float = 0.0
	for w: Variant in weights:
		total += maxf(float(w), 0.0)
	if total <= 0.0:
		return pick(rng, items)
	var r: float = rng.randf() * total
	for i: int in items.size():
		r -= maxf(float(weights[i]), 0.0)
		if r <= 0.0:
			return items[i]
	return items[items.size() - 1]


## Embaralha (Fisher-Yates) e devolve uma CÓPIA.
static func shuffled(rng: RandomNumberGenerator, items: Array) -> Array:
	var out: Array = items.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = out[i]
		out[i] = out[j]
		out[j] = tmp
	return out


## Inteiro com distribuição aproximadamente normal, limitado a [lo, hi].
static func normal_int(rng: RandomNumberGenerator, mean: float, deviation: float, lo: int, hi: int) -> int:
	return clampi(roundi(rng.randfn(mean, deviation)), lo, hi)


## Id curto determinístico (hex) a partir de um texto.
static func short_id(text: String) -> String:
	return "%08x" % hash32(text)
