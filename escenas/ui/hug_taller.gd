# Ruta: res://escenas/ui/hud_taller.gd
# Versión: v0.2.0 | Fecha: 2026-12-30
# Presentación pura del taller (640x360):
# - Lateral izq: botón Menú Pausa + herramientas verticales + ranuras reales 12->36 + Pad ON/OFF.
# - Superior der: tira horizontal Día/Fase/Oro/Ubicación creciendo de derecha a izquierda.
# - Lateral der: marco minimapa reservado + tubos verticales Energía/Vida (Opción A).
# - Inferior der: Post-it de pergamino con materiales faltantes (ordenable desde Menú Pausa).
# - Modales: PanelAccion (5 estaciones) y PanelPausa (Pedidos detallados + Mochila completa).
extends CanvasLayer

signal panel_cerrado()
signal accion_panel_solicitada(accion: String, datos: Dictionary)
signal direccion_tactil_cambiada(dir: Vector2)
signal interaccion_tactil_solicitada()
signal controles_tactiles_cambiados(activos: bool)
signal menu_pausa_solicitado(pestana: String)

const VERSION_HUD: String = "0.2.0"

@export var mostrar_controles_tactiles: bool = true:
	set(valor):
		mostrar_controles_tactiles = valor
		_actualizar_visibilidad_tactiles()

@export var mostrar_boton_toggle_tactil: bool = true:
	set(valor):
		mostrar_boton_toggle_tactil = valor
		if _btn_toggle_pad != null:
			_btn_toggle_pad.visible = valor

@export var mostrar_marco_minimapa: bool = true:
	set(valor):
		mostrar_marco_minimapa = valor
		if _panel_minimapa != null:
			_panel_minimapa.visible = valor

# --- NODOS INTERNOS ---
var _raiz: Control

# Top-left & bottom-left
var _btn_pausa: Button
var _btn_toggle_pad: Button

# Sidebar izquierdo (herramientas + ranuras)
var _lbl_tool_pico: Label
var _lbl_tool_mart: Label
var _lbl_tool_yunq: Label
var _lbl_mochila: Label
var _grid_ranuras: GridContainer

# Superior derecho (crece de derecha a izquierda)
var _lbl_tira_sup: Label

# Lateral derecho (minimapa reservado + tubos verticales)
var _panel_minimapa: PanelContainer
var _tubo_energia_fill: ColorRect
var _lbl_energia_val: Label
var _tubo_vida_fill: ColorRect
var _lbl_vida_val: Label

# Inferior derecho (post-it de pergamino)
var _panel_postit: PanelContainer
var _vbox_postit: VBoxContainer

# Aviso inferior
var _lbl_aviso: Label

# Controles táctiles
var _capa_tactil: Control
var _teclas_tactiles: Dictionary = { "W": false, "A": false, "S": false, "D": false }

# Modal compartido (estaciones + menú pausa)
var _fondo_modal: ColorRect
var _panel_modal: PanelContainer
var _lbl_titulo_modal: Label
var _lbl_mensaje_modal: Label
var _contenido_modal: VBoxContainer
var _modal_abierto: bool = false


func _ready() -> void:
	# Ocultar el Label antiguo de taller.tscn si existe para evitar texto duplicado
	var aviso_viejo: Node = get_node_or_null("AvisoInteraccion")
	if aviso_viejo is CanvasItem:
		(aviso_viejo as CanvasItem).visible = false

	_construir_interfaz()
	_actualizar_visibilidad_tactiles()


# --- 1. CONSTRUCCIÓN DE LA INTERFAZ (640x360) ---
func _construir_interfaz() -> void:
	_raiz = Control.new()
	_raiz.name = "RaizHUD"
	_raiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_raiz)

	_construir_esquina_sup_izq()
	_construir_lateral_izq()
	_construir_tira_sup_der()
	_construir_lateral_der()
	_construir_postit_pergamino()
	_construir_aviso_inferior()
	_construir_controles_tactiles()
	_construir_modal()


func _construir_esquina_sup_izq() -> void:
	_btn_pausa = Button.new()
	_btn_pausa.text = "≡ Menú"
	_btn_pausa.position = Vector2(4, 2)
	_btn_pausa.size = Vector2(56, 20)
	_btn_pausa.focus_mode = Control.FOCUS_NONE
	_btn_pausa.add_theme_font_size_override("font_size", 8)
	_btn_pausa.add_theme_stylebox_override("normal", _estilo_caja(Color("#252a33"), Color("#6b7280"), 1, 2, 2, 1))
	_btn_pausa.add_theme_stylebox_override("hover", _estilo_caja(Color("#343b48"), Color("#c9983e"), 1, 2, 2, 1))
	_btn_pausa.add_theme_stylebox_override("pressed", _estilo_caja(Color("#1b1f26"), Color("#f2c14e"), 1, 2, 2, 1))
	_btn_pausa.pressed.connect(func() -> void: menu_pausa_solicitado.emit("pedidos"))
	_raiz.add_child(_btn_pausa)

	_btn_toggle_pad = Button.new()
	_btn_toggle_pad.position = Vector2(4, 336)
	_btn_toggle_pad.size = Vector2(56, 20)
	_btn_toggle_pad.focus_mode = Control.FOCUS_NONE
	_btn_toggle_pad.visible = mostrar_boton_toggle_tactil
	_btn_toggle_pad.add_theme_font_size_override("font_size", 8)
	_btn_toggle_pad.add_theme_stylebox_override("normal", _estilo_caja(Color("#222730"), Color("#565e6b"), 1, 2, 2, 1))
	_btn_toggle_pad.add_theme_stylebox_override("hover", _estilo_caja(Color("#2f3642"), Color("#9aa3b2"), 1, 2, 2, 1))
	_btn_toggle_pad.pressed.connect(func() -> void:
		mostrar_controles_tactiles = not mostrar_controles_tactiles
		controles_tactiles_cambiados.emit(mostrar_controles_tactiles)
	)
	_raiz.add_child(_btn_toggle_pad)


