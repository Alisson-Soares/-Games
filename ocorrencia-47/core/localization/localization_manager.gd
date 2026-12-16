class_name LocalizationManager
extends RefCounted
## Gerenciador central de textos multi-idioma carregados de res://core/localization/texts.json.

signal language_changed(language_code: String)

const TEXTS_JSON_PATH: String = "res://core/localization/texts.json"
const DEFAULT_LANGUAGE: String = "pt-br"

static var _instance: LocalizationManager = null

var _default_language: String = DEFAULT_LANGUAGE
var _current_language: String = DEFAULT_LANGUAGE
var _languages: Dictionary = {}
var _ordered_codes: Array[String] = []
var _loaded: bool = false


static func get_singleton() -> LocalizationManager:
	if _instance == null:
		_instance = LocalizationManager.new()
		_instance._load_from_disk()
	elif not _instance._loaded:
		_instance._load_from_disk()
	return _instance


static func reload() -> void:
	var inst: LocalizationManager = get_singleton()
	inst._load_from_disk()
	inst.language_changed.emit(inst._current_language)


static func get_language() -> String:
	return get_singleton()._current_language


static func get_default_language() -> String:
	return get_singleton()._default_language


static func set_language(lang_code: String) -> String:
	var inst: LocalizationManager = get_singleton()
	var normalized: String = lang_code.strip_edges().to_lower()
	var resolved: String = normalized if inst._is_language_available(normalized) else inst._default_language
	if resolved.is_empty():
		resolved = DEFAULT_LANGUAGE

	var changed: bool = inst._current_language != resolved
	inst._current_language = resolved
	if changed:
		inst.language_changed.emit(inst._current_language)
	return inst._current_language


static func get_available_languages() -> Array[Dictionary]:
	var inst: LocalizationManager = get_singleton()
	var out: Array[Dictionary] = []
	for code: String in inst._ordered_codes:
		var lang_entry: Dictionary = inst._languages.get(code, {}) as Dictionary
		out.append({
			"code": code,
			"name": str(lang_entry.get("name", code)),
		})
	return out


static func has_key(key: String, lang_code: String = "") -> bool:
	var inst: LocalizationManager = get_singleton()
	var target_lang: String = lang_code.strip_edges().to_lower() if not lang_code.is_empty() else inst._current_language
	return inst._lookup_raw(key, target_lang) != ""


static func t(key: String, params: Dictionary = {}, fallback: String = "") -> String:
	var inst: LocalizationManager = get_singleton()
	var template: String = inst._lookup_raw(key, inst._current_language)
	if template == "" and inst._current_language != inst._default_language:
		template = inst._lookup_raw(key, inst._default_language)
	if template == "":
		template = fallback if not fallback.is_empty() else key

	if params.is_empty():
		return template

	var formatted: String = template
	for param_key: Variant in params.keys():
		var token: String = "{" + str(param_key) + "}"
		formatted = formatted.replace(token, str(params[param_key]))
	return formatted


static func connect_language_changed(callback: Callable) -> void:
	var inst: LocalizationManager = get_singleton()
	if callback.is_valid() and not inst.language_changed.is_connected(callback):
		inst.language_changed.connect(callback)


static func disconnect_language_changed(callback: Callable) -> void:
	if _instance == null:
		return
	if callback.is_valid() and _instance.language_changed.is_connected(callback):
		_instance.language_changed.disconnect(callback)


func _load_from_disk() -> void:
	_loaded = true
	_languages.clear()
	_ordered_codes.clear()
	_default_language = DEFAULT_LANGUAGE

	if not FileAccess.file_exists(TEXTS_JSON_PATH):
		push_warning("[Localization] Arquivo não encontrado: %s" % TEXTS_JSON_PATH)
		_current_language = _default_language
		return

	var file: FileAccess = FileAccess.open(TEXTS_JSON_PATH, FileAccess.READ)
	if file == null:
		push_warning("[Localization] Falha ao abrir %s (erro %d)" % [TEXTS_JSON_PATH, FileAccess.get_open_error()])
		_current_language = _default_language
		return

	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_warning("[Localization] JSON inválido em %s" % TEXTS_JSON_PATH)
		_current_language = _default_language
		return

	var root_dict: Dictionary = parsed as Dictionary
	var default_raw: String = str(root_dict.get("default_language", DEFAULT_LANGUAGE)).strip_edges().to_lower()
	if not default_raw.is_empty():
		_default_language = default_raw

	var langs_var: Variant = root_dict.get("languages", {})
	if langs_var is Dictionary:
		var langs_dict: Dictionary = langs_var as Dictionary
		for raw_code: Variant in langs_dict.keys():
			var code: String = str(raw_code).strip_edges().to_lower()
			var entry_var: Variant = langs_dict[raw_code]
			if code.is_empty() or not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var as Dictionary
			if not bool(entry.get("enabled", true)):
				continue
			var strings_var: Variant = entry.get("strings", {})
			if not (strings_var is Dictionary):
				continue
			var strings_dict: Dictionary = strings_var as Dictionary
			if strings_dict.is_empty():
				continue
			_languages[code] = {
				"name": str(entry.get("name", code)),
				"strings": strings_dict,
			}
			_ordered_codes.append(code)

	if _ordered_codes.has(_default_language):
		_ordered_codes.erase(_default_language)
		_ordered_codes.push_front(_default_language)
	elif not _ordered_codes.is_empty():
		_default_language = _ordered_codes[0]

	if not _is_language_available(_current_language):
		_current_language = _default_language


func _is_language_available(lang_code: String) -> bool:
	return not lang_code.is_empty() and _languages.has(lang_code)


func _lookup_raw(key: String, lang_code: String) -> String:
	if key.is_empty() or not _languages.has(lang_code):
		return ""
	var lang_entry: Dictionary = _languages[lang_code] as Dictionary
	var strings_dict: Dictionary = lang_entry.get("strings", {}) as Dictionary
	if strings_dict.is_empty():
		return ""

	if strings_dict.has(key) and not (strings_dict[key] is Dictionary):
		return str(strings_dict[key])

	var parts: PackedStringArray = key.split(".")
	var cursor: Variant = strings_dict
	for part: String in parts:
		if not (cursor is Dictionary):
			return ""
		var cursor_dict: Dictionary = cursor as Dictionary
		if not cursor_dict.has(part):
			return ""
		cursor = cursor_dict[part]

	if cursor is Dictionary or cursor == null:
		return ""
	return str(cursor)
