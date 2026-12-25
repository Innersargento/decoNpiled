extends SceneTree
## Le todas as fases originais e confere a estrutura.
## Uso: godot --headless --path godot --script res://tests/test_levels.gd


func _init() -> void:
	var data := GameData.new()
	if data.open() != OK:
		printerr("Dados do jogo nao encontrados")
		quit(1)
		return
	var failures := 0
	var total_objects := 0
	var levels := data.list(".nlev")
	for path in levels:
		var bytes := data.read(path)
		var level := LevelData.parse(bytes)
		var ok := level != null
		if ok:
			total_objects += level.objects.size()
			for tile in level.tiles:
				ok = ok and (tile >> 4) <= 3
			for obj in level.objects:
				ok = ok and obj.type in LevelData.ObjectType.values()
			var tail := 4 + (1 + level.name.to_utf8_buffer().size() if level.name_id == -1 else 0)
			ok = ok and bytes.size() == 28 + (level.width - 2) * (level.height - 2) \
					+ level.objects.size() * LevelData.OBJECT_SIZE + tail
		if not ok:
			failures += 1
			printerr("FALHOU: ", path)
	print("%d fases, %d objetos, %d falhas" % [levels.size(), total_objects, failures])
	quit(1 if failures > 0 or levels.is_empty() else 0)
