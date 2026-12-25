class_name ScreenData
extends RefCounted
## Tela de menu original (.nscr, big-endian). Formato em docs/formato-nscr.md.

enum Type {
	PANEL = 1, BUTTON, STATIC_TEXT, LIST_BOX, STATIC_ART, PROGRESS_BAR, GRID_BOX, TITLED_PANEL,
	SELECTION_BOX, SLIDER, IN_GAME_ART, TEXT_BOX, REPLAY_BOX, WAITING_ICON,
}


class Element:
	var type: int
	var id: int
	var name: String
	var rect: Rect2
	var delay_in: float
	var delay_out: float
	var children: Array[Element] = []
	var nav := PackedInt32Array([-1, -1, -1, -1])  # esquerda, direita, cima, baixo
	var text_id := -1
	var color := Color.WHITE
	var texture: String
	var flip_h := false
	var align := 0  # StaticText: 0-2 topo, 3-5 meio, 6-8 base; esquerda/centro/direita
	var style := 0  # Button: 0 simples, 1 com icone e numero, 2 coluna de episodio
	var icon := 0
	var number := 0
	var grid := Vector2i.ONE
	var character: String  # InGameArt: arquivo .nchar, animacao e tamanho
	var animation: String
	var zoom := 1.0


var version: int
var name: String
var root: Element
var anims_in: Dictionary = {}  # nome do elemento -> nome da animacao
var anims_out: Dictionary = {}

var _s := StreamPeerBuffer.new()
var _ok := true


static func parse(bytes: PackedByteArray) -> ScreenData:
	var screen := ScreenData.new()
	screen._s.data_array = bytes
	screen._s.big_endian = true
	screen.version = screen._int()
	screen.name = screen._string()
	screen.root = screen._element()
	screen.anims_in = screen._anims()
	screen.anims_out = screen._anims()
	return screen if screen._ok else null


func _element() -> Element:
	var e := Element.new()
	e.type = _int()
	e.id = _int()
	e.name = _string()
	e.rect = Rect2(_int(), _int(), _int(), _int())
	if version >= 2:
		e.delay_in = _float()
		e.delay_out = _float()
	match e.type:
		Type.PANEL:
			for i in _count():
				e.children.append(_element())
				if not _ok:
					return e
			_byte()
		Type.BUTTON:
			_read_nav(e)
			e.text_id = _int()
			_int()
			if version >= 2:
				e.style = _int()
				e.icon = _int()
				e.number = _int()
		Type.STATIC_TEXT:
			e.text_id = _int()
			e.align = _int()
			e.color = _color()
		Type.LIST_BOX:
			_read_nav(e)
			_byte()
		Type.STATIC_ART:
			e.color = _color()
			e.texture = _string()
			if version >= 4:
				e.flip_h = _int() == 1
		Type.PROGRESS_BAR:
			_int()
			e.color = _color()
		Type.GRID_BOX:
			e.grid = Vector2i(_int(), _int())
		Type.TITLED_PANEL:
			_int()
			if version <= 2:
				_string()
			else:
				e.text_id = _int()
		Type.SELECTION_BOX, Type.SLIDER:
			_read_nav(e)
		Type.IN_GAME_ART:
			e.character = _string()
			e.animation = _string()
			e.zoom = _float()
		Type.TEXT_BOX:
			_read_nav(e)
			for i in 3:
				_int()
		Type.REPLAY_BOX:
			_string()
			_byte()
		Type.WAITING_ICON:
			pass
		_:
			_ok = false
	return e


func _read_nav(e: Element) -> void:
	for i in 4:
		e.nav[i] = _int()


func _anims() -> Dictionary:
	var out := {}
	for i in _count():
		var anim := _string()
		out[_string()] = anim
		if not _ok:
			break
	return out


func _has(size: int) -> bool:
	_ok = _ok and size >= 0 and _s.get_available_bytes() >= size
	return _ok


func _count() -> int:
	var n := _int()
	if n < 0 or n > 1024:
		_ok = false
	return n if _ok else 0


func _int() -> int:
	return _s.get_32() if _has(4) else 0


func _float() -> float:
	return _s.get_float() if _has(4) else 0.0


func _byte() -> int:
	return _s.get_u8() if _has(1) else 0


func _string() -> String:
	var size := _byte()
	return _s.get_data(size)[1].get_string_from_ascii() if size > 0 and _has(size) else ""


func _color() -> Color:
	var argb := _int() & 0xFFFFFFFF
	return Color.hex(((argb << 8) & 0xFFFFFFFF) | (argb >> 24))
