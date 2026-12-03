class_name CgPoly
extends RefCounted
## Malha poligonal do gerador de personagens (Agente 3D): faces de qualquer grau (quads, triângulos, n-gonos),
## atributos por vértice num vetor plano (posição + pesos densos dos 19 ossos + canais extras) e subdivisão
## Catmull-Clark (regras de borda inclusas) + projeção na superfície-limite. Todos os atributos são combinações
## afins dos vizinhos, então os pesos continuam somando 1 depois de subdividir.
##
## Layout do vetor de cada vértice (STRIDE floats): [x, y, z, w0..w18, a0..a(NA-1)]

const NB := 19
const NA := 8
const STRIDE := 3 + NB + NA
const W0 := 3
const A0 := 3 + NB

## Canais extras (a0..a7)
const A_ARM := 0      # t ao longo do braço (0 ombro .. 1 punho; mão > 1); -1 fora do braço
const A_LEG := 1      # t ao longo da perna (0 quadril .. 1 tornozelo; pé > 1); -1 fora da perna
const A_REGION := 2   # 0 corpo, 1 cabeça/pescoço
const A_HAND := 3     # 1 na mão
const A_AROUND := 4   # ângulo em volta do membro/tronco (0..1) para padrões
const A_TORSO := 5    # 1 no tronco
const A_SIDE := 6     # -1 esquerda, +1 direita
const A_SPARE := 7

var data := PackedFloat32Array()   # n_verts * STRIDE
var fidx := PackedInt32Array()     # índices concatenados das faces
var fstart := PackedInt32Array([0])  # início de cada face; tamanho = n_faces + 1
var ftag := PackedInt32Array()     # rótulo por face (parte do corpo)


func vcount() -> int:
	return data.size() / STRIDE


func fcount() -> int:
	return fstart.size() - 1


func add_vertex(p: Vector3) -> int:
	var i: int = vcount()
	data.resize(data.size() + STRIDE)
	var o: int = i * STRIDE
	data[o] = p.x
	data[o + 1] = p.y
	data[o + 2] = p.z
	return i


func get_pos(i: int) -> Vector3:
	var o: int = i * STRIDE
	return Vector3(data[o], data[o + 1], data[o + 2])


func set_pos(i: int, p: Vector3) -> void:
	var o: int = i * STRIDE
	data[o] = p.x
	data[o + 1] = p.y
	data[o + 2] = p.z


func set_attr(i: int, ch: int, v: float) -> void:
	data[i * STRIDE + A0 + ch] = v


func get_attr(i: int, ch: int) -> float:
	return data[i * STRIDE + A0 + ch]


## Pesos: dicionário {índice_do_osso: peso}; normaliza.
func set_weights(i: int, wd: Dictionary) -> void:
	var o: int = i * STRIDE + W0
	var tot: float = 0.0
	for k: Variant in wd:
		tot += float(wd[k])
	for b: int in NB:
		data[o + b] = 0.0
	if tot <= 0.0:
		return
	for k: Variant in wd:
		data[o + int(k)] += float(wd[k]) / tot


func get_weight(i: int, b: int) -> float:
	return data[i * STRIDE + W0 + b]


func add_face(vs: Array, tag: int = 0) -> void:
	for v: Variant in vs:
		if int(v) < 0:
			push_error("CgPoly: face com vértice inválido %s" % [vs])
			return
	for v: Variant in vs:
		fidx.append(int(v))
	fstart.append(fidx.size())
	ftag.append(tag)


## Acrescenta face orientada de modo que a normal aponte para longe de `inside` (ponto interno de referência).
func add_face_out(vs: Array, inside: Vector3, tag: int = 0) -> void:
	var n := Vector3.ZERO
	var c := Vector3.ZERO
	var k: int = vs.size()
	for i: int in k:
		var a: Vector3 = get_pos(vs[i])
		var b: Vector3 = get_pos(vs[(i + 1) % k])
		n += a.cross(b)   # Newell
		c += a
	c /= float(k)
	if n.dot(c - inside) < 0.0:
		var r: Array = vs.duplicate()
		r.reverse()
		add_face(r, tag)
	else:
		add_face(vs, tag)


## Acrescenta face orientada pela direção `outward` (vetor) em vez de ponto interno.
func add_face_dir(vs: Array, outward: Vector3, tag: int = 0) -> void:
	var n := Vector3.ZERO
	var k: int = vs.size()
	for i: int in k:
		n += get_pos(vs[i]).cross(get_pos(vs[(i + 1) % k]))
	if n.dot(outward) < 0.0:
		var r: Array = vs.duplicate()
		r.reverse()
		add_face(r, tag)
	else:
		add_face(vs, tag)