func _construir_lateral_izq() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(4, 26)
	panel.size = Vector2(56, 304)
	panel.add_theme_stylebox_override("panel", _estilo_caja(Color("#1b1f26ee"), Color("#4b5362"), 1, 2, 3, 4))
	_raiz.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	panel.add_child(vbox)

	# 3 herramientas en columna vertical
	_lbl_tool_pico = _crear_fila_herramienta(vbox, "P", Color("#d99a4e"))
	_lbl_tool_mart = _crear_fila_herramienta(vbox, "M", Color("#c25a4d"))
	_lbl_tool_yunq = _crear_fila_herramienta(vbox, "Y", Color("#6a9ec4"))

	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 2)
	vbox.add_child(sep)

	_lbl_mochila = Label.new()
	_lbl_mochila.text = "Moch 0/12"
	_lbl_mochila.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_mochila.add_theme_font_size_override("font_size", 8)
	_lbl_mochila.add_theme_color_override("font_color", Color("#d8dde6"))
	vbox.add_child(_lbl_mochila)

	# Scroll vertical listo para crecer de 12 -> 36 ranuras sin desbordar la franja
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(48, 204)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(scroll)

	_grid_ranuras = GridContainer.new()
	_grid_ranuras.columns = 2
	_grid_ranuras.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_ranuras.add_theme_constant_override("h_separation", 4)
	_grid_ranuras.add_theme_constant_override("v_separation", 3)
	scroll.add_child(_grid_ranuras)


func _crear_fila_herramienta(padre: Node, letra: String, color_badge: Color) -> Label:
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 4)
	padre.add_child(fila)

	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(14, 14)
	badge.add_theme_stylebox_override("panel", _estilo_caja(color_badge, Color("#111318"), 1, 1, 0, 0))
	fila.add_child(badge)

	var lbl_letra := Label.new()
	lbl_letra.text = letra
	lbl_letra.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_letra.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_letra.add_theme_font_size_override("font_size", 8)
	lbl_letra.add_theme_color_override("font_color", Color("#111318"))
	badge.add_child(lbl_letra)

	var lbl_nv := Label.new()
	lbl_nv.text = "Nv.1"
	lbl_nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_nv.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_nv.add_theme_font_size_override("font_size", 8)
	lbl_nv.add_theme_color_override("font_color", Color("#e5e9f0"))
	fila.add_child(lbl_nv)
	return lbl_nv


func _construir_tira_sup_der() -> void:
	# Anclada arriba a la derecha: nace y se estira hacia la izquierda
	var tira := PanelContainer.new()
	tira.anchor_left = 1.0
	tira.anchor_right = 1.0
	tira.anchor_top = 0.0
	tira.anchor_bottom = 0.0
	tira.offset_right = -4
	tira.offset_top = 2
	tira.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tira.add_theme_stylebox_override("panel", _estilo_caja(Color("#1b1f26ee"), Color("#6b7280"), 1, 2, 6, 2))
	_raiz.add_child(tira)

	_lbl_tira_sup = Label.new()
	_lbl_tira_sup.text = "DÍA 1 · MAÑANA | 50g | Taller"
	_lbl_tira_sup.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lbl_tira_sup.add_theme_font_size_override("font_size", 9)
	_lbl_tira_sup.add_theme_color_override("font_color", Color("#f2d08b"))
	tira.add_child(_lbl_tira_sup)


func _construir_lateral_der() -> void:
	# Hueco reservado para el minimapa (se enciende al entrar a Mina del Valle)
	_panel_minimapa = PanelContainer.new()
	_panel_minimapa.anchor_left = 1.0
	_panel_minimapa.anchor_right = 1.0
	_panel_minimapa.offset_left = -60
	_panel_minimapa.offset_right = -4
	_panel_minimapa.offset_top = 26
	_panel_minimapa.offset_bottom = 72
	_panel_minimapa.visible = mostrar_marco_minimapa
	_panel_minimapa.add_theme_stylebox_override("panel", _estilo_caja(Color("#14181dcc"), Color("#3e4652"), 1, 2, 2, 2))
	_raiz.add_child(_panel_minimapa)

	var lbl_mapa := Label.new()
	lbl_mapa.text = "MAPA\n(pronto)"
	lbl_mapa.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_mapa.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_mapa.add_theme_font_size_override("font_size", 7)
	lbl_mapa.add_theme_color_override("font_color", Color("#6a7280"))
	_panel_minimapa.add_child(lbl_mapa)

	# Opción A: módulo de tubos verticales lado a lado (Energía + Vida + futuras columnas)
	var panel_barras := PanelContainer.new()
	panel_barras.anchor_left = 1.0
	panel_barras.anchor_right = 1.0
	panel_barras.offset_left = -60
	panel_barras.offset_right = -4
	panel_barras.offset_top = 78
	panel_barras.offset_bottom = 236
	panel_barras.add_theme_stylebox_override("panel", _estilo_caja(Color("#1b1f26ee"), Color("#4b5362"), 1, 2, 4, 4))
	_raiz.add_child(panel_barras)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)
	panel_barras.add_child(hbox)

	var col_e: Dictionary = _crear_tubo_vertical(hbox, "E", Color("#e8a838"))
	_tubo_energia_fill = col_e["fill"]
	_lbl_energia_val = col_e["valor"]

	var col_v: Dictionary = _crear_tubo_vertical(hbox, "V", Color("#d94848"))
	_tubo_vida_fill = col_v["fill"]
	_lbl_vida_val = col_v["valor"]


