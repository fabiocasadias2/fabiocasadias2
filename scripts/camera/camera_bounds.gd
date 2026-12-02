class_name CameraBounds
extends RefCounted
## Limites da câmera no estádio (Agente 6) — SEM raycasts: envelope analítico do estádio do contrato
## (campo 105×68, placas de publicidade a +3/+4 m, arquibancadas a partir de +5,5 m subindo ~0,5 m por metro,
## gols com rede de 2 m de profundidade). Vale para todos os tipos de estádio (é conservador nos pequenos).
##   constrain(p)                 empurra a posição para fora do chão, das placas, das arquibancadas e dos gols
##   constrain_keeper(p, gsign)   idem + nunca atrás da linha do gol `gsign` (câmera do goleiro: rede nunca na frente)
##   inside_geometry(p)           true se a posição está dentro de algo sólido (testes)
##   is_behind_net(p, gsign)      true se a posição está atrás/dentro do gol `gsign` (testes)

const HL := 52.5                       # Consts.HALF_LENGTH
const HW := 34.0                       # Consts.HALF_WIDTH
const GOAL_HALF_W := 3.66 + 0.25       # meia largura do gol + espessura/folga
const GOAL_TOP := 2.44 + 0.35          # travessão + folga
const GOAL_BACK := 2.0 + 0.4           # profundidade da rede + folga
const LINE_MARGIN := 0.3               # câmera do goleiro: distância mínima à frente da linha
const MIN_Y := 0.25                    # acima do gramado
const BOARD_IN := 2.4                  # recuo (além da linha) até onde a câmera pode ficar baixa
const BOARD_OUT := 4.8                 # fim da faixa das placas/bancos
const BOARD_Y := 1.55                  # altura mínima sobre placas/bancos
const STAND_SLOPE := 0.62              # subida mínima por metro sobre as arquibancadas
const MAX_OUT := 42.0                  # distância máxima além da linha
const MAX_Y := 80.0


## Recuo de um ponto além das linhas do campo (0 dentro do campo).
static func outside_offset(p: Vector3) -> float:
	return maxf(maxf(absf(p.x) - HL, absf(p.z) - HW), 0.0)


## Altura mínima permitida a uma distância `o` além da linha.
static func min_height(o: float) -> float:
	if o <= BOARD_IN:
		return MIN_Y
	if o <= BOARD_OUT:
		return BOARD_Y
	return BOARD_Y + 0.4 + (o - BOARD_OUT) * STAND_SLOPE


static func constrain(p: Vector3) -> Vector3:
	var q: Vector3 = p
	# distância máxima (não sai do estádio)
	var lim_x: float = HL + MAX_OUT
	var lim_z: float = HW + MAX_OUT
	q.x = clampf(q.x, -lim_x, lim_x)
	q.z = clampf(q.z, -lim_z, lim_z)
	q.y = minf(q.y, MAX_Y)
	# arquibancadas/placas: sobe até o envelope
	var o: float = outside_offset(q)
	q.y = maxf(q.y, min_height(o))
	# gols (traves + rede): empurra para a frente da linha
	if absf(q.z) < GOAL_HALF_W and q.y < GOAL_TOP:
		var ax: float = absf(q.x)
		if ax > HL - LINE_MARGIN and ax < HL + GOAL_BACK:
			q.x = signf(q.x) * (HL - LINE_MARGIN)
	return q


## Câmera do goleiro do gol `gsign` (-1 = x negativo, +1 = x positivo): nunca atrás da linha (rede na frente).
static func constrain_keeper(p: Vector3, gsign: float) -> Vector3:
	var q: Vector3 = p
	var line: float = HL - LINE_MARGIN
	if gsign > 0.0:
		q.x = minf(q.x, line)
	else:
		q.x = maxf(q.x, -line)
	return constrain(q)


static func is_behind_net(p: Vector3, gsign: float) -> bool:
	return p.x * signf(gsign) > HL - 0.05 and absf(p.z) < GOAL_HALF_W + 1.5 and p.y < 4.0


static func inside_geometry(p: Vector3) -> bool:
	if p.y < MIN_Y - 0.01:
		return true
	var o: float = outside_offset(p)
	if p.y < min_height(o) - 0.01:
		return true
	if absf(p.z) < GOAL_HALF_W and p.y < GOAL_TOP:
		var ax: float = absf(p.x)
		if ax > HL - LINE_MARGIN + 0.01 and ax < HL + GOAL_BACK:
			return true
	return false
