class_name CgHead
extends RefCounted
## Gerador da CABEÇA + PESCOÇO (Agente 3D). A forma é um campo de distância (SDF) esculpido com anatomia: crânio
## (abóbada, occipital, frontal), maxila, zigomáticos, mandíbula (ramo, ângulo, corpo, mento), arcos
## superciliares, órbitas, pálpebras, nariz (dorso, ponta, asas, narinas), lábios (tubérculo, filtro, sulco
## mentolabial), bochechas, pescoço (esternocleidomastoides, trapézio, pomo de adão). A malha é uma GRADE
## estruturada (linhas horizontais no rosto, colunas mais densas na frente) projetada no SDF por raios a partir do
## centro da cabeça — mesma topologia para qualquer parâmetro, então os blend shapes saem de graça.
## Olhos: fenda real nas pálpebras (borda com espessura) + globos com córnea em relevo. Orelhas: malha própria
## (hélix, anti-hélix, concha, trago, lóbulo). Boca: sulco entre os lábios.
##
## Espaço local: origem O (centro da cabeça), +X direita, +Y cima, −Z frente, metros (adulto); o corpo aplica
## escala `head` e translação O.

var p: Dictionary
var O: Vector3
var hs: float
var neck_base_y: float     # y local da base do pescoço
var neck_r: float
# parâmetros esculpidos (preenchidos em _setup)
var cr_c: Vector3
var cr_r: Vector3
var occ_c: Vector3
var occ_r: Vector3
var fr_c: Vector3
var fr_r: Vector3
var mx_c: Vector3
var mx_r: Vector3
var zy_c: Vector3
var zy_r: Vector3
var ramus_a: Vector3
var gonion: Vector3
var ment_t: Vector3
var jaw_r: float
var chin_c: Vector3
var chin_r: Vector3
var cheek_c: Vector3
var cheek_r: Vector3
var brow_a: Vector3
var brow_b: Vector3
var brow_rad: float
var eye_c: Vector3
var eye_R: float
var lid_R: float
var sock_c: Vector3
var sock_r: Vector3
var nasion: Vector3
var tip: Vector3
var tip_r: Vector3
var ala_c: Vector3
var ala_r: Vector3
var nos_c: Vector3
var nos_r: Vector3
var ul_c: Vector3
var ul_r: Vector3
var ll_c: Vector3
var ll_r: Vector3
var stomion_y: float
var mouth_w: float
var ear_c: Vector3
var ear_s: float
var nk_a: Vector3
var nk_b: Vector3
var nk_ra: float
var nk_rb: float
var scm_a: Vector3
var scm_b: Vector3
var adam: float
var temple: float
var jowl: float
var naso: float
var bag: float
var canth_in: Vector3
var canth_out: Vector3
var lid_up_h: float
var lid_lo_h: float


func _init(params: Dictionary, origin: Vector3, head_scale: float, neck_base_world_y: float, neck_radius: float) -> void:
	p = params
	O = origin
	hs = head_scale
	neck_base_y = (neck_base_world_y - O.y) / hs
	neck_r = neck_radius / hs
	_setup()


func _f(k: String, d: float = 0.0) -> float:
	return float(p.get(k, d))


func _setup() -> void:
	var young: float = _f("young")
	var mature: float = _f("mature")
	var aged: float = _f("aged")
	# 15 anos: rosto mais redondo e mais curto, mandíbula e queixo menores (a diferença para 18+ tem de ler)
	var jw: float = _f("jaw_wide") + 0.35 * mature - 0.95 * young
	var fl: float = _f("face_long") - 0.75 * young
	var fn: float = _f("face_narrow")
	var cp: float = _f("chin_point")
	var cf: float = _f("cheeks_full") + 0.9 * young - 0.4 * mature + 0.3 * aged
	var cb: float = _f("cheekbones") + 0.3 * mature - 0.4 * young
	var br: float = _f("brow_ridge") + 0.4 * mature - 0.5 * young
	var nb: float = _f("nose_big") - 0.5 * young + 0.25 * aged
	var hl: float = _f("head_long")
	var hw: float = _f("head_wide")
	var fh: float = _f("forehead_high")
	var cl: float = _f("chin_long") - 0.5 * young
	var lw: float = 1.0 - 0.045 * fn
	# crânio
	cr_c = Vector3(0, 0.030, 0.014 + 0.004 * hl)
	cr_r = Vector3(0.0755 * (1.0 + 0.05 * hw), 0.098 + 0.004 * fh, 0.097 * (1.0 + 0.05 * hl))
	occ_c = Vector3(0, -0.002, 0.052 + 0.006 * hl)
	occ_r = Vector3(0.058 * (1.0 + 0.04 * hw), 0.062, 0.054)
	fr_c = Vector3(0, 0.040 + 0.004 * fh, -0.031)
	fr_r = Vector3(0.064 * lw, 0.072 + 0.006 * fh, 0.055 - 0.004 * fh)
	temple = 0.006
	# face média
	mx_c = Vector3(0, -0.040 - 0.004 * fl, -0.034)
	mx_r = Vector3(0.054 * lw, 0.056 + 0.006 * fl, 0.049)
	zy_c = Vector3(0.050 * lw, -0.008, -0.044)
	zy_r = Vector3(0.021 + 0.004 * cb, 0.014 + 0.002 * cb, 0.028)
	cheek_c = Vector3(0.037 * lw, -0.036 - 0.004 * fl, -0.058)
	cheek_r = Vector3(0.018 + 0.006 * cf, 0.020 + 0.004 * cf, 0.0145 + 0.005 * cf)
	# mandíbula
	ramus_a = Vector3(0.050 * lw, -0.008, 0.020)
	gonion = Vector3((0.0370 + 0.008 * jw) * lw, -0.073 - 0.006 * fl - 0.004 * aged, 0.012)
	ment_t = Vector3(0.0125 - 0.003 * cp, -0.1010 - 0.008 * fl - 0.006 * cl, -0.070 - 0.002 * cp)
	jaw_r = 0.0110 + 0.002 * jw
	chin_c = Vector3(0, -0.0950 - 0.008 * fl - 0.007 * cl, -0.0765 - 0.004 * cp)
	chin_r = Vector3(0.0150 - 0.004 * cp + 0.004 * jw, 0.0130 + 0.002 * cl, 0.0140 + 0.002 * cp)
	jowl = 0.004 * aged
	# sobrancelhas / órbitas / olhos
	var eb: float = _f("eyes_big") + 0.35 * young
	var es: float = _f("eye_spacing")
	var ed: float = _f("eyes_deep")
	var et: float = _f("eye_tilt")
	brow_a = Vector3(0.0, 0.028, -0.0805 - 0.004 * br)
	brow_b = Vector3(0.050 * lw, 0.026 + 0.002 * et, -0.066 - 0.002 * br)
	brow_rad = 0.0092 + 0.0022 * br
	eye_R = 0.0121 * (1.0 + 0.03 * eb)
	eye_c = Vector3(0.0325 + 0.0025 * es, 0.012, -0.0655 + 0.003 * ed)
	lid_R = eye_R + 0.0019
	sock_c = eye_c + Vector3(0.001, 0.005, -0.010)
	sock_r = Vector3(0.020, 0.013, 0.012) * (1.0 + 0.1 * ed)
	canth_in = eye_c + Vector3(-0.0155 - 0.0008 * eb, -0.0005 - 0.0015 * et, -0.0055)
	canth_out = eye_c + Vector3(0.0145 + 0.001 * eb, 0.0018 + 0.0028 * et, 0.0015)
	lid_up_h = 0.300 + 0.04 * eb - 0.05 * aged
	lid_lo_h = 0.25 + 0.03 * eb
	bag = 0.0015 * aged
	# nariz
	var nw: float = _f("nose_wide")
	var nh: float = _f("nose_hook")
	var nu: float = _f("nose_up")
	var nf: float = _f("nose_flat")
	var nsz: float = 1.0 + 0.12 * nb
	nasion = Vector3(0, 0.012, -0.0815 + 0.004 * nf)
	tip = Vector3(0, -0.032 - 0.004 * fl + 0.004 * nu - 0.003 * nh, -0.1005 * lerpf(1.0, nsz, 0.8) + 0.006 * nf + 0.003 * nu)
	tip_r = Vector3(0.0094 + 0.0022 * nw, 0.0088, 0.0090) * nsz
	ala_c = Vector3(0.0128 + 0.004 * nw, -0.038 - 0.004 * fl, -0.0870 * lerpf(1.0, nsz, 0.5) + 0.003 * nf)
	ala_r = Vector3(0.0068 + 0.0016 * nw, 0.0060, 0.0072) * lerpf(1.0, nsz, 0.6)
	nos_c = Vector3(0.0068 + 0.0015 * nw, -0.0425 - 0.004 * fl + 0.002 * nu, -0.1035 * lerpf(1.0, nsz, 0.7) + 0.004 * nf)
	nos_r = Vector3(0.0034 + 0.001 * nw, 0.0022, 0.0045)
	set_meta("nose_hook", nh)
	# boca
	var lf: float = _f("lips_full") - 0.4 * aged
	var mw: float = _f("mouth_wide")
	stomion_y = -0.0665 - 0.006 * fl
	mouth_w = 0.0268 + 0.0025 * mw
	ul_c = Vector3(0, stomion_y + 0.0042, -0.0866 - 0.001 * lf)
	ul_r = Vector3(mouth_w * 0.95, 0.0042 + 0.0008 * lf, 0.0041 + 0.0008 * lf)
	ll_c = Vector3(0, stomion_y - 0.0050, -0.0856 - 0.001 * lf)
	ll_r = Vector3(mouth_w * 0.78, 0.0050 + 0.0009 * lf, 0.0047 + 0.0008 * lf)
	naso = 0.0008 + 0.0030 * aged + 0.0006 * mature
	# orelhas
	ear_c = Vector3(0.0715 * (1.0 + 0.04 * hw), -0.008, 0.012)
	ear_s = 1.0 + 0.12 * _f("ears_big") + 0.06 * aged + 0.04 * young
	# pescoço (y local)
	var ng: float = neck_r
	nk_a = Vector3(0, neck_base_y, 0.030 / hs)
	nk_b = Vector3(0, -0.035, 0.022)
	nk_ra = ng
	nk_rb = ng * 0.82
	scm_a = Vector3(0.042, -0.030, 0.026)
	scm_b = Vector3(0.014, neck_base_y + 0.010, -0.034 / hs)
	adam = 0.0025 * (1.0 - young)


