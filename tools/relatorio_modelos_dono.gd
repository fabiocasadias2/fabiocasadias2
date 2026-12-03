extends SceneTree
## Relatório dos modelos do dono (Agente 3E; chamado por tools/check_modelos_dono.sh). Para cada jogador_1..5:
## ossos achados/faltando e o mapeamento, escala/altura/orientação, correções do retarget, materiais do uniforme,
## triângulos por LOD, texturas (tamanho, compressão, memória de vídeo), estimativa de RAM e de tamanho no build.
## Uso: /opt/godot47 --headless --path . -s res://tools/relatorio_modelos_dono.gd -- [--dir=res://...] [--out=arquivo.md]
## Última linha: "RELATORIO: <n_ok> ok, <n_erro> com erro, <n_faltando> sem arquivo".

const INSTANCES := 23   # 22 jogadores + árbitro em campo


func _init() -> void:
	var dir: String = ModelosDono.DIR
	var out: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6).trim_suffix("/") + "/"
		elif a.begins_with("--out="):
			out = a.substr(6)
	ModelosDono.search_dir = dir
	ModelosDono.clear_cache()
	var L: PackedStringArray = []
	L.append("# Relatório dos modelos do dono")
	L.append("")
	L.append("Pasta: `%s` — gerado por `tools/check_modelos_dono.sh` em %s." % [dir, Time.get_datetime_string_from_system(false, true)])
	L.append("")
	var n_ok: int = 0
	var n_err: int = 0
	var n_miss: int = 0
	var total_ram: int = 0
	var total_build: int = 0
	for id: int in range(1, ModelosDono.COUNT + 1):
		L.append("## jogador_%d" % id)
		L.append("")
		if not ModelosDono.has_owner_file(id):
			n_miss += 1
			L.append("- **Sem arquivo** (`jogador_%d.glb`/.gltf/.fbx): o jogo usa o placeholder procedural." % id)
			L.append("")
			continue
		var d: OwnerModelData = ModelosDono.owner_data(id)
		var info: Dictionary = ModelosDono.info(id)
		L.append("- Arquivo: `%s` (%.1f MB) — nome: **%s**%s" % [d.source, _src_mb(d.source), info["name"],
			(" (\"%s\")" % info["nickname"]) if str(info["nickname"]) != "" else ""])
		if not d.ok:
			n_err += 1
			L.append("- **ERRO — o jogo vai usar o placeholder:**")
			for e: String in d.errors:
				L.append("  - %s" % e)
			if not d.mapping.is_empty():
				_mapping(L, d)
			L.append("")
			continue
		n_ok += 1
		L.append("- Esqueleto: %d ossos, padrão **%s**; %d ossos extras seguem o pai (dedos, torção, pontas)" % [
			d.source_bones, d.convention, d.extra_bones.size()])
		L.append("- Altura final **%.2f m** (no arquivo %.3f unidades, escala ×%.4f); %s; pés em y = 0" % [d.height,
			d.source_height, d.scale_applied, d.orientation])
		L.append("- Adaptação: %d ms (uma vez por partida/menu; depois é compartilhado)" % d.adapt_ms)
		_mapping(L, d)
		var corr: PackedStringArray = []
		for k: Variant in d.corrections:
			if float(d.corrections[k]) >= 1.0:
				corr.append("%s %.0f°" % [k, float(d.corrections[k])])
		L.append("- Correções de repouso (modelo → pose A do contrato): %s" % (", ".join(corr) if corr.size() > 0 else "nenhuma (já estava em pose A)"))
		L.append("- Triângulos por LOD: **%d / %d / %d** (vértices %d / %d / %d)" % [d.lod_tris[0], d.lod_tris[1],
			d.lod_tris[2], d.lod_verts[0], d.lod_verts[1], d.lod_verts[2]])
		L.append("")
		L.append("| Superfície | Material | Uniforme | Triângulos |")
		L.append("|---|---|---|---|")
		for s: Dictionary in d.surfaces:
			L.append("| %s | %s | %s | %d |" % [s["name"], s["material"], s["slot_name"], s["tris"]])
		L.append("")
		if d.textures.is_empty():
			L.append("- Texturas: nenhuma")
		else:
			L.append("| Textura | Tamanho | Compressão | Mipmaps | Memória de vídeo |")
			L.append("|---|---|---|---|---|")
			for t: Dictionary in d.textures:
				L.append("| `%s` | %s | %s | %s | %.2f MB |" % [str(t["path"]).get_file(), t["size"], t["compress"],
					"sim" if t["mipmaps"] else "não", float(t["vram_bytes"]) / 1048576.0])
		var ram: int = d.mesh_bytes() + d.texture_bytes() + d.instance_bytes(1) * INSTANCES
		var build: int = _build_bytes(d)
		total_ram += d.mesh_bytes() + d.texture_bytes()
		total_build += build
		L.append("")
		L.append("- RAM estimada: malhas %.1f MB + texturas %.1f MB (compartilhadas) + %.2f MB por jogador em campo (LOD1) → **%.1f MB** com %d jogadores deste modelo" % [
			float(d.mesh_bytes()) / 1048576.0, float(d.texture_bytes()) / 1048576.0, float(d.instance_bytes(1)) / 1048576.0,
			float(ram) / 1048576.0, INSTANCES])
		L.append("- Tamanho no build (Android, arquivos importados): **%.1f MB**" % (float(build) / 1048576.0))
		if d.warnings.size() > 0:
			L.append("- Avisos:")
			for w: String in d.warnings:
				L.append("  - %s" % w)
		L.append("")
	L.append("## Total")
	L.append("")
	L.append("- %d ok, %d com erro, %d sem arquivo. Malhas+texturas compartilhadas: %.1f MB de RAM; build: %.1f MB (teto do jogo: 1,5 GB)." % [
		n_ok, n_err, n_miss, float(total_ram) / 1048576.0, float(total_build) / 1048576.0])
	var text: String = "\n".join(L) + "\n"
	print(text)
	if out != "":
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	print("RELATORIO: %d ok, %d com erro, %d sem arquivo" % [n_ok, n_err, n_miss])
	quit()


