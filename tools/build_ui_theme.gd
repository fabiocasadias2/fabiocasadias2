extends RefCounted
## Gera assets/ui/tema.tres a partir de UITheme.build() (o tema é definido em código; o .tres é a versão
## "congelada" para o editor e para carregar mais rápido). Rodar depois de mudar scripts/ui/ui_theme.gd:
##   /opt/godot47 --headless --path . res://tests/dev/run_one_test.tscn -- --test=res://tools/build_ui_theme.gd


func run(_host: Node) -> Array[String]:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui"))
	var err: int = ResourceSaver.save(UITheme.build(), UITheme.THEME_PATH)
	print("tema salvo em %s (erro=%d)" % [UITheme.THEME_PATH, err])
	return [] if err == OK else ["falha ao salvar o tema: %d" % err]
