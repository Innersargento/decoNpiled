class_name HowToPlayScreen
extends ScreenController
## Ajuda em tres abas. Cada assunto tem um texto, uma partida gravada e um desenho (0x8274E0A8).

const REPLAY := "Replays/help_%s_%d.dat"
const CHARACTER := "Characters/%s.nchar"
const ART_ZOOM := 0.75
const TAB_OFF := Color8(96, 88, 84)

## Cada assunto: id do titulo (o texto e o seguinte), partida, personagem e animacao.
const PLAYER := [
	[3010, "player_keys", "Ninja", "stand"], [3012, "player_rules", "Ninja", "skid"],
	[3014, "player_movement", "Ninja", "run"], [3016, "player_jump1", "Ninja", "jump"],
	[3018, "player_jump2", "Ninja", "jump"], [3020, "player_wallslide1", "Ninja", "wallslide"],
	[3022, "player_wallslide2", "Ninja", "wallslide"], [3024, "player_walljump", "Ninja", "jump"],
	[3026, "player_falling", "Ninja", "fall"], [3028, "player_falling2", "Ninja", "fall"],
]
const OBJECTS := [
	[3050, "objects_gold", "Gold", "idle"], [3052, "objects_oneway", "OneWayPlatform", "idle"],
	[3054, "objects_launchpad", "LaunchPad", "idle"], [3056, "objects_bounceblock", "BounceBlock", "idle"],
	[3058, "objects_door", "NormalDoor", "idle"], [3060, "objects_trapdoor", "TrapDoor", "idle"],
	[3062, "objects_lockeddoor", "LockedDoor", "idle"], [3064, "objects_lockeddoor", "LockedDoorSwitch", "idle"],
	[3068, "objects_exit", "ExitDoorSwitch", "idle"], [3070, "objects_zapdoor", "LaserDoor", "idle"],
]
const ENEMIES := [
	[3100, "enemies_mine", "Mine", "idle"], [3102, "enemies_floorguard", "FloorGuard", "idle"],
	[3104, "enemies_homing", "HomingTurret", "idle"], [3106, "enemies_gauss", "GaussTurret", "idle"],
	[3108, "enemies_thwump", "Thwump", "idle"], [3110, "enemies_drone", "ZapDrone", "idle"],
	[3112, "enemies_laser", "LaserDrone", "idle"], [3114, "enemies_chaingun", "ChainGunDrone", "idle"],
	[3116, "enemies_sweep", "RotatingTurret", "idle"], [3118, "enemies_pulse", "ForceFieldDrone", "idle"],
]
const TABS := {"Player": PLAYER, "Objects": OBJECTS, "Enemies": ENEMIES}

var _tab := 0
var _part := 0  # alguns assuntos tem mais de uma partida, em sequencia
var _replay: ReplayBox


func navigate(nav: UIScreen.Nav, _held: bool) -> void:
	if nav == UIScreen.Nav.LEFT or nav == UIScreen.Nav.RIGHT:
		_play(SOUND_CHANGE)
		_show_entry(posmod(screen.grid_selected + (1 if nav == UIScreen.Nav.RIGHT else -1), _entries().size()))


func swipe(nav: UIScreen.Nav) -> void:
	navigate(nav, false)


func key(pressed: String) -> void:
	if pressed == "LT" or pressed == "RT":
		_show_tab(posmod(_tab + (1 if pressed == "RT" else -1), TABS.size()))


func click(pos: Vector2) -> bool:
	var cell := screen.cell_at("HelpEntryGrid", pos)
	if cell >= 0:
		if cell != screen.grid_selected:
			_play(SOUND_CHANGE)
			_show_entry(cell)
		return true
	for i in TABS.size():
		if screen.is_over("StaticArt" + TABS.keys()[i], pos):
			_show_tab(i)
			return true
	return false


func process(delta: float) -> void:
	_replay.process(delta)
	if _replay.view.player.finished():
		_part += 1
		_play_replay()


func close() -> void:
	_replay.view.stop()
	app.set_backdrop_muted(false)
	super()


func _setup() -> void:
	app.set_backdrop_muted(true)
	_replay = ReplayBox.new(app, screen, "ReplayBox", "LStick")
	_replay.view.follow = false
	_show_tab(0)


func _entries() -> Array:
	return TABS.values()[_tab]


func _show_tab(tab: int) -> void:
	_tab = tab
	for i in TABS.size():
		var tab_name: String = TABS.keys()[i]
		screen.tints["StaticArt" + tab_name] = screen.element("StaticArtBackground").color if i == tab else TAB_OFF
		screen.tints[tab_name + "Txt"] = UIScreen.FOCUS if i == tab else UIScreen.LIGHT
	var grid := screen.element("HelpEntryGrid")
	var arts: Array[Node2D] = []
	for entry: Array in _entries():
		var art := CharacterArt.new(app.ctx.character(CHARACTER % entry[2]), entry[3],
				grid.rect.size / Vector2(grid.grid), ART_ZOOM, false)
		art.colors = app.costumes.colors(0)
		arts.append(art)
	screen.set_cells(arts)
	_show_entry(0)


func _show_entry(index: int) -> void:
	screen.grid_selected = index
	var id: int = _entries()[index][0]
	screen.texts["InfoTitleTxt"] = _text(id)
	screen.texts["InfoTxt"] = _text(id + 1)
	_part = 0
	_play_replay()


## Depois da ultima partida do assunto, volta a primeira (0x82169090).
func _play_replay() -> void:
	var replay: String = _entries()[screen.grid_selected][1]
	if not app.ctx.data.has(REPLAY % [replay, _part]):
		_part = 0
	_replay.play(REPLAY % [replay, _part])
