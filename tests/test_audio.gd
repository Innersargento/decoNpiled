extends SceneTree
## Sons: arquivos, volumes, polifonia, sons continuos e o som de cada evento da simulacao.
## Joga ao acaso uma parte das fases para ver quais eventos aparecem e se todos tem som.

const SILENT := ["death", "hint", "laser", "win"]  # sem som no original
const LEVEL_STEP := 4
const STEPS := 600

var failures := 0


class Recorder extends SoundPlayer:
	var played: Dictionary = {}

	func play(sound_name: String, volume := 1.0) -> bool:
		played[sound_name] = maxf(played.get(sound_name, 0.0), volume)
		return super(sound_name, volume)

	func start_loop(key: Variant, sound_name: String, volume: float) -> void:
		played[sound_name] = maxf(played.get(sound_name, 0.0), volume)
		super(key, sound_name, volume)


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var data := GameData.new()
	data.open()
	var sounds := Recorder.new(data)
	root.add_child(sounds)
	_check(sounds._sounds.size() == 38, "38 sons lidos")
	for event: String in GameSounds.EVENTS:
		_check(sounds.has_sound(GameSounds.EVENTS[event]), "som de " + event)
	for sound: String in GameSounds.DEATHS.values() + ["NinjaDieRagdollWet", "NinjaDieRagdollDry",
			"NinjaSlideLoop", "NinjaWallSlideLoop", "MissileLoop", "LaserLoop"]:
		_check(sounds.has_sound(sound), "som " + sound)
	for sound: String in [ScreenController.SOUND_MOVE, ScreenController.SOUND_CHANGE,
			ScreenController.SOUND_CLICK, ScreenController.SOUND_FORWARD, ScreenController.SOUND_BACK,
			ScreenController.SOUND_POPUP]:
		_check(sounds.has_sound(sound), "som " + sound)

	_check(is_equal_approx(SoundPlayer.to_db(0.5), -6.0) and SoundPlayer.to_db(0.0) == -100.0, "curva de volume")
	_check(sounds.play("LaserDeath") and not sounds.play("LaserDeath"), "polifonia 1 ignora o segundo")
	sounds.set_volumes(0.5, 0.25)
	sounds.start_loop("teste", "LaserLoop", 0.5)
	_check(is_equal_approx(sounds._loops["teste"].player.volume_db, -12.0), "volume do som vezes o geral")
	sounds.mute_loops()
	_check(sounds._loops["teste"].player.volume_db == -100.0, "laco mudo na pausa")
	sounds.stop_loop("teste")
	_check(not sounds.has_loop("teste"), "laco parado")
	var tracks: Array[String] = []
	sounds.play_menu_music()
	for i in 3:
		sounds.play_game_music()
		tracks.append(sounds.music)
	_check(tracks == ["InGame1", "InGame2", "InGame1"], "revezamento de musicas")
	_check(sounds._music_player.playing and sounds._music_player.stream.loop, "musica em laco")

	sounds.played.clear()
	var game_sounds := GameSounds.new(sounds)
	var unknown := {}
	var paths := data.list(".nlev")
	seed(1)
	for l in range(0, paths.size(), LEVEL_STEP):
		var sim := Simulation.new(LevelData.parse(data.read(paths[l])))
		game_sounds.level_loaded()
		var axis := 0
		var jump := false
		for i in STEPS:
			if i % 20 == 0:
				axis = randi_range(-1, 1)
				jump = randf() < 0.6
			sim.step(axis, jump)
			for event: Array in sim.events:
				if not GameSounds.EVENTS.has(event[0]) and event[0] not in SILENT:
					unknown[event[0]] = true
			game_sounds.after_step(sim, PackedFloat32Array(), false)
	for path in paths:
		_visit_rare_objects(LevelData.parse(data.read(path)), game_sounds, sounds)
	# o drone de pulso so existe no editor e na ajuda
	var pulse := Replay.Player.new(Replay.parse(data.read("Replays/help_enemies_pulse_0.dat")))
	while not pulse.finished():
		pulse.advance()
		game_sounds.after_step(pulse.sim, PackedFloat32Array(), false)
	game_sounds.level_loaded()
	_check(sounds.loop_keys().is_empty(), "nenhum laco sobrou")
	_check(unknown.is_empty(), "eventos sem som: %s" % [unknown.keys()])
	var missing := []
	for sound: String in GameSounds.EVENTS.values() + GameSounds.DEATHS.values() + ["NinjaSlideLoop",
			"NinjaWallSlideLoop", "MissileLoop", "LaserLoop"]:
		if not sounds.played.has(sound):
			missing.append(sound)
	_check(missing.is_empty(), "sons que nunca tocaram: %s" % [missing])
	await _check_mixer(data)
	print("som: %d falhas" % failures)
	quit(1 if failures > 0 else 0)


## Poe o ninja ao lado dos objetos que o jogo ao acaso quase nunca alcanca.
func _visit_rare_objects(level: LevelData, game_sounds: GameSounds, sounds: Recorder) -> void:
	var wanted := {
		LevelData.ObjectType.NORMAL_DOOR: "NormalDoorClose", LevelData.ObjectType.TRAP_DOOR: "TrapDoor",
		LevelData.ObjectType.LASER_DRONE: "LaserLoop", LevelData.ObjectType.ROTATING_TURRET: "LaserDeath",
	}
	for data in level.objects:
		if not wanted.has(data.type) or sounds.played.has(wanted[data.type]):
			continue
		var sim := Simulation.new(level)
		game_sounds.level_loaded()
		for object in sim.objects:
			if object.type == data.type and object.pos == data.position:
				var target := object.pos
				if object is SimItems.Door:
					target = object.center if data.type == LevelData.ObjectType.NORMAL_DOOR else object.switch_pos
				elif object is SimEnemies.RotatingTurret:
					target += object.direction() * 0.9
				sim.ninja.pos = target
				break
		var start := sim.ninja.pos
		for i in 200:
			if i == 20 and data.type == LevelData.ObjectType.NORMAL_DOOR:
				sim.ninja.pos = Vector2(start.x + (5.0 if start.x < 16.0 else -5.0), start.y)  # sai da porta
			sim.step(0, false)
			game_sounds.after_step(sim, PackedFloat32Array(), false)


## O som chega ao mixer, e o volume geral vale.
func _check_mixer(data: GameData) -> void:
	var sounds := SoundPlayer.new(data)
	root.add_child(sounds)
	for child in root.get_children():
		if child is Recorder:
			child.queue_free()
	await create_timer(0.3).timeout
	var peaks: Array[float] = []
	for volume: float in [1.0, 0.25, 0.0]:
		sounds.set_volumes(1.0, volume)
		if sounds.music.is_empty():
			sounds.play_game_music()
		await create_timer(0.3).timeout
		var peak := -200.0
		for i in 40:
			await process_frame
			peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(0, 0))
			OS.delay_msec(10)
		peaks.append(peak)
	print("pico da musica a 100%%, 25%% e 0%%: %s dB" % [peaks])
	_check(peaks[0] > -40.0 and peaks[1] < peaks[0] - 6.0 and peaks[2] < -80.0, "nivel no mixer")
	sounds.queue_free()
	await create_timer(0.2).timeout


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("FALHOU: ", what)
		failures += 1