func _crear_tubo_vertical(padre: Node, titulo: String, color_relleno: Color) -> Dictionary:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	padre.add_child(col)

	var lbl_t := Label.new()
	lbl_t.text = titulo
	lbl_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_t.add_theme_font_size_override("font_size", 8)
	lbl_t.add_theme_color_override("font_color", color_relleno.lightened(0.25))
	col.add_child(lbl_t)

	var tubo := Panel.new()
	tubo.custom_minimum_size = Vector2(18, 118)
	tubo.add_theme_stylebox_override("panel", _estilo_caja(Color("#11151a"), Color("#6b7280"), 1, 2, 0, 0))
	col.add_child(tubo)

	var interior := Control.new()
	interior.anchor_left = 0.0
	interior.anchor_right = 1.0
	interior.anchor_top = 0.0
	interior.anchor_bottom = 1.0
	interior.offset_left = 2
	interior.offset_right = -2
	interior.offset_top = 2
	interior.offset_bottom = -2
	interior.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tubo.add_child(interior)

	var fill := ColorRect.new()
	fill.color = color_relleno
	fill.anchor_left = 0.0
	fill.anchor_right = 1.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interior.add_child(fill)

	# Brillo vertical pixel-art de vidrio
	var brillo := ColorRect.new()
	brillo.color = Color(1.0, 1.0, 1.0, 0.18)
	brillo.position = Vector2(2, 1)
	brillo.size = Vector2(2, 112)
	brillo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interior.add_child(brillo)

	var lbl_val := Label.new()
	lbl_val.text = "0"
	lbl_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_val.add_theme_font_size_override("font_size", 8)
	lbl_val.add_theme_color_override("font_color", Color("#e5e9f0"))
	col.add_child(lbl_val)

	return { "fill": fill, "valor": lbl_val }


func _construir_postit_pergamino() -> void:
	# Anclado en esquina inferior derecha encima de y:340 (deja libre AvisoInteraccion)
	_panel_postit = PanelContainer.new()
	_panel_postit.anchor_left = 1.0
	_panel_postit.anchor_right = 1.0
	_panel_postit.anchor_top = 1.0
	_panel_postit.anchor_bottom = 1.0
	_panel_postit.offset_right = -4
	_panel_postit.offset_bottom = -20
	_panel_postit.custom_minimum_size = Vector2(56, 30)
	_panel_postit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel_postit.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel_postit.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel_postit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_panel_postit.add_theme_stylebox_override("panel", _estilo_caja(Color("#ebdcb4"), Color("#8c6d46"), 2, 2, 4, 3))
	_panel_postit.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			menu_pausa_solicitado.emit("pedidos")
	)
	_raiz.add_child(_panel_postit)

	_vbox_postit = VBoxContainer.new()
	_vbox_postit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox_postit.add_theme_constant_override("separation", 2)
	_panel_postit.add_child(_vbox_postit)


func _construir_aviso_inferior() -> void:
	_lbl_aviso = Label.new()
	_lbl_aviso.position = Vector2(64, 341)
	_lbl_aviso.size = Vector2(512, 18)
	_lbl_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_aviso.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_aviso.add_theme_font_size_override("font_size", 10)
	_lbl_aviso.add_theme_color_override("font_color", Color("#f2f4f8"))
	_lbl_aviso.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(_lbl_aviso)


func _construir_controles_tactiles() -> void:
	_capa_tactil = Control.new()
	_capa_tactil.name = "ControlesTactiles"
	_capa_tactil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_capa_tactil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(_capa_tactil)

	_crear_boton_direccion("W", Vector2(98, 246), Vector2(28, 26))
	_crear_boton_direccion("A", Vector2(70, 274), Vector2(28, 26))
	_crear_boton_direccion("S", Vector2(98, 274), Vector2(28, 26))
	_crear_boton_direccion("D", Vector2(126, 274), Vector2(28, 26))

	var btn_usar := Button.new()
	btn_usar.text = "E Usar"
	btn_usar.position = Vector2(496, 270)
	btn_usar.size = Vector2(64, 34)
	btn_usar.focus_mode = Control.FOCUS_NONE
	btn_usar.add_theme_font_size_override("font_size", 10)
	btn_usar.add_theme_stylebox_override("normal", _estilo_caja(Color("#2a4a3fcc"), Color("#5ea389"), 1, 3, 2, 2))
	btn_usar.add_theme_stylebox_override("pressed", _estilo_caja(Color("#3a6959ee"), Color("#9ee0c7"), 1, 3, 2, 2))
	btn_usar.pressed.connect(func() -> void: interaccion_tactil_solicitada.emit())
	_capa_tactil.add_child(btn_usar)


func _crear_boton_direccion(tecla: String, pos: Vector2, tam: Vector2) -> void:
	var btn := Button.new()
	btn.text = tecla
	btn.position = pos
	btn.size = tam
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 10)
	btn.add_theme_stylebox_override("normal", _estilo_caja(Color("#1f2530b8"), Color("#6c788a"), 1, 3, 0, 0))
	btn.add_theme_stylebox_override("pressed", _estilo_caja(Color("#3c485ce0"), Color("#d8e0ed"), 1, 3, 0, 0))
	btn.button_down.connect(func() -> void:
		_teclas_tactiles[tecla] = true
		_emitir_direccion_tactil()
	)
	btn.button_up.connect(func() -> void:
		_teclas_tactiles[tecla] = false
		_emitir_direccion_tactil()
	)
	_capa_tactil.add_child(btn)


