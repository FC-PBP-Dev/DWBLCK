# Ruta: res://modulos/inventario/modulo_inventario.gd
# Versión: v0.2.0 | Fecha: 2026-12-30
# Módulo de inventario: mochila por ranuras/stacks (12->36: mochila/carreta/drones) y almacén del taller.
extends Node

# --- SEÑALES DEL MÓDULO ---
signal inventario_lleno(destino: String, id_item: String, sobrante: int)
signal stock_cambiado(destino: String, id_item: String, cantidad_actual: int)
signal transferencia_completada(origen: String, destino: String, items_movidos: Dictionary, sobrantes: Dictionary)
signal capacidad_cambiada(ranuras_max: int, fuentes: Dictionary)

# --- CONSTANTES ---
const VERSION_MODULO: String = "0.2.0"
const DESTINO_MOCHILA: String = "carga_viaje"
const DESTINO_ALMACEN: String = "almacen_taller"

# --- INTERRUPTOR EN EL INSPECTOR ---
@export var ejecutar_prueba_al_iniciar: bool = false


func _ready() -> void:
	DatosJuego.recalcular_capacidad_mochila()
	print("ModuloInventario v%s listo | Ranuras mochila: %d/%d | Tipos en almacén: %d" % [
		VERSION_MODULO,
		obtener_usado_mochila(),
		obtener_capacidad_mochila(),
		DatosJuego.inventario[DESTINO_ALMACEN].size(),
	])

	if ejecutar_prueba_al_iniciar:
		_ejecutar_prueba_rapida()


# --- 1. CONSULTAS, RANURAS Y CAPACIDAD ---
func obtener_capacidad_mochila() -> int:
	return maxi(0, int(DatosJuego.inventario.get("capacidad_ranuras_max", 0)))


func obtener_usado_mochila() -> int:
	return DatosJuego.obtener_ranuras_usadas()


func obtener_espacio_libre_mochila() -> int:
	return maxi(0, obtener_capacidad_mochila() - obtener_usado_mochila())


func obtener_unidades_mochila() -> int:
	return DatosJuego.obtener_total_carga_viaje()


func esta_mochila_llena() -> bool:
	return obtener_espacio_libre_mochila() <= 0


func obtener_fuentes_capacidad() -> Dictionary:
	return DatosJuego.inventario["fuentes_capacidad"].duplicate(true)


func establecer_fuente_capacidad(fuente: String, ranuras: int) -> Dictionary:
	var fuentes: Dictionary = DatosJuego.inventario["fuentes_capacidad"]
	if not fuentes.has(fuente):
		return { "exito": false, "motivo": "fuente_invalida", "ranuras_max": obtener_capacidad_mochila() }

	var otros: int = 0
	for k in fuentes.keys():
		if str(k) != fuente:
			otros += maxi(0, int(fuentes[k]))

	var permitido_fuente: int = clampi(ranuras, 0, maxi(0, DatosJuego.CAPACIDAD_RANURAS_TOPE - otros))
	fuentes[fuente] = permitido_fuente
	var nuevo_max: int = DatosJuego.recalcular_capacidad_mochila()
	capacidad_cambiada.emit(nuevo_max, obtener_fuentes_capacidad())
	DatosJuego.notificar_cambio("inventario")
	return {
		"exito": true,
		"motivo": "",
		"fuente": fuente,
		"asignado": permitido_fuente,
		"ranuras_max": nuevo_max,
	}


func obtener_stack_max(id_item: String) -> int:
	return DatosJuego.obtener_stack_max(id_item)


func obtener_ranuras_mochila() -> Array[Dictionary]:
	var resultado: Array[Dictionary] = []
	var ranuras: Array = DatosJuego.inventario["ranuras_viaje"]
	for i in range(ranuras.size()):
		var raw: Variant = ranuras[i]
		if not (raw is Dictionary) or (raw as Dictionary).is_empty():
			resultado.append({})
			continue
		var slot: Dictionary = raw
		var id_item: String = str(slot.get("id", ""))
		var info: Dictionary = DatosJuego.obtener_info_item(id_item)
		resultado.append({
			"indice": i,
			"id": id_item,
			"cantidad": int(slot.get("cantidad", 0)),
			"stack_max": int(info["stack_max"]),
			"tamano": str(info["tamano"]),
			"nombre": str(info["nombre"]),
			"icono_corto": str(info["icono_corto"]),
			"color_icono": str(info["color_icono"]),
		})
	return resultado


func obtener_cantidad(id_item: String, destino: String = DESTINO_ALMACEN) -> int:
	if not _es_destino_valido(destino) or id_item == "":
		return 0
	if destino == DESTINO_MOCHILA:
		DatosJuego.sincronizar_carga_viaje()
	var contenedor: Dictionary = DatosJuego.inventario[destino]
	return int(contenedor.get(id_item, 0))


