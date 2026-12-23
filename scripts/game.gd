extends Node
## Global: command-line test hooks, shared state, settings, run report, screenshots, error capture.

var state := {"phase": "menu", "wave": 0, "lives": DB.START_LIVES, "gold": 0, "level": 1, "enemies_alive": 0}
var args := {}
var autoplay := false
var autoplay_mode := "smart"
var soak: Node = null      # --soak monitor of the current run (scripts/soak.gd)
var god := false
var timescale := 1.0
var settings := {"auto_shop": true, "shake": true, "sound": true, "music": true, "skins": {}, "skins_owned": [], "lang": "",
	"music_vol": 80, "sound_vol": 100, "vibrate": true, "quality": "high"}

## Graphics presets on the Settings screen: 3D resolution scale and frame cap. "saver" is for weak or hot phones.
const QUALITY := {"high": {"name": "High", "scale": 1.0, "fps": 60}, "balanced": {"name": "Balanced", "scale": 0.8, "fps": 60},
	"saver": {"name": "Battery saver", "scale": 0.67, "fps": 30}}
const QUALITY_ORDER := ["high", "balanced", "saver"]
## Where the Feedback button goes. Swap for a Google Form link when there is one; "{v}" and "{model}" are filled in.
const FEEDBACK_URL := "https://github.com/icmrnbw/life-in-arena/issues/new?title=Feedback%20{v}&body=Version%3A%20{v}%0APhone%3A%20{model}%0A%0AWhat%20happened%20or%20what%20would%20you%20change%3F%0A"
## The policy as it stood at 1.0.0: a release tag never moves or disappears. Point it at a newer tag if the text changes.
const PRIVACY_URL := "https://github.com/icmrnbw/life-in-arena/blob/v1.0.0/PRIVACY.md"
var paused_by_shop := false
var run: Run = null
var last_result := ""
var errors: Array = []
## Trail of the previous session when it ended without a clean exit (a crash or a kill by the OS while in front).
var prev_crash := {}

var _quit_after := -1.0
var _start_ms := 0
var _fps_sum := 0.0
var _fps_n := 0
var _min_fps := 1e9
var _fps_t := 0.0
var _shot_dir := ""
var _shot_every := 0.0
var _shot_t := 0.0
var _shot_n := 0
var _report_path := ""
var _logger: ErrLogger
var _quitting := false
var _trail: Array = []
var _watch: Array = []      # [frames_left, label]: crumbs a few frames after a risky moment (boss death)
var _beat_t := 0.0
var _live: Array = []      # last few "live" snapshots (every 0.5 s in a wave), to see the moment before a crash
var _live_t := 0.0
var _frame_ms := 0       # ticks at the previous frame, for the longest-frame figure
var _max_frame := 0      # longest frame (ms) since the last snapshot
var _fx_recent := {}       # fx name -> spawns since the last snapshot
var _trail_on := false      # off under test hooks (they quit abruptly), unless --trail is passed
## Freeze watchdog: a thread that notices when frames stop coming and records which part of the frame was running.
## Main-thread code only writes plain ints (heartbeat time, mark code), so the thread never reads a half-written value.
const MARKS := ["engine/rendering", "game", "timers", "wave logic", "hero", "hero kit", "enemies", "allies", "separation",
	"projectiles", "walls/pools", "burns", "corpses", "bot", "visual sync", "camera", "hud"]
const STUCK_PATH := "user://crash_stuck.json"
var _mark := 0
var _hb_ms := 0
var _wd_active := false
var _wd_run := false
var _wd_thread: Thread = null
var _wd_stuck := false      # set by the thread while frames are missing; cleared by the main thread when they resume

const TRAIL_PATH := "user://crash_trail.json"


