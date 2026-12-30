# Ruta: res://escenas/ui/controles_tactiles_temp.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Cruceta y botón Usar temporales para probar el prototipo con clic o toque (sin teclado físico).
extends CanvasLayer

@export var mostrar_controles: bool = true

var _enano: CharacterBody2D = null
var _direcciones_activas: Array[Vector2] = []


func _ready() -> void:
	if not mostrar_controles:
		return

	_enano = get_parent().get_node_or_null("EnanoPlayer") as CharacterBody2D
	if _enano == null:
		push_warning("ControlesTactiles: no se encontró el nodo hermano EnanoPlayer.")
		return

	_crear_boton_direccion("W", Vector2(32.0, 134.0), Vector2(30.0, 30.0), Vector2.UP)
	_crear_boton_direccion("A", Vector2(2.0, 166.0), Vector2(30.0, 30.0), Vector2.LEFT)
	_crear_boton_direccion("S", Vector2(32.0, 198.0), Vector2(30.0, 30.0), Vector2.DOWN)
	_crear_boton_direccion("D", Vector2(62.0, 166.0), Vector2(30.0, 30.0), Vector2.RIGHT)

	var btn_usar: Button = _crear_boton_base("E\nUsar", Vector2(580.0, 166.0), Vector2(56.0, 56.0))
	btn_usar.pressed.connect(_al_pulsar_usar)


func _crear_boton_base(texto: String, pos: Vector2, tam: Vector2) -> Button:
	var btn: Button = Button.new()
	btn.text = texto
	btn.position = pos
	btn.size = tam
	btn.custom_minimum_size = tam
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 11)
	add_child(btn)
	return btn


func _crear_boton_direccion(texto: String, pos: Vector2, tam: Vector2, dir: Vector2) -> void:
	var btn: Button = _crear_boton_base(texto, pos, tam)
	btn.button_down.connect(_al_presionar_direccion.bind(dir))
	btn.button_up.connect(_al_soltar_direccion.bind(dir))


func _al_presionar_direccion(dir: Vector2) -> void:
	if not _direcciones_activas.has(dir):
		_direcciones_activas.append(dir)
	_aplicar_direccion()


func _al_soltar_direccion(dir: Vector2) -> void:
	_direcciones_activas.erase(dir)
	_aplicar_direccion()


func _aplicar_direccion() -> void:
	if _enano == null or not is_instance_valid(_enano):
		return
	var total: Vector2 = Vector2.ZERO
	for d in _direcciones_activas:
		total += d
	_enano.call("establecer_direccion_externa", total)


func _al_pulsar_usar() -> void:
	if _enano == null or not is_instance_valid(_enano):
		return
	_enano.call("intentar_interactuar")
