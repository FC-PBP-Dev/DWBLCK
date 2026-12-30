# Ruta: res://escenas/taller_controlador.gd
# Versión: v0.3.0 | Fecha: 2026-12-30
# Coordinador del taller: enlaza EnanoPlayer, HUDTaller v0.2.0 (ranuras, tubos, post-it, pausa) y módulos MVP.
extends Node2D

const VERSION_ESCENA: String = "0.3.0"

const FASES_CORTAS: Dictionary = {
	"MANANA_PEDIDOS": "MAÑANA",
	"MEDIODIA_SALIDA": "SALIDA",
	"CIERRE_DIA": "CIERRE",
}

const MODOS_POSTIT_CORTO: Dictionary = {
	"cantidad": "C",
	"dificultad": "D",
	"urgencia": "U",
}

@export var habilitar_boton_prueba_mochila: bool = true

@onready var _modulo_tiempo: Node = $ModuloTiempo
@onready var _modulo_pedidos: Node = $ModuloPedidos
@onready var _modulo_viaje: Node = $ModuloViaje
@onready var _modulo_inventario: Node = $ModuloInventario
@onready var _modulo_fabricacion: Node = $ModuloFabricacion
@onready var _enano: CharacterBody2D = $EnanoPlayer
@onready var _hud: CanvasLayer = $HUDTemporal

var _propuesta_actual: Dictionary = {}
var _panel_abierto: String = ""
var _pestana_pausa: String = "pedidos"
var _zona_actual: Area2D = null
var _vencidos_ultimo_cierre: int = 0


func _ready() -> void:
	_enano.zona_enfocada_cambiada.connect(_al_cambiar_zona_enfocada)
	_enano.interaccion_solicitada.connect(_al_interactuar_con_zona)
	_modulo_tiempo.dia_terminado.connect(_al_terminar_dia)
	_modulo_tiempo.cambio_fase_pueblo.connect(_al_cambiar_fase)
	_modulo_pedidos.pedido_aceptado.connect(_al_pedido_aceptado)
	_modulo_pedidos.pedido_entregado.connect(_al_pedido_entregado)
	_modulo_pedidos.pedido_vencido.connect(_al_pedido_vencido)
	DatosJuego.datos_actualizados.connect(_al_actualizar_datos)

	_hud.panel_cerrado.connect(_al_cerrar_panel)
	_hud.accion_panel_solicitada.connect(_al_ejecutar_accion_panel)
	_hud.direccion_tactil_cambiada.connect(_al_direccion_tactil)
	_hud.interaccion_tactil_solicitada.connect(_al_interaccion_tactil)
	_hud.menu_pausa_solicitado.connect(_al_menu_pausa_solicitado)

	_actualizar_hud()
	_hud.mostrar_aviso("WASD / Cruceta: moverte | E: usar | P / Menú: pausa y pedidos")
	print("Taller v%s listo | Día %d | Oro %d | Ranuras %d/%d" % [
		VERSION_ESCENA,
		DatosJuego.dia_actual,
		int(DatosJuego.personaje["oro"]),
		_modulo_inventario.obtener_usado_mochila(),
		_modulo_inventario.obtener_capacidad_mochila(),
	])


func _unhandled_input(event: InputEvent) -> void:
	var es_tecla_p: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P
	if event.is_action_pressed("ui_cancel"):
		if _panel_abierto != "":
			_hud.cerrar_panel()
		else:
			_abrir_pausa("pedidos")
		get_viewport().set_input_as_handled()
	elif es_tecla_p:
		if _panel_abierto == "pausa":
			_hud.cerrar_panel()
		elif _panel_abierto == "":
			_abrir_pausa("pedidos")
		get_viewport().set_input_as_handled()


# --- 1. MOVIMIENTO, INTERACCIÓN Y MODALES ---
func _al_direccion_tactil(dir: Vector2) -> void:
	_enano.establecer_direccion_externa(dir)


func _al_interaccion_tactil() -> void:
	_enano.intentar_interactuar()


