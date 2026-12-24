class_name NavigationMetrics
extends RefCounted
## Módulo central de conversão, seleção e formatação das métricas de velocidade e profundidade.

signal metrics_changed(speed_metric_id: String, depth_metric_id: String)

const DEFAULT_SPEED_METRIC: String = "kmh"
const DEFAULT_DEPTH_METRIC: String = "m"

const SPEED_METRICS: Array[Dictionary] = [
	{"id": "kmh", "symbol": "km/h", "factor": 3.6, "decimals": 1, "label_key": "metrics.speed_units.kmh"},
	{"id": "kn", "symbol": "kn", "factor": 1.9438445, "decimals": 1, "label_key": "metrics.speed_units.kn"},
	{"id": "mph", "symbol": "mph", "factor": 2.2369363, "decimals": 1, "label_key": "metrics.speed_units.mph"},
	{"id": "mps", "symbol": "m/s", "factor": 1.0, "decimals": 1, "label_key": "metrics.speed_units.mps"},
]

const DEPTH_METRICS: Array[Dictionary] = [
	{"id": "m", "symbol": "m", "factor": 1.0, "decimals": 1, "label_key": "metrics.depth_units.m"},
	{"id": "ft", "symbol": "ft", "factor": 3.2808399, "decimals": 1, "label_key": "metrics.depth_units.ft"},
	{"id": "ftm", "symbol": "ftm", "factor": 0.5468066, "decimals": 1, "label_key": "metrics.depth_units.ftm"},
	{"id": "yd", "symbol": "yd", "factor": 1.0936133, "decimals": 1, "label_key": "metrics.depth_units.yd"},
]

static var _instance: NavigationMetrics = null

var _speed_metric_id: String = DEFAULT_SPEED_METRIC
var _depth_metric_id: String = DEFAULT_DEPTH_METRIC


static func get_singleton() -> NavigationMetrics:
	if _instance == null:
		_instance = NavigationMetrics.new()
	return _instance


static func connect_metrics_changed(callback: Callable) -> void:
	var inst: NavigationMetrics = get_singleton()
	if callback.is_valid() and not inst.metrics_changed.is_connected(callback):
		inst.metrics_changed.connect(callback)


static func disconnect_metrics_changed(callback: Callable) -> void:
	if _instance == null:
		return
	if callback.is_valid() and _instance.metrics_changed.is_connected(callback):
		_instance.metrics_changed.disconnect(callback)


static func get_speed_metric_id() -> String:
	return get_singleton()._speed_metric_id


static func set_speed_metric(metric_id: String) -> String:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = inst._resolve_metric_id(SPEED_METRICS, metric_id, DEFAULT_SPEED_METRIC)
	var changed: bool = inst._speed_metric_id != resolved
	inst._speed_metric_id = resolved
	if changed:
		inst.metrics_changed.emit(inst._speed_metric_id, inst._depth_metric_id)
	return inst._speed_metric_id


static func get_depth_metric_id() -> String:
	return get_singleton()._depth_metric_id


static func set_depth_metric(metric_id: String) -> String:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = inst._resolve_metric_id(DEPTH_METRICS, metric_id, DEFAULT_DEPTH_METRIC)
	var changed: bool = inst._depth_metric_id != resolved
	inst._depth_metric_id = resolved
	if changed:
		inst.metrics_changed.emit(inst._speed_metric_id, inst._depth_metric_id)
	return inst._depth_metric_id


static func restore_defaults() -> void:
	var inst: NavigationMetrics = get_singleton()
	var changed: bool = (
		inst._speed_metric_id != DEFAULT_SPEED_METRIC
		or inst._depth_metric_id != DEFAULT_DEPTH_METRIC
	)
	inst._speed_metric_id = DEFAULT_SPEED_METRIC
	inst._depth_metric_id = DEFAULT_DEPTH_METRIC
	if changed:
		inst.metrics_changed.emit(inst._speed_metric_id, inst._depth_metric_id)


static func get_available_speed_metrics() -> Array[Dictionary]:
	return _build_available_list(SPEED_METRICS)


