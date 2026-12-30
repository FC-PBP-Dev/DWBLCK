# Ruta: res://modulos/fabricacion/modulo_fabricacion.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Módulo de fabricación: orquesta recetas por etapas (placeholder MVP + base para minijuegos y magitech/mechas).
extends Node

# --- SEÑALES DEL MÓDULO ---
signal fabricacion_iniciada(id_receta: String, cantidad: int, etapas: Array)
signal etapa_completada(id_receta: String, etapa: String, indice: int, total_etapas: int)
signal pieza_refinada(id_item: String, calidad: String, cantidad: int)
signal item_fabricado(id_item: String, calidad: String, cantidad: int)
signal fabricacion_fallida(id_receta: String, motivo: String)
signal sin_energia(costo_requerido: float, energia_disponible: float)

# --- CONSTANTES DE REGLAS Y BALANCEO ---
const VERSION_MODULO: String = "0.1.0"
const CALIDAD_ESTANDAR: String = "estandar"
const CALIDAD_BUENA: String = "buena"
const CALIDAD_MAESTRA: String = "maestra"
const UMBRAL_DESEMPENO_BUENA: float = 0.60
const UMBRAL_DESEMPENO_MAESTRA: float = 0.85
const UMBRAL_HERRAMIENTAS_BUENA: int = 4   # martillo + yunque >= 4
const UMBRAL_HERRAMIENTAS_MAESTRA: int = 6 # martillo + yunque >= 6
const DESTINO_ALMACEN: String = "almacen_taller"

# --- ESTADO TEMPORAL DE SESIÓN (solo fabricación por etapas en curso) ---
var receta_activa: Dictionary = {}

# --- INTERRUPTORES EN EL INSPECTOR ---
@export var usar_almacen_taller: bool = true
@export var ejecutar_prueba_al_iniciar: bool = true


func _ready() -> void:
	var herramientas: Dictionary = obtener_niveles_herramientas()
	print("ModuloFabricacion v%s listo | Martillo Lv.%d | Yunque Lv.%d | Mesa Magitech Lv.%d" % [
		VERSION_MODULO,
		int(herramientas["martillo_nivel"]),
		int(herramientas["yunque_nivel"]),
		int(herramientas["mesa_magitech_nivel"]),
	])

	if ejecutar_prueba_al_iniciar:
		_ejecutar_prueba_rapida()


# --- 1. CONSULTAS DE RECETAS, HERRAMIENTAS Y CALIDAD ---
func obtener_niveles_herramientas() -> Dictionary:
	return {
		"martillo_nivel": int(DatosJuego.herramientas.get("martillo_nivel", 1)),
		"yunque_nivel": int(DatosJuego.herramientas.get("yunque_nivel", 1)),
		"mesa_magitech_nivel": int(DatosJuego.herramientas.get("mesa_magitech_nivel", 0)),
	}


func obtener_recetas_disponibles(filtrar_por_nivel: bool = true) -> Array[Dictionary]:
	var resultado: Array[Dictionary] = []
	var tier_actual: int = int(DatosJuego.personaje.get("tier_tecnologico", 1))
	var lectura_actual: int = int(DatosJuego.personaje.get("lectura_enana_nivel", 1))

	for id_raw in DatosJuego.TABLA_RECETAS.keys():
		var id_receta: String = str(id_raw)
		var receta: Dictionary = DatosJuego.TABLA_RECETAS[id_raw]
		var tier_req: int = int(receta.get("tier_tecnologico", 1))
		var lectura_req: int = int(receta.get("lectura_enana_requerida", 0))

		if filtrar_por_nivel and (tier_req > tier_actual or lectura_req > lectura_actual):
			continue

		resultado.append({
			"id": id_receta,
			"nombre": str(receta.get("nombre", id_receta)),
			"categoria": str(receta.get("categoria", "herreria")),
			"costo_energia": float(receta.get("costo_energia", 0.0)),
			"componentes": receta.get("componentes", {}).duplicate(true),
			"etapas_fabricacion": _convertir_etapas(receta.get("etapas_fabricacion", [])),
		})

	return resultado