class ErrLogger extends Logger:
	var sink: Array = []
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var msg := "%s (%s:%d %s) %s" % [code, file, line, function, rationale]
		var low := msg.to_lower()
		# audio drivers are absent in containers; that's not a game error
		if low.contains("audio") or low.contains("alsa") or low.contains("pulse") or low.contains("wasapi"):
			return
		if error_type == 1 and not low.contains("script"):
			pass
		mutex.lock()
		if sink.size() < 60:
			sink.append(("WARNING: " if error_type == 1 else "ERROR: ") + msg)
		mutex.unlock()

	func _log_message(message: String, error: bool) -> void:
		if not error:
			return
		var low := message.to_lower()
		if low.contains("audio") or low.contains("alsa") or low.contains("pulse"):
			return
		mutex.lock()
		if sink.size() < 60:
			sink.append("STDERR: " + message.strip_edges())
		mutex.unlock()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	_start_ms = Time.get_ticks_msec()
	_logger = ErrLogger.new()
	OS.add_logger(_logger)
	_parse_args()
	_load_settings()
	apply_settings()
	# "" = not chosen yet: follow the device. --lang=<code> (tests and screenshots) overrides without saving.
	L.setup(arg("lang") if args.has("lang") else String(settings.get("lang", "")))
	_trail_on = args.is_empty() or args.has("trail")
	_load_prev_trail()
	if _trail_on:
		_hb_ms = Time.get_ticks_msec()
		_wd_active = true
		_wd_run = true
		_wd_thread = Thread.new()
		_wd_thread.start(_watchdog)
	crumb("app start %s, %s, %s, msaa %d" % [ProjectSettings.get_setting("application/config/version", "?"), OS.get_model_name(),
		RenderingServer.get_video_adapter_name(), get_viewport().msaa_3d])


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = a
		if not s.begins_with("--"):
			continue
		s = s.substr(2)
		var k := s
		var v := "true"
		var eq := s.find("=")
		if eq >= 0:
			k = s.substr(0, eq)
			v = s.substr(eq + 1)
		args[k] = v
	if args.has("autoplay"):
		autoplay = true
		if args["autoplay"] != "true":
			autoplay_mode = args["autoplay"]
	god = args.has("god")
	if args.has("timescale"):
		timescale = clampf(float(args["timescale"]), 0.1, 20.0)
		Engine.time_scale = timescale
	if args.has("quit-after"):
		_quit_after = float(args["quit-after"])
	if args.has("report"):
		_report_path = args["report"]
	if args.has("screenshot-dir"):
		_shot_dir = args["screenshot-dir"]
		DirAccess.make_dir_recursive_absolute(_shot_dir)
		_shot_every = float(args.get("screenshot-every", "0"))
		_shot_t = _shot_every if _shot_every > 0.0 else 0.0
	if autoplay or args.has("hero"):
		# keep the sim steady when running accelerated on slow machines
		Engine.max_fps = 0


func arg(k: String, default := "") -> String:
	return str(args.get(k, default))


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("settings", k, settings[k])


## Applies the graphics preset (3D resolution scale, frame cap). Accelerated bot runs keep their uncapped frame rate.
func apply_settings() -> void:
	var q: Dictionary = QUALITY.get(String(settings.get("quality", "high")), QUALITY["high"])
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = float(q["scale"])
	if not (autoplay or args.has("hero")):
		Engine.max_fps = int(q["fps"])


## Screens squarer than 16:9 (tablets, unfolded phones) get a taller view, not a narrower one: whatever a 16:9 screen
## shows from side to side stays in frame.
## `shape` is the narrowest screen (width / height) the plain `fov` still works for.
func fit_camera(cam: Camera3D, fov: float, shape := 16.0 / 9.0) -> void:
	var view := get_viewport().get_visible_rect().size
	var squeeze := shape * view.y / maxf(1.0, view.x)
	cam.fov = fov if squeeze <= 1.0 else rad_to_deg(2.0 * atan(tan(deg_to_rad(fov * 0.5)) * squeeze))


## A short buzz on big hits, slams and blasts, when Vibration is on (phones only).
func vibrate(ms: int) -> void:
	if settings.get("vibrate", true) and OS.has_feature("mobile") and args.is_empty():
		Input.vibrate_handheld(clampi(ms, 10, 200))


