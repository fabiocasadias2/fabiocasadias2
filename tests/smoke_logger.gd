extends Logger
## Logger usado pelo smoke test para contar erros/avisos emitidos pelo engine e pelos scripts.
## Pode ser chamado de qualquer thread => protegido por Mutex.

var errors: int = 0
var warnings: int = 0
var last_errors: Array[String] = []
var _mutex := Mutex.new()


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	var text: String = "%s (%s:%d %s)" % [rationale if rationale != "" else code, file, line, function]
	if _is_ignored(text):
		return
	_mutex.lock()
	if error_type == Logger.ERROR_TYPE_WARNING:
		warnings += 1
	else:
		errors += 1
		last_errors.append(text)
		if last_errors.size() > 50:
			last_errors.pop_front()
	_mutex.unlock()


func _log_message(_message: String, _error: bool) -> void:
	pass


## Ruído conhecido do ambiente (áudio sem placa de som etc.).
func _is_ignored(text: String) -> bool:
	for pat: String in ["ALSA", "PulseAudio", "audio driver", "AudioDriver", "dummy"]:
		if text.contains(pat):
			return true
	return false


func snapshot() -> Dictionary:
	_mutex.lock()
	var d: Dictionary = {"errors": errors, "warnings": warnings, "last": last_errors.duplicate()}
	_mutex.unlock()
	return d
