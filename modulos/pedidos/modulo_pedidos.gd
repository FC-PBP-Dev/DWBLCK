# Ruta: res://modulos/pedidos/modulo_pedidos.gd
# Versión: v0.1.0 | Fecha: 2026-12-29
# Módulo de pedidos: clientes, origen de materiales, plazos (más días = menos paga), entrega y vencimientos.
extends Node

# --- SEÑALES DEL MÓDULO ---
signal pedido_aceptado(pedido: Dictionary)
signal pedido_entregado(pedido: Dictionary, paga_final: int)
signal pedido_vencido(pedido: Dictionary)

# --- CONSTANTES DE REGLAS Y BALANCEO ---
const VERSION_MODULO: String = "0.1.0"
const MULTIPLICADORES_PLAZO: Dictionary = {
	1: 1.25, # Urgente: +25%
	2: 1.00, # Estándar: 100%
	3: 0.85, # Holgado: -15%
	4: 0.70, # Largo: -30%
}
const MULTIPLICADOR_PLAZO_MINIMO: float = 0.50
const NOMBRES_CLIENTES_CIVILES: Array[String] = [
	"Aldeano Bram",
	"Cazadora Lira",
	"Arriero Torm",
	"Mercadera Sila",
]

# --- ESTADO INTERNO (solo contador de IDs de sesión) ---
var _siguiente_id: int = 1

# --- INTERRUPTOR DE PRUEBA (visible en el Inspector) ---
@export var ejecutar_prueba_al_iniciar: bool = true


func _ready() -> void:
	print("ModuloPedidos v%s listo | Pedidos activos: %d | Oro: %d" % [
		VERSION_MODULO,
		DatosJuego.pedidos_activos.size(),
		int(DatosJuego.personaje["oro"]),
	])

	if ejecutar_prueba_al_iniciar:
		_ejecutar_prueba_rapida()


# --- 1. COTIZACIÓN (más días prometidos = menor paga) ---
func calcular_paga_por_plazo(id_receta: String, dias_plazo: int, cantidad: int = 1) -> int:
	if not DatosJuego.TABLA_RECETAS.has(id_receta):
		return 0

	var receta: Dictionary = DatosJuego.TABLA_RECETAS[id_receta]
	var precio_base: int = int(receta.get("precio_base", 0))
	var plazo_seguro: int = maxi(1, dias_plazo)
	var cant_segura: int = maxi(1, cantidad)
	var multiplicador: float = float(MULTIPLICADORES_PLAZO.get(plazo_seguro, MULTIPLICADOR_PLAZO_MINIMO))

	return int(round(float(precio_base * cant_segura) * multiplicador))


# --- 2. GENERACIÓN DE CLIENTE (propuesta previa a aceptar) ---
func generar_pedido_cliente(faccion: String = "civil", id_receta_forzada: String = "") -> Dictionary:
	var id_receta: String = ""

	if id_receta_forzada != "" and DatosJuego.TABLA_RECETAS.has(id_receta_forzada):
		id_receta = id_receta_forzada
	else:
		var tier_actual: int = int(DatosJuego.personaje["tier_tecnologico"])
		var lectura_actual: int = int(DatosJuego.personaje["lectura_enana_nivel"])
		var candidatas: Array[String] = []

		for key in DatosJuego.TABLA_RECETAS:
			var receta_eval: Dictionary = DatosJuego.TABLA_RECETAS[key]
			var tier_req: int = int(receta_eval.get("tier_tecnologico", 1))
			var lectura_req: int = int(receta_eval.get("lectura_enana_requerida", 0))
			if tier_req <= tier_actual and lectura_req <= lectura_actual:
				candidatas.append(str(key))

		if candidatas.is_empty():
			return {}
		id_receta = str(candidatas.pick_random())

	var receta: Dictionary = DatosJuego.TABLA_RECETAS[id_receta]
	var id_pedido: String = "PED-%03d" % _siguiente_id
	_siguiente_id += 1

	var nombre_cliente: String = str(NOMBRES_CLIENTES_CIVILES.pick_random())
	return {
		"id_pedido": id_pedido,
		"cliente": nombre_cliente,
		"faccion": faccion, # En Fase 3+: "gremio", "torneo", "militar"
		"categoria": str(receta.get("categoria", "herreria")),
		"id_receta": id_receta,
		"nombre_item": str(receta.get("nombre", id_receta)),
		"cantidad": 1,
		"dias_plazo": 0,
		"dias_restantes": 0,
		"paga_oro": 0,
		"estado": "propuesto", # propuesto | activo | entregado | vencido
	}