# ------------------------------------------------------------------------------------------ SDF

static func sd_ell(q: Vector3, r: Vector3) -> float:
	var k0: float = (q / r).length()
	var k1: float = (q / (r * r)).length()
	return k0 * (k0 - 1.0) / maxf(k1, 1e-9)


static func sd_cap(q: Vector3, a: Vector3, b: Vector3, ra: float, rb: float) -> float:
	var ba: Vector3 = b - a
	var t: float = clampf((q - a).dot(ba) / ba.length_squared(), 0.0, 1.0)
	return (q - a - ba * t).length() - lerpf(ra, rb, t)


static func smin(a: float, b: float, k: float) -> float:
	var h: float = maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


static func smax(a: float, b: float, k: float) -> float:
	return -smin(-a, -b, k)


## Distância assinada (negativa dentro) no espaço local da cabeça.
func sdf(q: Vector3) -> float:
	var qa := Vector3(absf(q.x), q.y, q.z)
	# crânio
	var d: float = sd_ell(q - cr_c, cr_r)
	d = smin(d, sd_ell(q - occ_c, occ_r), 0.03)
	d = smin(d, sd_ell(q - fr_c, fr_r), 0.035)
	# têmporas levemente achatadas
	d = smax(d, qa.x - (cr_r.x - temple) - 0.012 * maxf(0.0, -q.z / 0.08), 0.03)
	# face média e maçãs
	# maxila curvada ao redor da arcada dentária (os lados recuam): sem isso a frente do rosto vira um "focinho"
	var qm := Vector3(q.x, q.y, q.z - 7.0 * q.x * q.x)
	d = smin(d, sd_ell(qm - mx_c, mx_r), 0.022)
	d = smin(d, sd_ell(qa - Vector3(0.040 * (1.0 - 0.045 * _f("face_narrow")), -0.048, -0.018), Vector3(0.013, 0.025, 0.030)), 0.02)
	d = smin(d, sd_ell(qa - zy_c, zy_r), 0.02)
	d = smin(d, sd_ell(qa - cheek_c, cheek_r), 0.022)
	# mandíbula (ramo -> ângulo -> corpo -> mento)
	var dj: float = sd_cap(qa, ramus_a, gonion, jaw_r * 1.05, jaw_r)
	# corpo da mandíbula em U (dois segmentos): uma reta ângulo→mento cortava a arcada e afundava os lados
	var jb := Vector3(lerpf(gonion.x, ment_t.x, 0.3), lerpf(gonion.y, ment_t.y, 0.62), lerpf(gonion.z, ment_t.z, 0.66))
	dj = smin(dj, sd_cap(qa, gonion, jb, jaw_r, jaw_r * 0.95), 0.012)
	dj = smin(dj, sd_cap(qa, jb, ment_t, jaw_r * 0.95, jaw_r * 0.8), 0.012)
	dj = smin(dj, sd_ell(q - chin_c, chin_r), 0.014)
	if jowl > 0.0:
		dj = smin(dj, sd_ell(qa - Vector3(0.042, -0.088, -0.050), Vector3(0.016, 0.012, 0.016)) + 0.004 - jowl, 0.01)
	d = smin(d, dj, 0.028)
	# arcos superciliares e glabela
	d = smin(d, sd_cap(qa, brow_a, brow_b, brow_rad, brow_rad * 0.75), 0.014)
	# órbita (escava) e pálpebras (esfera em volta do globo)
	d = smax(d, -sd_ell(qa - sock_c, sock_r), 0.014)
	d = smin(d, (qa - eye_c).length() - lid_R, 0.0045)
	# dobra da pálpebra superior: pele da órbita que cobre o alto da pálpebra (a sombra marca o sulco)
	d = smin(d, sd_ell(qa - (eye_c + Vector3(0.0015, 0.0085, -0.0072)), Vector3(0.0145, 0.0040, 0.0058)), 0.0035)
	if bag > 0.0:
		d = smin(d, sd_ell(qa - (eye_c + Vector3(0.002, -0.012, -0.006)), Vector3(0.012, 0.004, 0.006)) - bag, 0.006)
	# nariz: dorso, ponta, asas, narinas
	var hook: float = float(get_meta("nose_hook", 0.0))
	var mid := Vector3(0, lerpf(nasion.y, tip.y, 0.55), lerpf(nasion.z, tip.z, 0.55) - 0.002 * hook)
	var dn: float = sd_cap(q, nasion, mid, 0.0062, 0.0066)
	dn = smin(dn, sd_cap(q, mid, tip + Vector3(0, 0.004, 0.003), 0.0066, 0.0078), 0.005)
	dn = smin(dn, sd_cap(q, tip + Vector3(0, -0.004, 0.004), Vector3(0, ala_c.y - 0.004, ala_c.z - 0.003), 0.0042, 0.0035), 0.004)
	dn = smin(dn, sd_ell(q - tip, tip_r), 0.006)
	# corpo do nariz (septo): preenche entre o dorso, a ponta e a base — sem ele o raio a partir do centro
	# da cabeça acha a face atrás da ponta e o perfil vira "espinho"
	var nb_c := Vector3(0, lerpf(nasion.y, tip.y, 0.62), lerpf(nasion.z, tip.z, 0.45) + 0.007)
	dn = smin(dn, sd_cap(q, nb_c, Vector3(0, tip.y - 0.006, lerpf(tip.z, ala_c.z, 0.55)), 0.0085, 0.0075), 0.006)
	dn = smin(dn, sd_ell(q - Vector3(0, tip.y - 0.004, lerpf(tip.z, ala_c.z, 0.7) + 0.004), Vector3(0.0105, 0.0085, 0.010)), 0.005)
	dn = smin(dn, sd_ell(qa - ala_c, ala_r), 0.005)
	d = smin(d, dn, 0.007)
	# volume do orbicular/arcada inferior: frente larga e arredondada entre a boca e o queixo (sem ele os
	# lados da boca afundam em diagonal e a boca vira um "bico")
	var qo := Vector3(q.x, q.y, q.z - 9.0 * q.x * q.x)
	d = smin(d, sd_ell(qo - Vector3(0, stomion_y - 0.004, -0.060), Vector3(0.034, 0.024, 0.026)), 0.012)
	d = smin(d, sd_ell(qa - Vector3(0.029, stomion_y - 0.001, -0.058), Vector3(0.016, 0.019, 0.016)), 0.012)
	# lábios e sulcos
	# lábios curvados ao redor da arcada (cantos para trás) + tubérculo
	var ql := Vector3(q.x, q.y, q.z - 22.0 * q.x * q.x)
	var dl: float = smin(sd_ell(ql - ul_c, ul_r), sd_ell(ql - ll_c, ll_r), 0.003)
	dl = smin(dl, sd_ell(ql - Vector3(0, stomion_y + 0.0024, ul_c.z - 0.0010), Vector3(0.0045, 0.0022, 0.0022)), 0.003)
	# pele do lábio superior (subnasal -> vermelhão): sem ela o perfil afunda atrás do nariz e o lábio "espeta"
	dl = smin(dl, sd_ell(ql - Vector3(0, stomion_y + 0.0125, -0.0800 - 0.001 * _f("lips_full")), Vector3(mouth_w * 0.82, 0.0115, 0.0095)), 0.006)
	d = smin(d, dl, 0.0075)
	# filtro (sulco central raso do lábio superior)
	d = smax(d, -sd_cap(q, Vector3(0, stomion_y + 0.0095, -0.0928), Vector3(0, stomion_y + 0.020, -0.0928), 0.0022, 0.0022), 0.003)
	# sulco mentolabial (suave)
	d = smax(d, -sd_cap(qa, Vector3(0.0, stomion_y - 0.0160, -0.0935), Vector3(0.013, stomion_y - 0.0145, -0.0895), 0.0030, 0.0024), 0.006)
	# sulco nasolabial
	d = smax(d, -sd_cap(qa, ala_c + Vector3(0.006, -0.003, 0.004), Vector3(mouth_w + 0.006, stomion_y - 0.004, -0.080), naso, naso * 0.6), 0.004)
	# pescoço
	# pescoço um pouco mais estreito de lado que de frente para trás (no topo); na base casa com o anel do corpo
	var nsx: float = lerpf(1.0, 1.1, smoothstep(nk_a.y + 0.03, nk_a.y + 0.09, q.y))
	var dk: float = sd_cap(Vector3(q.x * nsx, q.y, q.z), nk_a, nk_b, nk_ra, nk_rb) / nsx
	dk = smin(dk, sd_cap(qa, scm_a, scm_b, 0.0072, 0.0062), 0.016)
	dk = smin(dk, sd_cap(qa, Vector3(0.030, nk_a.y, 0.052), Vector3(0.022, -0.030, 0.050), 0.018, 0.016), 0.025)
	if adam > 0.0:
		dk = smin(dk, sd_ell(q - Vector3(0, nk_a.y + 0.055, -0.052), Vector3(0.008, 0.012, 0.006)) + 0.002 - adam, 0.01)
	# junção pescoço–cabeça: larga atrás (nuca) e estreita na frente/embaixo do queixo, para o ângulo
	# cervicomentual (mandíbula definida) não sumir numa "papada"
	var kn: float = lerpf(0.014, 0.030, smoothstep(-0.03, 0.03, q.z))
	d = smin(d, dk, kn)
	# base das orelhas (raiz)
	d = smin(d, sd_ell(qa - (ear_c + Vector3(-0.004, 0.0, -0.006)), Vector3(0.006, 0.016, 0.010)), 0.008)
	return d