func _al_cambiar_zona_enfocada(zona: Area2D) -> void:
	_zona_actual = zona
	if _panel_abierto != "":
		return
	if zona == null:
		_hud.mostrar_aviso("WASD / Cruceta: moverte | Acércate a una estación | P: pedidos")
		return
	if zona.has_method("obtener_aviso_interaccion"):
		_hud.mostrar_aviso(str(zona.call("obtener_aviso_interaccion")))


func _al_interactuar_con_zona(zona: Area2D) -> void:
	if _panel_abierto != "" or zona == null or not ("id_zona" in zona):
		return
	_abrir_panel_estacion(str(zona.get("id_zona")))


func _al_menu_pausa_solicitado(pestana: String) -> void:
	if _panel_abierto == "pausa" and _pestana_pausa == pestana:
		_hud.cerrar_panel()
		return
	_abrir_pausa(pestana)


func _abrir_pausa(pestana: String = "pedidos", mensaje: String = "", es_error: bool = false) -> void:
	_pestana_pausa = pestana
	_panel_abierto = "pausa"
	_bloquear_enano(true)
	_refrescar_panel_abierto(mensaje, es_error)


func _abrir_panel_estacion(id_zona: String, mensaje: String = "", es_error: bool = false) -> void:
	_panel_abierto = id_zona
	_bloquear_enano(true)
	_refrescar_panel_abierto(mensaje, es_error)


func _al_cerrar_panel() -> void:
	_panel_abierto = ""
	_bloquear_enano(false)
	_al_cambiar_zona_enfocada(_zona_actual)


func _bloquear_enano(bloqueado: bool) -> void:
	if bloqueado:
		_enano.establecer_direccion_externa(Vector2.ZERO)
		_enano.velocity = Vector2.ZERO
	_enano.set_physics_process(not bloqueado)
	_enano.set_process_unhandled_input(not bloqueado)


# --- 2. CONSTRUCCIÓN DE VISTAS ---
func _refrescar_panel_abierto(mensaje: String = "", es_error: bool = false) -> void:
	match _panel_abierto:
		"pausa":
			_hud.mostrar_panel_pausa(_armar_datos_pausa(), mensaje, es_error)
		"mostrador":
			if _propuesta_actual.is_empty():
				_propuesta_actual = _modulo_pedidos.generar_pedido_cliente("civil")
			_hud.mostrar_panel_mostrador(_armar_datos_mostrador(), mensaje, es_error)
		"fragua":
			_hud.mostrar_panel_fragua(_armar_datos_fragua(), mensaje, es_error)
		"almacen":
			_hud.mostrar_panel_almacen(_armar_datos_almacen(), mensaje, es_error)
		"cama":
			_hud.mostrar_panel_cama(_armar_datos_cama(), mensaje, es_error)
		"puerta_mina":
			_hud.mostrar_panel_puerta_mina(_armar_datos_puerta_mina(), mensaje, es_error)
		_:
			_hud.cerrar_panel()