## The feedback link with this build's version and the phone model filled in.
func feedback_url() -> String:
	var v := String(ProjectSettings.get_setting("application/config/version", "?"))
	return FEEDBACK_URL.replace("{v}", v.uri_encode()).replace("{model}", OS.get_model_name().uri_encode())


func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	cf.save("user://settings.cfg")


func real_seconds() -> float:
	return (Time.get_ticks_msec() - _start_ms) / 1000.0


func _process(delta: float) -> void:
	var real := real_seconds()
	# Game processes last (process_priority): everything after this, until the next frame, is the engine/renderer
	_hb_ms = Time.get_ticks_msec()
	_mark = 0
	if _wd_stuck:
		_wd_stuck = false
		var d = JSON.parse_string(FileAccess.get_file_as_string(STUCK_PATH)) if FileAccess.file_exists(STUCK_PATH) else null
		if d is Dictionary:
			crumb("recovered from a %d ms freeze in %s" % [int(d.get("ms", 0)), d.get("mark", "?")])
		DirAccess.remove_absolute(STUCK_PATH)
	_tick_trail(delta)
	# fps sampling (after warm-up)
	_fps_t += delta / maxf(0.01, Engine.time_scale)
	if _fps_t >= 1.0:
		_fps_t = 0.0
		if real > 3.0:
			var f := Engine.get_frames_per_second()
			_fps_sum += f
			_fps_n += 1
			_min_fps = minf(_min_fps, f)
	# screenshots
	if _shot_dir != "" and DisplayServer.get_name() != "headless":
		if _shot_every > 0.0:
			_shot_t -= delta / maxf(0.01, Engine.time_scale)
			if args.has("shots-only"):     # draw just before each shot: films run many times faster without a GPU
				RenderingServer.render_loop_enabled = _shot_t < 0.4
			if _shot_t <= 0.0:
				_shot_t = _shot_every
				screenshot()
	if _quit_after > 0.0 and real >= _quit_after and not _quitting:
		quit_game()


func screenshot(tag := "") -> void:
	if _shot_dir == "" or DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	if vp == null:
		return
	var tex := vp.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null:
		return
	_shot_n += 1
	var nm := "shot_%04d%s.png" % [_shot_n, ("_" + tag) if tag != "" else ""]
	img.save_png(_shot_dir.path_join(nm))


func on_run_started(r: Run) -> void:
	run = r
	last_result = ""
	crumb("run start " + r.hero_id)


func on_prep() -> void:
	pass


func on_run_ended(res: String) -> void:
	last_result = res
	write_report()
	if autoplay:
		# give QA screenshots of the end screen, then exit
		get_tree().create_timer(3.0, true, false, true).timeout.connect(quit_game)


func avg_fps() -> float:
	if _fps_n == 0:
		return Engine.get_frames_per_second()
	return _fps_sum / _fps_n