func grad(q: Vector3) -> Vector3:
	var e: float = 0.0005
	return Vector3(sdf(q + Vector3(e, 0, 0)) - sdf(q - Vector3(e, 0, 0)),
		sdf(q + Vector3(0, e, 0)) - sdf(q - Vector3(0, e, 0)),
		sdf(q + Vector3(0, 0, e)) - sdf(q - Vector3(0, 0, e))).normalized()


## Primeiro cruzamento (de dentro para fora) do raio o + t·d com a superfície.
func cast(o: Vector3, d: Vector3) -> Vector3:
	var t: float = 0.0
	var v: float = sdf(o)
	var guard: int = 0
	while v < 0.0 and guard < 200:
		var step: float = maxf(-v * 0.8, 0.0012)
		t += step
		v = sdf(o + d * t)
		guard += 1
	var t0: float = maxf(t - 0.0025, 0.0)
	var t1: float = t
	# garante t0 dentro
	while sdf(o + d * t0) > 0.0 and t0 > 0.0:
		t0 = maxf(t0 - 0.004, 0.0)
	for _i: int in 14:
		var tm: float = (t0 + t1) * 0.5
		if sdf(o + d * tm) < 0.0:
			t0 = tm
		else:
			t1 = tm
	return o + d * ((t0 + t1) * 0.5)


static func dir_of(th: float, ph: float) -> Vector3:
	return Vector3(sin(th) * cos(ph), sin(ph), -cos(th) * cos(ph))


static func angles_of(v: Vector3) -> Vector2:
	return Vector2(atan2(v.x, -v.z), atan2(v.y, Vector2(v.x, v.z).length()))


func to_world(q: Vector3) -> Vector3:
	return O + q * hs


func to_local(w: Vector3) -> Vector3:
	return (w - O) / hs


# ------------------------------------------------------------------------------------------ linha do cabelo

