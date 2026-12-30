# Ruta: res://modulos/viaje/modulo_viaje.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Módulo de viaje: transiciones entre ubicaciones (Fase 1 directo / Fase 2 trayecto).
extends Node

# --- SEÑALES DEL MÓDULO ---
signal viaje_iniciado(origen: String, destino: String, modo: String, dias_viaje: int)
signal llegada_ubicacion(ubicacion_id: String, info_ubicacion: Dictionary)
signal viaje_riesgoso(destino: String, nivel_jugador: int, nivel_recomendado: int)
signal viaje_rechazado(destino: String, motivo: String)

# --- CONSTANTES DE REGLAS Y RUTAS ---
const VERSION_MODULO: String = "0.1.0"
const UBICACION_BASE: String = "taller"
const MODOS_VIAJE: Array[String] = ["directo", "trayecto"]

# Rutas conectadas (en Fase 2 se migra a JSON junto con TABLA_UBICACIONES)
const TABLA_RUTAS: Dictionary = {
	"taller": {
		"mina_local": { "distancia_dias": 0, "tiene_trayecto": false, "escena_ruta": "" },
	},
	"mina_local": {
		"taller": { "distancia_dias": 0, "tiene_trayecto": false, "escena_ruta": "" },
	},
}

# Mapa de escenas físicas por ubicación (se usa solo si cambiar_escena_fisica = true)
const ESCENAS_UBICACIONES: Dictionary = {
	"taller": "res://escenas/taller.tscn",
	"mina_local": "res://escenas/mina_local.tscn",
}

# --- INTERRUPTORES EN EL INSPECTOR ---
@export var cambiar_escena_fisica: bool = false
@export var ejecutar_prueba_al_iniciar: bool = true


func _ready() -> void:
	var ubicacion: String = DatosJuego.ubicacion_actual
	var info: Dictionary = obtener_info_ubicacion(ubicacion)
	print("ModuloViaje v%s listo | Ubicación: %s (%s) | Nivel jugador: %d" % [
		VERSION_MODULO,
		str(info.get("nombre", ubicacion)),
		ubicacion,
		int(DatosJuego.personaje["nivel"]),
	])

	if ejecutar_prueba_al_iniciar:
		_ejecutar_prueba_rapida()


# --- 1. CONSULTAS DE UBICACIÓN Y DESTINOS ---
func obtener_info_ubicacion(id_ubicacion: String) -> Dictionary:
	if DatosJuego.TABLA_UBICACIONES.has(id_ubicacion):
		return DatosJuego.TABLA_UBICACIONES[id_ubicacion]
	return {}


func es_destino_riesgoso(nivel_jugador: int, nivel_recomendado: int) -> bool:
	return nivel_jugador < nivel_recomendado


func obtener_destinos_disponibles(desde: String = "") -> Array[Dictionary]:
	var origen: String = DatosJuego.ubicacion_actual if desde == "" else desde
	var destinos: Array[Dictionary] = []

	if not TABLA_RUTAS.has(origen):
		return destinos

	var salidas: Dictionary = TABLA_RUTAS[origen]
	var nivel_jugador: int = int(DatosJuego.personaje["nivel"])

	for id_destino in salidas:
		var id_dest_str: String = str(id_destino)
		if not DatosJuego.TABLA_UBICACIONES.has(id_dest_str):
			continue

		var ruta: Dictionary = salidas[id_dest_str]
		var info: Dictionary = DatosJuego.TABLA_UBICACIONES[id_dest_str]
		var nivel_rec: int = int(info.get("nivel_recomendado", 1))
		var dias_ruta: int = int(ruta.get("distancia_dias", info.get("distancia_dias", 0)))

		destinos.append({
			"id": id_dest_str,
			"nombre": str(info.get("nombre", id_dest_str)),
			"tipo": str(info.get("tipo", "desconocido")),
			"nivel_recomendado": nivel_rec,
			"riesgoso": es_destino_riesgoso(nivel_jugador, nivel_rec),
			"distancia_dias": dias_ruta,
			"tiene_trayecto": bool(ruta.get("tiene_trayecto", false)),
		})

	return destinos


# --- 2. EVALUACIÓN PREVIA (permite mostrar advertencias en UI antes de salir) ---
func evaluar_viaje(id_destino: String, modo: String = "directo") -> Dictionary:
	var origen: String = DatosJuego.ubicacion_actual

	if not DatosJuego.TABLA_UBICACIONES.has(id_destino):
		return { "permitido": false, "motivo": "destino_inexistente" }

	if id_destino == origen:
		return { "permitido": false, "motivo": "ya_en_ubicacion" }

	if not TABLA_RUTAS.has(origen) or not TABLA_RUTAS[origen].has(id_destino):
		return { "permitido": false, "motivo": "sin_ruta_conectada" }

	var ruta: Dictionary = TABLA_RUTAS[origen][id_destino]
	var info: Dictionary = DatosJuego.TABLA_UBICACIONES[id_destino]
	var nivel_jugador: int = int(DatosJuego.personaje["nivel"])
	var nivel_rec: int = int(info.get("nivel_recomendado", 1))
	var tiene_trayecto: bool = bool(ruta.get("tiene_trayecto", false))

	var modo_solicitado: String = modo if MODOS_VIAJE.has(modo) else "directo"
	# En Fase 1, si la ruta aún no tiene escena intermedia, resuelve seguro a "directo"
	var modo_final: String = "trayecto" if (modo_solicitado == "trayecto" and tiene_trayecto) else "directo"
	var dias_viaje: int = int(ruta.get("distancia_dias", info.get("distancia_dias", 0)))

	return {
		"permitido": true,
		"motivo": "",
		"origen": origen,
		"destino": id_destino,
		"nombre_destino": str(info.get("nombre", id_destino)),
		"modo_final": modo_final,
		"dias_viaje": dias_viaje,
		"nivel_jugador": nivel_jugador,
		"nivel_recomendado": nivel_rec,
		"riesgoso": es_destino_riesgoso(nivel_jugador, nivel_rec),
		"escena_ruta": str(ruta.get("escena_ruta", "")),
	}


