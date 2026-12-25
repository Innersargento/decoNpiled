class_name LevelView
extends Node2D
## Desenha uma fase como o original (0x821D3D78): fundo, tiles claros vistos com a camera
## a 97,8% do tamanho e tiles escuros por cima. Unidade: 1 tile. Y aponta para cima.

const COLOR_OUTSIDE := Color8(0x88, 0x82, 0x7C)
const COLOR_EDGE := Color8(0xA0, 0x9B, 0x95)
const EDGE_ZOOM := 0.978
const BACKGROUND_TILES := 51.2  # tiles por repeticao da textura (0x821EA200)
const BACKGROUND_DRIFT := 0.005  # quanto o fundo acompanha a camera, em texturas por tile
const ATLAS_CELL := 0.125
const ATLAS_INSET := 0.01416015625

var level: LevelData
var background: Texture2D
var atlas: Texture2D
var camera := LevelCamera.new()
var actors: SimView  # objetos e ninja, entre os tiles claros e os escuros
var effects: GameEffects
var screen_center := Vector2.INF  # onde a camera aponta; sem valor, o meio da janela
var _mesh: ArrayMesh
var _front := Node2D.new()


func _init(data: GameData) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	atlas = data.load_texture("Textures/TileTexture.dds")
	background = data.load_texture("Textures/Backgrounds/CirB001.png")
	actors = SimView.new(data)
	actors.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	add_child(actors)
	_front.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	_front.draw.connect(_draw_front)
	add_child(_front)
	var effects_view := EffectsView.new(data)
	add_child(effects_view)
	effects = GameEffects.new(effects_view)


func show_level(new_level: LevelData) -> void:
	show_simulation(Simulation.new(new_level))


func show_simulation(sim: Simulation) -> void:
	level = sim.level
	_mesh = build_mesh(level)
	actors.show_simulation(sim)
	effects.start(sim)
	camera.reset(Vector2(level.width, level.height))
	_front.queue_redraw()
	fit()


## So os tiles, sem objetos nem ninja, para o editor.
func show_tiles(new_level: LevelData) -> void:
	level = new_level
	_mesh = build_mesh(level)
	actors.visible = false
	_front.queue_redraw()
	fit()


## Chamar depois de cada passo da simulacao.
func after_step() -> void:
	actors.after_step()
	effects.after_step(actors.sim, actors.body, actors.is_torn())


## Aplica a camera a tela. Chamar quando ela se mover ou a janela mudar.
func fit() -> void:
	if level == null:
		return
	scale = Vector2(camera.zoom, -camera.zoom)
	var middle := screen_center if screen_center.is_finite() else get_viewport_rect().size * 0.5
	position = middle - camera.center * scale
	if actors.sim != null:
		actors.refresh_ninja()
	queue_redraw()


func _draw() -> void:
	if level == null:
		return
	if background:
		_draw_background()
	# Menor que os tiles da frente, em torno da camera: a borda aparece para o lado de dentro.
	var edge := Transform2D(0.0, Vector2.ONE * EDGE_ZOOM, 0.0, camera.center * (1.0 - EDGE_ZOOM))
	draw_mesh(_mesh, atlas, edge, COLOR_EDGE)


func _draw_background() -> void:
	var half := Vector2.ONE * 0.5
	var rect := Rect2(half, Vector2(level.width, level.height) - half * 2.0)
	var pixels := background.get_size()
	var offset := -camera.center * BACKGROUND_DRIFT
	draw_texture_rect_region(background, rect, Rect2(
			(rect.position / BACKGROUND_TILES + offset) * pixels, rect.size / BACKGROUND_TILES * pixels))


func _draw_front() -> void:
	if level != null:
		_front.draw_mesh(_mesh, atlas, Transform2D.IDENTITY, COLOR_OUTSIDE)


static func build_mesh(level: LevelData) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in level.height:
		for x in level.width:
			var tile := level.tile_at(x, y)
			var shape := tile & 0xF
			if shape == 0:
				continue
			var cell := shape * 4 + ((tile >> 4) & 3)
			var uv0 := Vector2(cell % 8, cell / 8) * ATLAS_CELL + Vector2.ONE * ATLAS_INSET
			var uv1 := uv0 + Vector2.ONE * (ATLAS_CELL - 2.0 * ATLAS_INSET)
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
					Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				st.set_uv(uv0 + (uv1 - uv0) * corner)
				st.add_vertex(Vector3(x + corner.x, y + corner.y, 0.0))
	return st.commit()