## Elevação (graus) da linha do cabelo por azimute (graus, 0 = frente) e quanto ela recua com a idade (0..1).
static func hairline(th_deg: float) -> Vector2:
	var a: float = absf(wrapf(th_deg, -180.0, 180.0))
	var keys: Array = [[0.0, 47.0, 0.7], [22.0, 45.0, 0.9], [38.0, 37.0, 1.0], [52.0, 26.0, 0.6], [66.0, 6.0, 0.15],
		[76.0, -12.0, 0.0], [84.0, 4.0, 0.0], [100.0, 16.0, 0.0], [118.0, -10.0, 0.0], [135.0, -28.0, 0.0],
		[160.0, -40.0, 0.0], [180.0, -44.0, 0.0]]
	for i: int in keys.size() - 1:
		if a <= float(keys[i + 1][0]):
			var t: float = smoothstep(float(keys[i][0]), float(keys[i + 1][0]), a)
			return Vector2(lerpf(keys[i][1], keys[i + 1][1], t), lerpf(keys[i][2], keys[i + 1][2], t))
	return Vector2(-44.0, 0.0)


# ------------------------------------------------------------------------------------------ grade

## Parâmetros de densidade por LOD: colunas = 2 × anel do pescoço.
const ROWS_SCALE: Array[float] = [0.945, 0.43, 0.2]
const NECK_ROWS: Array[int] = [5, 3, 2]


static func col_theta(c: int, ncols: int) -> float:
	var half: int = ncols / 2
	var x: float
	var sgn: float = 1.0
	if c <= half:
		x = float(c) / float(half)
	else:
		x = float(ncols - c) / float(half)
		sgn = -1.0
	var a: float = 0.56
	var g: float = x * (a + (1.0 - a) * x)
	return sgn * PI * g


## Elevações (graus) das linhas da cabeça na frente (θ = 0), por integração de uma densidade alvo.
static func row_pitches(scale: float) -> PackedFloat32Array:
	# passo (graus) suave em função da elevação: sem saltos de densidade (cada salto virava uma faixa de
	# sombreamento atravessando o rosto); denso do queixo às sobrancelhas, ralo no alto do crânio
	var knots: Array = [[-64.0, 3.4], [-54.0, 2.4], [-47.0, 1.75], [-28.0, 1.7], [0.0, 1.8], [18.0, 2.0],
		[28.0, 4.6], [48.0, 7.5], [90.0, 11.0]]
	var out := PackedFloat32Array([-64.0])
	var ph: float = -64.0
	while ph < 90.0:
		var st: float = float(knots[knots.size() - 1][1])
		for k: int in knots.size() - 1:
			if ph <= float(knots[k + 1][0]):
				var t: float = smoothstep(float(knots[k][0]), float(knots[k + 1][0]), ph)
				st = lerpf(float(knots[k][1]), float(knots[k + 1][1]), t)
				break
		ph += st / scale
		out.append(ph)
	# estica para terminar exatamente no polo
	var last: float = out[out.size() - 1]
	if out.size() > 2 and last - 90.0 > 0.5 * (last - out[out.size() - 2]):
		out.remove_at(out.size() - 1)
		last = out[out.size() - 1]
	for i: int in out.size():
		out[i] = -64.0 + (out[i] + 64.0) * 154.0 / (last + 64.0)
	return out


## Elevação mínima (linha 0 da cabeça) por azimute: mais baixa na frente (debaixo do queixo).
static func phi0(th: float) -> float:
	var f: float = (1.0 + cos(th)) * 0.5
	return deg_to_rad(lerpf(-40.0, -64.0, pow(f, 1.6)))


## Elevação da linha (valor da tabela da frente, graus) remapeada para o azimute θ.
static func phi_at(fr: float, th: float) -> float:
	var p0f: float = deg_to_rad(-64.0)
	var p0: float = phi0(th)
	var t: float = (deg_to_rad(fr) - p0f) / (PI * 0.5 - p0f)
	return p0 + t * (PI * 0.5 - p0)


## Monta a cabeça no CgPoly (vértices novos com pesos/atributos), ligada ao anel do pescoço `ring`
## (ids, ordem de ângulo crescente a partir da frente). Olhos e boca são REMENDOS de anéis concêntricos
## (loops como na modelagem manual) encaixados em blocos da grade.
func build(P: CgPoly, ring: Array, lod: int, neck_bone: int, head_bone: int, chest_bone: int) -> Dictionary:
	_P = P
	_bones = [neck_bone, head_bone, chest_bone]
	var nring: int = ring.size()
	# colunas = 2 × anel do pescoço (LOD0/LOD2) ou 1 × (LOD1: gaiola densa sem subdivisão — economiza ~40%)
	var mult: int = 1 if lod == 1 else 2
	var ncols: int = nring * mult
	var pitches: PackedFloat32Array = row_pitches(ROWS_SCALE[lod])
	var nrows: int = pitches.size()
	var th_neck := PackedFloat32Array()
	th_neck.resize(ncols)
	for k: int in nring:
		var a: Vector2 = angles_of(to_local(P.get_pos(ring[k])) - Vector3(0, 0, nk_a.z))
		th_neck[mult * k] = a.x
	if mult == 2:
		for k: int in nring:
			var a0: float = th_neck[2 * k]
			var a1: float = th_neck[(2 * k + 2) % ncols]
			th_neck[2 * k + 1] = a0 + wrapf(a1 - a0, -PI, PI) * 0.5
	var th_head := PackedFloat32Array()
	for c: int in ncols:
		th_head.append(col_theta(c, ncols))
	# ---- blocos (travados entre a base e os blend shapes)
	var lock: Dictionary = get_meta("lock", {})
	var blocks: Array = []
	if lock.has("blocks"):
		blocks = lock["blocks"]
	else:
		if lod < 2:
			for side: int in [1, -1]:
				blocks.append(_eye_block(th_head, pitches, ncols, side, lod))
		blocks.append(_mouth_block(th_head, pitches, ncols, lod))
		lock["blocks"] = blocks
	var skip_v: Dictionary = {}   # (j, c) interiores dos blocos
	var skip_f: Dictionary = {}   # (j, c) quads dentro dos blocos
	for b: Dictionary in blocks:
		var cset: Dictionary = {}
		for c: Variant in b["cols"]:
			cset[int(c)] = true
		for j: int in range(int(b["j0"]), int(b["j1"])):
			for c: Variant in b["cols"]:
				if cset.has((int(c) + 1) % ncols):
					skip_f[Vector2i(j, int(c))] = true
		for j: int in range(int(b["j0"]) + 1, int(b["j1"])):
			for k: int in range(1, b["cols"].size() - 1):
				skip_v[Vector2i(j, int(b["cols"][k]))] = true
	# ---- linhas do pescoço (raios horizontais a partir do eixo)
	var grid: Array = []
	var nneck: int = NECK_ROWS[lod]
	var p_first: Array = []
	for c: int in ncols:
		p_first.append(cast(Vector3.ZERO, dir_of(th_neck[c], phi0(th_neck[c]))))
	for r: int in range(1, nneck + 1):
		var t: float = float(r) / float(nneck + 1)
		var row: Array = []
		for c: int in ncols:
			var th: float = lerp_angle(th_neck[c], th_head[c], t * t)
			var base_q: Vector3
			if mult == 1:
				base_q = to_local(P.get_pos(ring[c]))
			elif c % 2 == 0:
				base_q = to_local(P.get_pos(ring[c / 2]))
			else:
				base_q = (to_local(P.get_pos(ring[c / 2])) + to_local(P.get_pos(ring[(c / 2 + 1) % nring]))) * 0.5
			var top_q: Vector3 = p_first[c]
			var y: float = lerpf(base_q.y, top_q.y, t)
			var axis := Vector3(0, y, lerpf(nk_a.z, nk_b.z, clampf((y - nk_a.y) / (nk_b.y - nk_a.y), 0.0, 1.0)))
			var hq: Vector3 = cast(axis, Vector3(sin(th), 0.0, -cos(th)))
			row.append(_hv(hq, 0.15 + 0.6 * t))
		grid.append(row)
	# ---- linhas da cabeça (raios a partir de O)
	for j: int in nrows:
		var row: Array = []
		if j == nrows - 1:
			var v: int = _hv(cast(Vector3.ZERO, Vector3.UP), 1.0)
			for c: int in ncols:
				row.append(v)
			grid.append(row)
			break
		for c: int in ncols:
			if skip_v.has(Vector2i(j, c)):
				row.append(-1)
				continue
			row.append(_hv(cast(Vector3.ZERO, dir_of(th_head[c], phi_at(pitches[j], th_head[c]))), 1.0))
		grid.append(row)
	# ---- faces da grade
	var tag: int = CgBody.T_HEAD
	var r1: Array = grid[0]
	for k: int in nring:
		var b0: int = ring[k]
		var b1: int = ring[(k + 1) % nring]
		if mult == 1:
			P.add_face_out([b0, b1, r1[(k + 1) % ncols], r1[k]], _hint_axis(P, [b0, b1, r1[(k + 1) % ncols], r1[k]]), tag)
			continue
		var h0: int = r1[2 * k]
		var h1: int = r1[2 * k + 1]
		var h2: int = r1[(2 * k + 2) % ncols]
		P.add_face_out([b0, b1, h2, h1], _hint_axis(P, [b0, b1, h2, h1]), tag)
		P.add_face_out([b0, h1, h0], _hint_axis(P, [b0, h1, h0]), tag)
	for r: int in range(0, grid.size() - 1):
		var lo: Array = grid[r]
		var hi: Array = grid[r + 1]
		var j: int = r - nneck
		var pole: bool = r + 1 == grid.size() - 1
		for c: int in ncols:
			var c2: int = (c + 1) % ncols
			if j >= 0 and skip_f.has(Vector2i(j, c)):
				continue
			if pole:
				P.add_face_out([lo[c], lo[c2], hi[c]], O, tag)
			else:
				P.add_face_out([lo[c], lo[c2], hi[c2], hi[c]], _hint_axis(P, [lo[c], lo[c2], hi[c2], hi[c]]), tag)
	# ---- remendos
	for b: Dictionary in blocks:
		var perim: Array = _block_perimeter(grid, nneck, b)
		if str(b["kind"]) == "eye":
			_eye_patch(P, perim, b, lod)
		else:
			_mouth_patch(P, perim, b, lod)
	if lod < 2:
		for side: int in [1, -1]:
			_eyeball(P, side, lod, head_bone)
	_ears(P, lod, head_bone)
	return {"ncols": ncols, "nrows": nrows}


