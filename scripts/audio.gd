extends Node
## Sounds, music and ambience.
## Sound effects: res://audio/sfx, rendered by tools/make_sfx.py. All files are equally loud; SOUNDS sets the mix.
## Music: three original looping tunes (res://audio/music, rendered by tools/compose_music.py), picked from the
## game state and crossfaded: tavern tune on the title and in camp, battle tune in waves, boss tune on boss waves.
## Ambience under it: the bonfire on the title and in camp, rain, wind, the Undercroft's drips.

signal asked(id: String)   # a sound was requested (also without an audio device: tests listen to this)

const SFX := "res://audio/sfx/"

## id: [variants, volume dB, shortest gap between two plays ms, pitch spread]
const SOUNDS := {
	# interface
	"click": [1, -15.0, 40, 0.05], "deny": [1, -13.0, 200, 0.02], "buy": [1, -10.0, 60, 0.04], "sell": [1, -10.0, 60, 0.05],
	"rank": [1, -10.0, 60, 0.0], "level_up": [1, -7.0, 200, 0.0], "item": [1, -9.0, 100, 0.03], "relic": [1, -7.0, 400, 0.0],
	"gold": [2, -21.0, 90, 0.08], "count": [1, -14.0, 60, 0.0],
	# blows
	"hit": [4, -11.0, 70, 0.07], "slash": [3, -16.0, 80, 0.07], "swing": [2, -15.0, 80, 0.07], "crit": [2, -8.0, 90, 0.05],
	"impact": [3, -17.0, 70, 0.10], "hurt": [3, -10.0, 170, 0.06], "block": [2, -11.0, 120, 0.06], "parry": [1, -6.0, 80, 0.05],
	"foe_die": [4, -14.0, 70, 0.12], "big_die": [1, -6.0, 200, 0.06],
	# shots
	"shot_fire": [2, -14.0, 70, 0.07], "shot_ice": [2, -14.0, 70, 0.07], "shot_magic": [2, -15.0, 70, 0.07], "shot_time": [2, -15.0, 70, 0.06],
	"shot_bow": [2, -13.0, 70, 0.06], "shot_gun": [3, -12.0, 60, 0.06], "shot_spit": [2, -14.0, 70, 0.08], "shot_throw": [2, -14.0, 70, 0.08],
	"shot_foe": [2, -19.0, 140, 0.08],
	# casts
	"cast": [1, -9.0, 80, 0.04], "cast_fire": [1, -8.0, 80, 0.04], "cast_ice": [1, -9.0, 80, 0.04], "cast_storm": [1, -9.0, 80, 0.04],
	"cast_swarm": [1, -11.0, 80, 0.05], "cast_shadow": [1, -9.0, 80, 0.04], "cast_holy": [1, -9.0, 80, 0.02], "cast_blood": [1, -8.0, 80, 0.04],
	"cast_time": [1, -9.0, 80, 0.03], "cast_stone": [1, -8.0, 80, 0.05], "cast_steel": [1, -9.0, 80, 0.05], "cast_soul": [1, -9.0, 80, 0.04],
	"cast_tech": [1, -9.0, 80, 0.05], "cast_beast": [1, -9.0, 80, 0.06], "shift": [1, -8.0, 120, 0.03],
	# the pit
	"slam": [2, -9.0, 90, 0.06], "explode": [2, -9.0, 90, 0.06], "barrel": [3, -10.0, 80, 0.07], "knock": [2, -13.0, 80, 0.08],
	"orb": [1, -13.0, 120, 0.06], "beam": [1, -12.0, 200, 0.03], "teleport": [1, -12.0, 90, 0.05], "portal": [2, -17.0, 160, 0.10],
	"heal": [1, -13.0, 250, 0.03], "shatter": [2, -11.0, 90, 0.06], "zap": [2, -11.0, 90, 0.06], "trap": [2, -10.0, 80, 0.05],
	"blood": [2, -14.0, 90, 0.08], "soul": [2, -17.0, 120, 0.08], "hatch": [2, -15.0, 90, 0.10], "telegraph": [1, -17.0, 220, 0.06],
	"rumble": [1, -8.0, 400, 0.05], "seal": [1, -8.0, 400, 0.03], "chest": [1, -8.0, 300, 0.0], "shrine": [1, -8.0, 300, 0.0],
	"stairs": [1, -8.0, 400, 0.0], "thunder": [2, -9.0, 300, 0.06],
	# voices of war
	"wave": [1, -7.0, 500, 0.0], "warcry": [1, -8.0, 200, 0.04], "roar": [2, -8.0, 400, 0.06], "boss": [1, -5.0, 500, 0.0],
	"gong": [1, -8.0, 400, 0.0], "clear": [1, -8.0, 500, 0.0], "victory": [1, -6.0, 900, 0.0], "defeat": [1, -6.0, 900, 0.0],
	"death": [1, -6.0, 500, 0.0], "heartbeat": [1, -13.0, 400, 0.0],
}

