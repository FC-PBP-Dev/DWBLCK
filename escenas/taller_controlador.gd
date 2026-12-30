# Ruta: res://escenas/taller_controlador.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Coordinador del prototipo en gris del taller: enlaza al enano y las estaciones con los módulos MVP.
extends Node2D

const VERSION_ESCENA: String = "0.1.0"

@onready var _modulo_tiempo: Node = $ModuloTiempo
@onready var _modulo_pedidos: Node = $ModuloPedidos
@onready var _modulo_viaje: Node = $ModuloViaje
@onready var _modulo_inventario: Node = $ModuloInventario
@onready var _modulo_fabricacion: Node = $ModuloFabricacion
@onready var _enano: CharacterBody2D = $EnanoPlayer
@onready var _aviso: Label = $HUDTemporal/AvisoInteraccion


func _ready() -> void:
	_enano.zona_enfocada_cambiada.connect(_al_cambiar_zona_enfocada)
	_enano.interaccion_solicitada.connect(_al_interactuar_con_zona)
	_modulo_tiempo.dia_terminado.connect(_al_terminar_dia)

	_aviso.text = "WASD / Flechas: moverte | Acércate a una estación y pulsa E o Espacio"
	print("Taller gris v%s listo | Día %d | Oro %d | Energía %.1f/%.1f" % [
		VERSION_ESCENA,
		DatosJuego.dia_actual,
		int(DatosJuego.personaje["oro"]),
		float(DatosJuego.personaje["energia_actual"]),
		float(DatosJuego.personaje["energia_max"]),
	])


func _al_cambiar_zona_enfocada(zona: Area2D) -> void:
	if zona == null:
		_aviso.text = "WASD / Flechas: moverte | Acércate a una estación"
		return
	if zona.has_method("obtener_aviso_interaccion"):
		_aviso.text = str(zona.call("obtener_aviso_interaccion"))


func _al_interactuar_con_zona(zona: Area2D) -> void:
	if zona == null or not ("id_zona" in zona):
		return

	var id_zona: String = str(zona.get("id_zona"))
	match id_zona:
		"mostrador":
			var propuesta: Dictionary = _modulo_pedidos.generar_pedido_cliente("civil", "daga_cobre")
			var paga_1d: int = _modulo_pedidos.calcular_paga_por_plazo(str(propuesta["id_receta"]), 1)
			var paga_2d: int = _modulo_pedidos.calcular_paga_por_plazo(str(propuesta["id_receta"]), 2)
			var msg: String = "%s pide 1x %s (1d: %d oro / 2d: %d oro)" % [
				str(propuesta["cliente"]),
				str(propuesta["nombre_item"]),
				paga_1d,
				paga_2d,
			]
			_aviso.text = msg
			print("[Mostrador] %s" % msg)

		"fragua":
			var recetas: Array[Dictionary] = _modulo_fabricacion.obtener_recetas_disponibles()
			var nombres: PackedStringArray = PackedStringArray()
			for r in recetas:
				nombres.append("%s (%.0f ene)" % [str(r["nombre"]), float(r["costo_energia"])])
			var msg_fragua: String = "Recetas: %s | Energía: %.1f" % [
				", ".join(nombres),
				float(DatosJuego.personaje["energia_actual"]),
			]
			_aviso.text = msg_fragua
			print("[Fragua] %s" % msg_fragua)

		"almacen":
			var stock: Dictionary = _modulo_inventario.obtener_resumen_inventario("almacen_taller")
			var partes: PackedStringArray = PackedStringArray()
			for k in stock.keys():
				partes.append("%s=%d" % [_modulo_inventario.obtener_nombre_item(str(k)), int(stock[k])])
			var texto_stock: String = "vacío" if partes.is_empty() else ", ".join(partes)
			var msg_alm: String = "Almacén: %s | Mochila: %d/%d" % [
				texto_stock,
				_modulo_inventario.obtener_usado_mochila(),
				_modulo_inventario.obtener_capacidad_mochila(),
			]
			_aviso.text = msg_alm
			print("[Almacén] %s" % msg_alm)

		"cama":
			_modulo_tiempo.cerrar_dia(true)

		"puerta_mina":
			var eval: Dictionary = _modulo_viaje.evaluar_viaje("mina_local", "directo")
			var msg_puerta: String = "Destino: %s | Permitido=%s | Riesgo=%s (escena Mina en Paso 14)" % [
				str(eval.get("nombre_destino", "Mina del Valle")),
				str(eval.get("permitido", false)),
				str(eval.get("riesgoso", false)),
			]
			_aviso.text = msg_puerta
			print("[Puerta] %s" % msg_puerta)

		_:
			print("[Taller] Zona sin acción asignada: %s" % id_zona)


func _al_terminar_dia(dia_anterior: int, nuevo_dia: int) -> void:
	_modulo_pedidos.revisar_vencimientos()
	var msg: String = "Día %d -> Día %d | Energía restaurada %.1f/%.1f" % [
		dia_anterior,
		nuevo_dia,
		float(DatosJuego.personaje["energia_actual"]),
		float(DatosJuego.personaje["energia_max"]),
	]
	_aviso.text = msg
	print("[Descanso] %s" % msg)
