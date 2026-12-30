# Ruta: res://modulos/inventario/modulo_inventario.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Módulo de inventario: gestión de mochila de viaje (con límite) y almacén del taller.
extends Node

# --- SEÑALES DEL MÓDULO ---
signal inventario_lleno(destino: String, id_item: String, sobrante: int)
signal stock_cambiado(destino: String, id_item: String, cantidad_actual: int)
signal transferencia_completada(origen: String, destino: String, items_movidos: Dictionary, sobrantes: Dictionary)

# --- CONSTANTES ---
const VERSION_MODULO: String = "0.1.0"
const DESTINO_MOCHILA: String = "carga_viaje"
const DESTINO_ALMACEN: String = "almacen_taller"

# --- INTERRUPTOR EN EL INSPECTOR ---
@export var ejecutar_prueba_al_iniciar: bool = true


func _ready() -> void:
	print("ModuloInventario v%s listo | Mochila: %d/%d | Tipos en almacén: %d" % [
		VERSION_MODULO,
		obtener_usado_mochila(),
		obtener_capacidad_mochila(),
		DatosJuego.inventario[DESTINO_ALMACEN].size(),
	])

	if ejecutar_prueba_al_iniciar:
		_ejecutar_prueba_rapida()


# --- 1. CONSULTAS Y CAPACIDAD ---
func obtener_capacidad_mochila() -> int:
	return maxi(0, int(DatosJuego.inventario.get("capacidad_mochila_max", 0)))


func obtener_usado_mochila() -> int:
	return DatosJuego.obtener_total_carga_viaje()


func obtener_espacio_libre_mochila() -> int:
	return maxi(0, obtener_capacidad_mochila() - obtener_usado_mochila())


func esta_mochila_llena() -> bool:
	return obtener_espacio_libre_mochila() <= 0


func obtener_cantidad(id_item: String, destino: String = DESTINO_ALMACEN) -> int:
	if not _es_destino_valido(destino) or id_item == "":
		return 0
	var contenedor: Dictionary = DatosJuego.inventario[destino]
	return int(contenedor.get(id_item, 0))


func tiene_cantidad(id_item: String, cantidad: int, destino: String = DESTINO_ALMACEN) -> bool:
	if cantidad <= 0:
		return true
	return obtener_cantidad(id_item, destino) >= cantidad


func obtener_resumen_inventario(destino: String = DESTINO_ALMACEN) -> Dictionary:
	if not _es_destino_valido(destino):
		return {}
	return DatosJuego.inventario[destino].duplicate(true)