## The sound of an effect (Run.fx); a call can pass its own as opts["snd"] ("" = silent).
const FX := {
	"teleport": "teleport", "slam": "slam", "explosion": "explode", "sacrifice_explosion": "explode", "shatter": "shatter",
	"heal": "heal", "fountain_heal": "heal", "trap_snap": "trap", "gold": "gold", "blood_burst": "blood", "rift_strike": "slash",
	"form_shift": "shift", "brood_hatch": "hatch", "soul_wisp": "soul", "telegraph_circle": "telegraph", "telegraph_line": "telegraph",
	"bloater_pool": "shot_spit",
}

## The sound of a projectile leaving (Run.fire_projectile).
const SHOTS := {
	"fire_bolt": "shot_fire", "frost_bolt": "shot_ice", "hero_bolt": "shot_magic", "time_bolt": "shot_time", "grave_bolt": "soul",
	"crossbow_bolt": "shot_bow", "bullet": "shot_gun", "spit": "shot_spit", "vial": "shot_throw", "dagger": "shot_throw",
	"hex_bolt": "shot_foe", "boss_orb": "orb",
}

## What each hero's skills sound like unless SKILLS says otherwise.
const SCHOOL := {
	"ashwarden": "cast_fire", "riftdancer": "cast_shadow", "hivemother": "cast_swarm", "sanguine": "cast_blood", "snarewright": "cast_tech",
	"twinhide": "cast_soul", "gravekeeper": "cast_soul", "stoneshaper": "cast_stone", "gunsmith": "cast_tech", "sunspeaker": "cast_holy",
	"duelist": "cast_steel", "vanguard": "warcry", "nightblade": "cast_shadow", "skyspear": "cast_steel", "frostweaver": "cast_ice",
	"stormcaller": "cast_storm", "alchemist": "shot_throw", "chronomancer": "cast_time",
}
const SKILLS := {
	"tether_pull": "cast_steel", "slip": "teleport", "rift_cascade": "cast_steel", "brood": "hatch", "crimson_cleave": "swing",
	"moonwell": "heal", "shift": "shift", "twin_fury": "cast_beast", "grave_chill": "cast_ice", "avalanche": "rumble", "quake": "slam",
	"scattershot": "shot_gun", "mortar": "shot_gun", "sunbeam": "beam", "lunge": "slash", "feint": "slash", "shield_bash": "block",
	"iron_will": "cast_steel", "fan_of_knives": "shot_throw", "hurl_spear": "swing", "vault": "swing", "chain_lightning": "zap",
	"storm_step": "zap", "elixir": "item", "golden_touch": "sell",
}
## A melee hero's weapon cutting the air.
const SWING := {
	"ashwarden": "swing", "riftdancer": "slash", "sanguine": "swing", "stoneshaper": "swing", "duelist": "slash", "vanguard": "swing",
	"nightblade": "slash", "skyspear": "slash",
}
## The four skills of a hero share a voice at different pitches; the ultimate is the deepest.
const SLOT_PITCH := [1.0, 1.09, 0.94, 0.82]

