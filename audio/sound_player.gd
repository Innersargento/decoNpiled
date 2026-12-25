class_name SoundPlayer
extends Node
## Toca os sons (.ptch) e as musicas originais. Como no jogo, nada muda com a posicao na tela,
## varios arquivos do mesmo som se revezam e um som alem da polifonia e ignorado (0x822B9C28).

const PATCHES := "Sound/Patch/"
const MUSIC := "Sound/Music/%s.ogg"
const SILENCE_DB := -100.0


class Voice:
	var player: AudioStreamPlayer
	var volume := 1.0


class Sound:
	var streams: Array[AudioStreamOggVorbis] = []
	var voices: Array = []  # por arquivo, um Array de Voice
	var polyphony := 1
	var next := 0


var sound_volume := 1.0
var music_volume := 1.0
var music := ""  # nome da musica atual

var _data: GameData
var _sounds: Dictionary = {}  # nome -> Sound
var _loops: Dictionary = {}  # chave -> Voice, ou null se nao havia voz livre
var _music_player := AudioStreamPlayer.new()
var _track := 0


func _init(data: GameData) -> void:
	_data = data
	add_child(_music_player)
	for path in data.list(".ptch"):
		var patch := SoundPatch.parse(data.read(path).get_string_from_ascii())
		if patch == null:
			push_error("Som invalido: %s" % path)
			continue
		var sound := Sound.new()
		sound.polyphony = patch.polyphony
		for file in patch.files:
			var stream := _load_ogg(file)
			if stream != null:
				sound.streams.append(stream)
				sound.voices.append([])
		if not sound.streams.is_empty():
			_sounds[patch.name] = sound


## O volume do jogo cai 6 dB a cada metade (0x82119678).
static func to_db(volume: float) -> float:
	return maxf(6.0 * log(volume) / log(2.0), SILENCE_DB) if volume > 0.0 else SILENCE_DB


func set_volumes(new_sound: float, new_music: float) -> void:
	sound_volume = clampf(new_sound, 0.0, 1.0)
	music_volume = clampf(new_music, 0.0, 1.0)
	_music_player.volume_db = to_db(music_volume)
	for sound: Sound in _sounds.values():
		for voices: Array in sound.voices:
			for voice: Voice in voices:
				_apply_volume(voice)


func has_sound(sound_name: String) -> bool:
	return _sounds.has(sound_name)


## Devolve false se o som nao existe ou se todas as vozes dele estao ocupadas.
func play(sound_name: String, volume := 1.0) -> bool:
	return _start(sound_name, volume, false) != null


# --- Sons continuos, identificados por uma chave ---

func has_loop(key: Variant) -> bool:
	return _loops.has(key)


func start_loop(key: Variant, sound_name: String, volume: float) -> void:
	stop_loop(key)
	_loops[key] = _start(sound_name, volume, true)


func set_loop_volume(key: Variant, volume: float) -> void:
	var voice: Voice = _loops.get(key)
	if voice != null:
		voice.volume = volume
		_apply_volume(voice)


func stop_loop(key: Variant) -> void:
	var voice: Voice = _loops.get(key)
	if voice != null:
		voice.player.stop()
	_loops.erase(key)


func loop_keys() -> Array:
	return _loops.keys()


## Na pausa os sons continuos seguem mudos; o proximo volume os traz de volta (0x8211E4C0).
func mute_loops() -> void:
	for key: Variant in _loops:
		set_loop_volume(key, 0.0)


# --- Musica ---

func play_menu_music() -> void:
	if music != "MainMenu":
		_play_music("MainMenu")


## InGame1, InGame2... uma por partida, voltando a primeira no fim (0x82119930).
func play_game_music() -> void:
	_track += 1
	if not _data.has(MUSIC % ("InGame%d" % _track)):
		_track = 1
	_play_music("InGame%d" % _track)


func _play_music(music_name: String) -> void:
	music = music_name
	var stream := _load_ogg(MUSIC % music_name)
	if stream == null:
		return
	stream.loop = true
	_music_player.stream = stream
	_music_player.volume_db = to_db(music_volume)
	_music_player.play()


func _start(sound_name: String, volume: float, looped: bool) -> Voice:
	var sound: Sound = _sounds.get(sound_name)
	if sound == null:
		push_error("Som desconhecido: %s" % sound_name)
		return null
	sound.next = (sound.next + 1) % sound.streams.size()
	var voice := _free_voice(sound)
	if voice == null:
		return null
	var stream := sound.streams[sound.next]
	if looped:
		stream = stream.duplicate()
		stream.loop = true
	voice.player.stream = stream
	voice.volume = volume
	_apply_volume(voice)
	voice.player.play()
	return voice


func _free_voice(sound: Sound) -> Voice:
	var voices: Array = sound.voices[sound.next]
	for voice: Voice in voices:
		if not voice.player.playing:
			return voice
	if voices.size() >= sound.polyphony:
		return null
	var voice := Voice.new()
	voice.player = AudioStreamPlayer.new()
	add_child(voice.player)
	voices.append(voice)
	return voice


func _apply_volume(voice: Voice) -> void:
	voice.player.volume_db = to_db(clampf(voice.volume * sound_volume, 0.0, 1.0))


func _load_ogg(path: String) -> AudioStreamOggVorbis:
	var bytes := _data.read(path)
	if bytes.is_empty():
		return null
	# Os arquivos tem um comentario fora do padrao, e o Godot avisa em cada um deles.
	var printing := Engine.print_error_messages
	Engine.print_error_messages = false
	var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
	Engine.print_error_messages = printing
	if stream == null:
		push_error("Som invalido: %s" % path)
	return stream
