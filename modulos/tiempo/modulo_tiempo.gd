# Ruta: res://modulos/tiempo/modulo_tiempo.gd
# Versión: v0.1.0 | Fecha: 2026-12-28
# Módulo de tiempo híbrido (D10): bloques del día en pueblo + energía/acciones.
extends Node

# --- SEÑALES DEL MÓDULO ---
signal cambio_fase_pueblo(nueva_fase: String)
signal energia_cambiada(actual: float, maxima: float)
signal sin_energia(costo_requerido: float, energia_disponible: float)
signal dia_terminado(dia_anterior: int, nuevo_dia: int)

# --- CONSTANTES DE REGLAS ---
const VERSION_MODULO: String = "0.1.0"
const ORDEN_FASES: Array[String] = ["MANANA_PEDIDOS", "MEDIODIA_SALIDA", "CIERRE_DIA"]
const FACTOR_DESCANSO_CASA: float = 1.0        # 100% al dormir en el taller
const FACTOR_DESCANSO_CAMPAMENTO: float = 0.75 # 75% fuera de casa (Fase 2)

# --- INTERRUPTOR DE PRUEBA (visible en el Inspector) ---
@export var ejecutar_prueba_al_iniciar: bool = true


func _ready() -> void:
	print("ModuloTiempo v%s listo | Día %d | Fase: %s | Energía: %.1f/%.1f" % [
		VERSION_MODULO,
		DatosJuego.dia_actual,
		DatosJuego.fase_pueblo,
		DatosJuego.personaje["energia_actual"],
		DatosJuego.personaje["energia_max"],
	])

	if ejecutar_prueba_al_iniciar:
		_ejecutar_prueba_rapida()


# --- 1. BLOQUES DEL DÍA (solo pueblo / atención de tienda) ---
func avanzar_fase_pueblo() -> String:
	var indice_actual: int = ORDEN_FASES.find(DatosJuego.fase_pueblo)

	# Respaldo seguro si fase_pueblo tuviera un texto inválido
	if indice_actual == -1:
		DatosJuego.fase_pueblo = ORDEN_FASES[0]
		cambio_fase_pueblo.emit(DatosJuego.fase_pueblo)
		DatosJuego.notificar_cambio("tiempo")
		return DatosJuego.fase_pueblo

	# Si aún no es la última fase, avanza al siguiente bloque
	if indice_actual < ORDEN_FASES.size() - 1:
		DatosJuego.fase_pueblo = ORDEN_FASES[indice_actual + 1]
		cambio_fase_pueblo.emit(DatosJuego.fase_pueblo)
		DatosJuego.notificar_cambio("tiempo")
		return DatosJuego.fase_pueblo

	# Si ya estaba en CIERRE_DIA, cerrar el día y empezar el siguiente
	cerrar_dia(true)
	return DatosJuego.fase_pueblo


func cerrar_dia(descanso_en_casa: bool = true) -> void:
	var dia_anterior: int = DatosJuego.dia_actual
	DatosJuego.dia_actual += 1
	DatosJuego.fase_pueblo = ORDEN_FASES[0]

	# Descontar 1 día a los pedidos activos (cuando exista ModuloPedidos)
	for pedido in DatosJuego.pedidos_activos:
		if pedido.has("dias_restantes"):
			pedido["dias_restantes"] = int(pedido["dias_restantes"]) - 1

	# Recuperar energía y vida según dónde descansaste (100% casa / 75% campo)
	recuperar_por_descanso(descanso_en_casa)

	dia_terminado.emit(dia_anterior, DatosJuego.dia_actual)
	cambio_fase_pueblo.emit(DatosJuego.fase_pueblo)
	DatosJuego.notificar_cambio("tiempo")


# --- 2. ENERGÍA Y ACCIONES (herrería y recolección) ---
func tiene_energia(costo: float) -> bool:
	return float(DatosJuego.personaje["energia_actual"]) >= costo


func consumir_energia(costo: float) -> bool:
	var actual: float = float(DatosJuego.personaje["energia_actual"])
	var maxima: float = float(DatosJuego.personaje["energia_max"])

	if costo <= 0.0:
		return true

	if actual < costo:
		sin_energia.emit(costo, actual)
		return false

	var nueva_energia: float = maxf(0.0, actual - costo)
	DatosJuego.personaje["energia_actual"] = nueva_energia
	energia_cambiada.emit(nueva_energia, maxima)
	DatosJuego.notificar_cambio("energia")
	return true


func recuperar_energia(cantidad: float) -> void:
	var actual: float = float(DatosJuego.personaje["energia_actual"])
	var maxima: float = float(DatosJuego.personaje["energia_max"])
	var nueva_energia: float = minf(maxima, actual + maxf(0.0, cantidad))
	DatosJuego.personaje["energia_actual"] = nueva_energia
	energia_cambiada.emit(nueva_energia, maxima)
	DatosJuego.notificar_cambio("energia")


func recuperar_por_descanso(en_casa: bool = true) -> void:
	var factor: float = FACTOR_DESCANSO_CASA if en_casa else FACTOR_DESCANSO_CAMPAMENTO
	var energia_max: float = float(DatosJuego.personaje["energia_max"])
	var vida_max: int = int(DatosJuego.personaje["vida_max"])

	DatosJuego.personaje["energia_actual"] = energia_max * factor
	DatosJuego.personaje["vida"] = int(round(vida_max * factor))

	energia_cambiada.emit(DatosJuego.personaje["energia_actual"], energia_max)
	DatosJuego.notificar_cambio("personaje")


# --- 3. PRUEBA AUTOMÁTICA TEMPORAL (se desactiva en el Inspector) ---
func _ejecutar_prueba_rapida() -> void:
	print("--- [Prueba ModuloTiempo] Inicio ---")
	var exito_golpe: bool = consumir_energia(6.0)
	print("1) Forjar/picar (-6.0): éxito=%s | Energía=%.1f/%.1f" % [
		str(exito_golpe),
		DatosJuego.personaje["energia_actual"],
		DatosJuego.personaje["energia_max"],
	])

	var intento_excesivo: bool = consumir_energia(50.0)
	print("2) Acción cara (-50.0): éxito=%s | Energía sin cambios=%.1f/%.1f" % [
		str(intento_excesivo),
		DatosJuego.personaje["energia_actual"],
		DatosJuego.personaje["energia_max"],
	])

	avanzar_fase_pueblo()
	print("3) Avanzar fase -> %s" % DatosJuego.fase_pueblo)

	cerrar_dia(false) # Simula dormir en campamento (75%)
	print("4) Cerrar día en campamento -> Día %d | %s | Energía=%.1f/%.1f | Vida=%d/%d" % [
		DatosJuego.dia_actual,
		DatosJuego.fase_pueblo,
		DatosJuego.personaje["energia_actual"],
		DatosJuego.personaje["energia_max"],
		DatosJuego.personaje["vida"],
		DatosJuego.personaje["vida_max"],
	])

	cerrar_dia(true) # Simula dormir en el taller (100%)
	print("5) Cerrar día en taller -> Día %d | %s | Energía=%.1f/%.1f | Vida=%d/%d" % [
		DatosJuego.dia_actual,
		DatosJuego.fase_pueblo,
		DatosJuego.personaje["energia_actual"],
		DatosJuego.personaje["energia_max"],
		DatosJuego.personaje["vida"],
		DatosJuego.personaje["vida_max"],
	])
	print("--- [Prueba ModuloTiempo] Fin ---")