const MUSIC := {"menu": "res://audio/music/menu.ogg", "battle": "res://audio/music/battle.ogg", "boss": "res://audio/music/boss.ogg"}
const MUSIC_DB := -9.0
const AMBIENCE := {
	"fire": [SFX + "amb_fire.wav", -21.0], "rain": [SFX + "amb_rain.wav", -23.0], "wind": [SFX + "amb_wind.wav", -21.0],
	"cave": [SFX + "amb_cave.wav", -19.0],
}
## Big moments push the music back for a while (seconds).
const DUCK := {"boss": 3.0, "victory": 4.0, "defeat": 4.2, "clear": 1.8, "wave": 1.6, "death": 2.2, "relic": 1.6, "level_up": 0.8}

const VOICES := 18
const PAN := 0.45

var music_id := ""
var _streams := {}       # id -> [AudioStream]
var _to_load: Array = []
var _players: Array = []
var _next := 0
var _last := {}
var _music: Fader
var _ambience: Fader
var _check := 0.0
var _duck := 0.0


## Two players that fade into each other.
class Fader:
	var players: Array = []
	var gain := [0.0, 0.0]
	var db := [0.0, 0.0]
	var cur := 0
	var id := ""
	var hold := 0.0   # silence before the next one fades in

	func _init(parent: Node) -> void:
		for i in 2:
			var p := AudioStreamPlayer.new()
			p.volume_db = -80.0
			parent.add_child(p)
			players.append(p)

	func switch(new_id: String, stream: AudioStream, volume: float, wait := 0.0) -> void:
		id = new_id
		if stream == null:
			return
		hold = wait
		cur = 1 - cur
		gain[cur] = 0.0
		db[cur] = volume
		var p: AudioStreamPlayer = players[cur]
		p.stream = stream
		p.volume_db = -80.0
		p.play()

	func tick(delta: float, on: bool, level: float, volume: float) -> void:
		hold = maxf(0.0, hold - delta)
		for i in 2:
			var p: AudioStreamPlayer = players[i]
			var target := level if i == cur and on and id != "" and hold <= 0.0 else 0.0
			gain[i] = move_toward(gain[i], target, delta / (2.0 if target > gain[i] else 1.2))
			if gain[i] <= 0.0:
				if p.playing and (i != cur or not on or id == ""):
					p.stop()
				continue
			if i == cur and p.stream and not p.playing:
				p.play()
			p.volume_db = linear_to_db(gain[i] * maxf(0.001, volume)) + db[i]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	_add_buses()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = Fader.new(self)
	_ambience = Fader.new(self)
	_to_load = SOUNDS.keys()


## Left, middle and right for sounds in the pit, and a ceiling over everything so a crowded fight never crackles.
func _add_buses() -> void:
	for side in [["SfxL", -PAN], ["SfxR", PAN]]:
		var n := AudioServer.bus_count
		AudioServer.add_bus(n)
		AudioServer.set_bus_name(n, side[0])
		AudioServer.set_bus_send(n, "Master")
		var pan := AudioEffectPanner.new()
		pan.pan = side[1]
		AudioServer.add_bus_effect(n, pan)
	var top := AudioEffectHardLimiter.new()
	top.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, top)


func _process(delta: float) -> void:
	if _music == null:
		return
	for i in mini(3, _to_load.size()):   # a few files per frame, so the start stays smooth
		_stream(_to_load.pop_back())
	_check -= delta
	if _check <= 0.0:
		_check = 0.25
		var want := _wanted_music()
		if want != music_id:
			_switch_music(want)
		var amb := _wanted_ambience()
		if amb != _ambience.id:
			var a: Array = AMBIENCE.get(amb, ["", 0.0])
			_ambience.switch(amb, _loop(a[0]) if amb != "" else null, a[1])
	_duck = maxf(0.0, _duck - delta)
	var paused := get_tree().paused
	_music.tick(delta, Game.settings.get("music", true), 0.45 if paused or _duck > 0.0 else 1.0, float(Game.settings.get("music_vol", 80)) / 100.0)
	_ambience.tick(delta, Game.settings.get("sound", true), 0.4 if paused else 1.0, _sound_volume())