func obtener_nombre_item(id_item: String) -> String:
	if DatosJuego.TABLA_MINERALES.has(id_item):
		return str(DatosJuego.TABLA_MINERALES[id_item].get("nombre", id_item))
	if DatosJuego.TABLA_RECETAS.has(id_item):
		return str(DatosJuego.TABLA_RECETAS[id_item].get("nombre", id_item))
	return id_item


func calcular_calidad(desempeno_minijuego: float = -1.0, bonus_herramientas: int = 0) -> String:
	# Si llega un puntaje de minijuego (0.0 a 1.0, Fase 2+), domina la calidad final
	if desempeno_minijuego >= 0.0:
		if desempeno_minijuego >= UMBRAL_DESEMPENO_MAESTRA:
			return CALIDAD_MAESTRA
		if desempeno_minijuego >= UMBRAL_DESEMPENO_BUENA:
			return CALIDAD_BUENA
		return CALIDAD_ESTANDAR

	# Respaldo MVP (Fase 1): calidad determinada por niveles de martillo y yunque
	var h: Dictionary = obtener_niveles_herramientas()
	var suma_niveles: int = int(h["martillo_nivel"]) + int(h["yunque_nivel"]) + bonus_herramientas
	if suma_niveles >= UMBRAL_HERRAMIENTAS_MAESTRA:
		return CALIDAD_MAESTRA
	if suma_niveles >= UMBRAL_HERRAMIENTAS_BUENA:
		return CALIDAD_BUENA
	return CALIDAD_ESTANDAR


# --- 2. EVALUACIÓN PREVIA (no descuenta energía ni materiales) ---
func evaluar_fabricacion(id_receta: String, cantidad: int = 1) -> Dictionary:
	if not DatosJuego.TABLA_RECETAS.has(id_receta):
		return { "permitido": false, "motivo": "receta_inexistente" }

	if cantidad <= 0:
		return { "permitido": false, "motivo": "cantidad_invalida" }

	var receta: Dictionary = DatosJuego.TABLA_RECETAS[id_receta]
	var tier_actual: int = int(DatosJuego.personaje.get("tier_tecnologico", 1))
	var tier_req: int = int(receta.get("tier_tecnologico", 1))
	if tier_actual < tier_req:
		return {
			"permitido": false,
			"motivo": "tier_insuficiente",
			"tier_requerido": tier_req,
			"tier_actual": tier_actual,
		}

	var lectura_actual: int = int(DatosJuego.personaje.get("lectura_enana_nivel", 1))
	var lectura_req: int = int(receta.get("lectura_enana_requerida", 0))
	if lectura_actual < lectura_req:
		return {
			"permitido": false,
			"motivo": "lectura_enana_insuficiente",
			"lectura_requerida": lectura_req,
			"lectura_actual": lectura_actual,
		}

	var costo_energia: float = float(receta.get("costo_energia", 0.0)) * float(cantidad)
	var energia_actual: float = float(DatosJuego.personaje["energia_actual"])
	if energia_actual < costo_energia:
		return {
			"permitido": false,
			"motivo": "sin_energia",
			"costo_energia": costo_energia,
			"energia_disponible": energia_actual,
		}

	var componentes_raw: Dictionary = receta.get("componentes", {})
	var componentes_req: Dictionary = {}
	var faltantes: Dictionary = {}
	var almacen: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN]

	for id_comp_raw in componentes_raw.keys():
		var id_comp: String = str(id_comp_raw)
		var cant_req: int = int(componentes_raw[id_comp_raw]) * cantidad
		var en_almacen: int = int(almacen.get(id_comp, 0))
		componentes_req[id_comp] = cant_req
		if en_almacen < cant_req:
			faltantes[id_comp] = cant_req - en_almacen

	if not faltantes.is_empty():
		return {
			"permitido": false,
			"motivo": "materiales_insuficientes",
			"faltantes": faltantes,
			"componentes_req": componentes_req,
		}

	var etapas: Array[String] = _convertir_etapas(receta.get("etapas_fabricacion", []))
	if etapas.is_empty():
		etapas.append("herreria")

	return {
		"permitido": true,
		"motivo": "",
		"id_receta": id_receta,
		"cantidad": cantidad,
		"costo_energia": costo_energia,
		"energia_disponible": energia_actual,
		"componentes_req": componentes_req,
		"faltantes": {},
		"etapas": etapas,
	}