func obtener_nombre_item(id_item: String) -> String:
	if DatosJuego.TABLA_MINERALES.has(id_item):
		return str(DatosJuego.TABLA_MINERALES[id_item].get("nombre", id_item))
	if DatosJuego.TABLA_RECETAS.has(id_item):
		return str(DatosJuego.TABLA_RECETAS[id_item].get("nombre", id_item))
	return id_item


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

	var contenedor: Dictionary = DatosJuego.inventario[destino]
	var agregado: int = cantidad
	var sobrante: int = 0

	if destino == DESTINO_MOCHILA:
		var espacio_libre: int = obtener_espacio_libre_mochila()
		agregado = mini(cantidad, espacio_libre)
		sobrante = cantidad - agregado

	var total_item: int = int(contenedor.get(id_item, 0))
	if agregado > 0:
		total_item += agregado
		contenedor[id_item] = total_item
		stock_cambiado.emit(destino, id_item, total_item)
		DatosJuego.notificar_cambio("inventario")

	if sobrante > 0:
		inventario_lleno.emit(destino, id_item, sobrante)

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

	var contenedor: Dictionary = DatosJuego.inventario[origen]
	var actual: int = int(contenedor.get(id_item, 0))

	if actual < cantidad:
		return {
			"exito": false,
			"motivo": "stock_insuficiente",
			"quitado": 0,
			"restante": actual,
		}

	var restante: int = actual - cantidad
	if restante > 0:
		contenedor[id_item] = restante
	else:
		contenedor.erase(id_item)

	stock_cambiado.emit(origen, id_item, restante)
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
	var mochila: Dictionary = DatosJuego.inventario[DESTINO_MOCHILA]
	var almacen: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN]

	if mochila.is_empty():
		return {
			"exito": false,
			"motivo": "mochila_vacia",
			"movidos": {},
			"sobrantes": {},
		}

	var movidos: Dictionary = {}
	var claves: Array = mochila.keys()

	for id_raw in claves:
		var id_item: String = str(id_raw)
		var cantidad: int = int(mochila[id_raw])
		if cantidad <= 0:
			continue

		var nuevo_total_alm: int = int(almacen.get(id_item, 0)) + cantidad
		almacen[id_item] = nuevo_total_alm
		movidos[id_item] = cantidad

		stock_cambiado.emit(DESTINO_MOCHILA, id_item, 0)
		stock_cambiado.emit(DESTINO_ALMACEN, id_item, nuevo_total_alm)

	mochila.clear()
	transferencia_completada.emit(DESTINO_MOCHILA, DESTINO_ALMACEN, movidos, {})
	DatosJuego.notificar_cambio("inventario")

	return {
		"exito": not movidos.is_empty(),
		"motivo": "" if not movidos.is_empty() else "mochila_vacia",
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

	var dict_origen: Dictionary = DatosJuego.inventario[origen]
	var dict_destino: Dictionary = DatosJuego.inventario[destino]
	var disponible: int = int(dict_origen.get(id_item, 0))

	if disponible < cantidad:
		return {
			"exito": false,
			"motivo": "stock_insuficiente",
			"movido": 0,
			"sobrante": cantidad,
		}

	var movido: int = cantidad
	var sobrante: int = 0
	if destino == DESTINO_MOCHILA:
		var espacio_libre: int = obtener_espacio_libre_mochila()
		movido = mini(cantidad, espacio_libre)
		sobrante = cantidad - movido

	if sobrante > 0:
		inventario_lleno.emit(destino, id_item, sobrante)

	if movido == 0:
		return {
			"exito": false,
			"motivo": "mochila_llena",
			"movido": 0,
			"sobrante": sobrante,
		}

	var restante_origen: int = disponible - movido
	if restante_origen > 0:
		dict_origen[id_item] = restante_origen
	else:
		dict_origen.erase(id_item)

	var nuevo_destino: int = int(dict_destino.get(id_item, 0)) + movido
	dict_destino[id_item] = nuevo_destino

	var sobrantes: Dictionary = {}
	if sobrante > 0:
		sobrantes[id_item] = sobrante

	stock_cambiado.emit(origen, id_item, restante_origen)
	stock_cambiado.emit(destino, id_item, nuevo_destino)
	transferencia_completada.emit(origen, destino, { id_item: movido }, sobrantes)
	DatosJuego.notificar_cambio("inventario")

	return {
		"exito": true,
		"motivo": "",
		"movido": movido,
		"sobrante": sobrante,
	}


# --- 4. ADAPTADOR DE SEÑAL (listo para conectar a ModuloRecoleccion.mineral_extraido) ---
func _al_extraer_mineral(id_material: String, cantidad: int) -> void:
	agregar_a_mochila(id_material, cantidad)


# --- 5. HELPERS INTERNOS ---
func _es_destino_valido(destino: String) -> bool:
	return destino == DESTINO_MOCHILA or destino == DESTINO_ALMACEN


func _formatear_stock(contenedor: Dictionary) -> String:
	if contenedor.is_empty():
		return "vacío"
	var partes: PackedStringArray = PackedStringArray()
	for id_raw in contenedor.keys():
		var id_item: String = str(id_raw)
		partes.append("%s=%d" % [obtener_nombre_item(id_item), int(contenedor[id_raw])])
	return ", ".join(partes)


# --- 6. PRUEBA AUTOMÁTICA TEMPORAL (restaura el estado al terminar) ---
func _ejecutar_prueba_rapida() -> void:
	print("--- [Prueba ModuloInventario] Inicio ---")

	# Guardar estado previo para dejar DatosJuego intacto
	var cap_previa: int = int(DatosJuego.inventario["capacidad_mochila_max"])
	var carga_previa: Dictionary = DatosJuego.inventario[DESTINO_MOCHILA].duplicate(true)
	var almacen_previo: Dictionary = DatosJuego.inventario[DESTINO_ALMACEN].duplicate(true)

	print("1) Estado inicial -> mochila=%d/%d | almacén: %s" % [
		obtener_usado_mochila(),
		obtener_capacidad_mochila(),
		_formatear_stock(DatosJuego.inventario[DESTINO_ALMACEN]),
	])

	var res_cobre: Dictionary = agregar_a_mochila("mineral_cobre", 8)
	print("2) Guardar 8 Cobre en mochila -> éxito=%s | agregado=%d | sobrante=%d | mochila=%d/%d" % [
		str(res_cobre["exito"]),
		int(res_cobre["agregado"]),
		int(res_cobre["sobrante"]),
		obtener_usado_mochila(),
		obtener_capacidad_mochila(),
	])

	var res_carbon: Dictionary = agregar_a_mochila("mineral_carbon", 6)
	print("3) Guardar 6 Carbón (caben 4) -> éxito=%s | agregado=%d | sobrante=%d | mochila=%d/%d | llena=%s" % [
		str(res_carbon["exito"]),
		int(res_carbon["agregado"]),
		int(res_carbon["sobrante"]),
		obtener_usado_mochila(),
		obtener_capacidad_mochila(),
		str(esta_mochila_llena()),
	])

	var res_hierro: Dictionary = agregar_a_mochila("mineral_hierro", 1)
	print("4) Guardar 1 Hierro con mochila llena -> éxito=%s | motivo=%s | sobrante=%d" % [
		str(res_hierro["exito"]),
		str(res_hierro["motivo"]),
		int(res_hierro["sobrante"]),
	])

	var res_dep: Dictionary = depositar_todo_en_almacen()
	print("5) Depositar mochila -> éxito=%s | mochila=%d/%d | almacén: %s" % [
		str(res_dep["exito"]),
		obtener_usado_mochila(),
		obtener_capacidad_mochila(),
		_formatear_stock(DatosJuego.inventario[DESTINO_ALMACEN]),
	])

	var res_falta: Dictionary = quitar_de_almacen("mineral_hierro", 2)
	print("6) Quitar 2 Hierro (sin stock) -> éxito=%s | motivo=%s" % [
		str(res_falta["exito"]),
		str(res_falta["motivo"]),
	])

	var res_quitar: Dictionary = quitar_de_almacen("mineral_cobre", 4)
	var res_trans: Dictionary = transferir_item("mineral_carbon", 3, DESTINO_ALMACEN, DESTINO_MOCHILA)
	print("7) Quitar 4 Cobre (ok=%s) + pasar 3 Carbón a mochila (ok=%s, mov=%d) -> almacén: %s | mochila=%d/%d" % [
		str(res_quitar["exito"]),
		str(res_trans["exito"]),
		int(res_trans["movido"]),
		_formatear_stock(DatosJuego.inventario[DESTINO_ALMACEN]),
		obtener_usado_mochila(),
		obtener_capacidad_mochila(),
	])

	# Restaurar estado original
	DatosJuego.inventario["capacidad_mochila_max"] = cap_previa
	DatosJuego.inventario[DESTINO_MOCHILA] = carga_previa
	DatosJuego.inventario[DESTINO_ALMACEN] = almacen_previo

	print("--- [Prueba ModuloInventario] Fin ---")
