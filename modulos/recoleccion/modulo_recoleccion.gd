# Ruta: res://modulos/recoleccion/modulo_recoleccion.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Módulo de recolección: extracción parametrizada por pico_nivel, dureza, energía y mochila.
extends Node

# --- SEÑALES DEL MÓDULO ---
signal golpe_aplicado(id_mineral: String, dano: int, hp_restante: int, hp_max: int, animacion: String)
signal mineral_extraido(id_material: String, cantidad: int)
signal herramienta_insuficiente(id_material: String, dureza_requerida: int, dureza_pico: int)
signal sin_energia(costo_requerido: float, energia_disponible: float)
signal inventario_sin_espacio(id_material: String, cantidad_restante: int)

# --- CONSTANTES ---
const VERSION_MODULO: String = "0.1.0"

# --- INTERRUPTORES EN EL INSPECTOR ---
@export var guardar_en_mochila: bool = true
@export var ejecutar_prueba_al_iniciar: bool = true


func _ready() -> void:
	var stats_pico: Dictionary = obtener_stats_pico_actual()
	print("ModuloRecoleccion v%s listo | Pico Lv.%d (%s, dur.máx %d, daño %d)" % [
		VERSION_MODULO,
		int(DatosJuego.herramientas["pico_nivel"]),
		str(stats_pico.get("nombre", "Desconocido")),
		int(stats_pico.get("dureza_max", 1)),
		int(stats_pico.get("poder_golpe", 1)),
	])

	if ejecutar_prueba_al_iniciar:
		_ejecutar_prueba_rapida()


# --- 1. CONSULTAS DE PICO, MINERALES Y CREACIÓN DE MENAS ---
func obtener_stats_pico_actual() -> Dictionary:
	return DatosJuego.obtener_stats_pico()


func obtener_minerales_de_ubicacion(id_ubicacion: String = "") -> Array[Dictionary]:
	var ubicacion: String = DatosJuego.ubicacion_actual if id_ubicacion == "" else id_ubicacion
	var resultado: Array[Dictionary] = []

	if not DatosJuego.TABLA_UBICACIONES.has(ubicacion):
		return resultado

	var info_ubic: Dictionary = DatosJuego.TABLA_UBICACIONES[ubicacion]
	var lista_ids: Array = info_ubic.get("minerales", [])
	var stats_pico: Dictionary = obtener_stats_pico_actual()
	var dureza_pico: int = int(stats_pico.get("dureza_max", 1))

	for id_mat in lista_ids:
		var id_str: String = str(id_mat)
		if not DatosJuego.TABLA_MINERALES.has(id_str):
			continue

		var info_mat: Dictionary = DatosJuego.TABLA_MINERALES[id_str]
		var dureza_mat: int = int(info_mat.get("dureza", 1))

		resultado.append({
			"id": id_str,
			"nombre": str(info_mat.get("nombre", id_str)),
			"dureza": dureza_mat,
			"hp": int(info_mat.get("hp", 1)),
			"drop_min": int(info_mat.get("drop_min", 1)),
			"drop_max": int(info_mat.get("drop_max", 1)),
			"alcanzable": dureza_pico >= dureza_mat,
		})

	return resultado


func crear_mena(id_mineral: String) -> Dictionary:
	if not DatosJuego.TABLA_MINERALES.has(id_mineral):
		return {}

	var info: Dictionary = DatosJuego.TABLA_MINERALES[id_mineral]
	var hp_max: int = maxi(1, int(info.get("hp", 1)))
	var drop_min: int = maxi(1, int(info.get("drop_min", 1)))
	var drop_max: int = maxi(drop_min, int(info.get("drop_max", drop_min)))

	return {
		"id_mineral": id_mineral,
		"nombre": str(info.get("nombre", id_mineral)),
		"dureza": int(info.get("dureza", 1)),
		"hp_actual": hp_max,
		"hp_max": hp_max,
		"drop_min": drop_min,
		"drop_max": drop_max,
		"agotada": false,
	}