var _P: CgPoly
var _bones: Array = []


## Vértice da cabeça a partir de um ponto local.
func _hv(q: Vector3, head_t: float) -> int:
	var v: int = _P.add_vertex(to_world(q))
	var a: Vector2 = angles_of(q)
	_head_vertex(_P, v, q, a.x, a.y, _bones[0], _bones[1], _bones[2], head_t)
	return v


func _hint_axis(P: CgPoly, vs: Array) -> Vector3:
	var c := Vector3.ZERO
	for v: Variant in vs:
		c += P.get_pos(int(v))
	c /= float(vs.size())
	var q: Vector3 = to_local(c)
	if q.y < nk_b.y + 0.01:
		return to_world(Vector3(0, q.y, lerpf(nk_a.z, nk_b.z, clampf((q.y - nk_a.y) / (nk_b.y - nk_a.y), 0.0, 1.0))))
	return O


func _head_vertex(P: CgPoly, v: int, q: Vector3, th: float, _ph: float, neck_bone: int, head_bone: int,
		chest_bone: int, head_t: float) -> void:
	var hb: float = smoothstep(0.35, 0.95, head_t)
	var cb: float = (1.0 - smoothstep(0.0, 0.3, head_t)) * 0.4
	P.set_weights(v, {head_bone: hb, neck_bone: (1.0 - hb) * (1.0 - cb), chest_bone: (1.0 - hb) * cb})
	P.set_attr(v, CgPoly.A_ARM, -1.0)
	P.set_attr(v, CgPoly.A_LEG, -1.0)
	P.set_attr(v, CgPoly.A_REGION, 1.0)
	P.set_attr(v, CgPoly.A_AROUND, fposmod(th / TAU, 1.0))
	P.set_attr(v, CgPoly.A_SIDE, signf(q.x))


# ------------------------------------------------------------------------------------------ blocos / remendos

func _nearest_row(pitches: PackedFloat32Array, th: float, ph: float) -> int:
	var best: int = 0
	var bd: float = 1e9
	for j: int in pitches.size():
		var d: float = absf(phi_at(pitches[j], th) - ph)
		if d < bd:
			bd = d
			best = j
	return best


func _nearest_col(th_head: PackedFloat32Array, a: float) -> int:
	var best: int = 0
	var bd: float = 1e9
	for c: int in th_head.size():
		var d: float = absf(wrapf(th_head[c] - a, -PI, PI))
		if d < bd:
			bd = d
			best = c
	return best


func _col_range(c0: int, c1: int, ncols: int) -> Array:
	# de c0 a c1 pelo caminho mais curto
	var out: Array = []
	var fwd: int = (c1 - c0 + ncols) % ncols
	var step: int = 1 if fwd <= ncols / 2 else -1
	var c: int = c0
	while true:
		out.append(c)
		if c == c1:
			break
		c = (c + step + ncols) % ncols
	return out


func _eye_block(th_head: PackedFloat32Array, pitches: PackedFloat32Array, ncols: int, side: int, lod: int) -> Dictionary:
	var ec: Vector2 = angles_of(Vector3(eye_c.x * side, eye_c.y, eye_c.z - eye_R))
	var je: int = _nearest_row(pitches, ec.x, ec.y)
	var K: int = 4 if lod == 0 else 2
	var ci: Vector2 = angles_of(Vector3(canth_in.x * side, canth_in.y, canth_in.z))
	var co: Vector2 = angles_of(Vector3(canth_out.x * side, canth_out.y, canth_out.z))
	var m: int = 2 if lod == 0 else 1
	var c_in: int = _nearest_col(th_head, ci.x)
	var c_out: int = _nearest_col(th_head, co.x)
	var cols: Array = _col_range(c_in, c_out, ncols)
	# margem de colunas de cada lado
	var step: int = 1 if side > 0 else -1
	for _k: int in m:
		cols.push_front((int(cols[0]) - step + ncols) % ncols)
		cols.push_back((int(cols[cols.size() - 1]) + step + ncols) % ncols)
	return {"kind": "eye", "side": side, "j0": je - K, "j1": je + K, "jc": je, "cols": cols,
		"loops": 4 if lod == 0 else 2}


func _mouth_block(th_head: PackedFloat32Array, pitches: PackedFloat32Array, ncols: int, lod: int) -> Dictionary:
	var st: Vector2 = angles_of(Vector3(0, stomion_y, ul_c.z - 0.008))
	var jm: int = _nearest_row(pitches, 0.0, st.y)
	var K: int = [4, 2, 1][lod]
	var cw: Vector2 = angles_of(Vector3(mouth_w, stomion_y, -0.085))
	var c_r: int = _nearest_col(th_head, cw.x)
	var m: int = [3, 2, 1][lod]
	var c0: int = (ncols - c_r - m) % ncols
	var c1: int = (c_r + m) % ncols
	var cols: Array = _col_range(c0, c1, ncols)
	return {"kind": "mouth", "j0": jm - K, "j1": jm + K, "jc": jm, "cols": cols, "inner_m": m,
		"loops": [4, 2, 1][lod]}