func _sound_volume() -> float:
	return clampf(float(Game.settings.get("sound_vol", 100)) / 100.0, 0.0, 1.0)


func _run() -> Node:
	var main := get_tree().current_scene
	if main == null or not ("run" in main):
		return null
	var r = main.get("run")
	return r if r != null and is_instance_valid(r) else null


## Which tune fits right now: the run's phase decides (boss waves get their own), anything else is the title.
func _wanted_music() -> String:
	var r = _run()
	if r == null or r.result != "":
		return "menu"
	match String(r.phase):
		"wave", "dead":
			return "boss" if r.boss_title != "" else "battle"
		"clear", "victory_wait":
			return music_id  # let the fight tune ring out through the cleared banner
	return "menu"


func _wanted_ambience() -> String:
	var r = _run()
	if r == null or r.result != "":
		return "fire"
	if r.hero == null or r.weather == null:
		return ""
	if r.weather.id in ["rain", "storm"]:
		return "rain"
	if r.weather.id in ["gale", "fog"]:
		return "wind"
	if r.hero.in_camp:
		return "fire"
	if r.delve:
		return "cave"
	return "wind" if Maps.theme() == "frost" else ""


func _switch_music(id: String) -> void:
	var from := music_id
	music_id = id
	Game.crumb("music " + id)
	if id == "":
		return
	# a fight ending (camp, end screen) leaves a short breath before the tavern tune; fights cut in right away
	_music.switch(id, _loop(MUSIC[id]), MUSIC_DB, 2.0 if id == "menu" and from != "" else 0.0)


func _loop(path: String) -> AudioStream:
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s


## The files of a sound: one, or its variants _1, _2, ...
func files(id: String) -> Array:
	var n: int = SOUNDS[id][0]
	if n == 1:
		return [SFX + id + ".wav"]
	return range(1, n + 1).map(func(i): return "%s%s_%d.wav" % [SFX, id, i])


func _stream(id: String) -> AudioStream:
	if not _streams.has(id):
		_streams[id] = files(id).map(func(path): return load(path))
	return _streams[id].pick_random()


## Plays a sound. db: louder / quieter than its place in the mix; pan: -1 left .. 1 right.
func play(id: String, db := 0.0, pitch := 1.0, pan := 0.0) -> void:
	asked.emit(id)
	if _players.is_empty() or not SOUNDS.has(id):
		return
	var volume := _sound_volume()
	if not Game.settings.get("sound", true) or volume <= 0.0:
		return
	var s: Array = SOUNDS[id]
	var now := Time.get_ticks_msec()
	if now - int(_last.get(id, -10000)) < int(s[2]):
		return
	_last[id] = now
	_duck = maxf(_duck, float(DUCK.get(id, 0.0)))
	var p := _free_player()
	p.stream = _stream(id)
	p.bus = "SfxL" if pan < -0.35 else ("SfxR" if pan > 0.35 else "Master")
	p.volume_db = float(s[1]) + db + linear_to_db(volume)
	p.pitch_scale = maxf(0.1, pitch * randf_range(1.0 - float(s[3]), 1.0 + float(s[3])))
	p.play()


## A silent player if there is one, else the one that has been playing longest.
func _free_player() -> AudioStreamPlayer:
	for i in _players.size():
		var k := (_next + i) % _players.size()
		if not _players[k].playing:
			_next = (k + 1) % _players.size()
			return _players[k]
	_next = (_next + 1) % _players.size()
	return _players[_next - 1]


## What a skill sounds like: its own sound, or its hero's voice.
func skill_sound(hero_id: String, skill: String) -> String:
	return SKILLS.get(skill, SCHOOL.get(hero_id, "cast"))