func _armar_datos_pausa() -> Dictionary:
	var postit: Dictionary = _construir_resumen_postit()
	var partes_prev: PackedStringArray = PackedStringArray()
	for m_raw in postit.get("materiales", []):
		var m: Dictionary = m_raw
		var fal: int = int(m.get("faltante", 0))
		partes_prev.append("%s x%d" % [str(m["icono_corto"]), fal] if fal > 0 else "%s OK" % str(m["icono_corto"]))

	var pedidos_detalle: Array[Dictionary] = []
	for p in DatosJuego.pedidos_activos:
		var id_rec: String = str(p.get("id_receta", ""))
		var cant_p: int = int(p.get("cantidad", 1))
		var en_alm: int = _modulo_inventario.obtener_cantidad(id_rec, "almacen_taller")
		var reporte: Array[Dictionary] = _modulo_pedidos.consultar_origen_materiales(id_rec, cant_p)
		var partes_m: PackedStringArray = PackedStringArray()
		for entry in reporte:
			partes_m.append("%s %d/%d (falta %d)" % [
				str(entry["nombre_material"]),
				int(entry["en_almacen"]),
				int(entry["requerido"]),
				int(entry["faltante"]),
			])
		var puntaje_dif: int = _calcular_dificultad_pedido(p)
		pedidos_detalle.append({
			"id_pedido": str(p.get("id_pedido", "")),
			"cliente": str(p.get("cliente", "")),
			"nombre_item": str(p.get("nombre_item", id_rec)),
			"cantidad": cant_p,
			"dias_restantes": int(p.get("dias_restantes", 0)),
			"paga_oro": int(p.get("paga_oro", 0)),
			"puede_entregar": en_alm >= cant_p,
			"dificultad_texto": _etiqueta_dificultad(puntaje_dif),
			"materiales_texto": ", ".join(partes_m) if not partes_m.is_empty() else "—",
		})

	return {
		"pestana": _pestana_pausa,
		"orden_postit": DatosJuego.preferencia_orden_postit,
		"preview_postit": ", ".join(partes_prev) if not partes_prev.is_empty() else "Sin materiales pendientes",
		"pedidos_count": DatosJuego.pedidos_activos.size(),
		"pedidos_detalle": pedidos_detalle,
		"mochila_usada": _modulo_inventario.obtener_usado_mochila(),
		"mochila_max": _modulo_inventario.obtener_capacidad_mochila(),
		"tope_ranuras": DatosJuego.CAPACIDAD_RANURAS_TOPE,
		"fuentes_capacidad": _modulo_inventario.obtener_fuentes_capacidad(),
		"ranuras": _modulo_inventario.obtener_ranuras_mochila(),
	}


func _armar_datos_mostrador() -> Dictionary:
	var materiales_ui: Array[Dictionary] = []
	var opciones_plazo: Array[Dictionary] = []

	if not _propuesta_actual.is_empty():
		var id_rec: String = str(_propuesta_actual["id_receta"])
		var cant: int = int(_propuesta_actual.get("cantidad", 1))
		var reporte: Array[Dictionary] = _modulo_pedidos.consultar_origen_materiales(id_rec, cant)
		for entry in reporte:
			var zonas: PackedStringArray = PackedStringArray()
			for z_raw in entry.get("ubicaciones", []):
				var z: Dictionary = z_raw
				zonas.append("%s Nv.%d" % [str(z.get("nombre", "")), int(z.get("nivel_recomendado", 1))])
			materiales_ui.append({
				"nombre_material": str(entry.get("nombre_material", "")),
				"requerido": int(entry.get("requerido", 0)),
				"en_almacen": int(entry.get("en_almacen", 0)),
				"faltante": int(entry.get("faltante", 0)),
				"zonas_texto": ", ".join(zonas) if not zonas.is_empty() else "Mina",
			})
		for dias in [1, 2, 3]:
			opciones_plazo.append({
				"dias": dias,
				"paga": _modulo_pedidos.calcular_paga_por_plazo(id_rec, dias, cant),
			})

	var activos_ui: Array[Dictionary] = []
	for p in DatosJuego.pedidos_activos:
		var id_item: String = str(p.get("id_receta", ""))
		var cant_p: int = int(p.get("cantidad", 1))
		activos_ui.append({
			"id_pedido": str(p.get("id_pedido", "")),
			"nombre_item": str(p.get("nombre_item", id_item)),
			"cantidad": cant_p,
			"dias_restantes": int(p.get("dias_restantes", 0)),
			"paga_oro": int(p.get("paga_oro", 0)),
			"puede_entregar": _modulo_inventario.obtener_cantidad(id_item, "almacen_taller") >= cant_p,
		})

	return {
		"propuesta": _propuesta_actual,
		"materiales_propuesta": materiales_ui,
		"opciones_plazo": opciones_plazo,
		"pedidos_activos": activos_ui,
	}