## Contorno do bloco: começa no meio da coluna inicial (linha jc), sobe, percorre o topo, desce a coluna final
## até o fundo, volta pela base e sobe até antes do início. Devolve ids dos vértices.
func _block_perimeter(grid: Array, nneck: int, b: Dictionary) -> Array:
	var cols: Array = b["cols"]
	var j0: int = b["j0"]
	var j1: int = b["j1"]
	var jc: int = b["jc"]
	var c_first: int = cols[0]
	var c_last: int = cols[cols.size() - 1]
	var out: Array = []
	for j: int in range(jc, j1 + 1):
		out.append(grid[nneck + j][c_first])
	for k: int in range(1, cols.size()):
		out.append(grid[nneck + j1][cols[k]])
	for j: int in range(j1 - 1, j0 - 1, -1):
		out.append(grid[nneck + j][c_last])
	for k: int in range(cols.size() - 2, -1, -1):
		out.append(grid[nneck + j0][cols[k]])
	for j: int in range(j0 + 1, jc):
		out.append(grid[nneck + j][c_first])
	return out


## Reamostra uma polilinha fechada (pontos 3D) por frações de comprimento.
static func _resample(pts: Array, fr: PackedFloat32Array) -> Array:
	var n: int = pts.size()
	var acc := PackedFloat32Array([0.0])
	for i: int in n:
		acc.append(acc[i] + (pts[(i + 1) % n] as Vector3).distance_to(pts[i]))
	var total: float = acc[n]
	var out: Array = []
	var k: int = 0
	for f: float in fr:
		var s: float = f * total
		while k < n - 1 and acc[k + 1] < s:
			k += 1
		var t: float = (s - acc[k]) / maxf(acc[k + 1] - acc[k], 1e-9)
		out.append((pts[k] as Vector3).lerp(pts[(k + 1) % n], clampf(t, 0.0, 1.0)))
	return out


static func _fractions(P: CgPoly, ids: Array) -> PackedFloat32Array:
	var n: int = ids.size()
	var acc := PackedFloat32Array([0.0])
	for i: int in n:
		acc.append(acc[i] + P.get_pos(ids[(i + 1) % n]).distance_to(P.get_pos(ids[i])))
	var out := PackedFloat32Array()
	for i: int in n:
		out.append(acc[i] / acc[n])
	return out


## Liga anéis do remendo (de fora para dentro) com quads.
func _loops_between(P: CgPoly, outer: Array, inner: Array, tag: int, inside: Vector3) -> void:
	var n: int = outer.size()
	for i: int in n:
		var j: int = (i + 1) % n
		var vs: Array = [outer[i], outer[j], inner[j], inner[i]]
		if inner[i] == inner[j]:
			vs = [outer[i], outer[j], inner[i]]
		P.add_face_out(vs, inside, tag)


## Anéis intermediários: interpola em direção (a partir de O) e projeta no SDF.
func _mid_loops(P: CgPoly, perim: Array, inner_pts: Array, loops: int, gamma: float) -> Array:
	var rings: Array = [perim]
	for m: int in range(1, loops):
		var s: float = pow(float(m) / float(loops), gamma)
		var ring: Array = []
		for k: int in perim.size():
			var qo: Vector3 = to_local(P.get_pos(perim[k]))
			var qi: Vector3 = inner_pts[k]
			var d: Vector3 = qo.normalized().slerp(qi.normalized(), s)
			ring.append(_hv(cast(Vector3.ZERO, d), 1.0))
		rings.append(ring)
	return rings


func _eye_patch(P: CgPoly, perim: Array, b: Dictionary, lod: int) -> void:
	var side: int = b["side"]
	var fr: PackedFloat32Array = _fractions(P, perim)
	# contorno da margem palpebral: canto interno -> pálpebra de cima -> canto externo -> de baixo
	var n_s: int = 48
	var margin: Array = []
	for i: int in n_s + 1:
		margin.append(_lid_margin(float(i) / float(n_s), true, side))
	for i: int in range(n_s - 1, 0, -1):
		margin.append(_lid_margin(float(i) / float(n_s), false, side))
	# as frações do contorno do bloco começam no meio da coluna do lado interno (canto interno)
	# e sobem; a metade (0,5) é o canto externo.
	var fr_m := PackedFloat32Array()
	var half_idx: int = perim.size() / 2
	for k: int in perim.size():
		fr_m.append(fr[k])
	# força os cantos: k = 0 -> 0, k = metade -> 0,5 (reamostra as duas metades separadas)
	var up_pts: Array = margin.slice(0, n_s + 1)
	var lo_pts: Array = [margin[n_s]] + margin.slice(n_s + 1) + [margin[0]]
	var inner_pts: Array = []
	var f_half: float = fr[half_idx]
	for k: int in perim.size():
		var f: float = fr[k]
		if k < half_idx:
			inner_pts.append(_open_sample(up_pts, f / f_half))
		elif k == half_idx:
			inner_pts.append(margin[n_s])
		else:
			inner_pts.append(_open_sample(lo_pts, (f - f_half) / (1.0 - f_half)))
	# a coluna inicial do bloco pode estar do lado externo (olho esquerdo): inverte a correspondência
	var c_first_q: Vector3 = to_local(P.get_pos(perim[0]))
	if c_first_q.distance_to(inner_pts[half_idx]) < c_first_q.distance_to(inner_pts[0]):
		var sw: Array = []
		for k: int in perim.size():
			sw.append(inner_pts[(k + half_idx) % perim.size()])
		inner_pts = sw
	var loops: int = b["loops"]
	var rings: Array = _mid_loops(P, perim, inner_pts, loops, 0.85)
	# margem (borda da pálpebra) e borda interna (espessura sobre o globo)
	var mring: Array = []
	var iring: Array = []
	var ec := Vector3(eye_c.x * side, eye_c.y, eye_c.z)
	var corner_ids: Dictionary = {}
	for k: int in perim.size():
		var q: Vector3 = inner_pts[k]
		var key: int = k
		var v: int = _hv(q, 1.0)
		_P.set_attr(v, CgPoly.A_SPARE, 1.0)
		mring.append(v)
		var dv: Vector3 = (q - ec).normalized()
		var qi: Vector3 = ec + dv * (eye_R + 0.00035) + Vector3(0, 0, 0.0007)
		var is_corner: bool = absf(fr[k]) < 1e-6 or k == half_idx
		if is_corner:
			iring.append(v)
		else:
			var vi: int = _hv(qi, 1.0)
			_P.set_attr(vi, CgPoly.A_REGION, 3.0)
			iring.append(vi)
		corner_ids[key] = v
	rings.append(mring)
	var inside: Vector3 = O
	for m: int in rings.size() - 1:
		_loops_between(P, rings[m], rings[m + 1], CgBody.T_HEAD, inside)
	# borda interna: normal voltada para o vão do olho
	var n: int = mring.size()
	for i: int in n:
		var j: int = (i + 1) % n
		var vs: Array = [mring[i], mring[j], iring[j], iring[i]]
		if iring[i] == mring[i]:
			vs = [mring[i], mring[j], iring[j]]
		elif iring[j] == mring[j]:
			vs = [mring[i], mring[j], iring[i]]
		var cc := Vector3.ZERO
		for v: Variant in vs:
			cc += to_local(P.get_pos(int(v)))
		cc /= float(vs.size())
		var outd: Vector3 = (ec + Vector3(0, 0, -eye_R) - cc)
		outd.z = -absf(outd.z) * 0.3 - 0.001
		P.add_face_dir(vs, outd, CgBody.T_LID)
	if lod < 0:
		pass