# --- 3. EJECUCIÓN DEL VIAJE ---
func viajar_a(id_destino: String, modo: String = "directo") -> bool:
	var eval: Dictionary = evaluar_viaje(id_destino, modo)

	if not bool(eval.get("permitido", false)):
		viaje_rechazado.emit(id_destino, str(eval.get("motivo", "error_desconocido")))
		return false

	var origen: String = str(eval["origen"])
	var modo_final: String = str(eval["modo_final"])
	var dias_viaje: int = int(eval["dias_viaje"])

	if bool(eval["riesgoso"]):
		viaje_riesgoso.emit(id_destino, int(eval["nivel_jugador"]), int(eval["nivel_recomendado"]))

	viaje_iniciado.emit(origen, id_destino, modo_final, dias_viaje)

	# Si la ruta tiene escena intermedia (Fase 2) y el cambio físico está activo, ir primero ahí
	var escena_ruta: String = str(eval["escena_ruta"])
	if modo_final == "trayecto" and cambiar_escena_fisica and escena_ruta != "":
		if ResourceLoader.exists(escena_ruta):
			get_tree().call_deferred("change_scene_to_file", escena_ruta)
			return true
		push_warning("ModuloViaje: no existe escena de ruta '%s'; usando salto directo." % escena_ruta)

	# Actualizar estado global (salto directo Fase 1)
	DatosJuego.ubicacion_actual = id_destino
	var info_destino: Dictionary = obtener_info_ubicacion(id_destino)
	llegada_ubicacion.emit(id_destino, info_destino)
	DatosJuego.notificar_cambio("viaje")

	if cambiar_escena_fisica:
		_cambiar_escena_ubicacion(id_destino)

	return true


func volver_al_taller() -> bool:
	return viajar_a(UBICACION_BASE, "directo")


func esta_en_taller() -> bool:
	return DatosJuego.ubicacion_actual == UBICACION_BASE


func _cambiar_escena_ubicacion(id_destino: String) -> void:
	if not ESCENAS_UBICACIONES.has(id_destino):
		push_warning("ModuloViaje: '%s' no tiene escena asignada en ESCENAS_UBICACIONES." % id_destino)
		return

	var ruta_escena: String = str(ESCENAS_UBICACIONES[id_destino])
	if not ResourceLoader.exists(ruta_escena):
		push_warning("ModuloViaje: aún no existe el archivo '%s'; solo cambió ubicacion_actual." % ruta_escena)
		return

	get_tree().call_deferred("change_scene_to_file", ruta_escena)


# --- 4. PRUEBA AUTOMÁTICA TEMPORAL (se desactiva en el Inspector) ---
func _ejecutar_prueba_rapida() -> void:
	print("--- [Prueba ModuloViaje] Inicio ---")

	var destinos: Array[Dictionary] = obtener_destinos_disponibles()
	var nombres_dest: PackedStringArray = PackedStringArray()
	for d in destinos:
		nombres_dest.append("%s (Nv.%d, %dd, riesgo=%s)" % [
			str(d["nombre"]),
			int(d["nivel_recomendado"]),
			int(d["distancia_dias"]),
			str(d["riesgoso"]),
		])
	print("1) Destinos desde %s: %s" % [DatosJuego.ubicacion_actual, ", ".join(nombres_dest)])

	var eval_invalido: Dictionary = evaluar_viaje("volcan_fuego")
	print("2) Evaluar destino inválido -> permitido=%s | motivo=%s" % [
		str(eval_invalido["permitido"]),
		str(eval_invalido["motivo"]),
	])

	var mismo_lugar: bool = viajar_a("taller")
	print("3) Viajar al mismo lugar (taller) -> éxito=%s | ubicación=%s" % [
		str(mismo_lugar),
		DatosJuego.ubicacion_actual,
	])

	var ida_ok: bool = viajar_a("mina_local", "directo")
	print("4) Viaje taller -> mina_local -> éxito=%s | ubicación=%s | en_taller=%s" % [
		str(ida_ok),
		DatosJuego.ubicacion_actual,
		str(esta_en_taller()),
	])

	var eval_trayecto: Dictionary = evaluar_viaje("taller", "trayecto")
	var regreso_ok: bool = volver_al_taller()
	print("5) Regreso (pidiendo trayecto) -> modo_final=%s | éxito=%s | ubicación=%s" % [
		str(eval_trayecto["modo_final"]),
		str(regreso_ok),
		DatosJuego.ubicacion_actual,
	])

	var prueba_riesgo: bool = es_destino_riesgoso(int(DatosJuego.personaje["nivel"]), 3)
	print("6) Checar riesgo (Nv.1 vs zona Nv.3) -> riesgoso=%s" % str(prueba_riesgo))
	print("--- [Prueba ModuloViaje] Fin ---")