func _construir_modal() -> void:
	_fondo_modal = ColorRect.new()
	_fondo_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fondo_modal.color = Color(0.0, 0.0, 0.0, 0.55)
	_fondo_modal.visible = false
	_raiz.add_child(_fondo_modal)

	_panel_modal = PanelContainer.new()
	_panel_modal.position = Vector2(88, 34)
	_panel_modal.size = Vector2(464, 290)
	_panel_modal.add_theme_stylebox_override("panel", _estilo_caja(Color("#1f242c"), Color("#b8914f"), 2, 4, 8, 8))
	_fondo_modal.add_child(_panel_modal)

	var raiz_modal := VBoxContainer.new()
	raiz_modal.add_theme_constant_override("separation", 5)
	_panel_modal.add_child(raiz_modal)

	var cabecera := HBoxContainer.new()
	raiz_modal.add_child(cabecera)

	_lbl_titulo_modal = Label.new()
	_lbl_titulo_modal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_titulo_modal.add_theme_font_size_override("font_size", 12)
	_lbl_titulo_modal.add_theme_color_override("font_color", Color("#f2cf8d"))
	cabecera.add_child(_lbl_titulo_modal)

	var btn_cerrar := Button.new()
	btn_cerrar.text = "X"
	btn_cerrar.custom_minimum_size = Vector2(24, 20)
	btn_cerrar.focus_mode = Control.FOCUS_NONE
	btn_cerrar.add_theme_font_size_override("font_size", 10)
	btn_cerrar.pressed.connect(cerrar_panel)
	cabecera.add_child(btn_cerrar)

	_lbl_mensaje_modal = Label.new()
	_lbl_mensaje_modal.visible = false
	_lbl_mensaje_modal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_mensaje_modal.add_theme_font_size_override("font_size", 9)
	raiz_modal.add_child(_lbl_mensaje_modal)

	var sep := HSeparator.new()
	raiz_modal.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	raiz_modal.add_child(scroll)

	_contenido_modal = VBoxContainer.new()
	_contenido_modal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contenido_modal.add_theme_constant_override("separation", 5)
	scroll.add_child(_contenido_modal)


# --- 2. ACTUALIZACIÓN DEL HUD EN VIVO ---
func actualizar_resumen(datos: Dictionary) -> void:
	_lbl_tool_pico.text = "Nv.%d" % int(datos.get("pico_nivel", 1))
	_lbl_tool_mart.text = "Nv.%d" % int(datos.get("martillo_nivel", 1))
	_lbl_tool_yunq.text = "Nv.%d" % int(datos.get("yunque_nivel", 1))

	var moch_usada: int = int(datos.get("mochila_usada", 0))
	var moch_max: int = maxi(1, int(datos.get("mochila_max", 12)))
	_lbl_mochila.text = "Moch %d/%d" % [moch_usada, moch_max]
	if moch_usada >= moch_max:
		_lbl_mochila.add_theme_color_override("font_color", Color("#ef6b6b"))
	elif float(moch_usada) / float(moch_max) >= 0.8:
		_lbl_mochila.add_theme_color_override("font_color", Color("#f2c14e"))
	else:
		_lbl_mochila.add_theme_color_override("font_color", Color("#d8dde6"))

	_lbl_tira_sup.text = "DÍA %d · %s | %dg | %s" % [
		int(datos.get("dia", 1)),
		str(datos.get("fase_corta", "MAÑANA")),
		int(datos.get("oro", 0)),
		str(datos.get("ubicacion_corta", "Taller")),
	]

	var ene_act: float = float(datos.get("energia_actual", 0.0))
	var ene_max: float = maxf(1.0, float(datos.get("energia_max", 40.0)))
	_set_tubo(_tubo_energia_fill, _lbl_energia_val, ene_act, ene_max)

	var vid_act: float = float(datos.get("vida", 100))
	var vid_max: float = maxf(1.0, float(datos.get("vida_max", 100)))
	_set_tubo(_tubo_vida_fill, _lbl_vida_val, vid_act, vid_max)

	var ranuras_raw: Array = datos.get("ranuras", [])
	_dibujar_ranuras(ranuras_raw)

	var postit: Dictionary = datos.get("postit", {})
	_dibujar_postit(postit)


func _set_tubo(fill: ColorRect, lbl: Label, actual: float, maximo: float) -> void:
	var ratio: float = clampf(actual / maximo, 0.0, 1.0)
	fill.anchor_top = 1.0 - ratio
	lbl.text = "%d" % int(round(actual))


