extends "res://tests/test_regressions.gd"
## Checks added by the 1.0 pass: text layout, sounds, saves, and the bugs found while going through 0.9.1.
##   godot --headless --path . res://tests/test_release.tscn
## Exit code 0 = all pass, 1 = failures.


func _main() -> void:
	await get_tree().process_frame
	Engine.time_scale = 1.0
	Profile.use_paths("user://test_profile.json", "user://test_saved_run.json")
	Profile.reset()
	await test_line_height()
	await test_freed_menu()
	test_every_sound_exists()
	await test_sound_moments()
	await test_vault_bursts()
	test_saves_survive_a_kill()
	_end_section()
	print("\n==== RESULT: %d passed, %d failed" % [passed, failed])
	for f in fails:
		print("FAILED: ", f)
	OS.remove_logger(_log)
	get_tree().quit(0 if failed == 0 else 1)


# ------------------------------------------------------------------ text layout
## A label's line height is the tallest of its font and ALL fallbacks: the bundled Arabic font alone made every line
## of every language 55% taller, which pushed prices, buttons and descriptions out of their frames.
func test_line_height() -> void:
	section("bundled fonts keep the line height of the main font")
	var base := ThemeDB.fallback_font
	var fb := base.fallbacks
	base.fallbacks = [] as Array[Font]
	var plain := base.get_height(40)
	base.fallbacks = fb
	check(fb.size() >= 7, "every script has its fallback font", str(fb.size()))
	check(base.get_height(40) <= plain + 1.0, "line height with fallbacks", "%.0f vs %.0f" % [base.get_height(40), plain])
	# Thai and Arabic stack marks above and below the letters, so their lines need more air than Latin ones
	var was := L.lang
	var gap := {}
	for code in ["en", "ar", "th", "ru"]:
		L.set_lang(code)
		gap[code] = UIK.theme().get_constant("line_spacing", "Label")
	L.set_lang(was)
	check(gap["ar"] > gap["en"] and gap["th"] > gap["en"], "Arabic and Thai lines get more spacing", str(gap))
	check(gap["ru"] == gap["en"], "back to normal after switching away", str(gap))


## A menu closed within 3 frames of opening (Back pressed twice, a run ending over the pause card) logged
## "Lambda capture at index 0 was freed" from Menus.shrink_to_fit.
func test_freed_menu() -> void:
	section("a menu closed right after it opened leaves no error behind")
	for i in 3:
		var m := Menus.settings_panel(func(): pass)
		get_tree().root.add_child(m)
		await get_tree().process_frame
		m.queue_free()
		for k in 5:
			await get_tree().process_frame