func _armar_datos_fragua() -> Dictionary:
	var recetas_raw: Array[Dictionary] = _modulo_fabricacion.obtener_recetas_disponibles(true)
	var recetas_ui: Array[Dictionary] = []
	var almacen: Dictionary = DatosJuego.inventario["almacen_taller"]

	for r in recetas_raw:
		var id_rec: String = str(r["id"])
		var eval: Dictionary = _modulo_fabricacion.evaluar_fabricacion(id_rec, 1)
		var comps: Dictionary = r.get("componentes", {})
		var partes_insumos: PackedStringArray = PackedStringArray()
		for id_c_raw in comps.keys():
			var id_c: String = str(id_c_raw)
			partes_insumos.append("%s %d/%d" % [
				_modulo_fabricacion.obtener_nombre_item(id_c),
				int(almacen.get(id_c, 0)),
				int(comps[id_c_raw]),
			])

		var motivo_txt: String = "Bloqueado"
		match str(eval.get("motivo", "")):
			"sin_energia": motivo_txt = "Sin energía"
			"materiales_insuficientes": motivo_txt = "Faltan insumos"
			"tier_insuficiente": motivo_txt = "Tier bajo"
			"lectura_enana_insuficiente": motivo_txt = "Lectura baja"

		recetas_ui.append({
			"id": id_rec,
			"nombre": str(r["nombre"]),
			"costo_energia": float(r["costo_energia"]),
			"permitido": bool(eval.get("permitido", false)),
			"motivo_texto": motivo_txt,
			"detalle_insumos": ", ".join(partes_insumos),
		})

	return {
		"energia_actual": float(DatosJuego.personaje["energia_actual"]),
		"energia_max": float(DatosJuego.personaje["energia_max"]),
		"recetas": recetas_ui,
	}


func _armar_datos_almacen() -> Dictionary:
	return {
		"mochila_usada": _modulo_inventario.obtener_usado_mochila(),
		"mochila_max": _modulo_inventario.obtener_capacidad_mochila(),
		"unidades_mochila": _modulo_inventario.obtener_unidades_mochila(),
		"texto_mochila": _formatear_contenedor(_modulo_inventario.obtener_resumen_inventario("carga_viaje"), "Vacía"),
		"texto_almacen": _formatear_contenedor(_modulo_inventario.obtener_resumen_inventario("almacen_taller"), "Vacío"),
		"mostrar_boton_prueba": habilitar_boton_prueba_mochila,
	}


func _armar_datos_cama() -> Dictionary:
	var por_vencer: int = 0
	for p in DatosJuego.pedidos_activos:
		if int(p.get("dias_restantes", 0)) <= 1:
			por_vencer += 1
	return {
		"dia": DatosJuego.dia_actual,
		"fase_texto": DatosJuego.fase_pueblo,
		"energia_actual": float(DatosJuego.personaje["energia_actual"]),
		"energia_max": float(DatosJuego.personaje["energia_max"]),
		"vida": int(DatosJuego.personaje["vida"]),
		"vida_max": int(DatosJuego.personaje["vida_max"]),
		"pedidos_por_vencer": por_vencer,
	}


func _armar_datos_puerta_mina() -> Dictionary:
	var eval: Dictionary = _modulo_viaje.evaluar_viaje("mina_local", "directo")
	return {
		"nombre_destino": str(eval.get("nombre_destino", "Mina del Valle")),
		"nivel_recomendado": int(eval.get("nivel_recomendado", 1)),
		"nivel_jugador": int(eval.get("nivel_jugador", int(DatosJuego.personaje["nivel"]))),
		"dias_viaje": int(eval.get("dias_viaje", 0)),
		"modo_final": str(eval.get("modo_final", "directo")),
		"riesgoso": bool(eval.get("riesgoso", false)),
	}


