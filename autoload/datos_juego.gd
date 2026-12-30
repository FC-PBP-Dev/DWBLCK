# Ruta: res://autoload/datos_juego.gd
# Versión: v0.2.0 | Fecha: 2026-12-30
# Autoload global: base de datos en memoria, tablas maestras, ranuras con stacks y orden del post-it.
extends Node

signal datos_actualizados(seccion: String)

const VERSION_BD: String = "0.2.0"
const CAPACIDAD_RANURAS_TOPE: int = 36
const MODOS_ORDEN_POSTIT: Array[String] = ["cantidad", "dificultad", "urgencia"]

# --- ESTADO GENERAL DE LA PARTIDA ---
var dia_actual: int = 1
var fase_pueblo: String = "MANANA_PEDIDOS" # MANANA_PEDIDOS | MEDIODIA_SALIDA | CIERRE_DIA
var ubicacion_actual: String = "taller"
var preferencia_orden_postit: String = "cantidad" # cantidad | dificultad | urgencia

# --- ESTADO DEL PERSONAJE ---
var personaje: Dictionary = {
	"nivel": 1,
	"vida": 100,
	"vida_max": 100,
	"energia_actual": 40.0,
	"energia_max": 40.0,
	"oro": 50,
	"lectura_enana_nivel": 1,
	"tier_tecnologico": 1,
}

# --- NIVELES DE HERRAMIENTAS (controlan qué fila lee cada módulo) ---
var herramientas: Dictionary = {
	"pico_nivel": 1,
	"martillo_nivel": 1,
	"yunque_nivel": 1,
}

# --- INVENTARIO (mochila por ranuras/stacks 12->36 vs. almacén del taller) ---
var inventario: Dictionary = {
	"capacidad_mochila_max": 12, # Sincronizado con capacidad_ranuras_max por compatibilidad
	"capacidad_ranuras_max": 12,
	"fuentes_capacidad": {
		"mochila": 12,
		"carreta": 0,
		"dron_1": 0,
		"dron_2": 0,
	},
	"ranuras_viaje": [], # Array de tamaño capacidad_ranuras_max: {} o {"id": String, "cantidad": int}
	"carga_viaje": {},   # Resumen sincronizado {id_item: total_unidades}
	"almacen_taller": {
		"mineral_cobre": 2,
		"mineral_carbon": 2,
	},
}

# --- LISTAS DINÁMICAS ---
var pedidos_activos: Array[Dictionary] = []
var bots_activos: Array[Dictionary] = [] # Preparado para Fase 3

# --- TABLAS MAESTRAS (constantes = solo lectura en ejecución) ---
const TABLA_PICO: Dictionary = {
	1: { "nombre": "Madera/Cobre", "poder_golpe": 1, "costo_energia": 2.0, "velocidad_gps": 1.0,  "dureza_max": 1, "animacion": "picar_pico_1" },
	2: { "nombre": "Hierro",       "poder_golpe": 2, "costo_energia": 2.0, "velocidad_gps": 1.15, "dureza_max": 2, "animacion": "picar_pico_2" },
	3: { "nombre": "Acero",        "poder_golpe": 4, "costo_energia": 1.5, "velocidad_gps": 1.3,  "dureza_max": 3, "animacion": "picar_pico_3" },
	4: { "nombre": "Rúnico",       "poder_golpe": 7, "costo_energia": 1.0, "velocidad_gps": 1.5,  "dureza_max": 4, "animacion": "picar_pico_4" },
}

const TABLA_MINERALES: Dictionary = {
	"mineral_carbon": {
		"nombre": "Carbón",
		"dureza": 1,
		"hp": 2,
		"drop_min": 1,
		"drop_max": 2,
		"ubicaciones": ["mina_local"],
		"tamano": "pequeno",
		"stack_max": 10,
		"icono_corto": "K",
		"color_icono": "#596270",
		"icono_path": "",
	},
	"mineral_cobre": {
		"nombre": "Cobre",
		"dureza": 1,
		"hp": 3,
		"drop_min": 1,
		"drop_max": 2,
		"ubicaciones": ["mina_local"],
		"tamano": "pequeno",
		"stack_max": 10,
		"icono_corto": "C",
		"color_icono": "#d97c3e",
		"icono_path": "",
	},
	"mineral_hierro": {
		"nombre": "Hierro",
		"dureza": 2,
		"hp": 5,
		"drop_min": 1,
		"drop_max": 2,
		"ubicaciones": ["mina_local"],
		"tamano": "pequeno",
		"stack_max": 10,
		"icono_corto": "H",
		"color_icono": "#8fa8c2",
		"icono_path": "",
	},
}

const TABLA_UBICACIONES: Dictionary = {
	"taller": {
		"nombre": "Taller Enano",
		"tipo": "segura",
		"nivel_recomendado": 1,
		"distancia_dias": 0,
		"minerales": [],
	},
	"mina_local": {
		"nombre": "Mina del Valle",
		"tipo": "mina",
		"nivel_recomendado": 1,
		"distancia_dias": 0,
		"minerales": ["mineral_carbon", "mineral_cobre", "mineral_hierro"],
	},
}