# ------------------------------------------------------------------ sounds
## Every sound the scripts ask for must exist: "slash" (Duelist, Nightblade, Skyspear) never had one.
func test_every_sound_exists() -> void:
	section("every sound the scripts play exists")
	var re := RegEx.create_from_string("(?:Audio\\.play|\\bsfx)\\(")
	# a literal that names a sound, not a key (tr["kind"]) or the right side of a test (== "vent")
	var lit := RegEx.create_from_string("(?<!\\[)(?<!== )\"([a-z_0-9]+)\"")
	var opt := RegEx.create_from_string("\"snd\": \"([a-z_0-9]+)\"")
	var missing := {}
	var n := 0
	for dir in ["res://scripts", "res://scripts/ui", "res://scripts/kits"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or f == "audio.gd":
				continue
			var src := FileAccess.get_file_as_string(dir.path_join(f))
			var ids := []
			for m in re.search_all(src):
				for q in lit.search_all(_first_arg(src, m.get_end())):
					ids.append(q.get_string(1))
			for m in opt.search_all(src):
				ids.append(m.get_string(1))
			for id in ids:
				n += 1
				if not Audio.SOUNDS.has(id):
					missing[id] = f
	check(n > 40, "found the sound calls", str(n))
	check(missing.is_empty(), "no silent sounds", str(missing))
	var no_file := []
	for id in Audio.SOUNDS:
		for path in Audio.files(id):
			if not ResourceLoader.exists(path):
				no_file.append(path)
	for id in Audio.AMBIENCE:
		if not ResourceLoader.exists(Audio.AMBIENCE[id][0]):
			no_file.append(id)
	check(no_file.is_empty(), "every sound has its files", str(no_file))
	var bad := []
	for table in [Audio.FX, Audio.SHOTS, Audio.SKILLS, Audio.SCHOOL, Audio.SWING]:
		for k in table:
			if not Audio.SOUNDS.has(table[k]):
				bad.append("%s -> %s" % [k, table[k]])
	check(bad.is_empty(), "the tables only name real sounds", str(bad))
	var mute := []
	for h in DB.HERO_ORDER:
		if not Audio.SCHOOL.has(h):
			mute.append(h)
		if not DB.HEROES[h]["ranged"] and not Audio.SWING.has(h):
			mute.append(h + " swing")
	for k in Audio.SKILLS:
		if not DB.SKILLS.has(k):
			mute.append("unknown skill " + k)
	check(mute.is_empty(), "every hero has a voice", str(mute))


## The text of a call's first argument, `from` being just after the opening bracket.
func _first_arg(src: String, from: int) -> String:
	var depth := 0
	for i in range(from, src.length()):
		var c := src[i]
		if c in "([{":
			depth += 1
		elif c in ")]}":
			depth -= 1
		if depth < 0 or (depth == 0 and c == ","):
			return src.substr(from, i - from)
	return ""


## What the player hears for the moments that matter.
func test_sound_moments() -> void:
	section("the right sound at the right moment")
	var r := make_run("duelist", 1)
	start_wave(r)
	kill_all(r)
	var heard := []
	var ear := func(id): heard.append(id)
	Audio.asked.connect(ear)
	var e: Enemy = r.spawn_enemy("skitterling", r.hero.pos + Vector3(0, 0, -1.5))
	e.max_hp = 5000.0
	e.hp = 5000.0
	r.damage(e, 50.0, r.hero, "Attack", "phys", {"attack": true, "crit": true, "melee": true})
	check("crit" in heard, "a critical hit rings", str(heard))
	heard.clear()
	r.damage(r.hero, r.hero.max_hp * 0.1, e, "Claws", "phys", {"melee": true})
	check("hurt" in heard, "a blow on the hero is heard", str(heard))
	heard.clear()
	r.hero.ranks[0] = 1
	r.hero.mana = 0.0
	r.try_cast(0)
	check("deny" in heard, "no mana: a refusal", str(heard))
	heard.clear()
	r.hero.mana = 500.0
	r.try_cast(0)
	check(Audio.SKILLS.get("riposte", Audio.SCHOOL["duelist"]) in heard, "a cast has its hero's voice", str(heard))
	heard.clear()
	r.damage(r.hero, 40.0, e, "Claws", "phys", {"melee": true})
	check("parry" in heard and not "hurt" in heard, "a parry rings instead of hurting", str(heard))
	heard.clear()
	r.kill(e, r.hero)
	check("foe_die" in heard, "a foe falls", str(heard))
	Audio.asked.disconnect(ear)
	await free_run(r)


# ------------------------------------------------------------------ Delve
func make_delve(hero: String, wave: int, seed_ := 3) -> Run:
	var r := Run.new()
	r.setup(hero, wave, Modes.config("delve", "hard", {"seed": seed_}))
	get_tree().root.add_child(r)
	r.weather.pin("clear")
	return r


## The first two bursts used to land together: the tick saw an empty vault and fired one at once, the timer fired another.
func test_vault_bursts() -> void:
	section("the vault sends its foes one burst at a time")
	var r := make_delve("ashwarden", 4)
	await get_tree().process_frame
	start_wave(r)
	var dv: Delve = r.delve
	kill_all(r)
	r.hero.pos = Delve.cell_pos(Delve._center(dv.vault["rect"]))
	r._step(1.0 / 30.0)
	check(dv.vault["state"] == "sealed", "the vault seals", String(dv.vault["state"]))
	var seen := 0
	var earlier: Array = []      # foes of the bursts before the current one
	var overlap := 0
	var first_at := -1.0
	var t := 0.0
	while t < 60.0 and dv.vault["state"] == "sealed":
		r.hero.hp = r.hero.max_hp
		r._step(1.0 / 30.0)
		t += 1.0 / 30.0
		var b := int(dv.vault["burst"])
		if b != seen:
			if first_at < 0.0:
				first_at = t
			seen = b
			overlap += earlier.filter(func(e): return e.alive).size()
			earlier.append_array(dv.vault["units"])
		elif t - first_at > 1.5 and int(t * 30.0) % 45 == 0:   # clear the room every 1.5 s
			for e in r.enemies.duplicate():
				if e.alive:
					r.kill(e, r.hero)
	check(first_at >= 1.0, "the first burst waits for the warning", "%.2f s" % first_at)
	check(seen == Delve.VAULT_BURSTS, "all bursts came", str(seen))
	check(overlap == 0, "no burst lands on top of the last one", "%d foes still alive" % overlap)
	check(earlier.size() > 6 and r.enemies.filter(func(e): return e.alive).is_empty(), "the vault opens only when everything is dead", str(earlier.size()))
	await free_run(r)


# ------------------------------------------------------------------ saves
## The phone can kill the app in the middle of a write: half a file must never cost the profile or the saved run.
func test_saves_survive_a_kill() -> void:
	section("a kill in the middle of a save keeps the progress")
	Profile.reset()
	Profile.d()["souls"] = 120
	Profile.save()
	Profile.d()["souls"] = 150
	Profile.save()
	_cut(Profile.path)
	Profile.use_paths(Profile.path, Profile.run_path)
	check(int(Profile.d()["souls"]) >= 120, "souls survive a half-written profile", str(Profile.d()["souls"]))
	Profile.save_run({"version": Profile.VERSION, "hero": "ashwarden", "wave": 6})
	Profile.save_run({"version": Profile.VERSION, "hero": "ashwarden", "wave": 7})
	_cut(Profile.run_path)
	check(int(Profile.load_run().get("wave", 0)) >= 6, "the saved run survives a half-written file", str(Profile.load_run()))
	Profile.clear_run()
	check(not Profile.has_run(), "a finished run leaves no copy behind")
	Profile.reset()


func _cut(path: String) -> void:
	var txt := FileAccess.get_file_as_string(path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(txt.substr(0, txt.length() / 2))
	f.close()