func build_report() -> Dictionary:
	var rep := {"hero": arg("hero", ""), "result": "none", "wave_reached": 0, "level": 1, "gold_earned": 0, "kills": 0,
		"deaths": 0, "lives_left": 0, "duration_s": 0.0, "avg_fps": snappedf(avg_fps(), 0.1),
		"min_fps": snappedf(_min_fps if _min_fps < 1e8 else avg_fps(), 0.1), "errors": _logger.sink.duplicate() if _logger else []}
	if run != null and is_instance_valid(run):
		rep["hero"] = run.hero_id
		var res := run.result
		if res == "" or res == "quit":
			res = "in_progress" if res == "" else "quit"
		rep["result"] = res
		rep["wave_reached"] = maxi(run.max_wave_reached, 0)
		rep["level"] = run.hero.level
		# where a run that never finished stood (stalls): phase, hero, what is left alive
		rep["end_state"] = {"phase": run.phase, "wave_time": snappedf(run.wave_time, 0.1), "hero_pos": str(run.hero.pos.snapped(Vector3(0.1, 0.1, 0.1))),
			"foes": run.enemies.filter(func(e): return e.alive).map(func(e): return "%s@%s" % [e.kind, str(e.pos.snapped(Vector3(0.1, 0.1, 0.1)))]).slice(0, 8),
			"queued": run.spawn_queue.size(), "allies": run.companions.map(func(c): return "%s lv%d %s" % [c.hero_id, c.level, "down" if c.dead else "up"]),
			"duels": run.duel.record}
		rep["gold_earned"] = run.stats["gold_earned"]
		rep["kills"] = run.stats["kills"]
		rep["deaths"] = run.stats["deaths"]
		rep["lives_left"] = maxi(0, run.lives)
		rep["duration_s"] = snappedf(run.run_time, 0.1)
		rep["gold"] = run.gold
		rep["items"] = run.hero.items.map(func(it): return it["id"])
		rep["relics"] = run.hero.relics.duplicate()
		if run.delve:
			rep["delve"] = run.get_meta("delve_log", [])
		rep["ranks"] = run.hero.ranks.duplicate()
		rep["train"] = run.hero.train.duplicate()
		rep["tomes"] = run.hero.bonus.duplicate()
		rep["damage_by"] = run.stats["damage_by"].duplicate()
		rep["shield_blocks"] = run.stats.get("shield_blocks", 0)
		rep["shield_hits"] = run.stats.get("shield_hits", 0)
		rep["wave_log"] = run.get_meta("wave_log", [])
		rep["sim_ms_avg"] = snappedf(run.sim_us_sum / maxf(1.0, run.sim_frames) / 1000.0, 0.001)
		rep["sim_ms_max_busy"] = snappedf(run.sim_us_max_busy / 1000.0, 0.001)
		if soak != null and is_instance_valid(soak):
			rep["soak"] = soak.summary()
		rep["sim_ms_avg_busy"] = snappedf(run.sim_us_busy_sum / maxf(1.0, run.sim_busy_frames) / 1000.0, 0.001)
	elif last_result != "":
		rep["result"] = last_result
	return rep


func write_report() -> void:
	if _report_path == "":
		return
	var rep := build_report()
	var dir := _report_path.get_base_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(_report_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(rep, "  "))
		f.close()


func quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	write_report()
	_write_trail(false)
	get_tree().quit()


# ---------------------------------------------------------------- crash trail
## Breadcrumbs for crashes on phones: the last events are kept on disk while the app is in front, so a session
## that dies without a clean exit can be reported from the title screen on the next launch.
func crumb(what: String) -> void:
	if not _trail_on:
		return
	var w := 0
	if run != null and is_instance_valid(run):
		w = run.wave
	_trail.append("%7.2f w%d %s" % [real_seconds(), w, what])
	if _trail.size() > 40:
		_trail.remove_at(1)   # keep the "app start" line with the device and GPU
	_write_trail(true)


## Which part of the frame is running, for the freeze watchdog (index into MARKS).
func mark(code: int) -> void:
	_mark = code


func _watchdog() -> void:
	while _wd_run:
		OS.delay_msec(250)
		if not _wd_active:
			continue
		var gap := Time.get_ticks_msec() - _hb_ms
		if gap > 1500:
			_wd_stuck = true
			var f := FileAccess.open(STUCK_PATH, FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify({"ms": gap, "mark": MARKS[clampi(_mark, 0, MARKS.size() - 1)], "at": real_seconds()}))
				f.close()


func _exit_tree() -> void:
	_wd_run = false
	if _wd_thread and _wd_thread.is_started():
		_wd_thread.wait_to_finish()


## Counts an effect spawn for the next live snapshot.
func note_fx(fx_name: String) -> void:
	if _trail_on:
		_fx_recent[fx_name] = int(_fx_recent.get(fx_name, 0)) + 1


## Leaves crumbs 1, 10 and 60 frames after a risky moment, to tell a crash in the same frame from one in rendering.
func watch_frames(label: String) -> void:
	for n in [1, 10, 60]:
		_watch.append([n, "%s +%d frames" % [label, n]])


