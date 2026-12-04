extends SceneTree
## Configura a IMPORTAÇÃO dos modelos do dono para celular (Agente 3E). Roda antes de `godot --import`
## (tools/check_modelos_dono.sh e tools/check.sh chamam sozinhos). Mexe só nos `.import` da pasta:
##   jogador_N.glb/.gltf/.fbx  → sem animações do arquivo (o jogo usa as próprias), LODs e tangentes ligados,
##                               texturas embutidas extraídas para arquivos (para poderem ser comprimidas);
##   texturas jogador_N_*.png/.jpg/.webp (extraídas ou do dono, incluindo a máscara) → compressão VRAM
##                               (ETC2/ASTC no Android), mipmaps, tamanho máximo 2048 (ou "textura_max" do
##                               jogador_N.json), normal map detectado pelo nome (normal/nrm/_n).
## Quando um .import muda, os arquivos importados antigos são apagados para o Godot reimportar.
## Uso: /opt/godot47 --headless --path . -s res://tools/preparar_modelos_dono.gd -- [--dir=res://assets/jogadores_dono/]
## Saída: "PREPARAR: N alterado(s)" (0 = nada a fazer).

const SCENE_PARAMS: Dictionary = {
	"animation/import": false,
	"meshes/generate_lods": true,
	"meshes/ensure_tangents": true,
	"meshes/create_shadow_meshes": true,
	"skins/use_named_skins": true,
	"gltf/embedded_image_handling": 1,
}
const TEX_EXT: Array[String] = ["png", "jpg", "jpeg", "webp", "tga", "bmp", "exr", "hdr"]


func _init() -> void:
	var dir: String = "res://assets/jogadores_dono/"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6).trim_suffix("/") + "/"
	var changed: int = 0
	if DirAccess.open(dir) == null:
		print("PREPARAR: pasta %s não existe — nada a fazer" % dir)
		quit()
		return
	# a pasta principal e a dos modelos sem esqueleto já processados (tools/modelos_dono/processar.py, Agente 3F)
	for sub: String in ["", "processados/"]:
		changed += _prepare_dir(dir + sub, dir)
	print("PREPARAR: %d alterado(s) em %s" % [changed, dir])
	quit()


func _prepare_dir(dir: String, json_dir: String) -> int:
	var changed: int = 0
	var da := DirAccess.open(dir)
	if da == null:
		return 0
	for f: String in da.get_files():
		if not f.begins_with("jogador_") or not f.ends_with(".import"):
			continue
		var src: String = f.trim_suffix(".import")
		var ext: String = src.get_extension().to_lower()
		var n: int = int(src.get_slice("_", 1).get_slice(".", 0))
		if ext in ["glb", "gltf", "fbx"]:
			if _patch(dir + f, SCENE_PARAMS):
				changed += 1
		elif ext in TEX_EXT:
			var limit: int = _tex_limit(json_dir, n)
			var low: String = src.to_lower()
			var is_normal: bool = low.contains("normal") or low.contains("nrm") or low.get_basename().ends_with("_n")
			var p: Dictionary = {"compress/mode": 2, "mipmaps/generate": true, "process/size_limit": limit,
				"compress/high_quality": false}
			if is_normal:
				p["compress/normal_map"] = 1
			if low.contains("mascara") or low.contains("mask"):
				# a máscara usa o ALFA como canal (chuteira): o "fix_alpha_border" do Godot reescreveria o RGB dos
				# texels com alfa 0 (camisa/calção/meião) com a cor dos vizinhos → listras do uniforme
				p["process/fix_alpha_border"] = false
				# sem mipmaps: num atlas de UV os níveis pequenos misturam cartas vizinhas de outras peças (camisa
				# perto da pele) e a cor do time "desbota" em listras quando o jogador fica longe
				p["mipmaps/generate"] = false
			if _patch(dir + f, p):
				changed += 1
	return changed


func _tex_limit(dir: String, n: int) -> int:
	var jp: String = dir + "jogador_%d.json" % n
	if FileAccess.file_exists(jp):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(jp))
		if j is Dictionary and int((j as Dictionary).get("textura_max", 0)) > 0:
			return clampi(int(j["textura_max"]), 256, 4096)
	return 2048


## Aplica os parâmetros; se algo mudou, grava e apaga os arquivos importados (força a reimportação).
func _patch(path: String, params: Dictionary) -> bool:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return false
	var diff: bool = false
	for k: String in params:
		if not cf.has_section_key("params", k) or cf.get_value("params", k) != params[k]:
			cf.set_value("params", k, params[k])
			diff = true
	if not diff:
		return false
	cf.save(path)
	for dest: Variant in cf.get_value("deps", "dest_files", []):
		var dp: String = ProjectSettings.globalize_path(str(dest))
		DirAccess.remove_absolute(dp)
		DirAccess.remove_absolute(dp.get_basename() + ".md5")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(str(cf.get_value("remap", "path", "")).get_basename() + ".md5"))
	print("  configurado: ", path)
	return true
