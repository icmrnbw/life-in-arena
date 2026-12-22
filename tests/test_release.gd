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
	await test_particle_size()
	await test_damage_numbers_spread()
	await test_hints_can_be_read()
	await test_nothing_left_in_english()
	await test_wave_banner_says_it_once()
	test_projectiles_have_a_body()
	await test_spear_is_an_object()
	await test_potions_wait_for_the_fight()
	await test_meter_shows_its_own_color()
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


# ------------------------------------------------------------------ effects
## A billboard material drops the size each particle was given unless it is told to keep it: every spark, ember,
## rain splash and trail in the game was drawn a full metre wide (the "big bright blobs").
func test_particle_size() -> void:
	section("sparks and splashes are drawn at the size they were given")
	var seen := 0
	var wrong := []
	var holder := Node3D.new()
	add_child(holder)
	Art.set_fx_root(holder)
	for kind in ["heal", "level_up", "explosion", "teleport", "ring_burst", "zone", "ash_wall", "death_burst"]:
		Art.fx(kind, {"pos": Vector3.ZERO, "from": Vector3.ZERO, "to": Vector3(3, 0, 0), "radius": 2.0, "duration": 1.0})
	for kind in ["fire_bolt", "frost_bolt", "vial"]:
		holder.add_child(Art.create_projectile(kind))
	var fx := WeatherFxScript.new()
	holder.add_child(fx)
	fx.setup(holder)
	for p in holder.find_children("*", "CPUParticles3D", true, false):
		var m := (p as CPUParticles3D).material_override as BaseMaterial3D
		if m == null or m.billboard_mode != BaseMaterial3D.BILLBOARD_PARTICLES:
			continue
		seen += 1
		if not m.billboard_keep_scale:
			wrong.append(str(p.get_parent().name) + "/" + str(p.name))
	check(seen > 10, "found the particle systems", str(seen))
	check(wrong.is_empty(), "each keeps its own size", "%d of %d: %s" % [wrong.size(), seen, str(wrong.slice(0, 5))])
	Art.set_fx_root(null)
	holder.queue_free()
	await get_tree().process_frame


const WeatherFxScript := preload("res://art/weather_fx.gd")


## Ten hits on one crowd used to print ten numbers on top of each other: an unreadable blot.
func test_damage_numbers_spread() -> void:
	section("numbers that pop up together do not cover each other")
	var r := make_run("ashwarden", 1)
	start_wave(r)
	await get_tree().process_frame
	for i in 8:
		r.fx("damage_number", {"pos": r.hero.pos + Vector3(0.1 * i, 2.0, -0.05 * i), "amount": 43, "crit": i == 4})
	var cam := get_viewport().get_camera_3d()
	check(cam != null, "a camera to measure with")
	var boxes: Array[Rect2] = []
	for n in Art._get_fx_root().get_children():
		if str(n.get("kind")) == "damage_number":
			boxes.append(n.data["box"])
	check(boxes.size() == 8, "all eight are shown", str(boxes.size()))
	var hits := 0
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			if boxes[i].grow(-2.0).intersects(boxes[j]):
				hits += 1
	check(hits == 0, "none overlaps another", "%d pairs" % hits)
	free_run(r)