func tiene_cantidad(id_item: String, cantidad: int, destino: String = DESTINO_ALMACEN) -> bool:
	if cantidad <= 0:
		return true
	return obtener_cantidad(id_item, destino) >= cantidad


func obtener_resumen_inventario(destino: String = DESTINO_ALMACEN) -> Dictionary:
	if not _es_destino_valido(destino):
		return {}
	if destino == DESTINO_MOCHILA:
		DatosJuego.sincronizar_carga_viaje()
	return DatosJuego.inventario[destino].duplicate(true)


func obtener_nombre_item(id_item: String) -> String:
	return DatosJuego.obtener_nombre_item(id_item)


# --- 2. ALTAS Y BAJAS ---
func agregar_item(id_item: String, cantidad: int, destino: String = DESTINO_MOCHILA) -> Dictionary:
	if id_item == "" or cantidad <= 0:
		return {
			"exito": false,
			"motivo": "parametros_invalidos",
			"agregado": 0,
			"sobrante": maxi(0, cantidad),
			"total_item": 0,
		}

	if not _es_destino_valido(destino):
		return {
			"exito": false,
			"motivo": "destino_invalido",
			"agregado": 0,
			"sobrante": cantidad,
			"total_item": 0,
		}

	if destino == DESTINO_MOCHILA:
		return _agregar_en_ranuras_mochila(id_item, cantidad)

	var almacen: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN]
	var total_item: int = int(almacen.get(id_item, 0)) + cantidad
	almacen[id_item] = total_item
	stock_cambiado.emit(DESTINO_ALMACEN, id_item, total_item)
	DatosJuego.notificar_cambio("inventario")
	return {
		"exito": true,
		"motivo": "",
		"agregado": cantidad,
		"sobrante": 0,
		"total_item": total_item,
	}


func _agregar_en_ranuras_mochila(id_item: String, cantidad: int) -> Dictionary:
	var ranuras: Array = DatosJuego.inventario["ranuras_viaje"]
	var stack_max: int = obtener_stack_max(id_item)
	var restante: int = cantidad

	# Pasada 1: completar stacks existentes del mismo ítem
	for i in range(ranuras.size()):
		if restante <= 0:
			break
		var raw: Variant = ranuras[i]
		if not (raw is Dictionary) or (raw as Dictionary).is_empty():
			continue
		var slot: Dictionary = raw
		if str(slot.get("id", "")) != id_item:
			continue
		var actual: int = int(slot.get("cantidad", 0))
		var libre_stack: int = maxi(0, stack_max - actual)
		if libre_stack > 0:
			var poner: int = mini(restante, libre_stack)
			slot["cantidad"] = actual + poner
			ranuras[i] = slot
			restante -= poner

	# Pasada 2: abrir ranuras vacías con tope stack_max
	for i in range(ranuras.size()):
		if restante <= 0:
			break
		var raw: Variant = ranuras[i]
		if not (raw is Dictionary) or not (raw as Dictionary).is_empty():
			continue
		var poner: int = mini(restante, stack_max)
		ranuras[i] = { "id": id_item, "cantidad": poner }
		restante -= poner

	var agregado: int = cantidad - restante
	var sobrante: int = restante

	DatosJuego.sincronizar_carga_viaje()
	var total_item: int = int(DatosJuego.inventario[DESTINO_MOCHILA].get(id_item, 0))

	if agregado > 0:
		stock_cambiado.emit(DESTINO_MOCHILA, id_item, total_item)
		DatosJuego.notificar_cambio("inventario")

	if sobrante > 0:
		inventario_lleno.emit(DESTINO_MOCHILA, id_item, sobrante)

	if agregado == 0:
		return {
			"exito": false,
			"motivo": "mochila_llena",
			"agregado": 0,
			"sobrante": sobrante,
			"total_item": total_item,
		}

	return {
		"exito": true,
		"motivo": "",
		"agregado": agregado,
		"sobrante": sobrante,
		"total_item": total_item,
	}


func agregar_a_mochila(id_item: String, cantidad: int) -> Dictionary:
	return agregar_item(id_item, cantidad, DESTINO_MOCHILA)


func agregar_a_almacen(id_item: String, cantidad: int) -> Dictionary:
	return agregar_item(id_item, cantidad, DESTINO_ALMACEN)


