# Ruta: res://autoload/datos_juego.gd
# Versión: v0.1.0 | Fecha: 2026-12-28
# Autoload global: base de datos en memoria y tablas maestras del MVP.
extends Node

signal datos_actualizados(seccion: String)

const VERSION_BD: String = "0.1.0"

# --- ESTADO GENERAL DE LA PARTIDA ---
var dia_actual: int = 1
var fase_pueblo: String = "MANANA_PEDIDOS" # MANANA_PEDIDOS | MEDIODIA_SALIDA | CIERRE_DIA
var ubicacion_actual: String = "taller"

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

# --- INVENTARIO (mochila de viaje vs. almacén del taller) ---
var inventario: Dictionary = {
	"capacidad_mochila_max": 12,
	"carga_viaje": {},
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
	"mineral_carbon": { "nombre": "Carbón", "dureza": 1, "hp": 2, "drop_min": 1, "drop_max": 2, "ubicaciones": ["mina_local"] },
	"mineral_cobre":  { "nombre": "Cobre",  "dureza": 1, "hp": 3, "drop_min": 1, "drop_max": 2, "ubicaciones": ["mina_local"] },
	"mineral_hierro": { "nombre": "Hierro", "dureza": 2, "hp": 5, "drop_min": 1, "drop_max": 2, "ubicaciones": ["mina_local"] },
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
	},
}

func _ready() -> void:
	var stats_pico: Dictionary = obtener_stats_pico()
	print("DatosJuego v%s listo | Día %d | Pico Lv.%d (%s, daño %d) | Energía %.1f/%.1f" % [
		VERSION_BD,
		dia_actual,
		herramientas["pico_nivel"],
		stats_pico["nombre"],
		stats_pico["poder_golpe"],
		personaje["energia_actual"],
		personaje["energia_max"],
	])

func obtener_stats_pico() -> Dictionary:
	var nivel: int = herramientas["pico_nivel"]
	if TABLA_PICO.has(nivel):
		return TABLA_PICO[nivel]
	return TABLA_PICO[1]

func obtener_total_carga_viaje() -> int:
	var total: int = 0
	var carga: Dictionary = inventario["carga_viaje"]
	for id_item in carga:
		total += int(carga[id_item])
	return total

func notificar_cambio(seccion: String = "todo") -> void:
	datos_actualizados.emit(seccion)