## A hint was on screen for 1.6 s whatever its length, up to three at once in the middle of the fight.
func test_hints_can_be_read() -> void:
	section("long hints come one at a time and stay long enough to read")
	var r := make_run("ashwarden", 1)
	var hud = r.hud
	if hud == null:
		hud = load("res://scripts/ui/hud.gd").new()
		r.add_child(hud)
		hud.setup(r)
	var a := "Iron Hulk! Plate armor turns weapons aside, but spells melt it. Magic heroes, take this one."
	var b := "Hexed! Hexcaster bolts halve your healing. They are slow: sidestep them or hide behind pillars and barrels."
	hud.banner_box.visible = false
	hud.show_toast(a, Color.GOLD)
	hud.show_toast(b, Color.GOLD)
	hud.show_toast("Not enough mana", Color.SKY_BLUE)
	hud.tick_hints(0.02)
	check(hud.hint_pill.visible and hud.hint_label.text == L.t(a), "the first hint is up", hud.hint_label.text)
	check(hud.toast_box.get_child_count() == 1, "short feedback does not wait for it", str(hud.toast_box.get_child_count()))
	hud.tick_hints(3.5)
	check(hud.hint_label.text == L.t(a), "90 letters are still there after 3.5 s", hud.hint_label.text)
	var t := 0.0
	while hud.hint_label.text != L.t(b) and t < 6.0:
		hud.tick_hints(0.1)
		t += 0.1
	check(hud.hint_label.text == L.t(b), "then the second one", "%.1f s" % t)
	hud.show_banner("Wave 2", "")
	hud.show_toast("Warding elites shield nearby foes. Kill the warder first!", Color.GOLD)
	for i in 120:
		hud.tick_hints(0.1)
	check(not hud.hint_pill.visible, "a hint waits while a big banner is up")
	# the shop covers the HUD: what happened there is said in its header (toasts used to pop up behind it)
	hud.open_shop()
	r.gold = 5000
	hud.shop.selected = "iron_knuckles"
	hud.shop._buy("")
	check(hud.shop.note.text.contains(L.t(DB.ITEMS["iron_knuckles"]["name"])), "buying is confirmed in the shop", hud.shop.note.text)
	r.gold = 0
	hud.shop._buy("")
	check(hud.shop.note.text == L.t("Not enough gold"), "and so is a refusal", hud.shop.note.text)
	hud.close_shop()
	await free_run(r)
	# the same tip in every run is noise for someone who has played for a week
	Profile.d()["hints"].clear()
	var shown := 0
	for i in 5:
		var q := make_run("ashwarden", 1)
		q.toast_requested.connect(func(_t, _c): shown_hints.append(1))
		shown_hints.clear()
		q.hint_once("hex", a)
		q.hint_once("hex", a)
		shown += shown_hints.size()
		await free_run(q)
	check(shown == Run.HINT_RUNS, "a tip shows in the first runs only", str(shown))


var shown_hints := []


## Short words that kits and foes draw themselves (skill labels, meters, floating words, damage tags) were never
## collected for translation: a Russian player read "SWAP", "Poise 2 / 5", "Resisted", "Ashwarden (ally)".
func test_nothing_left_in_english() -> void:
	section("words drawn by kits, foes and the end screen are translated too")
	var was := L.lang
	L.set_lang("ru")
	var seen := {}
	var see := func(text: String, where: String) -> void:
		if text.strip_edges() != "" and not seen.has(L.t(text)):
			seen[L.t(text)] = where
	for id in DB.HERO_ORDER:
		var r := make_run(id, 9)
		r.toast_requested.connect(func(t, _c): see.call(t, id + " toast"))
		r.banner_requested.connect(func(t, sub): see.call(t, id + " banner"); see.call(sub, id + " banner"))
		start_wave(r)
		power_up(r.hero)
		for i in 150:
			if i % 25 == 0:
				cast_all(r)
			r.hero.hp = r.hero.max_hp
			r._step(1.0 / 15.0)
			for slot in 4:
				see.call(r.hero.kit.skill_label(slot), id + " skill label")
			see.call(String(r.hero.kit.hud_meter().get("label", "")), id + " meter")
		for tag in r.stats["damage_by"]:
			see.call(Menus.source_name(tag), id + " damage")
		if id == "duelist":
			r.hero.kit.parry_t = 0.5
			see.call(String(r.hero.kit.hud_meter().get("label", "")), id + " parry")
		await free_run(r)
	see.call(Menus.source_name("Ashwarden (ally)"), "allies")
	see.call("Weak!", "foes")
	see.call("Resisted", "foes")
	var latin := RegEx.create_from_string("[A-Za-z]{2,}")
	var left := []
	for w in seen:
		var rest: String = w
		for id in DB.HERO_ORDER:
			rest = rest.replace(DB.HEROES[id]["name"], "")
		if latin.search(rest):
			left.append("%s (%s)" % [w, seen[w]])
	L.set_lang(was)
	check(seen.size() > 60, "the words were collected", str(seen.size()))
	check(left.is_empty(), "none of them is English", "\n         ".join(left))


# --- "Bloodthirsty · Bloodthirsty": waves named after their twist said it twice ---
func test_wave_banner_says_it_once() -> void:
	section("wave banners: a wave named after its twist")
	var twice := []
	var r := make_run("ashwarden", 1)
	var got := [""]
	r.banner_requested.connect(func(_t, sub): got[0] = sub)
	for w in DB.WAVES:
		r.phase = "prep"
		r.wave = w
		got[0] = ""
		start_wave(r)
		var parts: Array = Array(String(got[0]).split("  ·  "))
		if parts.size() > 1 and parts[0] == parts[1]:
			twice.append("%d: %s" % [w, got[0]])
		for e in r.enemies.duplicate():
			e.queue_free()
		r.enemies.clear()
		r.spawn_queue.clear()
	check(twice.is_empty(), "a wave named after its twist says it once", ", ".join(twice))
	await free_run(r)