func quitar_item(id_item: String, cantidad: int, origen: String = DESTINO_ALMACEN) -> Dictionary:
	if id_item == "" or cantidad <= 0:
		return {
			"exito": false,
			"motivo": "parametros_invalidos",
			"quitado": 0,
			"restante": 0,
		}

	if not _es_destino_valido(origen):
		return {
			"exito": false,
			"motivo": "origen_invalido",
			"quitado": 0,
			"restante": 0,
		}

	if origen == DESTINO_MOCHILA:
		return _quitar_de_ranuras_mochila(id_item, cantidad)

	var almacen: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN]
	var actual: int = int(almacen.get(id_item, 0))
	if actual < cantidad:
		return {
			"exito": false,
			"motivo": "stock_insuficiente",
			"quitado": 0,
			"restante": actual,
		}

	var restante: int = actual - cantidad
	if restante > 0:
		almacen[id_item] = restante
	else:
		almacen.erase(id_item)

	stock_cambiado.emit(DESTINO_ALMACEN, id_item, restante)
	DatosJuego.notificar_cambio("inventario")
	return {
		"exito": true,
		"motivo": "",
		"quitado": cantidad,
		"restante": restante,
	}


func _quitar_de_ranuras_mochila(id_item: String, cantidad: int) -> Dictionary:
	var actual_total: int = obtener_cantidad(id_item, DESTINO_MOCHILA)
	if actual_total < cantidad:
		return {
			"exito": false,
			"motivo": "stock_insuficiente",
			"quitado": 0,
			"restante": actual_total,
		}

	var ranuras: Array = DatosJuego.inventario["ranuras_viaje"]
	var por_quitar: int = cantidad

	# Recorrer al revés para consumir primero los stacks parciales del final
	for i in range(ranuras.size() - 1, -1, -1):
		if por_quitar <= 0:
			break
		var raw: Variant = ranuras[i]
		if not (raw is Dictionary) or (raw as Dictionary).is_empty():
			continue
		var slot: Dictionary = raw
		if str(slot.get("id", "")) != id_item:
			continue
		var en_slot: int = int(slot.get("cantidad", 0))
		if en_slot <= por_quitar:
			por_quitar -= en_slot
			ranuras[i] = {}
		else:
			slot["cantidad"] = en_slot - por_quitar
			ranuras[i] = slot
			por_quitar = 0

	DatosJuego.sincronizar_carga_viaje()
	var restante: int = int(DatosJuego.inventario[DESTINO_MOCHILA].get(id_item, 0))
	stock_cambiado.emit(DESTINO_MOCHILA, id_item, restante)
	DatosJuego.notificar_cambio("inventario")
	return {
		"exito": true,
		"motivo": "",
		"quitado": cantidad,
		"restante": restante,
	}


func quitar_de_mochila(id_item: String, cantidad: int) -> Dictionary:
	return quitar_item(id_item, cantidad, DESTINO_MOCHILA)


func quitar_de_almacen(id_item: String, cantidad: int) -> Dictionary:
	return quitar_item(id_item, cantidad, DESTINO_ALMACEN)


# --- 3. TRANSFERENCIAS ENTRE MOCHILA Y ALMACÉN ---
func depositar_todo_en_almacen() -> Dictionary:
	var ranuras: Array = DatosJuego.inventario["ranuras_viaje"]
	var almacen: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN]
	var movidos: Dictionary = {}

	for i in range(ranuras.size()):
		var raw: Variant = ranuras[i]
		if not (raw is Dictionary) or (raw as Dictionary).is_empty():
			continue
		var slot: Dictionary = raw
		var id_item: String = str(slot.get("id", ""))
		var cant: int = int(slot.get("cantidad", 0))
		if id_item == "" or cant <= 0:
			ranuras[i] = {}
			continue
		movidos[id_item] = int(movidos.get(id_item, 0)) + cant
		ranuras[i] = {}

	if movidos.is_empty():
		return {
			"exito": false,
			"motivo": "mochila_vacia",
			"movidos": {},
			"sobrantes": {},
		}

	for id_raw in movidos.keys():
		var id_item: String = str(id_raw)
		var cant_mov: int = int(movidos[id_raw])
		var nuevo_alm: int = int(almacen.get(id_item, 0)) + cant_mov
		almacen[id_item] = nuevo_alm
		stock_cambiado.emit(DESTINO_MOCHILA, id_item, 0)
		stock_cambiado.emit(DESTINO_ALMACEN, id_item, nuevo_alm)

	DatosJuego.sincronizar_carga_viaje()
	transferencia_completada.emit(DESTINO_MOCHILA, DESTINO_ALMACEN, movidos, {})
	DatosJuego.notificar_cambio("inventario")
	return {
		"exito": true,
		"motivo": "",
		"movidos": movidos,
		"sobrantes": {},
	}