# --- 3. ACCIONES REALES DESDE LOS PANELES ---
func _al_ejecutar_accion_panel(accion: String, datos: Dictionary) -> void:
	match accion:
		"cambiar_orden_postit":
			DatosJuego.establecer_orden_postit(str(datos.get("modo", "cantidad")))
			_refrescar_panel_abierto("Orden del post-it actualizado.", false)

		"cambiar_pestana_pausa":
			_pestana_pausa = str(datos.get("pestana", "pedidos"))
			_refrescar_panel_abierto()

		"aceptar_pedido":
			if _propuesta_actual.is_empty():
				_refrescar_panel_abierto("No hay cliente pendiente.", true)
				return
			var dias: int = int(datos.get("dias", 2))
			var id_ped: String = str(_propuesta_actual.get("id_pedido", ""))
			var nombre_item: String = str(_propuesta_actual.get("nombre_item", ""))
			if _modulo_pedidos.aceptar_pedido(_propuesta_actual, dias):
				_propuesta_actual = {}
				_refrescar_panel_abierto("Aceptado %s: %s (%dd)" % [id_ped, nombre_item, dias], false)
			else:
				_refrescar_panel_abierto("No se pudo aceptar el pedido.", true)

		"nuevo_cliente":
			_propuesta_actual = _modulo_pedidos.generar_pedido_cliente("civil")
			_refrescar_panel_abierto("Nuevo cliente en el mostrador.", false)

		"entregar_pedido":
			var id_ent: String = str(datos.get("id_pedido", ""))
			if _modulo_pedidos.entregar_pedido(id_ent):
				_refrescar_panel_abierto("¡Pedido %s entregado! Pago sumado al oro." % id_ent, false)
			else:
				_refrescar_panel_abierto("Falta el ítem en almacén para entregar.", true)

		"fabricar":
			var id_rec: String = str(datos.get("id_receta", ""))
			var res: Dictionary = _modulo_fabricacion.fabricar_directo(id_rec, 1)
			if bool(res.get("exito", false)):
				var msg_ok: String = "Fabricado 1x %s (%s) | -%.1f ene" % [
					_modulo_fabricacion.obtener_nombre_item(id_rec),
					str(res.get("calidad", "estandar")),
					float(res.get("costo_energia", 0.0)),
				]
				_hud.mostrar_aviso(msg_ok)
				_refrescar_panel_abierto(msg_ok, false)
			else:
				_refrescar_panel_abierto("No se fabricó: %s" % str(res.get("motivo", "error")), true)

		"depositar_mochila":
			var res_dep: Dictionary = _modulo_inventario.depositar_todo_en_almacen()
			if bool(res_dep.get("exito", false)):
				var msg_dep: String = "Depositado: %s" % _formatear_contenedor(res_dep.get("movidos", {}), "nada")
				_hud.mostrar_aviso(msg_dep)
				_refrescar_panel_abierto(msg_dep, false)
			else:
				_refrescar_panel_abierto("La mochila ya está vacía.", true)

		"prueba_cargar_mochila":
			var r1: Dictionary = _modulo_inventario.agregar_a_mochila("mineral_cobre", 6)
			var r2: Dictionary = _modulo_inventario.agregar_a_mochila("mineral_carbon", 4)
			var r3: Dictionary = _modulo_inventario.agregar_a_mochila("daga_cobre", 1)
			var sob_tot: int = int(r1["sobrante"]) + int(r2["sobrante"]) + int(r3["sobrante"])
			var msg_sim: String = "[Prueba] +%d Cob, +%d Car, +%d Dag | sobraron=%d" % [
				int(r1["agregado"]), int(r2["agregado"]), int(r3["agregado"]), sob_tot
			]
			_hud.mostrar_aviso(msg_sim)
			_refrescar_panel_abierto(msg_sim, sob_tot > 0)

		"avanzar_fase":
			var dia_antes: int = DatosJuego.dia_actual
			var nueva_fase: String = _modulo_tiempo.avanzar_fase_pueblo()
			if DatosJuego.dia_actual > dia_antes:
				_hud.cerrar_panel()
			else:
				_refrescar_panel_abierto("Bloque cambiado a: %s" % nueva_fase, false)

		"dormir_taller":
			var dia_previo: int = DatosJuego.dia_actual
			_modulo_tiempo.cerrar_dia(true)
			_hud.cerrar_panel()
			var msg_dia: String = "Día %d -> Día %d | E=%.0f/%.0f | Vencidos=%d" % [
				dia_previo, DatosJuego.dia_actual,
				float(DatosJuego.personaje["energia_actual"]), float(DatosJuego.personaje["energia_max"]),
				_vencidos_ultimo_cierre,
			]
			_hud.mostrar_aviso(msg_dia)