# --- 3. CONSULTA RECURSIVA DE MATERIALES Y DÓNDE OBTENERLOS ---
func obtener_materiales_base(id_receta: String, cantidad: int = 1, _profundidad: int = 0) -> Dictionary:
	var resultado: Dictionary = {}
	if _profundidad > 10 or not DatosJuego.TABLA_RECETAS.has(id_receta):
		return resultado

	var receta: Dictionary = DatosJuego.TABLA_RECETAS[id_receta]
	var componentes: Dictionary = receta.get("componentes", {})
	var cant_segura: int = maxi(1, cantidad)

	for id_comp in componentes:
		var cant_total: int = int(componentes[id_comp]) * cant_segura
		if DatosJuego.TABLA_RECETAS.has(id_comp):
			# Si el componente también es una receta (ej. lingote -> daga), desglosar hacia abajo
			var sub_materiales: Dictionary = obtener_materiales_base(id_comp, cant_total, _profundidad + 1)
			for id_sub in sub_materiales:
				resultado[id_sub] = int(resultado.get(id_sub, 0)) + int(sub_materiales[id_sub])
		else:
			resultado[id_comp] = int(resultado.get(id_comp, 0)) + cant_total

	return resultado


func consultar_origen_materiales(id_receta: String, cantidad: int = 1) -> Array[Dictionary]:
	var reporte: Array[Dictionary] = []
	var materiales_base: Dictionary = obtener_materiales_base(id_receta, cantidad)
	var almacen: Dictionary = DatosJuego.inventario["almacen_taller"]

	for id_mat in materiales_base:
		var cant_req: int = int(materiales_base[id_mat])
		var en_almacen: int = int(almacen.get(id_mat, 0))
		var faltante: int = maxi(0, cant_req - en_almacen)

		var nombre_mat: String = str(id_mat)
		var ubicaciones_info: Array[Dictionary] = []

		if DatosJuego.TABLA_MINERALES.has(id_mat):
			var info_mat: Dictionary = DatosJuego.TABLA_MINERALES[id_mat]
			nombre_mat = str(info_mat.get("nombre", id_mat))
			var lista_ids_ubic: Array = info_mat.get("ubicaciones", [])

			for id_ubic in lista_ids_ubic:
				if DatosJuego.TABLA_UBICACIONES.has(id_ubic):
					var info_ubic: Dictionary = DatosJuego.TABLA_UBICACIONES[id_ubic]
					ubicaciones_info.append({
						"id": str(id_ubic),
						"nombre": str(info_ubic.get("nombre", id_ubic)),
						"nivel_recomendado": int(info_ubic.get("nivel_recomendado", 1)),
						"distancia_dias": int(info_ubic.get("distancia_dias", 0)),
					})

		reporte.append({
			"id_material": str(id_mat),
			"nombre_material": nombre_mat,
			"requerido": cant_req,
			"en_almacen": en_almacen,
			"faltante": faltante,
			"ubicaciones": ubicaciones_info,
		})

	return reporte


# --- 4. ACEPTAR, ENTREGAR Y VENCER PEDIDOS ---
func aceptar_pedido(propuesta: Dictionary, dias_plazo: int) -> bool:
	if propuesta.is_empty() or not propuesta.has("id_receta"):
		return false

	var id_receta: String = str(propuesta["id_receta"])
	if not DatosJuego.TABLA_RECETAS.has(id_receta):
		return false

	var plazo_seguro: int = maxi(1, dias_plazo)
	var cantidad: int = maxi(1, int(propuesta.get("cantidad", 1)))

	var pedido: Dictionary = propuesta.duplicate(true)
	pedido["cantidad"] = cantidad
	pedido["dias_plazo"] = plazo_seguro
	pedido["dias_restantes"] = plazo_seguro
	pedido["paga_oro"] = calcular_paga_por_plazo(id_receta, plazo_seguro, cantidad)
	pedido["estado"] = "activo"

	DatosJuego.pedidos_activos.append(pedido)
	pedido_aceptado.emit(pedido)
	DatosJuego.notificar_cambio("pedidos")
	return true


func entregar_pedido(id_pedido: String) -> bool:
	for i in range(DatosJuego.pedidos_activos.size()):
		var pedido: Dictionary = DatosJuego.pedidos_activos[i]
		if str(pedido.get("id_pedido", "")) != id_pedido:
			continue

		var id_receta: String = str(pedido.get("id_receta", ""))
		var cantidad: int = maxi(1, int(pedido.get("cantidad", 1)))
		var almacen: Dictionary = DatosJuego.inventario["almacen_taller"]
		var stock_actual: int = int(almacen.get(id_receta, 0))

		if stock_actual < cantidad:
			return false

		var stock_restante: int = stock_actual - cantidad
		if stock_restante <= 0:
			almacen.erase(id_receta)
		else:
			almacen[id_receta] = stock_restante

		var paga_final: int = int(pedido.get("paga_oro", 0))
		DatosJuego.personaje["oro"] = int(DatosJuego.personaje["oro"]) + paga_final
		pedido["estado"] = "entregado"
		DatosJuego.pedidos_activos.remove_at(i)

		pedido_entregado.emit(pedido, paga_final)
		DatosJuego.notificar_cambio("pedidos")
		return true

	return false