# --- 3. FABRICACIÓN DIRECTA (flujo simple MVP — Fase 1) ---
func fabricar_directo(id_receta: String, cantidad: int = 1, desempeno_minijuego: float = -1.0) -> Dictionary:
	var eval: Dictionary = evaluar_fabricacion(id_receta, cantidad)
	if not bool(eval.get("permitido", false)):
		return _fallo_fabricacion(id_receta, eval)

	var costo_energia: float = float(eval["costo_energia"])
	var componentes_req: Dictionary = eval["componentes_req"]
	var etapas: Array[String] = _convertir_etapas(eval["etapas"])

	_consumir_energia(costo_energia)
	if usar_almacen_taller:
		_consumir_componentes(componentes_req)

	fabricacion_iniciada.emit(id_receta, cantidad, etapas.duplicate())

	var total_etapas: int = etapas.size()
	for i in range(total_etapas):
		etapa_completada.emit(id_receta, etapas[i], i + 1, total_etapas)

	var calidad: String = calcular_calidad(desempeno_minijuego)
	var total_almacen: int = _entregar_producto(id_receta, cantidad, calidad, etapas)

	return {
		"exito": true,
		"motivo": "",
		"id_receta": id_receta,
		"cantidad": cantidad,
		"calidad": calidad,
		"costo_energia": costo_energia,
		"etapas": etapas,
		"total_en_almacen": total_almacen,
	}


# --- 4. FABRICACIÓN POR ETAPAS (base lista para minijuegos de Fase 2+) ---
func iniciar_fabricacion(id_receta: String, cantidad: int = 1) -> Dictionary:
	if not receta_activa.is_empty():
		return { "exito": false, "motivo": "fabricacion_en_curso" }

	var eval: Dictionary = evaluar_fabricacion(id_receta, cantidad)
	if not bool(eval.get("permitido", false)):
		return _fallo_fabricacion(id_receta, eval)

	var costo_energia: float = float(eval["costo_energia"])
	var componentes_req: Dictionary = eval["componentes_req"]
	var etapas: Array[String] = _convertir_etapas(eval["etapas"])

	_consumir_energia(costo_energia)
	if usar_almacen_taller:
		_consumir_componentes(componentes_req)

	receta_activa = {
		"id_receta": id_receta,
		"cantidad": cantidad,
		"costo_energia": costo_energia,
		"etapas": etapas.duplicate(),
		"indice_etapa": 0,
		"puntajes_etapa": [],
	}

	fabricacion_iniciada.emit(id_receta, cantidad, etapas.duplicate())

	return {
		"exito": true,
		"motivo": "",
		"id_receta": id_receta,
		"cantidad": cantidad,
		"etapa_actual": etapas[0],
		"indice_etapa": 1,
		"total_etapas": etapas.size(),
	}


func completar_etapa_actual(desempeno_etapa: float = -1.0) -> Dictionary:
	if receta_activa.is_empty():
		return { "exito": false, "motivo": "sin_fabricacion_activa", "terminada": false }

	var id_receta: String = str(receta_activa["id_receta"])
	var cantidad: int = int(receta_activa["cantidad"])
	var etapas: Array[String] = _convertir_etapas(receta_activa["etapas"])
	var idx: int = int(receta_activa["indice_etapa"])
	var etapa_hecha: String = etapas[idx]

	var puntajes: Array = receta_activa["puntajes_etapa"]
	if desempeno_etapa >= 0.0:
		puntajes.append(clampf(desempeno_etapa, 0.0, 1.0))

	idx += 1
	receta_activa["indice_etapa"] = idx
	etapa_completada.emit(id_receta, etapa_hecha, idx, etapas.size())

	if idx < etapas.size():
		return {
			"exito": true,
			"motivo": "",
			"terminada": false,
			"etapa_completada": etapa_hecha,
			"siguiente_etapa": etapas[idx],
			"indice_etapa": idx + 1,
			"total_etapas": etapas.size(),
		}

	# Última etapa terminada: promediar puntajes de minijuego si existieron
	var desempeno_final: float = -1.0
	if not puntajes.is_empty():
		var suma: float = 0.0
		for p in puntajes:
			suma += float(p)
		desempeno_final = suma / float(puntajes.size())

	var calidad: String = calcular_calidad(desempeno_final)
	var total_almacen: int = _entregar_producto(id_receta, cantidad, calidad, etapas)
	receta_activa = {}

	return {
		"exito": true,
		"motivo": "",
		"terminada": true,
		"etapa_completada": etapa_hecha,
		"id_receta": id_receta,
		"cantidad": cantidad,
		"calidad": calidad,
		"total_en_almacen": total_almacen,
	}