# --- Bolts were balls of added light: eight Matron orbs melted into one white blob that hid the fight ---
func test_projectiles_have_a_body() -> void:
	section("projectiles: a solid body that reads on any floor, light only around it")
	for kind in ["fire_bolt", "spit", "hex_bolt", "boss_orb", "hero_bolt", "bullet", "crossbow_bolt", "spirit_lance", "grave_bolt", "blood_bolt", "dagger", "frost_bolt", "vial", "time_bolt"]:
		var p := Art.create_projectile(kind)
		var body := (p.core as MeshInstance3D).material_override as ShaderMaterial
		check(not body.shader.code.contains("blend_add"), kind + ": the body is solid")
		p.free()


# --- Skyspear's whole kit is about where her spear is, but it lay as a flag on the ground while she still held one ---
func test_spear_is_an_object() -> void:
	section("Skyspear: the spear leaves her hand, stands where it lands and comes back")
	var r := make_run("skyspear", 1)
	start_wave(r)
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])   # nobody comes, and the wave stays open
	r.hero.ranks = [1, 1, 1, 1]
	var seen := func(kind: String) -> int:
		return get_tree().root.find_children("*", "Node3D", true, false).filter(func(n): return n.get("kind") == kind and n.get("stopping") == false and not n.is_queued_for_deletion()).size()
	check(r.hero.node.weapon_shown, "in her hand at first")
	r.hero.kit.cast(0, {"dir": Vector3(1, 0, 0)})
	await steps(r, 2)
	check(not r.hero.node.weapon_shown, "thrown: her hand is empty")
	check(seen.call("spear_fly") == 1, "thrown: a spear in the air")
	await steps(r, 40)
	check(seen.call("spear_planted") == 1 and seen.call("spear_fly") == 0, "landed: it stands in the ground", "%d planted, %d in the air" % [seen.call("spear_planted"), seen.call("spear_fly")])
	r.hero.kit.cast(1, {})
	await steps(r, 2)
	check(seen.call("spear_planted") == 0 and seen.call("spear_fly") == 1, "Recall: it flies")
	await steps(r, 40)
	check(r.hero.node.weapon_shown and seen.call("spear_fly") == 0, "Recall: back in her hand")
	r.hero.kit.cast(3, {"point": r.hero.pos + Vector3(4, 0, 0)})
	await steps(r, 60)
	check(seen.call("spear_planted") == 6, "Skyfall: six spears stand in the ground", str(seen.call("spear_planted")))
	r.hero.kit.on_wave_end()
	await steps(r, 20)
	check(seen.call("spear_planted") == 0, "the wave's end clears them")
	await free_run(r)


# --- A tap on an item slot in camp drank the potion next to the fountain that heals for free ---
func test_potions_wait_for_the_fight() -> void:
	section("potions: not in camp, and no buttons for them there")
	var r := make_run("ashwarden", 2)
	r.hero.items = [{"id": "healing_draught", "cd": 0.0, "charges": 3}, {"id": "mana_draught", "cd": 0.0, "charges": 1}]
	r.hero.hp = 10.0
	check(r.hero.in_camp and not r.use_item(0) and int(r.hero.items[0]["charges"]) == 3, "a potion tapped in camp stays in the bag")
	r.hud.controls._process(0.0)
	check(not r.hud.controls.item_buttons[0].visible, "no item buttons in camp")
	start_wave(r)
	r.hero.hp = 10.0
	r.hud.controls._process(0.0)
	check(r.hud.controls.item_buttons[0].visible and r.hud.controls.item_buttons[1].visible, "the buttons are there in the fight")
	check(r.use_item(0) and int(r.hero.items[0]["charges"]) == 2, "and the potion works")
	await free_run(r)


# --- Rage was a muddy green: its orange was multiplied into the teal of Riftdancer's Flow bar ---
func test_meter_shows_its_own_color() -> void:
	section("the hero's meter is drawn in its own colour")
	for id in ["vanguard", "sanguine", "duelist", "sunspeaker"]:
		var r := make_run(id, 1)
		r.hud._process(0.0)
		var fill: StyleBoxTexture = r.hud.meter_bar.get_theme_stylebox("fill")
		var img := fill.texture.get_image()
		var shown: Color = img.get_pixel(img.get_width() / 2, img.get_height() / 2) * fill.modulate_color * r.hud.meter_bar.self_modulate
		var want: Color = r.hero.kit.hud_meter()["color"]
		check(absf(shown.h - want.h) < 0.04 and shown.v > 0.6, "%s: %s for %s" % [id, shown.to_html(false), want.to_html(false)])
		await free_run(r)