func _dibujar_ranuras(ranuras: Array) -> void:
	_limpiar_hijos(_grid_ranuras)
	for i in range(ranuras.size()):
		var slot: Dictionary = ranuras[i] if ranuras[i] is Dictionary else {}
		var esta_vacia: bool = slot.is_empty()
		var bg: Color = Color("#12161c")
		var borde: Color = Color("#3a4250")

		if not esta_vacia:
			var cant: int = int(slot.get("cantidad", 0))
			var smax: int = maxi(1, int(slot.get("stack_max", 1)))
			bg = Color(str(slot.get("color_icono", "#6c7a89"))).darkened(0.45)
			borde = Color("#f2c14e") if cant >= smax else Color(str(slot.get("color_icono", "#9aa5b5")))

		var celda := Panel.new()
		celda.custom_minimum_size = Vector2(22, 22)
		celda.mouse_filter = Control.MOUSE_FILTER_STOP
		celda.add_theme_stylebox_override("panel", _estilo_caja(bg, borde, 1, 2, 0, 0))
		celda.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				menu_pausa_solicitado.emit("mochila")
		)
		_grid_ranuras.add_child(celda)

		if not esta_vacia:
			var lbl_ico := Label.new()
			lbl_ico.text = str(slot.get("icono_corto", "?"))
			lbl_ico.position = Vector2(2, 0)
			lbl_ico.size = Vector2(12, 12)
			lbl_ico.add_theme_font_size_override("font_size", 8)
			lbl_ico.add_theme_color_override("font_color", Color("#f8fafc"))
			lbl_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
			celda.add_child(lbl_ico)

			var lbl_cant := Label.new()
			lbl_cant.text = str(int(slot.get("cantidad", 0)))
			lbl_cant.position = Vector2(0, 10)
			lbl_cant.size = Vector2(20, 11)
			lbl_cant.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			lbl_cant.add_theme_font_size_override("font_size", 8)
			lbl_cant.add_theme_color_override("font_color", Color("#fff1bf"))
			lbl_cant.mouse_filter = Control.MOUSE_FILTER_IGNORE
			celda.add_child(lbl_cant)


func _dibujar_postit(postit: Dictionary) -> void:
	_limpiar_hijos(_vbox_postit)
	var count_ped: int = int(postit.get("pedidos_count", 0))
	var modo_letra: String = str(postit.get("modo_corto", "C"))
	var mats: Array = postit.get("materiales", [])

	var cabecera := Label.new()
	cabecera.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cabecera.add_theme_font_size_override("font_size", 7)
	cabecera.add_theme_color_override("font_color", Color("#5c3f21"))
	cabecera.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if count_ped <= 0:
		cabecera.text = "PED (0)"
		_vbox_postit.add_child(cabecera)
		var vacio := Label.new()
		vacio.text = "libre"
		vacio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vacio.add_theme_font_size_override("font_size", 7)
		vacio.add_theme_color_override("font_color", Color("#806544"))
		vacio.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vbox_postit.add_child(vacio)
		return

	cabecera.text = "PED·%s↓" % modo_letra
	_vbox_postit.add_child(cabecera)

	var max_visibles: int = 4
	var visibles: int = mini(mats.size(), max_visibles)
	for i in range(visibles):
		var m: Dictionary = mats[i]
		var faltante: int = int(m.get("faltante", 0))
		var fila := HBoxContainer.new()
		fila.alignment = BoxContainer.ALIGNMENT_CENTER
		fila.add_theme_constant_override("separation", 3)
		fila.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vbox_postit.add_child(fila)

		var ico := PanelContainer.new()
		ico.custom_minimum_size = Vector2(11, 11)
		ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ico.add_theme_stylebox_override("panel", _estilo_caja(Color(str(m.get("color_icono", "#777"))), Color("#3a2a18"), 1, 1, 0, 0))
		fila.add_child(ico)

		var lbl_g := Label.new()
		lbl_g.text = str(m.get("icono_corto", "?"))
		lbl_g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl_g.add_theme_font_size_override("font_size", 7)
		lbl_g.add_theme_color_override("font_color", Color("#ffffff"))
		lbl_g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ico.add_child(lbl_g)

		var lbl_q := Label.new()
		lbl_q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_q.add_theme_font_size_override("font_size", 8)
		if faltante > 0:
			lbl_q.text = "x%d" % faltante
			lbl_q.add_theme_color_override("font_color", Color("#2e1e0f"))
		else:
			lbl_q.text = "OK"
			lbl_q.add_theme_color_override("font_color", Color("#2b6b3b"))
		fila.add_child(lbl_q)

	if mats.size() > max_visibles:
		var lbl_mas := Label.new()
		lbl_mas.text = "+%d más" % (mats.size() - max_visibles)
		lbl_mas.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_mas.add_theme_font_size_override("font_size", 7)
		lbl_mas.add_theme_color_override("font_color", Color("#704e2a"))
		lbl_mas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vbox_postit.add_child(lbl_mas)


func mostrar_aviso(texto: String) -> void:
	_lbl_aviso.text = texto


func cerrar_panel() -> void:
	if not _modal_abierto:
		return
	_modal_abierto = false
	_fondo_modal.visible = false
	_actualizar_visibilidad_tactiles()
	panel_cerrado.emit()


# --- 3. MENÚ PAUSA / PEDIDOS (DETALLE + ORDEN DEL POST-IT + MOCHILA) ---
func mostrar_panel_pausa(datos: Dictionary, mensaje: String = "", es_error: bool = false) -> void:
	var pestana: String = str(datos.get("pestana", "pedidos"))
	_abrir_modal("PAUSA / PEDIDOS", mensaje, es_error)

	# Pestañas
	var barra_tabs := HBoxContainer.new()
	barra_tabs.add_theme_constant_override("separation", 6)
	_contenido_modal.add_child(barra_tabs)

	_agregar_boton_tab(barra_tabs, "Pedidos (%d)" % int(datos.get("pedidos_count", 0)), pestana == "pedidos", "pedidos")
	_agregar_boton_tab(barra_tabs, "Mochila (%d/%d)" % [int(datos.get("mochila_usada", 0)), int(datos.get("mochila_max", 12))], pestana == "mochila", "mochila")

	if pestana == "mochila":
		_dibujar_tab_mochila(datos)
	else:
		_dibujar_tab_pedidos(datos)

	var fila_pie := HBoxContainer.new()
	fila_pie.add_theme_constant_override("separation", 8)
	_contenido_modal.add_child(fila_pie)

	var btn_cont := _crear_boton_compacto("Continuar (Esc)", func() -> void: cerrar_panel())
	fila_pie.add_child(btn_cont)

	var lbl_save := Label.new()
	lbl_save.text = "Guardado: próximamente"
	lbl_save.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_save.add_theme_font_size_override("font_size", 8)
	lbl_save.add_theme_color_override("font_color", Color("#7f8999"))
	fila_pie.add_child(lbl_save)