# --- 2. EVALUACIÓN PREVIA (no descuenta energía ni daña la mena) ---
func evaluar_golpe(mena: Dictionary, en_rango: bool = true) -> Dictionary:
	if mena.is_empty() or not mena.has("id_mineral"):
		return { "permitido": false, "motivo": "mena_invalida" }

	if bool(mena.get("agotada", false)) or int(mena.get("hp_actual", 0)) <= 0:
		return { "permitido": false, "motivo": "mena_agotada" }

	if not en_rango:
		return { "permitido": false, "motivo": "fuera_de_rango" }

	var stats_pico: Dictionary = obtener_stats_pico_actual()
	var costo_energia: float = float(stats_pico.get("costo_energia", 0.0))
	var energia_actual: float = float(DatosJuego.personaje["energia_actual"])
	var dureza_pico: int = int(stats_pico.get("dureza_max", 1))
	var dureza_mena: int = int(mena.get("dureza", 1))
	var poder_golpe: int = maxi(1, int(stats_pico.get("poder_golpe", 1)))

	if energia_actual < costo_energia:
		return {
			"permitido": false,
			"motivo": "sin_energia",
			"costo_energia": costo_energia,
			"energia_disponible": energia_actual,
		}

	if dureza_pico < dureza_mena:
		return {
			"permitido": false,
			"motivo": "herramienta_insuficiente",
			"dureza_pico": dureza_pico,
			"dureza_mena": dureza_mena,
		}

	return {
		"permitido": true,
		"motivo": "",
		"poder_golpe": poder_golpe,
		"costo_energia": costo_energia,
		"velocidad_gps": float(stats_pico.get("velocidad_gps", 1.0)),
		"dureza_pico": dureza_pico,
		"dureza_mena": dureza_mena,
		"animacion": str(stats_pico.get("animacion", "picar_pico_1")),
		"energia_disponible": energia_actual,
	}


# --- 3. EJECUCIÓN DEL GOLPE ---
func golpear_mena(mena: Dictionary, en_rango: bool = true) -> Dictionary:
	var eval: Dictionary = evaluar_golpe(mena, en_rango)

	if not bool(eval.get("permitido", false)):
		var motivo: String = str(eval.get("motivo", "error_desconocido"))
		var id_mat_err: String = str(mena.get("id_mineral", ""))

		if motivo == "sin_energia":
			sin_energia.emit(
				float(eval.get("costo_energia", 0.0)),
				float(eval.get("energia_disponible", 0.0))
			)
		elif motivo == "herramienta_insuficiente":
			herramienta_insuficiente.emit(
				id_mat_err,
				int(eval.get("dureza_mena", 1)),
				int(eval.get("dureza_pico", 1))
			)

		return {
			"exito": false,
			"motivo": motivo,
			"mena_rota": false,
			"cantidad_extraida": 0,
			"guardada": 0,
			"sobrante": 0,
			"hp_restante": int(mena.get("hp_actual", 0)),
			"animacion": "",
		}

	var id_mineral: String = str(mena["id_mineral"])
	var poder_golpe: int = int(eval["poder_golpe"])
	var costo_energia: float = float(eval["costo_energia"])
	var animacion: String = str(eval["animacion"])

	# Descontar energía en DatosJuego
	var nueva_energia: float = maxf(0.0, float(DatosJuego.personaje["energia_actual"]) - costo_energia)
	DatosJuego.personaje["energia_actual"] = nueva_energia
	DatosJuego.notificar_cambio("energia")

	# Aplicar daño a la mena
	var hp_max: int = int(mena.get("hp_max", 1))
	var hp_restante: int = maxi(0, int(mena.get("hp_actual", 0)) - poder_golpe)
	mena["hp_actual"] = hp_restante
	golpe_aplicado.emit(id_mineral, poder_golpe, hp_restante, hp_max, animacion)

	if hp_restante > 0:
		return {
			"exito": true,
			"motivo": "",
			"mena_rota": false,
			"cantidad_extraida": 0,
			"guardada": 0,
			"sobrante": 0,
			"hp_restante": hp_restante,
			"animacion": animacion,
		}

	# Mena agotada: calcular drop y opcionalmente guardar en mochila
	mena["agotada"] = true
	var drop_min: int = maxi(1, int(mena.get("drop_min", 1)))
	var drop_max: int = maxi(drop_min, int(mena.get("drop_max", drop_min)))
	var cantidad: int = randi_range(drop_min, drop_max)

	var guardada: int = 0
	var sobrante: int = 0
	if guardar_en_mochila:
		var res_mochila: Dictionary = _agregar_a_mochila(id_mineral, cantidad)
		guardada = int(res_mochila["guardada"])
		sobrante = int(res_mochila["sobrante"])

	mineral_extraido.emit(id_mineral, cantidad)

	return {
		"exito": true,
		"motivo": "",
		"mena_rota": true,
		"cantidad_extraida": cantidad,
		"guardada": guardada,
		"sobrante": sobrante,
		"hp_restante": 0,
		"animacion": animacion,
	}


func _agregar_a_mochila(id_material: String, cantidad: int) -> Dictionary:
	var cap_max: int = int(DatosJuego.inventario.get("capacidad_mochila_max", 0))
	var usado: int = DatosJuego.obtener_total_carga_viaje()
	var espacio_libre: int = maxi(0, cap_max - usado)
	var guardada: int = mini(cantidad, espacio_libre)
	var sobrante: int = cantidad - guardada

	if guardada > 0:
		var carga: Dictionary = DatosJuego.inventario["carga_viaje"]
		carga[id_material] = int(carga.get(id_material, 0)) + guardada
		DatosJuego.notificar_cambio("inventario")

	if sobrante > 0:
		inventario_sin_espacio.emit(id_material, sobrante)

	return { "guardada": guardada, "sobrante": sobrante }


