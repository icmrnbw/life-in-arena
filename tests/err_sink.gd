extends Logger
## Collects every engine or script error logged while a suite runs, so that a section with one fails.
## Warnings and the sound driver's complaints on machines without one don't count.

var errs: Array = []
var mutex := Mutex.new()

func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == 1:   # warnings
		return
	var msg := "%s (%s:%d %s) %s" % [code, file, line, function, rationale]
	var low := msg.to_lower()
	if low.contains("audio") or low.contains("alsa") or low.contains("pulse"):
		return
	mutex.lock()
	errs.append(msg)
	mutex.unlock()

func _log_message(_message: String, _error: bool) -> void:
	pass

func count() -> int:
	mutex.lock()
	var n := errs.size()
	mutex.unlock()
	return n