## Liga dois anéis do mesmo tamanho (fechados) com quads, normais para fora do eixo do anel A.
func bridge(ra: Array, rb: Array, tag: int, closed: bool = true) -> void:
	var n: int = ra.size()
	var ca := Vector3.ZERO
	var cb := Vector3.ZERO
	for i: int in n:
		ca += get_pos(ra[i])
		cb += get_pos(rb[i])
	ca /= float(n)
	cb /= float(n)
	var m: int = n if closed else n - 1
	for i: int in m:
		var j: int = (i + 1) % n
		var quad: Array = [ra[i], ra[j], rb[j], rb[i]]
		# referência interna: ponto do eixo mais próximo do centro da face
		var fc: Vector3 = (get_pos(ra[i]) + get_pos(ra[j]) + get_pos(rb[j]) + get_pos(rb[i])) * 0.25
		var ax: Vector3 = cb - ca
		var t: float = clampf((fc - ca).dot(ax) / maxf(ax.length_squared(), 1e-9), -0.5, 1.5)
		add_face_out(quad, ca + ax * t, tag)


# ------------------------------------------------------------------------------------------ Catmull-Clark

## Uma iteração de Catmull-Clark. Devolve a malha nova; `emap` (se dado) recebe {chave_da_aresta: índice do
## ponto de aresta} para localizar vértices novos. Vértices originais mantêm o índice (0..V-1).
func subdivide(emap: Dictionary = {}) -> CgPoly:
	var V: int = vcount()
	var F: int = fcount()
	var S: int = STRIDE
	# arestas
	var edge_of: Dictionary = {}
	var ea := PackedInt32Array()
	var eb := PackedInt32Array()
	var ef0 := PackedInt32Array()
	var ef1 := PackedInt32Array()
	var face_edges := PackedInt32Array()
	face_edges.resize(fidx.size())
	for f: int in F:
		var s0: int = fstart[f]
		var k: int = fstart[f + 1] - s0
		for i: int in k:
			var a: int = fidx[s0 + i]
			var b: int = fidx[s0 + (i + 1) % k]
			var key: int = mini(a, b) * 1048576 + maxi(a, b)
			var e: int
			if edge_of.has(key):
				e = edge_of[key]
				ef1[e] = f
			else:
				e = ea.size()
				edge_of[key] = e
				ea.append(mini(a, b))
				eb.append(maxi(a, b))
				ef0.append(f)
				ef1.append(-1)
			face_edges[s0 + i] = e
	var E: int = ea.size()
	var out := CgPoly.new()
	out.data.resize((V + E + F) * S)
	var nd: PackedFloat32Array = out.data
	# pontos de face
	var fp_off: int = (V + E) * S
	for f: int in F:
		var s0: int = fstart[f]
		var k: int = fstart[f + 1] - s0
		var o: int = fp_off + f * S
		var inv: float = 1.0 / float(k)
		for i: int in k:
			var vo: int = fidx[s0 + i] * S
			for c: int in S:
				nd[o + c] += data[vo + c] * inv
	# pontos de aresta + acumuladores dos vértices
	var boundary := PackedByteArray()
	boundary.resize(V)
	var bsum := PackedFloat32Array()
	bsum.resize(V * S)
	var bcnt := PackedInt32Array()
	bcnt.resize(V)
	var esum := PackedFloat32Array()   # soma dos pontos médios das arestas
	esum.resize(V * S)
	var ecnt := PackedInt32Array()
	ecnt.resize(V)
	for e: int in E:
		var a: int = ea[e]
		var b: int = eb[e]
		var o: int = (V + e) * S
		var ao: int = a * S
		var bo: int = b * S
		if ef1[e] < 0:
			for c: int in S:
				nd[o + c] = (data[ao + c] + data[bo + c]) * 0.5
			boundary[a] = 1
			boundary[b] = 1
			for c: int in S:
				bsum[ao + c] += data[bo + c]
				bsum[bo + c] += data[ao + c]
			bcnt[a] += 1
			bcnt[b] += 1
		else:
			var f0o: int = fp_off + ef0[e] * S
			var f1o: int = fp_off + ef1[e] * S
			for c: int in S:
				nd[o + c] = (data[ao + c] + data[bo + c] + nd[f0o + c] + nd[f1o + c]) * 0.25
		for c: int in S:
			var mid: float = (data[ao + c] + data[bo + c]) * 0.5
			esum[ao + c] += mid
			esum[bo + c] += mid
		ecnt[a] += 1
		ecnt[b] += 1
		emap[mini(a, b) * 1048576 + maxi(a, b)] = V + e
	# soma dos pontos de face por vértice
	var fsum := PackedFloat32Array()
	fsum.resize(V * S)
	var fcnt := PackedInt32Array()
	fcnt.resize(V)
	for f: int in F:
		var s0: int = fstart[f]
		var k: int = fstart[f + 1] - s0
		var fo: int = fp_off + f * S
		for i: int in k:
			var v: int = fidx[s0 + i]
			var vo: int = v * S
			for c: int in S:
				fsum[vo + c] += nd[fo + c]
			fcnt[v] += 1
	# pontos de vértice
	for v: int in V:
		var o: int = v * S
		if boundary[v] == 1:
			if bcnt[v] == 2:
				for c: int in S:
					nd[o + c] = data[o + c] * 0.75 + bsum[o + c] * 0.125
			else:
				for c: int in S:
					nd[o + c] = data[o + c]
		elif fcnt[v] == 0:
			for c: int in S:
				nd[o + c] = data[o + c]
		else:
			var n: float = float(ecnt[v])
			var qf: float = 1.0 / float(fcnt[v])
			var rf: float = 2.0 / n
			for c: int in S:
				nd[o + c] = (fsum[o + c] * qf + esum[o + c] * rf + (n - 3.0) * data[o + c]) / n
	out.data = nd
	# faces novas (quads)
	for f: int in F:
		var s0: int = fstart[f]
		var k: int = fstart[f + 1] - s0
		var fpv: int = V + E + f
		for i: int in k:
			var v: int = fidx[s0 + i]
			var e_next: int = V + face_edges[s0 + i]
			var e_prev: int = V + face_edges[s0 + (i + k - 1) % k]
			out.fidx.append(v)
			out.fidx.append(e_next)
			out.fidx.append(fpv)
			out.fidx.append(e_prev)
			out.fstart.append(out.fidx.size())
			out.ftag.append(ftag[f])
	return out