# --- 4. PRUEBA AUTOMÁTICA TEMPORAL (restaura el estado al terminar) ---
func _ejecutar_prueba_rapida() -> void:
	print("--- [Prueba ModuloRecoleccion] Inicio ---")

	# Guardar estado previo para no ensuciar DatosJuego
	var pico_previo: int = int(DatosJuego.herramientas["pico_nivel"])
	var energia_previa: float = float(DatosJuego.personaje["energia_actual"])
	var carga_previa: Dictionary = DatosJuego.inventario["carga_viaje"].duplicate(true)

	# 1) Minerales de mina_local con pico actual (Lv.1)
	var minerales: Array[Dictionary] = obtener_minerales_de_ubicacion("mina_local")
	var resumen: PackedStringArray = PackedStringArray()
	for m in minerales:
		resumen.append("%s (dur.%d, HP %d, ok=%s)" % [
			str(m["nombre"]),
			int(m["dureza"]),
			int(m["hp"]),
			str(m["alcanzable"]),
		])
	print("1) Minerales en mina_local (pico Lv.%d): %s" % [
		int(DatosJuego.herramientas["pico_nivel"]),
		", ".join(resumen),
	])

	# 2) Intentar picar Hierro (dureza 2) con pico Lv.1
	var mena_hierro: Dictionary = crear_mena("mineral_hierro")
	var res_hierro_lv1: Dictionary = golpear_mena(mena_hierro, true)
	print("2) Picar Hierro con pico Lv.1 -> éxito=%s | motivo=%s | Energía=%.1f" % [
		str(res_hierro_lv1["exito"]),
		str(res_hierro_lv1["motivo"]),
		float(DatosJuego.personaje["energia_actual"]),
	])

	# 3) Intentar picar fuera de rango
	var mena_carbon: Dictionary = crear_mena("mineral_carbon")
	var res_rango: Dictionary = golpear_mena(mena_carbon, false)
	print("3) Picar Carbón fuera de rango -> éxito=%s | motivo=%s" % [
		str(res_rango["exito"]),
		str(res_rango["motivo"]),
	])

	# 4) Extraer Carbón completo con pico Lv.1 (HP 2, daño 1 -> 2 golpes)
	var golpes_carbon: int = 0
	var res_carbon: Dictionary = {}
	while not bool(mena_carbon["agotada"]) and golpes_carbon < 10:
		res_carbon = golpear_mena(mena_carbon, true)
		golpes_carbon += 1
	print("4) Extraer Carbón (pico Lv.1) -> golpes=%d | extraído=%d | mochila=%d/%d | Energía=%.1f" % [
		golpes_carbon,
		int(res_carbon.get("cantidad_extraida", 0)),
		DatosJuego.obtener_total_carga_viaje(),
		int(DatosJuego.inventario["capacidad_mochila_max"]),
		float(DatosJuego.personaje["energia_actual"]),
	])

	# 5) Subir temporalmente a pico Lv.2 y extraer Hierro (HP 5, daño 2 -> 3 golpes)
	DatosJuego.herramientas["pico_nivel"] = 2
	var mena_hierro_2: Dictionary = crear_mena("mineral_hierro")
	var golpes_hierro: int = 0
	var res_hierro_lv2: Dictionary = {}
	while not bool(mena_hierro_2["agotada"]) and golpes_hierro < 10:
		res_hierro_lv2 = golpear_mena(mena_hierro_2, true)
		golpes_hierro += 1
	print("5) Extraer Hierro (pico Lv.2) -> golpes=%d | extraído=%d | Energía=%.1f | anim=%s" % [
		golpes_hierro,
		int(res_hierro_lv2.get("cantidad_extraida", 0)),
		float(DatosJuego.personaje["energia_actual"]),
		str(res_hierro_lv2.get("animacion", "")),
	])

	# 6) Probar bloqueo por falta de energía (1.0 < 2.0)
	DatosJuego.personaje["energia_actual"] = 1.0
	var mena_cobre: Dictionary = crear_mena("mineral_cobre")
	var res_energia: Dictionary = golpear_mena(mena_cobre, true)
	print("6) Picar sin energía (1.0 vs costo 2.0) -> éxito=%s | motivo=%s | Energía=%.1f" % [
		str(res_energia["exito"]),
		str(res_energia["motivo"]),
		float(DatosJuego.personaje["energia_actual"]),
	])

	# Restaurar estado original
	DatosJuego.herramientas["pico_nivel"] = pico_previo
	DatosJuego.personaje["energia_actual"] = energia_previa
	DatosJuego.inventario["carga_viaje"] = carga_previa

	print("--- [Prueba ModuloRecoleccion] Fin ---")