static func get_available_depth_metrics() -> Array[Dictionary]:
	return _build_available_list(DEPTH_METRICS)


static func convert_speed_from_mps(speed_mps: float, metric_id: String = "") -> float:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = (
		inst._speed_metric_id
		if metric_id.is_empty()
		else inst._resolve_metric_id(SPEED_METRICS, metric_id, DEFAULT_SPEED_METRIC)
	)
	var entry: Dictionary = _find_entry(SPEED_METRICS, resolved)
	return speed_mps * float(entry.get("factor", 1.0))


static func format_speed_from_mps(speed_mps: float, metric_id: String = "") -> String:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = (
		inst._speed_metric_id
		if metric_id.is_empty()
		else inst._resolve_metric_id(SPEED_METRICS, metric_id, DEFAULT_SPEED_METRIC)
	)
	var entry: Dictionary = _find_entry(SPEED_METRICS, resolved)
	var value: float = speed_mps * float(entry.get("factor", 1.0))
	if absf(value) < 0.05:
		value = 0.0
	var decimals: int = int(entry.get("decimals", 1))
	var fmt: String = "%%.%df %%s" % decimals
	return fmt % [value, str(entry.get("symbol", ""))]


static func get_speed_symbol(metric_id: String = "") -> String:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = (
		inst._speed_metric_id
		if metric_id.is_empty()
		else inst._resolve_metric_id(SPEED_METRICS, metric_id, DEFAULT_SPEED_METRIC)
	)
	var entry: Dictionary = _find_entry(SPEED_METRICS, resolved)
	return str(entry.get("symbol", "km/h"))


static func convert_depth_from_meters(depth_meters: float, metric_id: String = "") -> float:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = (
		inst._depth_metric_id
		if metric_id.is_empty()
		else inst._resolve_metric_id(DEPTH_METRICS, metric_id, DEFAULT_DEPTH_METRIC)
	)
	var entry: Dictionary = _find_entry(DEPTH_METRICS, resolved)
	return maxf(depth_meters, 0.0) * float(entry.get("factor", 1.0))


static func format_depth_from_meters(depth_meters: float, metric_id: String = "") -> String:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = (
		inst._depth_metric_id
		if metric_id.is_empty()
		else inst._resolve_metric_id(DEPTH_METRICS, metric_id, DEFAULT_DEPTH_METRIC)
	)
	var entry: Dictionary = _find_entry(DEPTH_METRICS, resolved)
	var value: float = maxf(depth_meters, 0.0) * float(entry.get("factor", 1.0))
	if absf(value) < 0.05:
		value = 0.0
	var decimals: int = int(entry.get("decimals", 1))
	var fmt: String = "%%.%df %%s" % decimals
	return fmt % [value, str(entry.get("symbol", ""))]


static func get_depth_symbol(metric_id: String = "") -> String:
	var inst: NavigationMetrics = get_singleton()
	var resolved: String = (
		inst._depth_metric_id
		if metric_id.is_empty()
		else inst._resolve_metric_id(DEPTH_METRICS, metric_id, DEFAULT_DEPTH_METRIC)
	)
	var entry: Dictionary = _find_entry(DEPTH_METRICS, resolved)
	return str(entry.get("symbol", "m"))


static func _build_available_list(definitions: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in definitions:
		var symbol: String = str(entry.get("symbol", ""))
		var label_key: String = str(entry.get("label_key", ""))
		out.append({
			"id": str(entry.get("id", "")),
			"symbol": symbol,
			"label": LocalizationManager.t(label_key, {}, symbol),
		})
	return out


static func _find_entry(definitions: Array[Dictionary], metric_id: String) -> Dictionary:
	for entry: Dictionary in definitions:
		if str(entry.get("id", "")) == metric_id:
			return entry
	if not definitions.is_empty():
		return definitions[0]
	return {}


func _resolve_metric_id(definitions: Array[Dictionary], raw_id: String, fallback_id: String) -> String:
	var normalized: String = raw_id.strip_edges().to_lower()
	for entry: Dictionary in definitions:
		if str(entry.get("id", "")) == normalized:
			return normalized
	return fallback_id
