# Ruta: res://escenas/sala_gris.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Generador de sala en gris (prototipo 640x360, tiles 32x32) con suelo, rejilla y muros sólidos.
extends Node2D

@export var origen_sala: Vector2 = Vector2(64.0, 20.0)
@export var tamano_sala: Vector2 = Vector2(512.0, 320.0) # 16x10 tiles de 32x32
@export var grosor_muro: float = 32.0
@export var tamano_tile: float = 32.0
@export var mostrar_rejilla: bool = true
@export var mostrar_marcos_hud: bool = true
@export var color_fondo_exterior: Color = Color("#18171c")
@export var color_zona_hud: Color = Color("#222029")
@export var color_suelo: Color = Color("#46423d")
@export var color_rejilla: Color = Color(1.0, 1.0, 1.0, 0.08)
@export var color_muro: Color = Color("#2b2724")


func _ready() -> void:
	z_index = -10
	_construir_muros_solidos()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(640.0, 360.0)), color_fondo_exterior, true)

	if mostrar_marcos_hud:
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(64.0, 360.0)), color_zona_hud, true)
		draw_rect(Rect2(Vector2(576.0, 0.0), Vector2(64.0, 360.0)), color_zona_hud, true)
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(64.0, 360.0)), Color(1, 1, 1, 0.12), false, 1.0)
		draw_rect(Rect2(Vector2(576.0, 0.0), Vector2(64.0, 360.0)), Color(1, 1, 1, 0.12), false, 1.0)

	var interior: Rect2 = Rect2(
		origen_sala + Vector2(grosor_muro, grosor_muro),
		tamano_sala - Vector2(grosor_muro * 2.0, grosor_muro * 2.0)
	)
	draw_rect(interior, color_suelo, true)

	if mostrar_rejilla and tamano_tile > 0.0:
		var x: float = interior.position.x
		while x <= interior.end.x:
			draw_line(Vector2(x, interior.position.y), Vector2(x, interior.end.y), color_rejilla, 1.0)
			x += tamano_tile
		var y: float = interior.position.y
		while y <= interior.end.y:
			draw_line(Vector2(interior.position.x, y), Vector2(interior.end.x, y), color_rejilla, 1.0)
			y += tamano_tile

	draw_rect(Rect2(origen_sala.x, origen_sala.y, tamano_sala.x, grosor_muro), color_muro, true)
	draw_rect(Rect2(origen_sala.x, origen_sala.y + tamano_sala.y - grosor_muro, tamano_sala.x, grosor_muro), color_muro, true)
	draw_rect(Rect2(origen_sala.x, origen_sala.y + grosor_muro, grosor_muro, tamano_sala.y - grosor_muro * 2.0), color_muro, true)
	draw_rect(Rect2(origen_sala.x + tamano_sala.x - grosor_muro, origen_sala.y + grosor_muro, grosor_muro, tamano_sala.y - grosor_muro * 2.0), color_muro, true)


func _construir_muros_solidos() -> void:
	var alto_int: float = tamano_sala.y - grosor_muro * 2.0

	_crear_muro("MuroNorte", Vector2(origen_sala.x + tamano_sala.x * 0.5, origen_sala.y + grosor_muro * 0.5), Vector2(tamano_sala.x, grosor_muro))
	_crear_muro("MuroSur", Vector2(origen_sala.x + tamano_sala.x * 0.5, origen_sala.y + tamano_sala.y - grosor_muro * 0.5), Vector2(tamano_sala.x, grosor_muro))
	_crear_muro("MuroOeste", Vector2(origen_sala.x + grosor_muro * 0.5, origen_sala.y + grosor_muro + alto_int * 0.5), Vector2(grosor_muro, alto_int))
	_crear_muro("MuroEste", Vector2(origen_sala.x + tamano_sala.x - grosor_muro * 0.5, origen_sala.y + grosor_muro + alto_int * 0.5), Vector2(grosor_muro, alto_int))


func _crear_muro(nombre: String, centro: Vector2, tamano: Vector2) -> void:
	var cuerpo: StaticBody2D = StaticBody2D.new()
	cuerpo.name = nombre
	cuerpo.position = centro

	var colision: CollisionShape2D = CollisionShape2D.new()
	var forma: RectangleShape2D = RectangleShape2D.new()
	forma.size = tamano
	colision.shape = forma

	cuerpo.add_child(colision)
	add_child(cuerpo)