## Posições na superfície-limite (malha só de quads, depois de ≥ 1 subdivisão). Atributos não mudam.
func limit_positions() -> PackedVector3Array:
	var V: int = vcount()
	var F: int = fcount()
	var adj := PackedVector3Array()
	adj.resize(V)
	var diag := PackedVector3Array()
	diag.resize(V)
	var nf := PackedInt32Array()
	nf.resize(V)
	var bnd: PackedByteArray = boundary_flags()
	var bn := PackedVector3Array()
	bn.resize(V)
	var bc := PackedInt32Array()
	bc.resize(V)
	for f: int in F:
		var s0: int = fstart[f]
		var k: int = fstart[f + 1] - s0
		for i: int in k:
			var v: int = fidx[s0 + i]
			var nx: Vector3 = get_pos(fidx[s0 + (i + 1) % k])
			var pv: Vector3 = get_pos(fidx[s0 + (i + k - 1) % k])
			adj[v] += nx + pv
			if k == 4:
				diag[v] += get_pos(fidx[s0 + (i + 2) % k])
			else:
				diag[v] += (nx + pv) * 0.5
			nf[v] += 1
	# vizinhos de borda
	var be: Dictionary = boundary_edges()
	for key: Variant in be:
		var a: int = int(key) / 1048576
		var b: int = int(key) % 1048576
		bn[a] += get_pos(b)
		bn[b] += get_pos(a)
		bc[a] += 1
		bc[b] += 1
	var out := PackedVector3Array()
	out.resize(V)
	for v: int in V:
		var p: Vector3 = get_pos(v)
		if bnd[v] == 1:
			out[v] = (p * 4.0 + bn[v]) / 6.0 if bc[v] == 2 else p
		elif nf[v] == 0:
			out[v] = p
		else:
			var n: float = float(nf[v])
			out[v] = (p * n * n + adj[v] * 2.0 + diag[v]) / (n * (n + 5.0))
	return out


func boundary_edges() -> Dictionary:
	var cnt: Dictionary = {}
	for f: int in fcount():
		var s0: int = fstart[f]
		var k: int = fstart[f + 1] - s0
		for i: int in k:
			var a: int = fidx[s0 + i]
			var b: int = fidx[s0 + (i + 1) % k]
			var key: int = mini(a, b) * 1048576 + maxi(a, b)
			cnt[key] = int(cnt.get(key, 0)) + 1
	var out: Dictionary = {}
	for key: Variant in cnt:
		if int(cnt[key]) == 1:
			out[key] = true
	return out


func boundary_flags() -> PackedByteArray:
	var fl := PackedByteArray()
	fl.resize(vcount())
	for key: Variant in boundary_edges():
		fl[int(key) / 1048576] = 1
		fl[int(key) % 1048576] = 1
	return fl


static func ekey(a: int, b: int) -> int:
	return mini(a, b) * 1048576 + maxi(a, b)


func apply_positions(p: PackedVector3Array) -> void:
	for i: int in p.size():
		set_pos(i, p[i])


func positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(vcount())
	for i: int in out.size():
		out[i] = get_pos(i)
	return out


## Triângulos (anti-horário visto de fora). Quads cortados pela diagonal mais curta; n-gonos em leque.
func triangles() -> PackedInt32Array:
	var t := PackedInt32Array()
	for f: int in fcount():
		var s0: int = fstart[f]
		var k: int = fstart[f + 1] - s0
		if k == 4:
			var a: int = fidx[s0]
			var b: int = fidx[s0 + 1]
			var c: int = fidx[s0 + 2]
			var d: int = fidx[s0 + 3]
			if get_pos(a).distance_squared_to(get_pos(c)) <= get_pos(b).distance_squared_to(get_pos(d)):
				t.append_array([a, b, c, a, c, d])
			else:
				t.append_array([a, b, d, b, c, d])
		else:
			for i: int in range(1, k - 1):
				t.append_array([fidx[s0], fidx[s0 + i], fidx[s0 + i + 1]])
	return t
