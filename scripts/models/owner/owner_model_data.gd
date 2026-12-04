class_name OwnerModelData
extends RefCounted
## Resultado da adaptação de um modelo do dono (OwnerModelAdapter.adapt) — compartilhado por TODOS os jogadores
## que usam esse modelo (malhas, materiais e texturas carregados uma vez só). Usado por PlayerAvatar.build_owner().

var model_id: int = 0
var source: String = ""
var ok: bool = false
var errors: Array[String] = []
var warnings: Array[String] = []

## Esqueleto do contrato (19 juntas na ordem de PlayerAvatar.BONES), em metros, pés em y = 0, frente −Z.
## Base de repouso identidade em todos os ossos (igual ao placeholder): as 75 ações funcionam sem mudança.
var joints: PackedVector3Array = PackedVector3Array()
## Malhas por LOD (0 = original do dono, 1 e 2 geradas). Ossos 0..18 = índices do contrato.
var meshes: Array[ArrayMesh] = []
var lod_tris: Array[int] = []
var lod_verts: Array[int] = []
var height: float = 0.0
var eye: Vector3 = Vector3(0, 1.68, -0.08)
var back_z: float = 0.12          # costas na altura do peito (número/nome)
var front_z: float = -0.12        # frente do peito
var number_offset: Vector3 = Vector3.ZERO

## Relatório (ferramenta tools/check_modelos_dono.sh e testes)
var convention: String = ""
var mapping: Dictionary = {}      # osso do contrato -> nome do osso no arquivo ("" = criado/sintético)
var mapping_how: Dictionary = {}  # osso do contrato -> "nome" | "hierarquia" | "json" | "sintetico"
var source_bones: int = 0
var extra_bones: PackedStringArray = PackedStringArray()   # ossos que seguem o pai (dedos, twist, pontas…)
var source_height: float = 0.0     # altura no arquivo (unidades do arquivo, depois da rotação)
var scale_applied: float = 1.0
var orientation: String = ""
var corrections: Dictionary = {}   # segmento -> graus corrigidos (pose T → pose A, eixos)
var surfaces: Array[Dictionary] = []   # {name, material, slot, slot_name, tris}
var textures: Array[Dictionary] = []   # {path, size, compress, vram_bytes, mipmaps}
var adapt_ms: int = 0
## LODs 1/2 vieram prontos no arquivo (nós *_LOD1/*_LOD2, ex.: tools/modelos_dono/processar.py) em vez de gerados
var lods_premade: bool = false
## Modelo sem esqueleto que passou pelo auto-rig offline (tools/modelos_dono/processar.py): arquivo de origem
var auto_rig_source: String = ""
var meta: Dictionary = {}          # do jogador_N.json (nome, apelido…)


func fail(msg: String) -> void:
	ok = false
	errors.append(msg)


func warn(msg: String) -> void:
	warnings.append(msg)


## Bytes aproximados das malhas compartilhadas (todos os LODs).
func mesh_bytes() -> int:
	var total: int = 0
	for i: int in meshes.size():
		total += lod_verts[i] * 56 + lod_tris[i] * 3 * 4
	return total


func texture_bytes() -> int:
	var total: int = 0
	for t: Dictionary in textures:
		total += int(t.get("vram_bytes", 0))
	return total


## Memória EXCLUSIVA de uma instância (buffers de skinning na GPU) no LOD `l`.
func instance_bytes(l: int) -> int:
	return lod_verts[clampi(l, 0, lod_verts.size() - 1)] * 48 + 8000 if lod_verts.size() > 0 else 0