# --- 4. CÁLCULO Y ORDEN DEL POST-IT DE PEDIDOS ---
func _construir_resumen_postit() -> Dictionary:
	var modo: String = DatosJuego.preferencia_orden_postit
	var acumulador: Dictionary = {}
	var almacen: Dictionary = DatosJuego.inventario["almacen_taller"]

	for p in DatosJuego.pedidos_activos:
		var id_rec: String = str(p.get("id_receta", ""))
		var cant_p: int = maxi(1, int(p.get("cantidad", 1)))
		var dias_p: int = int(p.get("dias_restantes", 0))
		var dif_p: int = _calcular_dificultad_pedido(p)
		var base: Dictionary = _modulo_pedidos.obtener_materiales_base(id_rec, cant_p)

		for id_mat_raw in base.keys():
			var id_mat: String = str(id_mat_raw)
			var req_p: int = int(base[id_mat_raw])
			if not acumulador.has(id_mat):
				var info: Dictionary = DatosJuego.obtener_info_item(id_mat)
				acumulador[id_mat] = {
					"id_material": id_mat,
					"nombre": str(info["nombre"]),
					"icono_corto": str(info["icono_corto"]),
					"color_icono": str(info["color_icono"]),
					"total_requerido": 0,
					"en_almacen": int(almacen.get(id_mat, 0)),
					"faltante": 0,
					"max_dificultad": dif_p,
					"min_dias": dias_p,
				}
			var reg: Dictionary = acumulador[id_mat]
			reg["total_requerido"] = int(reg["total_requerido"]) + req_p
			reg["max_dificultad"] = maxi(int(reg["max_dificultad"]), dif_p)
			reg["min_dias"] = mini(int(reg["min_dias"]), dias_p)
			acumulador[id_mat] = reg

	var lista: Array[Dictionary] = []
	for id_raw in acumulador.keys():
		var reg: Dictionary = acumulador[id_raw]
		reg["faltante"] = maxi(0, int(reg["total_requerido"]) - int(reg["en_almacen"]))
		lista.append(reg)

	lista.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		match modo:
			"dificultad":
				if int(a["max_dificultad"]) != int(b["max_dificultad"]):
					return int(a["max_dificultad"]) > int(b["max_dificultad"])
				return int(a["faltante"]) > int(b["faltante"])
			"urgencia":
				if int(a["min_dias"]) != int(b["min_dias"]):
					return int(a["min_dias"]) < int(b["min_dias"])
				return int(a["faltante"]) > int(b["faltante"])
			_:
				if int(a["faltante"]) != int(b["faltante"]):
					return int(a["faltante"]) > int(b["faltante"])
				if int(a["total_requerido"]) != int(b["total_requerido"]):
					return int(a["total_requerido"]) > int(b["total_requerido"])
				return int(a["min_dias"]) < int(b["min_dias"])
	)

	return {
		"pedidos_count": DatosJuego.pedidos_activos.size(),
		"modo": modo,
		"modo_corto": str(MODOS_POSTIT_CORTO.get(modo, "C")),
		"materiales": lista,
	}


func _calcular_dificultad_pedido(pedido: Dictionary) -> int:
	var id_rec: String = str(pedido.get("id_receta", ""))
	if not DatosJuego.TABLA_RECETAS.has(id_rec):
		return 10
	var rec: Dictionary = DatosJuego.TABLA_RECETAS[id_rec]
	var tier: int = int(rec.get("tier_tecnologico", 1))
	var lectura: int = int(rec.get("lectura_enana_requerida", 0))
	var etapas: int = (rec.get("etapas_fabricacion", []) as Array).size()
	var cant_p: int = maxi(1, int(pedido.get("cantidad", 1)))
	var base: Dictionary = _modulo_pedidos.obtener_materiales_base(id_rec, cant_p)
	var piezas_total: int = 0
	var max_dureza: int = 1
	var max_nivel_zona: int = 1

	for id_mat_raw in base.keys():
		var id_mat: String = str(id_mat_raw)
		piezas_total += int(base[id_mat_raw])
		if DatosJuego.TABLA_MINERALES.has(id_mat):
			var info_m: Dictionary = DatosJuego.TABLA_MINERALES[id_mat]
			max_dureza = maxi(max_dureza, int(info_m.get("dureza", 1)))
			for id_u in info_m.get("ubicaciones", []):
				if DatosJuego.TABLA_UBICACIONES.has(id_u):
					max_nivel_zona = maxi(max_nivel_zona, int(DatosJuego.TABLA_UBICACIONES[id_u].get("nivel_recomendado", 1)))

	return tier * 10 + lectura * 5 + etapas * 3 + max_nivel_zona * 4 + max_dureza * 2 + piezas_total