func transferir_item(id_item: String, cantidad: int, origen: String, destino: String) -> Dictionary:
	if id_item == "" or cantidad <= 0 or origen == destino:
		return {
			"exito": false,
			"motivo": "parametros_invalidos",
			"movido": 0,
			"sobrante": maxi(0, cantidad),
		}

	if not _es_destino_valido(origen) or not _es_destino_valido(destino):
		return {
			"exito": false,
			"motivo": "contenedor_invalido",
			"movido": 0,
			"sobrante": cantidad,
		}

	var disponible: int = obtener_cantidad(id_item, origen)
	if disponible < cantidad:
		return {
			"exito": false,
			"motivo": "stock_insuficiente",
			"movido": 0,
			"sobrante": cantidad,
		}

	if destino == DESTINO_MOCHILA:
		var res_add: Dictionary = _agregar_en_ranuras_mochila(id_item, cantidad)
		var movido: int = int(res_add["agregado"])
		var sobrante: int = int(res_add["sobrante"])
		if movido > 0:
			quitar_item(id_item, movido, DESTINO_ALMACEN)
			var sobs: Dictionary = {}
			if sobrante > 0:
				sobs[id_item] = sobrante
			transferencia_completada.emit(origen, destino, { id_item: movido }, sobs)
		return {
			"exito": movido > 0,
			"motivo": "" if movido > 0 else "mochila_llena",
			"movido": movido,
			"sobrante": sobrante,
		}

	var res_q: Dictionary = quitar_item(id_item, cantidad, DESTINO_MOCHILA)
	if not bool(res_q["exito"]):
		return {
			"exito": false,
			"motivo": str(res_q["motivo"]),
			"movido": 0,
			"sobrante": cantidad,
		}
	agregar_item(id_item, cantidad, DESTINO_ALMACEN)
	transferencia_completada.emit(origen, destino, { id_item: cantidad }, {})
	return {
		"exito": true,
		"motivo": "",
		"movido": cantidad,
		"sobrante": 0,
	}


# --- 4. ADAPTADOR DE SEÑAL (listo para conectar a ModuloRecoleccion.mineral_extraido) ---
func _al_extraer_mineral(id_material: String, cantidad: int) -> void:
	agregar_a_mochila(id_material, cantidad)


# --- 5. HELPERS INTERNOS ---
func _es_destino_valido(destino: String) -> bool:
	return destino == DESTINO_MOCHILA or destino == DESTINO_ALMACEN


# --- 6. PRUEBA AUTOMÁTICA TEMPORAL (restaura el estado al terminar) ---
func _ejecutar_prueba_rapida() -> void:
	print("--- [Prueba ModuloInventario v0.2.0 Ranuras/Stacks] Inicio ---")
	var fuentes_prev: Dictionary = DatosJuego.inventario["fuentes_capacidad"].duplicate(true)
	var ranuras_prev: Array = DatosJuego.inventario["ranuras_viaje"].duplicate(true)
	var almacen_prev: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN].duplicate(true)

	var r_cob: Dictionary = agregar_a_mochila("mineral_cobre", 12) # stack 10 -> 2 ranuras (10 + 2)
	var r_lin: Dictionary = agregar_a_mochila("lingote_cobre", 7)  # stack 5 -> 2 ranuras (5 + 2)
	print("1) 12 Cobre (stack 10) + 7 Lingotes (stack 5) -> ok=%s/%s | ranuras=%d/%d | unidades=%d" % [
		str(r_cob["exito"]), str(r_lin["exito"]), obtener_usado_mochila(), obtener_capacidad_mochila(), obtener_unidades_mochila()
	])

	var r_dag: Dictionary = agregar_a_mochila("daga_cobre", 10) # stack 1 -> caben 8 en las 8 ranuras libres, sobran 2
	print("2) 10 Dagas (stack 1) en 8 libres -> agregado=%d | sobrante=%d | ranuras=%d/%d | llena=%s" % [
		int(r_dag["agregado"]), int(r_dag["sobrante"]), obtener_usado_mochila(), obtener_capacidad_mochila(), str(esta_mochila_llena())
	])

	var r_cap: Dictionary = establecer_fuente_capacidad("carreta", 6)
	print("3) Activar carreta +6 -> ranuras=%d/%d (esperado 12/18)" % [
		obtener_usado_mochila(), int(r_cap["ranuras_max"])
	])

	var r_dep: Dictionary = depositar_todo_en_almacen()
	print("4) Depositar todo -> éxito=%s | ranuras=%d/%d | Cobre en alm=%d" % [
		str(r_dep["exito"]), obtener_usado_mochila(), obtener_capacidad_mochila(), obtener_cantidad("mineral_cobre", DESTINO_ALMACEN)
	])

	DatosJuego.inventario["fuentes_capacidad"] = fuentes_prev
	DatosJuego.inventario["ranuras_viaje"] = ranuras_prev
	DatosJuego.inventario[DESTINO_ALMACEN] = almacen_prev
	DatosJuego.recalcular_capacidad_mochila()
	print("--- [Prueba ModuloInventario v0.2.0] Fin ---")