const TABLA_RECETAS: Dictionary = {
	"lingote_cobre": {
		"id": "lingote_cobre",
		"nombre": "Lingote de cobre",
		"categoria": "herreria",
		"idioma": "comun",
		"lectura_enana_requerida": 0,
		"tier_tecnologico": 1,
		"costo_energia": 4.0,
		"componentes": { "mineral_cobre": 2, "mineral_carbon": 1 },
		"ranuras_modulo": 0,
		"etapas_fabricacion": ["refinamiento"],
		"precio_base": 15,
		"tamano": "mediano",
		"stack_max": 5,
		"icono_corto": "L",
		"color_icono": "#e8a552",
		"icono_path": "",
	},
	"daga_cobre": {
		"id": "daga_cobre",
		"nombre": "Daga de cobre",
		"categoria": "herreria",
		"idioma": "comun",
		"lectura_enana_requerida": 0,
		"tier_tecnologico": 1,
		"costo_energia": 6.0,
		"componentes": { "lingote_cobre": 2 },
		"ranuras_modulo": 0,
		"etapas_fabricacion": ["herreria", "armado"],
		"precio_base": 45,
		"tamano": "unico",
		"stack_max": 1,
		"icono_corto": "D",
		"color_icono": "#c9534c",
		"icono_path": "",
	},
}


func _ready() -> void:
	recalcular_capacidad_mochila()
	var stats_pico: Dictionary = obtener_stats_pico()
	print("DatosJuego v%s listo | Día %d | Pico Lv.%d (%s, daño %d) | Energía %.1f/%.1f | Ranuras %d/%d" % [
		VERSION_BD,
		dia_actual,
		herramientas["pico_nivel"],
		stats_pico["nombre"],
		stats_pico["poder_golpe"],
		personaje["energia_actual"],
		personaje["energia_max"],
		obtener_ranuras_usadas(),
		int(inventario["capacidad_ranuras_max"]),
	])


func obtener_stats_pico() -> Dictionary:
	var nivel: int = int(herramientas["pico_nivel"])
	if TABLA_PICO.has(nivel):
		return TABLA_PICO[nivel]
	return TABLA_PICO[1]


func obtener_total_carga_viaje() -> int:
	var total: int = 0
	var carga: Dictionary = inventario["carga_viaje"]
	for id_item in carga:
		total += int(carga[id_item])
	return total


func obtener_ranuras_usadas() -> int:
	var usadas: int = 0
	var ranuras: Array = inventario["ranuras_viaje"]
	for slot_raw in ranuras:
		if slot_raw is Dictionary and not (slot_raw as Dictionary).is_empty():
			usadas += 1
	return usadas


func recalcular_capacidad_mochila() -> int:
	var fuentes: Dictionary = inventario["fuentes_capacidad"]
	var total_solicitado: int = 0
	for k in fuentes.keys():
		total_solicitado += maxi(0, int(fuentes[k]))

	var objetivo: int = clampi(total_solicitado, 0, CAPACIDAD_RANURAS_TOPE)
	var ranuras: Array = inventario["ranuras_viaje"]

	while ranuras.size() < objetivo:
		ranuras.append({})

	# Si se reduce capacidad, solo recorta ranuras vacías al final para no perder ítems
	while ranuras.size() > objetivo:
		var ultimo: Variant = ranuras[ranuras.size() - 1]
		if ultimo is Dictionary and (ultimo as Dictionary).is_empty():
			ranuras.pop_back()
		else:
			break

	inventario["capacidad_ranuras_max"] = ranuras.size()
	inventario["capacidad_mochila_max"] = ranuras.size()
	sincronizar_carga_viaje()
	return ranuras.size()


func sincronizar_carga_viaje() -> void:
	var carga: Dictionary = {}
	var ranuras: Array = inventario["ranuras_viaje"]
	for slot_raw in ranuras:
		if not (slot_raw is Dictionary):
			continue
		var slot: Dictionary = slot_raw
		if slot.is_empty():
			continue
		var id_item: String = str(slot.get("id", ""))
		var cant: int = int(slot.get("cantidad", 0))
		if id_item != "" and cant > 0:
			carga[id_item] = int(carga.get(id_item, 0)) + cant
	inventario["carga_viaje"] = carga


func obtener_info_item(id_item: String) -> Dictionary:
	if TABLA_MINERALES.has(id_item):
		var m: Dictionary = TABLA_MINERALES[id_item]
		return {
			"id": id_item,
			"nombre": str(m.get("nombre", id_item)),
			"tamano": str(m.get("tamano", "pequeno")),
			"stack_max": maxi(1, int(m.get("stack_max", 10))),
			"icono_corto": str(m.get("icono_corto", id_item.left(1).to_upper())),
			"color_icono": str(m.get("color_icono", "#7f8c9a")),
			"icono_path": str(m.get("icono_path", "")),
			"es_receta": false,
		}
	if TABLA_RECETAS.has(id_item):
		var r: Dictionary = TABLA_RECETAS[id_item]
		return {
			"id": id_item,
			"nombre": str(r.get("nombre", id_item)),
			"tamano": str(r.get("tamano", "mediano")),
			"stack_max": maxi(1, int(r.get("stack_max", 5))),
			"icono_corto": str(r.get("icono_corto", id_item.left(1).to_upper())),
			"color_icono": str(r.get("color_icono", "#b58d52")),
			"icono_path": str(r.get("icono_path", "")),
			"es_receta": true,
		}
	return {
		"id": id_item,
		"nombre": id_item,
		"tamano": "mediano",
		"stack_max": 5,
		"icono_corto": id_item.left(1).to_upper() if id_item != "" else "?",
		"color_icono": "#7f8c9a",
		"icono_path": "",
		"es_receta": false,
	}


func obtener_stack_max(id_item: String) -> int:
	return int(obtener_info_item(id_item)["stack_max"])


func obtener_nombre_item(id_item: String) -> String:
	return str(obtener_info_item(id_item)["nombre"])


func establecer_orden_postit(modo: String) -> void:
	if not MODOS_ORDEN_POSTIT.has(modo):
		return
	if preferencia_orden_postit == modo:
		return
	preferencia_orden_postit = modo
	notificar_cambio("ui_pedidos")


func notificar_cambio(seccion: String = "todo") -> void:
	datos_actualizados.emit(seccion)