func cancelar_fabricacion() -> bool:
	# Nota Fase 2: decidir si cancelar reembolsa insumos/energía o genera chatarra
	if receta_activa.is_empty():
		return false
	receta_activa = {}
	return true


# --- 5. HELPERS INTERNOS ---
func _convertir_etapas(etapas_raw: Array) -> Array[String]:
	var etapas: Array[String] = []
	for e in etapas_raw:
		etapas.append(str(e))
	return etapas


func _fallo_fabricacion(id_receta: String, eval: Dictionary) -> Dictionary:
	var motivo: String = str(eval.get("motivo", "error_desconocido"))
	if motivo == "sin_energia":
		sin_energia.emit(
			float(eval.get("costo_energia", 0.0)),
			float(eval.get("energia_disponible", 0.0))
		)
	fabricacion_fallida.emit(id_receta, motivo)

	return {
		"exito": false,
		"motivo": motivo,
		"id_receta": id_receta,
		"cantidad": 0,
		"calidad": "",
		"faltantes": eval.get("faltantes", {}),
		"costo_energia": float(eval.get("costo_energia", 0.0)),
	}


func _consumir_energia(costo: float) -> void:
	if costo <= 0.0:
		return
	var nueva_energia: float = maxf(0.0, float(DatosJuego.personaje["energia_actual"]) - costo)
	DatosJuego.personaje["energia_actual"] = nueva_energia
	DatosJuego.notificar_cambio("energia")


func _consumir_componentes(componentes_req: Dictionary) -> void:
	var almacen: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN]
	for id_comp_raw in componentes_req.keys():
		var id_comp: String = str(id_comp_raw)
		var cant_req: int = int(componentes_req[id_comp_raw])
		var restante: int = int(almacen.get(id_comp, 0)) - cant_req
		if restante > 0:
			almacen[id_comp] = restante
		else:
			almacen.erase(id_comp)
	DatosJuego.notificar_cambio("inventario")


func _entregar_producto(id_receta: String, cantidad: int, calidad: String, etapas: Array[String]) -> int:
	var total_almacen: int = 0
	if usar_almacen_taller:
		var almacen: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN]
		total_almacen = int(almacen.get(id_receta, 0)) + cantidad
		almacen[id_receta] = total_almacen
		DatosJuego.notificar_cambio("inventario")

	if etapas.has("refinamiento"):
		pieza_refinada.emit(id_receta, calidad, cantidad)

	item_fabricado.emit(id_receta, calidad, cantidad)
	return total_almacen


func _formatear_items(items: Dictionary) -> String:
	if items.is_empty():
		return "vacío"
	var partes: PackedStringArray = PackedStringArray()
	for id_raw in items.keys():
		var id_item: String = str(id_raw)
		partes.append("%s=%d" % [obtener_nombre_item(id_item), int(items[id_raw])])
	return ", ".join(partes)