func _etiqueta_dificultad(puntaje: int) -> String:
	if puntaje <= 25:
		return "Fácil"
	if puntaje <= 40:
		return "Media"
	return "Difícil"


# --- 5. ACTUALIZACIÓN DEL HUD Y SEÑALES ---
func _actualizar_hud() -> void:
	var ubic_corta: String = "Taller" if DatosJuego.ubicacion_actual == "taller" else "Mina"
	_hud.actualizar_resumen({
		"pico_nivel": int(DatosJuego.herramientas.get("pico_nivel", 1)),
		"martillo_nivel": int(DatosJuego.herramientas.get("martillo_nivel", 1)),
		"yunque_nivel": int(DatosJuego.herramientas.get("yunque_nivel", 1)),
		"mochila_usada": _modulo_inventario.obtener_usado_mochila(),
		"mochila_max": _modulo_inventario.obtener_capacidad_mochila(),
		"ubicacion_corta": ubic_corta,
		"dia": DatosJuego.dia_actual,
		"fase_corta": str(FASES_CORTAS.get(DatosJuego.fase_pueblo, "MAÑANA")),
		"oro": int(DatosJuego.personaje.get("oro", 0)),
		"energia_actual": float(DatosJuego.personaje.get("energia_actual", 0.0)),
		"energia_max": float(DatosJuego.personaje.get("energia_max", 40.0)),
		"vida": int(DatosJuego.personaje.get("vida", 100)),
		"vida_max": int(DatosJuego.personaje.get("vida_max", 100)),
		"ranuras": _modulo_inventario.obtener_ranuras_mochila(),
		"postit": _construir_resumen_postit(),
	})


func _al_actualizar_datos(_seccion: String) -> void:
	_actualizar_hud()


func _al_cambiar_fase(_nueva_fase: String) -> void:
	_actualizar_hud()


func _al_terminar_dia(dia_anterior: int, nuevo_dia: int) -> void:
	var vencidos: Array[Dictionary] = _modulo_pedidos.revisar_vencimientos()
	_vencidos_ultimo_cierre = vencidos.size()
	_actualizar_hud()
	print("[Descanso] Día %d -> Día %d | Vencidos=%d" % [dia_anterior, nuevo_dia, _vencidos_ultimo_cierre])


func _al_pedido_aceptado(pedido: Dictionary) -> void:
	print("[Pedidos] Aceptado %s (%dx %s)" % [str(pedido.get("id_pedido", "")), int(pedido.get("cantidad", 1)), str(pedido.get("nombre_item", ""))])


func _al_pedido_entregado(pedido: Dictionary, paga_final: int) -> void:
	_hud.mostrar_aviso("Entregado %s (+%d oro)" % [str(pedido.get("id_pedido", "")), paga_final])


func _al_pedido_vencido(pedido: Dictionary) -> void:
	print("[Pedidos] Vencido %s (%s)" % [str(pedido.get("id_pedido", "")), str(pedido.get("nombre_item", ""))])


func _formatear_contenedor(contenedor: Dictionary, texto_vacio: String) -> String:
	if contenedor.is_empty():
		return texto_vacio
	var partes: PackedStringArray = PackedStringArray()
	for id_raw in contenedor.keys():
		var id_item: String = str(id_raw)
		partes.append("%s: %d" % [_modulo_inventario.obtener_nombre_item(id_item), int(contenedor[id_raw])])
	return ", ".join(partes)