func revisar_vencimientos() -> Array[Dictionary]:
	var vencidos: Array[Dictionary] = []

	# Recorremos al revés para que borrar elementos no salte ningún índice
	for i in range(DatosJuego.pedidos_activos.size() - 1, -1, -1):
		var pedido: Dictionary = DatosJuego.pedidos_activos[i]
		if int(pedido.get("dias_restantes", 0)) <= 0:
			pedido["estado"] = "vencido"
			DatosJuego.pedidos_activos.remove_at(i)
			vencidos.append(pedido)
			pedido_vencido.emit(pedido)

	if not vencidos.is_empty():
		DatosJuego.notificar_cambio("pedidos")

	return vencidos


# Adaptador listo para conectarse a ModuloTiempo.dia_terminado
func _al_terminar_dia(_dia_anterior: int, _nuevo_dia: int) -> void:
	revisar_vencimientos()


# --- 5. PRUEBA AUTOMÁTICA TEMPORAL (se desactiva en el Inspector) ---
func _ejecutar_prueba_rapida() -> void:
	print("--- [Prueba ModuloPedidos] Inicio ---")

	var propuesta: Dictionary = generar_pedido_cliente("civil", "daga_cobre")
	print("1) Cliente: %s (%s) | Pide: %dx %s" % [
		propuesta["cliente"],
		propuesta["faccion"],
		propuesta["cantidad"],
		propuesta["nombre_item"],
	])

	var reporte_materiales: Array[Dictionary] = consultar_origen_materiales(
		propuesta["id_receta"],
		propuesta["cantidad"]
	)
	for entry in reporte_materiales:
		var nombres_zonas: PackedStringArray = PackedStringArray()
		for zona in entry["ubicaciones"]:
			nombres_zonas.append("%s (Nv.%d)" % [zona["nombre"], zona["nivel_recomendado"]])
		print("2) Material: %s | Req=%d | Almacén=%d | Falta=%d | Zonas=%s" % [
			entry["nombre_material"],
			entry["requerido"],
			entry["en_almacen"],
			entry["faltante"],
			", ".join(nombres_zonas),
		])

	print("3) Cotización plazo -> 1d: %d oro | 2d: %d oro | 3d: %d oro | 4d: %d oro" % [
		calcular_paga_por_plazo("daga_cobre", 1),
		calcular_paga_por_plazo("daga_cobre", 2),
		calcular_paga_por_plazo("daga_cobre", 3),
		calcular_paga_por_plazo("daga_cobre", 4),
	])

	aceptar_pedido(propuesta, 2)
	var id_activo: String = propuesta["id_pedido"]
	var entrega_sin_item: bool = entregar_pedido(id_activo)
	print("4) Aceptado %s (2 días) | Entrega sin daga -> éxito=%s | Activos=%d" % [
		id_activo,
		str(entrega_sin_item),
		DatosJuego.pedidos_activos.size(),
	])

	# Simulamos haber fabricado la daga y la entregamos
	var almacen: Dictionary = DatosJuego.inventario["almacen_taller"]
	almacen["daga_cobre"] = int(almacen.get("daga_cobre", 0)) + 1
	var oro_antes: int = int(DatosJuego.personaje["oro"])
	var entrega_ok: bool = entregar_pedido(id_activo)
	print("5) Entrega con daga -> éxito=%s | Oro: %d -> %d | Activos=%d" % [
		str(entrega_ok),
		oro_antes,
		int(DatosJuego.personaje["oro"]),
		DatosJuego.pedidos_activos.size(),
	])

	# Simulamos un pedido urgente de 1 día que se vence al cerrar el día
	var propuesta_vencida: Dictionary = generar_pedido_cliente("civil", "lingote_cobre")
	aceptar_pedido(propuesta_vencida, 1)
	var idx_ultimo: int = DatosJuego.pedidos_activos.size() - 1
	DatosJuego.pedidos_activos[idx_ultimo]["dias_restantes"] = 0
	var vencidos: Array[Dictionary] = revisar_vencimientos()
	print("6) Vencimiento detectado=%d (%s) | Activos=%d" % [
		vencidos.size(),
		vencidos[0]["id_pedido"] if not vencidos.is_empty() else "ninguno",
		DatosJuego.pedidos_activos.size(),
	])
	print("--- [Prueba ModuloPedidos] Fin ---")