# --- 6. PRUEBA AUTOMÁTICA TEMPORAL (restaura el estado al terminar) ---
func _ejecutar_prueba_rapida() -> void:
	print("--- [Prueba ModuloFabricacion] Inicio ---")

	# Guardar estado previo para dejar DatosJuego intacto
	var energia_previa: float = float(DatosJuego.personaje["energia_actual"])
	var almacen_previo: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN].duplicate(true)
	var receta_activa_previa: Dictionary = receta_activa.duplicate(true)

	# 1) Recetas desbloqueadas según tier y lectura enana actuales
	var disponibles: Array[Dictionary] = obtener_recetas_disponibles()
	var nombres_recetas: PackedStringArray = PackedStringArray()
	for r in disponibles:
		nombres_recetas.append(str(r["nombre"]))
	print("1) Recetas disponibles (tier %d, lectura %d): %s" % [
		int(DatosJuego.personaje["tier_tecnologico"]),
		int(DatosJuego.personaje["lectura_enana_nivel"]),
		", ".join(nombres_recetas),
	])

	# 2) Intentar fabricar Daga sin lingotes en almacén
	var res_sin_mat: Dictionary = fabricar_directo("daga_cobre", 1)
	print("2) Fabricar Daga sin lingotes -> éxito=%s | motivo=%s | falta=%s | Energía=%.1f" % [
		str(res_sin_mat["exito"]),
		str(res_sin_mat["motivo"]),
		_formatear_items(res_sin_mat.get("faltantes", {})),
		float(DatosJuego.personaje["energia_actual"]),
	])

	# 3) Fabricar 1x Lingote de cobre de forma directa (Cobre=2, Carbón=1, Energía -4.0)
	var res_lingote: Dictionary = fabricar_directo("lingote_cobre", 1)
	print("3) Fabricar 1x Lingote -> éxito=%s | calidad=%s | Energía=%.1f | almacén: %s" % [
		str(res_lingote["exito"]),
		str(res_lingote["calidad"]),
		float(DatosJuego.personaje["energia_actual"]),
		_formatear_items(DatosJuego.inventario[DESTINO_ALMACEN]),
	])

	# 4) Probar bloqueo por falta de energía (2.0 < 4.0) teniendo materiales suficientes
	DatosJuego.inventario[DESTINO_ALMACEN]["mineral_cobre"] = 2
	DatosJuego.personaje["energia_actual"] = 2.0
	var res_sin_energia: Dictionary = fabricar_directo("lingote_cobre", 1)
	print("4) Fabricar Lingote sin energía (2.0 vs 4.0) -> éxito=%s | motivo=%s | Energía=%.1f" % [
		str(res_sin_energia["exito"]),
		str(res_sin_energia["motivo"]),
		float(DatosJuego.personaje["energia_actual"]),
	])

	# 5) Fabricar 2do Lingote por etapas (simulando minijuego de refinamiento con 0.90)
	DatosJuego.personaje["energia_actual"] = 36.0
	iniciar_fabricacion("lingote_cobre", 1)
	var res_lingote_etapa: Dictionary = completar_etapa_actual(0.90)
	print("5) Etapas Lingote (desempeño 0.90) -> éxito=%s | calidad=%s | Energía=%.1f | almacén: %s" % [
		str(res_lingote_etapa["exito"]),
		str(res_lingote_etapa["calidad"]),
		float(DatosJuego.personaje["energia_actual"]),
		_formatear_items(DatosJuego.inventario[DESTINO_ALMACEN]),
	])

	# 6) Fabricar 1x Daga de cobre por etapas (herreria 0.70 + armado 0.80 -> promedio 0.75)
	iniciar_fabricacion("daga_cobre", 1)
	completar_etapa_actual(0.70)
	var res_daga_etapa: Dictionary = completar_etapa_actual(0.80)
	print("6) Etapas Daga (herrería+armado, 0.70/0.80) -> éxito=%s | calidad=%s | Energía=%.1f | almacén: %s" % [
		str(res_daga_etapa["exito"]),
		str(res_daga_etapa["calidad"]),
		float(DatosJuego.personaje["energia_actual"]),
		_formatear_items(DatosJuego.inventario[DESTINO_ALMACEN]),
	])

	# 7) Receta inexistente
	var res_inex: Dictionary = fabricar_directo("mecha_fantasma", 1)
	print("7) Receta inexistente -> éxito=%s | motivo=%s" % [
		str(res_inex["exito"]),
		str(res_inex["motivo"]),
	])

	# Restaurar estado original
	DatosJuego.personaje["energia_actual"] = energia_previa
	DatosJuego.inventario[DESTINO_ALMACEN] = almacen_previo
	receta_activa = receta_activa_previa

	print("--- [Prueba ModuloFabricacion] Fin ---")