static func _open_sample(pts: Array, f: float) -> Vector3:
	var n: int = pts.size()
	var acc := PackedFloat32Array([0.0])
	for i: int in n - 1:
		acc.append(acc[i] + (pts[i + 1] as Vector3).distance_to(pts[i]))
	var s: float = clampf(f, 0.0, 1.0) * acc[n - 1]
	for i: int in n - 1:
		if acc[i + 1] >= s:
			var t: float = (s - acc[i]) / maxf(acc[i + 1] - acc[i], 1e-9)
			return (pts[i] as Vector3).lerp(pts[i + 1], t)
	return pts[n - 1]


## Ponto da margem palpebral (espaço local); u: 0 canto interno .. 1 externo.
func _lid_margin(u: float, upper: bool, side: int) -> Vector3:
	var ci := Vector3(canth_in.x * side, canth_in.y, canth_in.z)
	var co := Vector3(canth_out.x * side, canth_out.y, canth_out.z)
	var ec := Vector3(eye_c.x * side, eye_c.y, eye_c.z)
	u = clampf(u, 0.0, 1.0)
	var base: Vector3 = ci.lerp(co, u)
	var s: float = sin(PI * u)
	var h: float
	if upper:
		# pico da pálpebra superior um pouco medial
		h = lid_up_h * pow(s, 0.7) * (1.0 + 0.22 * (0.45 - u))
	else:
		h = -lid_lo_h * pow(s, 0.95) * (1.0 + 0.25 * (u - 0.5))
	var q: Vector3 = base + Vector3(0, h * eye_R * 1.4, 0)
	if u <= 0.0 or u >= 1.0:
		return q
	# projeta na esfera da pálpebra (por cima do globo)
	var dv: Vector3 = q - ec
	var dxy := Vector2(dv.x, dv.y)
	var rr: float = lid_R
	var zz: float = -sqrt(maxf(rr * rr - dxy.length_squared(), rr * rr * 0.04))
	return ec + Vector3(dxy.x, dxy.y, zz)


func _mouth_patch(P: CgPoly, perim: Array, b: Dictionary, lod: int) -> void:
	var fr: PackedFloat32Array = _fractions(P, perim)
	var n: int = perim.size()
	var half_idx: int = n / 2
	# linha da boca (estômio) de um canto ao outro, com leve arco (cantos um pouco acima) e sulco
	var line: Array = []
	var ns: int = 40
	for i: int in ns + 1:
		var x: float = lerpf(-mouth_w, mouth_w, float(i) / float(ns))
		var u: float = absf(x) / mouth_w
		var y: float = stomion_y - 0.0004 * u * u - 0.0003 * (1.0 - u)   # neutra: cantos sem sorriso
		var q0: Vector3 = cast(Vector3.ZERO, Vector3(x, y, -0.09).normalized())
		var depth: float = 0.0026 * (1.0 - u * u) + 0.0012
		line.append(q0 - grad(q0) * depth)
	var inner_pts: Array = []
	var f_half: float = fr[half_idx]
	var c_first_q: Vector3 = to_local(P.get_pos(perim[0]))
	var start_left: bool = c_first_q.x < 0.0
	var ln: Array = line if start_left else line.duplicate()
	if not start_left:
		ln.reverse()
	var lr: Array = ln.duplicate()
	lr.reverse()
	for k: int in n:
		var f: float = fr[k]
		if k <= half_idx:
			inner_pts.append(_open_sample(ln, f / f_half))
		else:
			inner_pts.append(_open_sample(lr, (f - f_half) / (1.0 - f_half)))
	var loops: int = b["loops"]
	var rings: Array = _mid_loops(P, perim, inner_pts, loops, 0.8)
	# anel interno: metade de cima e de baixo compartilham vértices (boca fechada)
	var inner: Array = []
	var shared: Dictionary = {}
	for k: int in n:
		var key: int = k if k <= half_idx else n - k
		if k > half_idx and key == 0:
			key = 0
		if shared.has(key):
			inner.append(shared[key])
			continue
		var v: int = _hv(inner_pts[k], 1.0)
		_P.set_attr(v, CgPoly.A_SPARE, 2.0)
		shared[key] = v
		inner.append(v)
	rings.append(inner)
	var inside: Vector3 = O
	for m: int in rings.size() - 1:
		_loops_between(P, rings[m], rings[m + 1], CgBody.T_HEAD, inside)
	if lod < 0:
		pass


func _eyeball(P: CgPoly, side: int, lod: int, head_bone: int) -> void:
	var seg: int = 16 if lod == 0 else 8
	var rings: int = 12 if lod == 0 else 5
	var ec := Vector3(eye_c.x * side, eye_c.y, eye_c.z)
	# eixo do olhar: frente com leve divergência
	var fwd: Vector3 = Vector3(0.04 * side, 0.0, -1.0).normalized()
	var bx: Vector3 = Vector3.UP.cross(fwd).normalized()
	var by: Vector3 = fwd.cross(bx)
	var ids: Array = []
	var tip_id: int = -1
	for r: int in rings + 1:
		var a: float = PI * float(r) / float(rings)   # 0 = frente (pupila) .. π = trás
		var row: Array = []
		if r == 0 or r == rings:
			var d: Vector3 = fwd if r == 0 else -fwd
			var rad: float = eye_R + (0.0011 if r == 0 else 0.0)
			var v: int = P.add_vertex(to_world(ec + d * rad))
			_eye_vertex(P, v, 0.0, 0.0, head_bone)
			for _s: int in seg:
				row.append(v)
			ids.append(row)
			continue
		for s: int in seg:
			var b: float = TAU * float(s) / float(seg)
			var d: Vector3 = fwd * cos(a) + (bx * cos(b) + by * sin(b)) * sin(a)
			# córnea: calota mais curva sobre a íris
			var bulge: float = 0.0011 * pow(maxf(0.0, (cos(a) - 0.80) / 0.20), 1.4) if a < 0.65 else 0.0
			var v: int = P.add_vertex(to_world(ec + d * (eye_R + bulge)))
			var ix: float = sin(a) * cos(b)
			var iy: float = sin(a) * sin(b)
			_eye_vertex(P, v, ix, iy, head_bone)
			row.append(v)
		ids.append(row)
	for r: int in rings:
		for s: int in seg:
			var s2: int = (s + 1) % seg
			var vs: Array = [ids[r][s], ids[r][s2], ids[r + 1][s2], ids[r + 1][s]]
			if r == 0:
				vs = [ids[0][0], ids[1][s2], ids[1][s]]
			elif r == rings - 1:
				vs = [ids[r][s], ids[r][s2], ids[r + 1][0]]
			P.add_face_out(vs, to_world(ec), CgBody.T_EYE)
	set_meta(("eye_center_r" if side > 0 else "eye_center_l"), to_world(ec))


func _eye_vertex(P: CgPoly, v: int, ix: float, iy: float, head_bone: int) -> void:
	P.set_weights(v, {head_bone: 1.0})
	P.set_attr(v, CgPoly.A_ARM, -1.0)
	P.set_attr(v, CgPoly.A_LEG, -1.0)
	P.set_attr(v, CgPoly.A_REGION, 5.0)
	P.set_attr(v, CgPoly.A_AROUND, ix)
	P.set_attr(v, CgPoly.A_SPARE, iy)