func _dibujar_tab_pedidos(datos: Dictionary) -> void:
	var orden_actual: String = str(datos.get("orden_postit", "cantidad"))

	_agregar_subtitulo("Orden del Post-it en pantalla:")
	var fila_orden := HBoxContainer.new()
	fila_orden.add_theme_constant_override("separation", 4)
	_contenido_modal.add_child(fila_orden)

	for opt in [
		{ "id": "cantidad", "txt": "Más piezas ↓" },
		{ "id": "dificultad", "txt": "Más difíciles ↓" },
		{ "id": "urgencia", "txt": "Más urgentes ↓" },
	]:
		var btn_o := Button.new()
		btn_o.text = str(opt["txt"])
		btn_o.focus_mode = Control.FOCUS_NONE
		btn_o.add_theme_font_size_override("font_size", 8)
		var activo: bool = str(opt["id"]) == orden_actual
		btn_o.add_theme_stylebox_override(
			"normal",
			_estilo_caja(Color("#7c5c26") if activo else Color("#28303b"), Color("#f2cf8d") if activo else Color("#525c6b"), 1, 2, 6, 3)
		)
		var modo_id: String = str(opt["id"])
		btn_o.pressed.connect(func() -> void: accion_panel_solicitada.emit("cambiar_orden_postit", { "modo": modo_id }))
		fila_orden.add_child(btn_o)

	var preview_txt: String = str(datos.get("preview_postit", "Sin materiales pendientes"))
	_agregar_texto("Vista post-it: %s" % preview_txt, Color("#e8d8b0"))

	_agregar_subtitulo("Pedidos activos en detalle:")
	var pedidos: Array = datos.get("pedidos_detalle", [])
	if pedidos.is_empty():
		_agregar_texto("No tienes pedidos activos. Ve al Mostrador para aceptar encargos.", Color("#9aa3b2"))
		return

	for p_raw in pedidos:
		var p: Dictionary = p_raw
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _estilo_caja(Color("#272d38"), Color("#4b5566"), 1, 3, 6, 4))
		_contenido_modal.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)

		var top := HBoxContainer.new()
		cv.add_child(top)

		var lbl_head := Label.new()
		lbl_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dias_r: int = int(p.get("dias_restantes", 0))
		lbl_head.text = "%s · %dx %s | %s | %dd · %dg" % [
			str(p.get("id_pedido", "")),
			int(p.get("cantidad", 1)),
			str(p.get("nombre_item", "")),
			str(p.get("dificultad_texto", "Media")),
			dias_r,
			int(p.get("paga_oro", 0)),
		]
		lbl_head.add_theme_font_size_override("font_size", 9)
		lbl_head.add_theme_color_override("font_color", Color("#f2a354") if dias_r <= 1 else Color("#e6edf5"))
		top.add_child(lbl_head)

		var btn_ent := Button.new()
		btn_ent.text = "Entregar"
		btn_ent.focus_mode = Control.FOCUS_NONE
		btn_ent.disabled = not bool(p.get("puede_entregar", false))
		btn_ent.add_theme_font_size_override("font_size", 8)
		var id_p: String = str(p.get("id_pedido", ""))
		btn_ent.pressed.connect(func() -> void: accion_panel_solicitada.emit("entregar_pedido", { "id_pedido": id_p }))
		top.add_child(btn_ent)

		var lbl_cli := Label.new()
		lbl_cli.text = "Cliente: %s | Materiales: %s" % [
			str(p.get("cliente", "")),
			str(p.get("materiales_texto", "-")),
		]
		lbl_cli.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl_cli.add_theme_font_size_override("font_size", 8)
		lbl_cli.add_theme_color_override("font_color", Color("#aeb8c7"))
		cv.add_child(lbl_cli)


func _dibujar_tab_mochila(datos: Dictionary) -> void:
	var fuentes: Dictionary = datos.get("fuentes_capacidad", {})
	_agregar_texto("Capacidad actual: %d/%d ranuras (tope futuro: %d)" % [
		int(datos.get("mochila_usada", 0)),
		int(datos.get("mochila_max", 12)),
		int(datos.get("tope_ranuras", 36)),
	], Color("#f2cf8d"))
	_agregar_texto("Fuentes -> Mochila: %d | Carreta: %d | Dron 1: %d | Dron 2: %d" % [
		int(fuentes.get("mochila", 12)),
		int(fuentes.get("carreta", 0)),
		int(fuentes.get("dron_1", 0)),
		int(fuentes.get("dron_2", 0)),
	], Color("#aeb8c7"))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_contenido_modal.add_child(grid)

	var ranuras: Array = datos.get("ranuras", [])
	for i in range(ranuras.size()):
		var slot: Dictionary = ranuras[i] if ranuras[i] is Dictionary else {}
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(138, 28)
		var bg: Color = Color("#181c23") if slot.is_empty() else Color(str(slot.get("color_icono", "#556"))).darkened(0.55)
		card.add_theme_stylebox_override("panel", _estilo_caja(bg, Color("#495366"), 1, 2, 4, 2))
		grid.add_child(card)

		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 8)
		if slot.is_empty():
			lbl.text = "#%d  Vacía" % (i + 1)
			lbl.add_theme_color_override("font_color", Color("#6a7382"))
		else:
			lbl.text = "#%d [%s] %s (%d/%d)" % [
				i + 1,
				str(slot.get("icono_corto", "?")),
				str(slot.get("nombre", "")).left(12),
				int(slot.get("cantidad", 0)),
				int(slot.get("stack_max", 1)),
			]
			lbl.add_theme_color_override("font_color", Color("#f2f5f9"))
		card.add_child(lbl)