func _mapping(L: PackedStringArray, d: OwnerModelData) -> void:
	var miss: PackedStringArray = []
	L.append("")
	L.append("| Osso do contrato | Osso no arquivo | Como |")
	L.append("|---|---|---|")
	for b: String in PlayerAvatar.BONES:
		var nm: String = str(d.mapping.get(b, ""))
		var how: String = str(d.mapping_how.get(b, ""))
		if nm == "" and how != "sintetico":
			miss.append(b)
		L.append("| %s | %s | %s |" % [b, ("`%s`" % nm) if nm != "" else "—", how])
	L.append("")
	L.append("- Ossos faltando: %s" % (", ".join(miss) if miss.size() > 0 else "nenhum"))


func _src_mb(path: String) -> float:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0.0
	var s: float = float(f.get_length()) / 1048576.0
	f.close()
	return s


## Soma dos arquivos importados (cena + texturas ETC2/ASTC) que vão para o APK/AAB.
func _build_bytes(d: OwnerModelData) -> int:
	var total: int = 0
	var imports: PackedStringArray = [d.source + ".import"]
	for t: Dictionary in d.textures:
		var p: String = str(t["path"])
		if p.begins_with("res://") and not p.contains("::"):
			imports.append(p + ".import")
	for ip: String in imports:
		var cf := ConfigFile.new()
		if cf.load(ip) != OK:
			continue
		for dest: Variant in cf.get_value("deps", "dest_files", []):
			var ds: String = str(dest)
			if ds.contains(".s3tc."):
				continue   # formato de PC; no Android vai o .etc2 (ETC2/ASTC)
			var f := FileAccess.open(ds, FileAccess.READ)
			if f:
				total += f.get_length()
				f.close()
	return total