# ------------------------------------------------------------------------------------------ orelhas

func _ears(P: CgPoly, lod: int, head_bone: int) -> void:
	if lod >= 2:
		return
	var nr: int = 9 if lod == 0 else 4
	var na: int = 20 if lod == 0 else 8
	for side: int in [1, -1]:
		var c := Vector3(ear_c.x * side, ear_c.y, ear_c.z)
		var tilt: float = deg_to_rad(16.0)
		var up := Vector3(0, cos(tilt), sin(tilt))            # inclinada para trás
		var outv := Vector3(side, 0, 0.18).normalized()         # olha um pouco para a frente
		var fw: Vector3 = up.cross(outv).normalized()
		if fw.z > 0.0:
			fw = -fw
		var s: float = ear_s
		var front: Array = []
		var back: Array = []
		for ri: int in nr + 1:
			var r: float = float(ri) / float(nr)
			var rowf: Array = []
			var rowb: Array = []
			var cf_id: int = -1
			var cb_id: int = -1
			for ai: int in na:
				var psi: float = TAU * float(ai) / float(na)   # 0 = cima, π/2 = trás, π = lóbulo, 3π/2 = trago
				var R: float = _ear_radius(psi) * s
				var cp: Vector2 = Vector2(0.004, -0.002) * s
				var e2: Vector2 = cp + Vector2(-sin(psi), cos(psi)) * R * r   # (frente, cima)
				var hf: float = _ear_height(r, psi) * s
				var hb: float = _ear_back(r, psi) * s
				var qf: Vector3 = c + fw * e2.x + up * e2.y + outv * hf
				var qb: Vector3 = c + fw * e2.x * 0.9 + up * e2.y * 0.95 + outv * hb
				if ri == 0:
					if cf_id < 0:
						cf_id = P.add_vertex(to_world(qf))
						_ear_vertex(P, cf_id, head_bone, 0.0)
						cb_id = P.add_vertex(to_world(qb))
						_ear_vertex(P, cb_id, head_bone, 0.0)
					rowf.append(cf_id)
					rowb.append(cb_id)
					continue
				var vf: int = P.add_vertex(to_world(qf))
				_ear_vertex(P, vf, head_bone, r)
				rowf.append(vf)
				if ri == nr:
					rowb.append(vf)
				else:
					var vb: int = P.add_vertex(to_world(qb))
					_ear_vertex(P, vb, head_bone, r)
					rowb.append(vb)
			front.append(rowf)
			back.append(rowb)
		for ri: int in nr:
			for ai: int in na:
				var a2: int = (ai + 1) % na
				var qf: Array = [front[ri][ai], front[ri][a2], front[ri + 1][a2], front[ri + 1][ai]]
				var qb: Array = [back[ri][ai], back[ri][a2], back[ri + 1][a2], back[ri + 1][ai]]
				if ri == 0:
					qf = [front[0][0], front[1][a2], front[1][ai]]
					qb = [back[0][0], back[1][a2], back[1][ai]]
				P.add_face_dir(qf, _ear_face_normal(P, qf, outv), CgBody.T_EAR)
				P.add_face_dir(qb, -_ear_face_normal(P, qb, outv), CgBody.T_EAR)
		# centro: fecha com leques (concha e fundo)
		set_meta(("ear_r" if side > 0 else "ear_l"), to_world(c))


func _ear_face_normal(P: CgPoly, q: Array, outv: Vector3) -> Vector3:
	var n := Vector3.ZERO
	for i: int in q.size():
		n += P.get_pos(q[i]).cross(P.get_pos(q[(i + 1) % q.size()]))
	if n.dot(outv) < 0.0:
		n = -n
	return n


func _ear_vertex(P: CgPoly, v: int, head_bone: int, r: float) -> void:
	P.set_weights(v, {head_bone: 1.0})
	P.set_attr(v, CgPoly.A_ARM, -1.0)
	P.set_attr(v, CgPoly.A_LEG, -1.0)
	P.set_attr(v, CgPoly.A_REGION, 4.0)
	P.set_attr(v, CgPoly.A_SPARE, r)


## Contorno da orelha (m) em função do ângulo ψ (0 cima, π/2 trás, π lóbulo, 3π/2 trago/rosto).
static func _ear_radius(psi: float) -> float:
	var up: float = 0.030
	var bk: float = 0.0195
	var lo: float = 0.031
	var fr: float = 0.0105
	var c: float = cos(psi)
	var s: float = sin(psi)
	var rv: float = up if c > 0.0 else lo
	var rh: float = bk if s > 0.0 else fr
	var e := Vector2(s * rh, c * rv)
	return e.length()


## Relevo da face externa: concha funda, anti-hélix, fossa escafoide, hélix enrolada; lóbulo liso; trago.
static func _ear_height(r: float, psi: float) -> float:
	var lobe: float = smoothstep(2.4, 2.9, psi) * (1.0 - smoothstep(3.5, 3.9, psi))
	var trag: float = smoothstep(4.3, 4.6, psi) * (1.0 - smoothstep(5.0, 5.3, psi))
	var flare: float = 0.010 * r * (0.45 + 0.55 * clampf(sin(psi) + 0.4 * cos(psi), 0.0, 1.0))
	var concha: float = -0.009 * pow(maxf(0.0, 1.0 - r / 0.5), 1.5) * (1.0 - lobe)
	var antih: float = 0.0032 * exp(-pow((r - 0.62) / 0.09, 2.0)) * (1.0 - lobe) * (1.0 - trag)
	var fossa: float = -0.0014 * exp(-pow((r - 0.80) / 0.06, 2.0)) * (1.0 - lobe)
	var helix: float = 0.0030 * exp(-pow((r - 0.93) / 0.06, 2.0)) - 0.004 * pow(maxf(0.0, r - 0.95) / 0.05, 2.0)
	var tragus: float = 0.0045 * trag * exp(-pow((r - 0.5) / 0.2, 2.0))
	return flare + concha + antih + fossa + helix * (1.0 - 0.6 * lobe) + tragus + 0.003 * lobe * r


## Face de trás: fica 2–3 mm atrás da frente na borda e entra na cabeça perto da raiz.
static func _ear_back(r: float, psi: float) -> float:
	var f: float = _ear_height(r, psi)
	var thick: float = lerpf(0.010, 0.0028, smoothstep(0.35, 0.9, r))
	var root: float = -0.010 * (1.0 - smoothstep(0.2, 0.75, r))
	return minf(f - thick, f * 0.4 + root)


## Máscara dos lábios (0..1) num ponto local (para pintar o vermelhão).
func lip_mask(q: Vector3) -> float:
	var ql := Vector3(q.x, q.y, q.z - 22.0 * q.x * q.x)
	var d: float = minf(sd_ell(ql - ul_c, ul_r), sd_ell(ql - ll_c, ll_r))
	return 1.0 - smoothstep(0.0004, 0.0022, d)


## Oclusão ambiente barata pelo SDF (5 amostras ao longo da normal).
func ao(q: Vector3, n: Vector3) -> float:
	var occ: float = 0.0
	var w: float = 1.0
	for i: int in 5:
		var h: float = 0.002 + 0.004 * float(i)
		occ += (h - sdf(q + n * h)) * w
		w *= 0.6
	return clampf(1.0 - occ * 28.0, 0.0, 1.0)