func _agregar_boton_tab(padre: Node, texto: String, activo: bool, pestana: String) -> void:
	var btn := Button.new()
	btn.text = texto
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 9)
	btn.add_theme_stylebox_override(
		"normal",
		_estilo_caja(Color("#3a4456") if activo else Color("#20252e"), Color("#f2cf8d") if activo else Color("#4a5363"), 1, 2, 8, 3)
	)
	btn.pressed.connect(func() -> void: accion_panel_solicitada.emit("cambiar_pestana_pausa", { "pestana": pestana }))
	padre.add_child(btn)


# --- 4. PANELES DE LAS 5 ESTACIONES ---
func mostrar_panel_mostrador(datos: Dictionary, mensaje: String = "", es_error: bool = false) -> void:
	_abrir_modal("MOSTRADOR — CLIENTES Y PEDIDOS", mensaje, es_error)
	var prop: Dictionary = datos.get("propuesta", {})
	if not prop.is_empty():
		_agregar_subtitulo("Cliente: %s (%dx %s)" % [
			str(prop.get("cliente", "")), int(prop.get("cantidad", 1)), str(prop.get("nombre_item", ""))
		])
		for mat_raw in datos.get("materiales_propuesta", []):
			var m: Dictionary = mat_raw
			_agregar_texto("• %s: req %d | alm %d | falta %d (%s)" % [
				str(m["nombre_material"]), int(m["requerido"]), int(m["en_almacen"]), int(m["faltante"]), str(m["zonas_texto"])
			])
		var fila_p := HBoxContainer.new()
		fila_p.add_theme_constant_override("separation", 4)
		_contenido_modal.add_child(fila_p)
		for op_raw in datos.get("opciones_plazo", []):
			var op: Dictionary = op_raw
			var d: int = int(op["dias"])
			fila_p.add_child(_crear_boton_compacto("Aceptar %dd (%dg)" % [d, int(op["paga"])], func() -> void:
				accion_panel_solicitada.emit("aceptar_pedido", { "dias": d })
			))
		fila_p.add_child(_crear_boton_compacto("Otro cliente", func() -> void:
			accion_panel_solicitada.emit("nuevo_cliente", {})
		))

	_agregar_subtitulo("Pedidos activos:")
	var activos: Array = datos.get("pedidos_activos", [])
	if activos.is_empty():
		_agregar_texto("Sin pedidos activos.", Color("#9aa3b2"))
	for a_raw in activos:
		var a: Dictionary = a_raw
		var fila_a := HBoxContainer.new()
		_contenido_modal.add_child(fila_a)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s: %dx %s | %dd · %dg" % [
			str(a["id_pedido"]), int(a["cantidad"]), str(a["nombre_item"]), int(a["dias_restantes"]), int(a["paga_oro"])
		]
		lbl.add_theme_font_size_override("font_size", 9)
		fila_a.add_child(lbl)
		var btn_e := Button.new()
		btn_e.text = "Entregar"
		btn_e.focus_mode = Control.FOCUS_NONE
		btn_e.disabled = not bool(a["puede_entregar"])
		btn_e.add_theme_font_size_override("font_size", 8)
		var id_ent: String = str(a["id_pedido"])
		btn_e.pressed.connect(func() -> void: accion_panel_solicitada.emit("entregar_pedido", { "id_pedido": id_ent }))
		fila_a.add_child(btn_e)