func _tick_trail(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _frame_ms > 0:
		_max_frame = maxi(_max_frame, now - _frame_ms)
	_frame_ms = now
	if not _watch.is_empty():
		var keep := []
		for w in _watch:
			w[0] -= 1
			if w[0] <= 0:
				crumb(w[1])
			else:
				keep.append(w)
		_watch = keep
	if run != null and is_instance_valid(run) and run.phase == "wave":
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = 5.0
			crumb("wave beat: %d enemies, %d bosses, hp %d, fps %d, rss %d MB" % [run.enemies.size(), run.boss_units.size(), int(run.hero.hp),
				int(Engine.get_frames_per_second()), rss_mb()])
		_live_t -= delta
		if _live_t <= 0.0:
			_live_t = 0.5
			var fxs := []
			for k in _fx_recent:
				fxs.append("%s x%d" % [k, _fx_recent[k]])
			_fx_recent.clear()
			_live.append("%7.2f w%d t%.1f: %d enemies, %d allies, %d corpses, %d projectiles, %d hazards, %d nodes, %.0f MB, rss %d MB, fps %d, longest frame %d ms | %s" % [
				real_seconds(), run.wave, run.wave_time, run.enemies.size(), run.allies.size(), run.corpses.size(), run.projs.size(),
				run.hazards.size(), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
				Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, rss_mb(), int(Engine.get_frames_per_second()), _max_frame, ", ".join(fxs)])
			_max_frame = 0
			if _live.size() > 6:
				_live.remove_at(0)
			_write_trail(true)


## Whole-process resident memory (MB) from /proc, which includes the GPU driver's allocations that Godot's own
## memory figure can't see; -1 where /proc isn't readable.
func rss_mb() -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return -1
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			return int(line.substr(6).strip_edges().split(" ")[0]) / 1024
	return -1


func _write_trail(open: bool) -> void:
	if not _trail_on:
		return
	var errs: Array = []
	if _logger:
		_logger.mutex.lock()
		errs = _logger.sink.slice(-10)
		_logger.mutex.unlock()
	var f := FileAccess.open(TRAIL_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"open": open, "trail": _trail, "live": _live, "errors": errs}))
		f.close()


func _load_prev_trail() -> void:
	if not _trail_on or not FileAccess.file_exists(TRAIL_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(TRAIL_PATH))
	if d is Dictionary and d.get("open", false):
		prev_crash = d
		prev_crash["log"] = _prev_log_tail(25)
		if FileAccess.file_exists(STUCK_PATH):
			var st = JSON.parse_string(FileAccess.get_file_as_string(STUCK_PATH))
			if st is Dictionary:
				prev_crash["stuck"] = st
	DirAccess.remove_absolute(STUCK_PATH)


## Last lines of the previous session's engine log (Godot rotates logs/godot.log to a timestamped name on start).
func _prev_log_tail(n: int) -> Array:
	var dir := DirAccess.open("user://logs")
	if dir == null:
		return []
	var newest := ""
	for fn in dir.get_files():
		if fn.ends_with(".log") and fn != "godot.log" and fn > newest:
			newest = fn
	if newest == "":
		return []
	var lines := FileAccess.get_file_as_string("user://logs/" + newest).split("\n", false)
	return Array(lines.slice(-n))


func crash_report_text() -> String:
	var out := ["Emberpit crash report"]
	out.append_array(prev_crash.get("trail", []))
	if prev_crash.has("stuck"):
		var st: Dictionary = prev_crash["stuck"]
		out.append("-- froze for %d ms in: %s (at %.2f)" % [int(st.get("ms", 0)), st.get("mark", "?"), float(st.get("at", 0.0))])
	var live: Array = prev_crash.get("live", [])
	if not live.is_empty():
		out.append("-- last moments")
		out.append_array(live)
	var errs: Array = prev_crash.get("errors", [])
	if not errs.is_empty():
		out.append("-- errors")
		out.append_array(errs)
	var lg: Array = prev_crash.get("log", [])
	if not lg.is_empty():
		out.append("-- log")
		out.append_array(lg)
	return "\n".join(out)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			_wd_active = false
			crumb("app paused / closing")
			_write_trail(false)
		NOTIFICATION_APPLICATION_RESUMED:
			_hb_ms = Time.get_ticks_msec()
			_wd_active = _trail_on
			crumb("app resumed")
