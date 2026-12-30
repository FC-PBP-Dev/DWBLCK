# Ruta: res://escenas/zona_interactuable.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Zona reutilizable para estaciones del taller y vetas/salidas de la mina (prototipo gris).
extends Area2D

@export var id_zona: String = "zona"
@export var titulo: String = "Estación"
@export var accion_texto: String = "Usar"
@export var color_bloque: Color = Color("#888888")
@export var tamano: Vector2 = Vector2(32.0, 32.0)
@export var margen_deteccion: float = 16.0
@export var es_solida: bool = true

@onready var _colision_zona: CollisionShape2D = $ColisionZona
@onready var _cuerpo_visual: ColorRect = $CuerpoVisual
@onready var _etiqueta: Label = $Etiqueta
@onready var _colision_solida: CollisionShape2D = $CuerpoSolido/ColisionSolida

var _enfocada: bool = false


func _ready() -> void:
	add_to_group("interactuables")
	_configurar_geometria_y_visual()
	establecer_enfoque(false)


func _configurar_geometria_y_visual() -> void:
	var forma_zona: RectangleShape2D = RectangleShape2D.new()
	forma_zona.size = tamano + Vector2(margen_deteccion, margen_deteccion)
	_colision_zona.shape = forma_zona

	var forma_solida: RectangleShape2D = RectangleShape2D.new()
	forma_solida.size = tamano
	_colision_solida.shape = forma_solida
	_colision_solida.set_deferred("disabled", not es_solida)

	_cuerpo_visual.position = -tamano * 0.5
	_cuerpo_visual.size = tamano
	_cuerpo_visual.color = color_bloque

	_etiqueta.text = titulo
	_etiqueta.position = Vector2(-60.0, -tamano.y * 0.5 - 16.0)
	_etiqueta.size = Vector2(120.0, 14.0)
	_etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etiqueta.add_theme_font_size_override("font_size", 10)
	_etiqueta.add_theme_color_override("font_color", Color("#f2f2f2"))
	_etiqueta.add_theme_color_override("font_outline_color", Color("#000000"))
	_etiqueta.add_theme_constant_override("outline_size", 2)


func establecer_enfoque(activa: bool) -> void:
	_enfocada = activa
	if _cuerpo_visual == null:
		return
	_cuerpo_visual.color = color_bloque.lightened(0.28) if _enfocada else color_bloque


func obtener_aviso_interaccion() -> String:
	return "[E / Espacio] %s: %s" % [accion_texto, titulo]