func mostrar_panel_fragua(datos: Dictionary, mensaje: String = "", es_error: bool = false) -> void:
	_abrir_modal("FRAGUA — FABRICACIÓN", mensaje, es_error)
	_agregar_texto("Energía disponible: %.1f / %.1f" % [float(datos.get("energia_actual", 0.0)), float(datos.get("energia_max", 40.0))], Color("#f2c14e"))
	for r_raw in datos.get("recetas", []):
		var r: Dictionary = r_raw
		var fila := HBoxContainer.new()
		_contenido_modal.add_child(fila)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = "%s (%.0f ene) | %s" % [str(r["nombre"]), float(r["costo_energia"]), str(r["detalle_insumos"])]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 9)
		fila.add_child(lbl)
		var btn := Button.new()
		btn.text = "Fabricar" if bool(r["permitido"]) else str(r["motivo_texto"])
		btn.disabled = not bool(r["permitido"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 8)
		var id_rec: String = str(r["id"])
		btn.pressed.connect(func() -> void: accion_panel_solicitada.emit("fabricar", { "id_receta": id_rec }))
		fila.add_child(btn)


func mostrar_panel_almacen(datos: Dictionary, mensaje: String = "", es_error: bool = false) -> void:
	_abrir_modal("ALMACÉN Y MOCHILA", mensaje, es_error)
	_agregar_subtitulo("Mochila (%d/%d ranuras | %d piezas)" % [
		int(datos.get("mochila_usada", 0)), int(datos.get("mochila_max", 12)), int(datos.get("unidades_mochila", 0))
	])
	_agregar_texto(str(datos.get("texto_mochila", "Vacía")))
	_agregar_subtitulo("Almacén del taller:")
	_agregar_texto(str(datos.get("texto_almacen", "Vacío")))

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	_contenido_modal.add_child(fila)
	fila.add_child(_crear_boton_compacto("Depositar mochila", func() -> void:
		accion_panel_solicitada.emit("depositar_mochila", {})
	))
	if bool(datos.get("mostrar_boton_prueba", false)):
		fila.add_child(_crear_boton_compacto("+Prueba (6 Cob, 4 Car, 1 Dag)", func() -> void:
			accion_panel_solicitada.emit("prueba_cargar_mochila", {})
		))


func mostrar_panel_cama(datos: Dictionary, mensaje: String = "", es_error: bool = false) -> void:
	_abrir_modal("CAMA — TIEMPO Y DESCANSO", mensaje, es_error)
	_agregar_texto("Día %d | Fase: %s" % [int(datos.get("dia", 1)), str(datos.get("fase_texto", ""))])
	_agregar_texto("Energía: %.0f/%.0f | Vida: %d/%d" % [
		float(datos.get("energia_actual", 0.0)), float(datos.get("energia_max", 40.0)),
		int(datos.get("vida", 100)), int(datos.get("vida_max", 100))
	])
	var pv: int = int(datos.get("pedidos_por_vencer", 0))
	if pv > 0:
		_agregar_texto("Atención: %d pedido(s) vencen si cierras el día." % pv, Color("#f2a354"))

	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	_contenido_modal.add_child(fila)
	fila.add_child(_crear_boton_compacto("Avanzar fase", func() -> void:
		accion_panel_solicitada.emit("avanzar_fase", {})
	))
	fila.add_child(_crear_boton_compacto("Dormir en taller (100%)", func() -> void:
		accion_panel_solicitada.emit("dormir_taller", {})
	))


func mostrar_panel_puerta_mina(datos: Dictionary, mensaje: String = "", es_error: bool = false) -> void:
	_abrir_modal("SALIDA — %s" % str(datos.get("nombre_destino", "Mina")), mensaje, es_error)
	_agregar_texto("Nivel recomendado: %d | Tu nivel: %d | Días: %d | Modo: %s" % [
		int(datos.get("nivel_recomendado", 1)), int(datos.get("nivel_jugador", 1)),
		int(datos.get("dias_viaje", 0)), str(datos.get("modo_final", "directo"))
	])
	if bool(datos.get("riesgoso", false)):
		_agregar_texto("Zona riesgosa para tu nivel actual.", Color("#ef6b6b"))
	_agregar_texto("La escena física Mina del Valle se conecta en el Paso 14.", Color("#9aa3b2"))


# --- 5. HELPERS INTERNOS ---
func _abrir_modal(titulo: String, mensaje: String, es_error: bool) -> void:
	_limpiar_hijos(_contenido_modal)
	_lbl_titulo_modal.text = titulo
	if mensaje == "":
		_lbl_mensaje_modal.visible = false
	else:
		_lbl_mensaje_modal.visible = true
		_lbl_mensaje_modal.text = mensaje
		_lbl_mensaje_modal.add_theme_color_override("font_color", Color("#ef7a7a") if es_error else Color("#7ce09c"))
	_modal_abierto = true
	_fondo_modal.visible = true
	_actualizar_visibilidad_tactiles()


func _actualizar_visibilidad_tactiles() -> void:
	if _capa_tactil != null:
		var visible_ahora: bool = mostrar_controles_tactiles and not _modal_abierto
		_capa_tactil.visible = visible_ahora
		if not visible_ahora:
			for k in _teclas_tactiles.keys():
				_teclas_tactiles[k] = false
			direccion_tactil_cambiada.emit(Vector2.ZERO)
	if _btn_toggle_pad != null:
		_btn_toggle_pad.text = "Pad: ON" if mostrar_controles_tactiles else "Pad: OFF"


func _emitir_direccion_tactil() -> void:
	var dir := Vector2.ZERO
	if bool(_teclas_tactiles["A"]): dir.x -= 1.0
	if bool(_teclas_tactiles["D"]): dir.x += 1.0
	if bool(_teclas_tactiles["W"]): dir.y -= 1.0
	if bool(_teclas_tactiles["S"]): dir.y += 1.0
	direccion_tactil_cambiada.emit(dir.normalized())


func _agregar_subtitulo(texto: String) -> void:
	var lbl := Label.new()
	lbl.text = texto
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", Color("#f2cf8d"))
	_contenido_modal.add_child(lbl)


func _agregar_texto(texto: String, color: Color = Color("#dbe2ec")) -> void:
	var lbl := Label.new()
	lbl.text = texto
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", color)
	_contenido_modal.add_child(lbl)


func _crear_boton_compacto(texto: String, accion: Callable) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 8)
	btn.pressed.connect(accion)
	return btn


func _estilo_caja(bg: Color, borde: Color, ancho_borde: int = 1, radio: int = 2, pad_x: int = 4, pad_y: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = borde
	sb.set_border_width_all(ancho_borde)
	sb.set_corner_radius_all(radio)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _limpiar_hijos(nodo: Node) -> void:
	for hijo in nodo.get_children():
		nodo.remove_child(hijo)
		hijo.queue_free()
