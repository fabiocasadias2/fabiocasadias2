extends SceneTree
## Gera os recursos dos personagens (Agente 3D) em res://assets/characters/ — rodar depois de mudar qualquer
## gerador em scripts/models/chargen/:
##   /opt/godot47 --headless --path . -s res://tools/build_characters.gd            (tudo, ~5–8 min)
##   /opt/godot47 --headless --path . -s res://tools/build_characters.gd -- hair    (só cabelos; body|outfit|boots|body0 = só corpo LOD0, rápido)


func _init() -> void:
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		only = a
	CgAssets.bake_all(only)
	quit()
