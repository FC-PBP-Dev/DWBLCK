# Ruta: res://escenas/enano_player.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Controlador 2D top-down del enano (movimiento y detección de zonas interactuables).
extends CharacterBody2D

signal zona_enfocada_cambiada(zona: Area2D)
signal interaccion_solicitada(zona: Area2D)

const VERSION_SCRIPT: String = "0.1.0"

@export var velocidad: float = 120.0
@export var color_enano: Color = Color("#e07a2b")
@export var color_visor: Color = Color("#ffd166")

@onready var _cuerpo_visual: ColorRect = $CuerpoVisual
@onready var _frente_visual: ColorRect = $FrenteVisual
@onready var _colision_cuerpo: CollisionShape2D = $ColisionCuerpo
@onready var _detector: Area2D = $DetectorInteraccion
@onready var _colision_detector: CollisionShape2D = $DetectorInteraccion/ColisionDetector

var _ultima_direccion: Vector2 = Vector2.DOWN
var _direccion_externa: Vector2 = Vector2.ZERO
var _zonas_cercanas: Array[Area2D] = []
var _zona_enfocada: Area2D = null


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_configurar_visual_y_colision()
	_detector.area_entered.connect(_al_entrar_zona)
	_detector.area_exited.connect(_al_salir_zona)
	_actualizar_visor()


func _configurar_visual_y_colision() -> void:
	_cuerpo_visual.position = Vector2(-12.0, -12.0)
	_cuerpo_visual.size = Vector2(24.0, 24.0)
	_cuerpo_visual.color = color_enano

	_frente_visual.size = Vector2(8.0, 6.0)
	_frente_visual.color = color_visor

	var forma_cuerpo: RectangleShape2D = RectangleShape2D.new()
	forma_cuerpo.size = Vector2(20.0, 20.0)
	_colision_cuerpo.shape = forma_cuerpo

	var forma_detector: CircleShape2D = CircleShape2D.new()
	forma_detector.radius = 26.0
	_colision_detector.shape = forma_detector


func _physics_process(_delta: float) -> void:
	var dir: Vector2 = _leer_direccion_entrada()
	velocity = dir * velocidad
	move_and_slide()

	if dir != Vector2.ZERO:
		_ultima_direccion = dir
		_actualizar_visor()
		_actualizar_zona_enfocada()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		intentar_interactuar()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_E:
			intentar_interactuar()


func _leer_direccion_entrada() -> Vector2:
	var dir: Vector2 = Vector2.ZERO
	if Input.is_action_pressed("ui_left") or Input.is_physical_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_action_pressed("ui_right") or Input.is_physical_key_pressed(KEY_D):
		dir.x += 1.0
	if Input.is_action_pressed("ui_up") or Input.is_physical_key_pressed(KEY_W):
		dir.y -= 1.0
	if Input.is_action_pressed("ui_down") or Input.is_physical_key_pressed(KEY_S):
		dir.y += 1.0

	if dir == Vector2.ZERO and _direccion_externa != Vector2.ZERO:
		dir = _direccion_externa

	return dir.normalized()


func establecer_direccion_externa(dir: Vector2) -> void:
	_direccion_externa = dir.limit_length(1.0)


func intentar_interactuar() -> void:
	if _zona_enfocada != null and is_instance_valid(_zona_enfocada):
		interaccion_solicitada.emit(_zona_enfocada)


func _actualizar_visor() -> void:
	var dominante: Vector2 = _ultima_direccion
	if absf(dominante.x) >= absf(dominante.y):
		_frente_visual.position = Vector2(4.0, -3.0) if dominante.x >= 0.0 else Vector2(-12.0, -3.0)
	else:
		_frente_visual.position = Vector2(-4.0, 6.0) if dominante.y >= 0.0 else Vector2(-4.0, -12.0)


func _al_entrar_zona(area: Area2D) -> void:
	if not area.is_in_group("interactuables"):
		return
	if not _zonas_cercanas.has(area):
		_zonas_cercanas.append(area)
	_actualizar_zona_enfocada()


func _al_salir_zona(area: Area2D) -> void:
	if _zonas_cercanas.has(area):
		_zonas_cercanas.erase(area)
	_actualizar_zona_enfocada()


func _actualizar_zona_enfocada() -> void:
	var mas_cercana: Area2D = null
	var dist_min: float = INF

	for i in range(_zonas_cercanas.size() - 1, -1, -1):
		var z: Area2D = _zonas_cercanas[i]
		if not is_instance_valid(z):
			_zonas_cercanas.remove_at(i)
			continue
		var d: float = global_position.distance_squared_to(z.global_position)
		if d < dist_min:
			dist_min = d
			mas_cercana = z

	if mas_cercana == _zona_enfocada:
		return

	if _zona_enfocada != null and is_instance_valid(_zona_enfocada) and _zona_enfocada.has_method("establecer_enfoque"):
		_zona_enfocada.call("establecer_enfoque", false)

	_zona_enfocada = mas_cercana

	if _zona_enfocada != null and _zona_enfocada.has_method("establecer_enfoque"):
		_zona_enfocada.call("establecer_enfoque", true)

	zona_enfocada_cambiada.emit(_zona_enfocada)
