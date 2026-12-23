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
	await test_dungeon_walls_are_solid()
	await test_nobody_leaves_a_sealed_vault()
	await test_walls_push_out_never_in()
	await test_shove_looks_for_something_hard()
	await test_stunned_bodies_still_fly()
	await test_backstab_kill_readies_shadowstep()
	await test_cascade_on_a_lone_boss()
	await test_toasts_can_be_read()
	await test_recommended_build_never_dead_ends()
	await test_items_for_casters()
	await test_voidglass_beats_spellward()
	await test_death_names_the_killer()
	await test_level_up_says_what_you_get()
	await test_sanctum_shelters()
	await test_sanctum_throws_foes_back()
	await test_ridge_stops_bolts()
	await test_brood_grows_with_rank()
	await test_crowd_separation()
	await test_barrel_lookups()
	await test_nobody_sticks_in_the_barrels()
	await test_foes_walk_round_a_fallen_pillar()
	await test_foes_come_from_anywhere()
	await test_nobody_is_walled_in()
	await test_poses_reach_the_skeleton()
	await test_square_screens_see_as_much()
	await test_normal_grows_into_the_waves()
	await test_deeper_is_meaner()
	await test_deep_packs_are_bigger()
	await test_training_never_gets_stuck()
	await test_endless_lives_in_the_shop()
	await test_stone_opens_over_the_hero()
	await test_hud_counts_only_real_foes()
	await test_drawn_ahead()
	await test_ladder_starts_gentle()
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


# --- Dashes, thrown spears, boulders and shoved bodies only knew the arena's pillars: in Delve they went through rock ---
func test_dungeon_walls_are_solid() -> void:
	section("Delve's walls stop dashes, spears, boulders and shoved bodies")
	for c in [["riftdancer", 0], ["duelist", 1], ["sanguine", 1], ["stormcaller", 2], ["skyspear", 0], ["twinhide", 1]]:
		var r := make_delve(c[0], 4)
		await get_tree().process_frame
		start_wave(r)
		kill_all(r)
		var at := _wall_up(r)
		power_up(r.hero)
		r.hero.pos = at
		if c[0] == "twinhide" and not r.hero.kit.beast():
			r.try_cast(3)
			for i in 20:
				r._step(1.0 / 30.0)
			r.hero.pos = at
		r.hero.facing = Vector3(0, 0, -1)
		r.hero.cds = [0.0, 0.0, 0.0, 0.0]
		check(r.try_cast(c[1], {"dir": Vector3(0, 0, -1), "point": at + Vector3(0, 0, -6)}), "%s dashes" % c[0])
		for i in 30:
			r._step(1.0 / 30.0)
		var end: Vector3 = r.hero.pos if c[0] != "skyspear" else r.hero.kit.spear.get("pos", Vector3.INF)
		check(r.delve.los(at, end), "%s stays on this side of the wall" % c[0], "%s -> %s" % [at, end])
		await free_run(r)
	var s := make_delve("stoneshaper", 4)
	await get_tree().process_frame
	start_wave(s)
	kill_all(s)
	var from := _wall_up(s)
	power_up(s.hero)
	s.hero.pos = from + Vector3(0, 0, 1.0)
	var e := s.spawn_enemy("gnawer", from + Vector3(0, 0, -0.6), 4)
	var far := s.spawn_enemy("gnawer", from + Vector3(0, 0, -8.0), 4)
	for u in [e, far]:
		u.max_hp = 1e6
		u.hp = 1e6
		u.stun_t = 5.0
	s.try_cast(0, {"dir": Vector3(0, 0, -1), "point": e.pos})
	for i in 20:
		s._step(1.0 / 30.0)
	check(s.stats["damage_by"].has("Impact"), "a foe shoved into the rock takes the impact", str(s.stats["damage_by"].keys()))
	var before := far.hp
	s.try_cast(3, {"dir": Vector3(0, 0, -1), "point": far.pos})
	for i in 40:
		s._step(1.0 / 30.0)
	check(s.stats["damage_by"].has("Avalanche") and far.hp == before, "the boulder breaks on the wall", "%.0f" % (before - far.hp))
	await free_run(s)


## A wall two cells thick across the start room; returns a floor point just south of it, with floor on both sides.
func _wall_up(r: Run) -> Vector3:
	var dv: Delve = r.delve
	var room: Rect2i = dv.rooms[0]["rect"]
	var mid := Delve._center(room)
	for i in range(room.position.x - 1, room.end.x + 1):
		for j in [mid.y - 1, mid.y - 2]:
			dv.solid[j * Delve.W + i] = 1
	for j in [mid.y - 3, mid.y - 4, mid.y - 5]:
		dv.solid[j * Delve.W + mid.x] = 0
	return Delve.cell_pos(mid)


# --- A blink out of the sealed vault (Rift Cascade, a swap with an afterimage) left the depth without an end ---
func test_nobody_leaves_a_sealed_vault() -> void:
	section("the sealed vault keeps the hero in")
	var r := make_delve("riftdancer", 4)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	var dv: Delve = r.delve
	var rect: Rect2i = dv.vault["rect"]
	r.hero.pos = Delve.cell_pos(Delve._center(rect))
	r._step(1.0 / 30.0)
	check(dv.vault["state"] == "sealed", "the vault seals")
	r.hero.pos = dv.start_pos
	for i in 12:
		r._step(1.0 / 30.0)
	check(rect.has_point(Delve.cell_of(r.hero.pos)), "the hero is back inside", str(r.hero.pos))
	await free_run(r)


# --- A body pressed exactly against the rock was pulled up to 80 cm into it, out of reach of every bolt; one pressed a
# --- little deeper hopped to the middle of the nearest cell; a sleeping captain could stand in the wall from the start ---
func test_walls_push_out_never_in() -> void:
	section("the dungeon's walls push bodies out, never in")
	var r := make_delve("ashwarden", 18, 15)
	await get_tree().process_frame
	start_wave(r)
	var dv: Delve = r.delve
	var u := Unit.new()
	var tried := 0
	var sunk := 0
	var worst := 0.0        # how far a body standing on the floor was moved, beyond its own radius
	var hop := 0.0          # ... and one pressed 10 cm into the rock
	var example := ""
	for j in range(1, Delve.H - 1):
		for i in range(1, Delve.W - 1):
			var c := Vector2i(i, j)
			if dv.is_solid(c) or not dv.solid_at(Delve.cell_pos(c), 1.5):
				continue
			for rad: float in [0.38, 0.5, 0.75]:
				u.radius = rad
				for o: Vector2 in [Vector2(-1, 0), Vector2(-1, -1), Vector2(-0.9995, 0.3), Vector2(0.9995, 0.3), Vector2(0.3, -1), Vector2(0.3, 0.9995),
						Vector2(0.9995, 0.9995), Vector2(-0.7, 0.8), Vector2(0.9, -0.95)]:
					var p := Delve.cell_pos(c) + Vector3(o.x, 0, o.y)
					var q := dv.resolve(u, p)
					tried += 1
					if not dv.walkable(q) or dv.solid_at(q, rad * 0.9) and not dv.solid_at(Delve.cell_pos(c), rad):
						sunk += 1
						example = "radius %.2f at %s -> %s" % [rad, p, q]
					worst = maxf(worst, q.distance_to(p) - rad)
				for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
					if dv.is_solid(c + d):
						var p := Delve.cell_pos(c) + Vector3(d.x, 0, d.y) * 1.1
						hop = maxf(hop, dv.resolve(u, p).distance_to(p) - rad)
	check(tried > 5000 and sunk == 0, "nobody ends up in the rock (%d spots)" % tried, "%d do, %s" % [sunk, example])
	check(worst < 0.4, "the push is as long as the overlap", "%.2f m longer than the radius" % worst)
	check(hop < 0.2, "a body pressed into the rock comes out where it went in", "%.2f m longer than the radius" % hop)
	await free_run(r)
	var deep := 0
	var foes := 0
	for s in [3, 15, 27]:
		for w in [4, 10, 18]:
			var rr := make_delve("ashwarden", w, s)
			await get_tree().process_frame
			start_wave(rr)
			for e in rr.enemies:
				foes += 1
				if rr.delve.solid_at(e.pos, e.radius * 0.9):
					deep += 1
					example = "%s%s at %s on depth %d of seed %d" % [e.kind, " captain" if e.captain else "", e.pos, w / 2, s]
			await free_run(rr)
	check(foes > 200 and deep == 0, "no foe sleeps with its body in a wall (%d foes)" % foes, "%d do, %s" % [deep, example])


# --- Tapping Rock Shove pushed the nearest foe straight away even with a pillar one step to the side ---
func test_shove_looks_for_something_hard() -> void:
	section("a tapped Rock Shove aims the foe at something hard")
	var r := make_run("stoneshaper", 3)
	start_wave(r)
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])   # nobody comes, and the wave stays open
	power_up(r.hero)
	var pl: Vector3 = Maps.pillars()[0]
	for side in [-1.0, 1.0]:
		r.stats["damage_by"].erase("Impact")
		r.hero.cds[0] = 0.0
		r.hero.pos = pl + Vector3(0, 0, 5.6)
		var e := r.spawn_enemy("gnawer", r.hero.pos + Vector3(0, 0, -1.7).rotated(Vector3.UP, side * 0.75), 3)
		e.max_hp = 1e6
		e.hp = 1e6
		e.stun_t = 5.0
		r.try_cast(0, r.hero.kit.smart_aim(0))
		for i in 20:
			r._step(1.0 / 30.0)
		check(r.stats["damage_by"].has("Impact"), "foe %s of the line to the pillar slams into it" % ("left" if side > 0.0 else "right"), str(e.pos - pl))
		r.kill(e, r.hero)
	await free_run(r)


# --- A stunned body hung in the air: the shove waited for the stun to end ---
func test_stunned_bodies_still_fly() -> void:
	section("a shove moves the stunned too")
	var r := make_run("stoneshaper", 3)
	start_wave(r)
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	r.hero.pos = Vector3(3, 0, 3)
	var e := r.spawn_enemy("gnawer", Vector3(0, 0, 3), 3)
	for u in [e, r.hero]:
		var from: Vector3 = u.pos
		u.stun_t = 1.0
		u.knock = Vector3(0, 0, -12)
		for i in 15:
			r._step(1.0 / 30.0)
		check(from.z - u.pos.z > 1.5 and u.stun_t > 0.0, "%s flies while stunned" % u.kind, "%.2f m" % (from.z - u.pos.z))
	await free_run(r)


# --- Nightblade was the weakest hero by far: a foe that dies to a stab in the back now readies the next Shadowstep ---
func test_backstab_kill_readies_shadowstep() -> void:
	section("Nightblade: a kill from behind readies Shadowstep")
	var r := make_run("nightblade", 3)
	start_wave(r)
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	power_up(r.hero)
	r.hero.pos = Vector3(3, 0, 3)
	var weak := r.spawn_enemy("gnawer", Vector3(3, 0, 0), 3)
	weak.hp = 10.0
	check(r.try_cast(0, {"dir": Vector3(0, 0, -1), "point": weak.pos}) and not weak.alive, "the step kills")
	check(r.hero.cds[0] <= 0.0, "and is ready again", "%.1f s" % r.hero.cds[0])
	r._step(1.0)      # past the pause between two casts
	var tough := r.spawn_enemy("gnawer", r.hero.pos + Vector3(0, 0, -3), 3)
	tough.max_hp = 1e6
	tough.hp = 1e6
	check(r.try_cast(0, {"dir": Vector3(0, 0, -1), "point": tough.pos}) and tough.alive, "a foe that lives")
	check(r.hero.cds[0] > 3.0, "costs the full cooldown", "%.1f s" % r.hero.cds[0])
	await free_run(r)


# --- The ultimate that strikes six times struck a lone boss once ---
func test_cascade_on_a_lone_boss() -> void:
	section("Rift Cascade against a single foe")
	var r := make_run("riftdancer", 5)
	start_wave(r)
	wait_bosses(r, 1)
	var boss: Unit = r.boss_units[0]
	for e in r.enemies.duplicate():
		if e != boss:
			r.kill(e, r.hero)
	r.spawn_queue.clear()
	power_up(r.hero)
	r.hero.pos = boss.pos + Vector3(0, 0, 4)
	check(r.try_cast(3), "cast on the boss")
	check(r.hero.kit.cascade_queue.size() == 3, "three strikes on the same foe", str(r.hero.kit.cascade_queue.size()))
	await free_run(r)


# --- "Level 9! Skill point ready" in dark violet over the barrels ---
func test_toasts_can_be_read() -> void:
	section("short messages are light enough to read")
	var r := make_run("nightblade", 1)
	for c in [Color(0.65, 0.36, 0.88), Color(0.95, 0.18, 0.25), Color(0.2, 0.3, 0.9), Color(1.0, 0.8, 0.3)]:
		r.hud.show_toast("Overload!", c)
		var l: Label = r.hud.toast_box.get_child(r.hud.toast_box.get_child_count() - 1)
		var shown := l.get_theme_color("font_color")
		check(shown.get_luminance() > 0.54 and absf(shown.h - c.h) < 0.05, "%s stays itself, only lighter" % c.to_html(false), shown.to_html(false))
		l.free()
	check(Meta.day_key() == Modes.today(), "bounties and the Daily Run change at the same midnight", "%s, %s" % [Meta.day_key(), Modes.today()])
	await free_run(r)


## The shop recommends one item after another. Two heroes ended with a full bag of leftover parts and an item that no
## longer fit (gold piled up unused from then on), and every caster stopped at four items out of six.
func test_recommended_build_never_dead_ends() -> void:
	section("the recommended items fill all six slots")
	for hid in DB.HERO_ORDER:
		var r := make_run(hid, 1)
		await get_tree().process_frame
		var why := ""
		var bought := []
		while not r.build_needs().is_empty() and bought.size() < 40 and why == "":
			r.gold = 99999
			var id: String = r.build_needs()[0]
			bought.append(id)
			why = r.buy(id, "agi" if r.hero.data["primary"] == "agi" else "int")
			if why != "":
				why = "%s: %s with %s" % [id, why, str(r.hero.items.map(func(it): return it["id"]))]
		var ids: Array = r.hero.items.map(func(it): return it["id"])
		check(why == "", "%s: every recommended item can be bought" % hid, why)
		check(bought == r.hero.data["build"], "%s: in the order of the plan" % hid, str(bought))
		check(ids.size() == 6 and ids.all(func(i): return DB.ITEMS[i]["kind"] == "advanced"), "%s: ends with six finished items" % hid, str(ids))
		check(ids.all(func(i): return r.hero.item_fits(i)), "%s: every one of them works for this hero" % hid, str(ids))
		free_run(r)
		await get_tree().process_frame


## Skills had no item of their own: nothing a caster could buy made them hit harder or healed the hero.
func test_items_for_casters() -> void:
	section("items that strengthen skills")
	var r := make_run("frostweaver", 6)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	var h := r.hero
	var e := r.spawn_enemy("shieldbearer", h.pos + Vector3(3, 0, 0), 6)
	e.max_hp = 1e6
	e.hp = 1e6
	h.hp = h.max_hp * 0.5
	var int0 := h.int_v
	var skill0 := r.damage(e, 100.0, h, "Ice Shard", "magic")
	var hit0 := r.damage(e, 100.0, h, "Frost Bolt", "magic", {"attack": true})
	h.items.append({"id": "runewood_staff", "charges": 0, "cd": 0.0})
	h.recalc()
	check(near(h.int_v, int0 + 10.0), "Runewood Staff: +10 to the main attribute", "%.1f -> %.1f" % [int0, h.int_v])
	check(near(r.damage(e, 100.0, h, "Ice Shard", "magic"), skill0 * 1.15, 0.05), "skills deal 15% more")
	check(near(r.damage(e, 100.0, h, "Frost Bolt", "magic", {"attack": true}), hit0, 0.05), "weapon attacks don't")
	h.items.append({"id": "soulthirst_chalice", "charges": 0, "cd": 0.0})
	h.recalc()
	h.hp = h.max_hp * 0.5
	var hp0 := h.hp
	var dealt := r.damage(e, 100.0, h, "Ice Shard", "magic")
	check(near(h.hp - hp0, dealt * 0.06, 0.05), "Soulthirst Chalice: skills heal for 6% of the damage", "%.2f of %.2f" % [h.hp - hp0, dealt])
	hp0 = h.hp
	r.damage(e, 100.0, h, "Frost Bolt", "magic", {"attack": true})
	check(near(h.hp, hp0, 0.01), "weapon attacks don't heal")
	hp0 = h.hp
	r.damage(e, 100.0, h, "Emberbrand Burn", "magic")
	check(near(h.hp, hp0, 0.01), "neither do the effects of other items")
	# summons strike in their hero's name (Brood, Skeleton, Ember Totem): they count as skills
	hp0 = h.hp
	dealt = r.damage(e, 100.0, h, "Brood", "phys")
	check(h.hp > hp0 and dealt > 0.0, "summons feed the chalice too")
	free_run(r)
	await get_tree().process_frame


## The Voidglass Focus says that it works on Spellwarded foes too; the wave's rule ignored it.
func test_voidglass_beats_spellward() -> void:
	section("Voidglass Focus cuts through a Spellwarded wave")
	var r := make_run("frostweaver", 13)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	r.wave_rule = "spellward"
	var h := r.hero
	h.items.clear()
	h.recalc()
	var e := r.spawn_enemy("gnawer", h.pos + Vector3(3, 0, 0), 13)
	e.max_hp = 1e6
	e.hp = 1e6
	check(near(r.damage(e, 100.0, h, "Ice Shard", "magic"), 50.0, 0.1), "without it half of a spell gets through")
	h.items.append({"id": "null_shard", "charges": 0, "cd": 0.0})
	h.recalc()
	check(near(r.damage(e, 100.0, h, "Ice Shard", "magic"), 65.0, 0.1), "Null Shard: 30% of the ward is ignored")
	h.items.assign([{"id": "voidglass_focus", "charges": 0, "cd": 0.0}])
	h.recalc()
	check(near(r.damage(e, 100.0, h, "Ice Shard", "magic"), 85.0, 0.1), "Voidglass Focus: 70% of it")
	free_run(r)
	await get_tree().process_frame


## "You have fallen" never said to what.
func test_death_names_the_killer() -> void:
	section("a death says what dealt the last blow")
	var r := make_run("ashwarden", 8)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	var said := []
	r.banner_requested.connect(func(_t: String, sub: String): said.append(sub))
	var e := r.spawn_enemy("ironhulk", r.hero.pos + Vector3(3, 0, 0), 8)
	e.make_elite("frenzied")
	r.damage(r.hero, 1e6, e, e.display_name, "phys", {"melee": true})
	check(r.hero.dead and said.size() > 0 and said[-1].contains("Frenzied Iron Hulk"), "the banner names the foe", str(said))
	free_run(r)
	await get_tree().process_frame
	r = make_run("ashwarden", 8)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	r.lives = 1
	r.damage(r.hero, 1e6, null, "Lightning", "pure")
	check(r.slain_by == L.t("Lightning"), "or the hazard", r.slain_by)
	r.result = "defeat"
	var es: Control = Menus.end_screen(r, func(): pass, func(): pass)
	add_child(es)
	await get_tree().process_frame
	var texts := []
	for c in es.find_children("*", "Label", true, false):
		texts.append((c as Label).text)
	check(texts.any(func(t): return t.contains(L.f("Slain by: %s.", [L.t("Lightning")]))), "and the end screen repeats it", str(texts.slice(0, 4)))
	es.queue_free()
	free_run(r)
	await get_tree().process_frame


## Every skill is learned by level 16. The levels after that promised a skill point that never came.
func test_level_up_says_what_you_get() -> void:
	section("the level-up message matches the reward")
	var r := make_run("ashwarden", 1)
	await get_tree().process_frame
	var said := []
	r.toast_requested.connect(func(text: String, _c: Color): said.append(text))
	r.hero.add_xp(DB.xp_to_next(1))
	r._on_level_up()
	check(said.size() > 0 and said[-1].contains("Skill point"), "early levels: a skill point", str(said))
	while r.hero.level < 16:
		r.hero.add_xp(DB.xp_to_next(r.hero.level))
	while r.hero.any_rank_up() and r.hero.skill_points > 0:
		for s in [3, 0, 1, 2]:
			r.rank_up(s)
	var str0 := r.hero.bonus["str"] as float
	r.hero.add_xp(DB.xp_to_next(16))
	r._on_level_up()
	check(near(r.hero.bonus["str"], str0 + 2.0) and r.hero.skill_points == 0, "level 17 raises the attributes")
	check(said[-1].contains("17") and said[-1].contains("attributes"), "and says so", str(said))
	free_run(r)
	await get_tree().process_frame


## Sunspeaker has to stand still to be strong and had nothing that made standing still safe.
func test_sanctum_shelters() -> void:
	section("Sanctum softens the hits taken inside it")
	var r := make_run("sunspeaker", 8)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	var h := r.hero
	h.pos = Vector3.ZERO
	h.max_hp = 5000.0
	h.hp = 5000.0
	h.ranks[2] = 1
	h.mana = h.max_mana
	var bare := r.damage(h, 100.0, null, "Lightning", "pure")
	check(h.kit.cast(2, {"dir": Vector3(0, 0, -1), "point": Vector3.ZERO}), "Sanctum is cast")
	check(near(r.damage(h, 100.0, null, "Lightning", "pure"), bare * 0.7, 0.01), "30% less damage inside it")
	h.pos = Vector3(8, 0, 0)
	check(near(r.damage(h, 100.0, null, "Lightning", "pure"), bare, 0.01), "full damage outside")
	free_run(r)
	await get_tree().process_frame


## An open arena at wave `w` with no foes, kept in the fighting phase.
func quiet_arena(hid: String, w: int) -> Run:
	var r := make_run(hid, w)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	r.hero.pos = Vector3.ZERO
	r.hero.max_hp = 9000.0
	r.hero.hp = 9000.0
	r.hero.mana = r.hero.max_mana
	return r


## Swarmed, the Sunspeaker had no way to make room for a beam.
func test_sanctum_throws_foes_back() -> void:
	section("Sanctum throws foes off the holy ground")
	var r: Run = await quiet_arena("sunspeaker", 8)
	var e := r.spawn_enemy("gnawer", Vector3(1.4, 0, 0), 8)
	var far := r.spawn_enemy("gnawer", Vector3(-7, 0, 0), 8)
	e.stun_t = 5.0
	far.stun_t = 5.0
	r.hero.ranks[2] = 1
	r.hero.kit.cast(2, {"dir": Vector3(0, 0, -1), "point": Vector3.ZERO})
	await steps(r, 40)
	check(e.pos.length() > 3.0, "a foe in her face lands outside", "%.1f m away" % e.pos.length())
	check(near(far.pos.length(), 7.0, 0.05), "one further off stays where it was", "%.1f m" % far.pos.length())
	free_run(r)
	await get_tree().process_frame


## The slowest melee hero could not get at Hexcasters: his own rock now covers him.
func test_ridge_stops_bolts() -> void:
	section("Stone Ridge is cover from foe bolts")
	var r: Run = await quiet_arena("stoneshaper", 8)
	var h := r.hero
	h.ranks[1] = 1
	var e := r.spawn_enemy("hexcaster", Vector3(0, 0, -9), 8)
	e.stun_t = 99.0
	var hp0 := h.hp
	r.fire_projectile("hex_bolt", Vector3(0, 1.3, -8), h, Vector3.ZERO, 12.0, 50.0, 1, e, "Hexcaster", {"dtype": "magic", "life": 3.0})
	await steps(r, 90)
	check(h.hp < hp0, "without it the bolt lands")
	h.kit.cast(1, {"point": Vector3(0, 0, -4), "dir": Vector3(0, 0, -1)})
	h.hp = hp0
	r.fire_projectile("hex_bolt", Vector3(0, 1.3, -8), h, Vector3.ZERO, 12.0, 50.0, 1, e, "Hexcaster", {"dtype": "magic", "life": 3.0})
	await steps(r, 90)
	check(near(h.hp, hp0, 0.5) or h.hp > hp0, "the ridge takes it", "%.0f of %.0f" % [h.hp, hp0])
	var ehp := e.hp
	r.fire_projectile("bullet", Vector3(0, 1.3, -1), null, Vector3(0, 0, -1), 20.0, 30.0, 0, h, "Rifle", {"dtype": "phys", "life": 2.0})
	await steps(r, 60)
	check(e.hp < ehp, "shots from his own side fly over it")
	for i in 5:
		r.spawn_enemy("gnawer", Vector3(8, 0, i - 2.0), 8)
	var aim: Dictionary = h.kit.smart_aim(1)
	check(aim["dir"].dot(Vector3(0, 0, -1)) > 0.9 and aim["point"].length() < 5.0, "a tap raises it between him and a caster, not in front of the biggest pack", str(aim))
	r.kill(e, null)
	check(h.kit.smart_aim(1)["dir"].x > 0.9, "with no caster around it bars the pack's way")
	free_run(r)
	await get_tree().process_frame


func test_brood_grows_with_rank() -> void:
	section("Brood hatches more from rank 3")
	var r: Run = await quiet_arena("hivemother", 8)
	var k = r.hero.kit
	for want in [[1, 2], [2, 2], [3, 3], [4, 3]]:
		for b in k.alive_brood():
			r.remove_ally(b, false)
		r.hero.ranks[0] = want[0]
		k.cast(0, {})
		check(k.brood_count() == want[1], "rank %d hatches %d" % want, str(k.brood_count()))
	free_run(r)
	await get_tree().process_frame


## Crowds are pushed apart with a neighbour search. It has to find every overlapping pair, however big the bodies are.
func test_crowd_separation() -> void:
	section("crowd separation finds every overlapping pair")
	var r := make_run("vanguard", 8)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	r.hero.pos = Vector3(0, 0, 17)
	var g := RandomNumberGenerator.new()
	g.seed = 5
	var kinds := ["gnawer", "shieldbearer", "hexcaster", "ironhulk", "bloater"]
	for i in 40:
		var e := r.spawn_enemy(kinds[i % kinds.size()], Vector3(g.randf_range(-5, 5), 0, g.randf_range(-5, 5)), 8)
		if i % 9 == 0:
			e.radius = 1.7                    # as wide as a boss
		e.no_push = i % 13 == 0
	var us: Array = r.enemies.filter(func(e): return e.alive and e.collides) + r.allies.filter(func(a): return a.alive and a.collides and a.pos.z <= 30.0)
	var want := {}
	for u in us:
		var push := Vector3.ZERO
		for v in us:
			var d := Vector2(u.pos.x - v.pos.x, u.pos.z - v.pos.z)
			if v != u and d.length() < u.radius + v.radius:
				push += Vector3(d.x, 0, d.y).normalized() * (u.radius + v.radius - d.length()) * (1.0 if v.no_push else 0.5)
		want[u] = u.pos if u.no_push else r.resolve_pos(u, u.pos + push.limit_length(0.5), u.pos)
	r._separate(1.0 / 60.0)
	var worst := 0.0
	for u in us:
		worst = maxf(worst, u.pos.distance_to(want[u]))
	check(worst < 0.001, "same result as comparing everyone with everyone", "off by %.3f m" % worst)
	free_run(r)
	await get_tree().process_frame


# --- One foe in five ran on the spot before the rubble of a toppled pillar and never reached a hero standing behind it ---
func test_foes_walk_round_a_fallen_pillar() -> void:
	section("foes walk round a fallen pillar")
	for s in [8, 12, 15, 17, 38, 47]:      # which pillar falls, and which way
		var r := make_run("vanguard", 5)
		await get_tree().process_frame
		start_wave(r)
		kill_all(r)
		r.phase = "wave"
		r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
		var i: int = s % r.arena.pillars.size()
		var fall := Vector3(cos(s * 2.4), 0, sin(s * 2.4))
		var over: Vector3 = r.arena.pillars[i]["pos"] + fall * 4.5
		var across := Vector3(-fall.z, 0, fall.x) * 2.5
		var open := r.barrels.clear_line(over - across, over + across, 0.5)
		r.arena.topple(i, fall, null)
		check(not r.barrels.clear_line(over - across, over + across, 0.5), "pillar %d, fall %d: the rubble closes the straight way" % [i, s])
		for k in 60:
			r._step(1.0 / 30.0)
		var pl: Dictionary = r.arena.pillars[i]
		var mid: Vector3 = (pl["a"] + pl["b"]) * 0.5
		var along: Vector3 = (pl["b"] - pl["a"]).normalized()
		var side := Vector3(-along.z, 0, along.x)
		var close: Vector3 = r.resolve_pos(r.hero, mid - side * 0.5, Vector3.ZERO)       # right up against the rubble
		r.hero.pos = close
		check(r.barrels.waypoint(r.hero, mid + side * 4.0).distance_to(mid + side * 4.0) > 1.0, "a path starts right at the rubble too", str(close - mid))
		r.hero.pos = r.resolve_pos(r.hero, mid + side * (2.0 if s % 2 == 0 else 3.2), Vector3.ZERO)
		var foes := []
		for k in 10:
			foes.append(r.spawn_enemy("gnawer" if k < 8 else "shieldbearer", r.resolve_pos(r.hero, mid - side * 3.5 + along * (k * 0.6 - 2.7), Vector3.ZERO), 5))
			foes[-1].max_hp = 1e9
			foes[-1].hp = 1e9
		var came := {}
		var t := 0.0
		while t < 25.0 and came.size() < 10:      # Shieldbearers are slow
			r.hero.hp = r.hero.max_hp
			r.hero.stun_t = 1.0
			r._step(1.0 / 30.0)
			t += 1.0 / 30.0
			for e in foes:
				if e.edge_dist(r.hero) < 2.5:
					came[e] = true
		check(came.size() == 10, "all ten reach the hero behind it", "%d did in %.0f s" % [came.size(), t])
		r.barrels.reset()
		r.arena.reset()
		check(r.barrels.clear_line(over - across, over + across, 0.5) == open, "and the way is as before once the pillar stands again")
		await free_run(r)


# --- Near rubble the path and the swerve round obstacles pulled a foe in opposite directions, and it ran on the spot;
# a boss wedged itself in between rubble and the rim, where it could be shot at leisure ---
func test_foes_come_from_anywhere() -> void:
	section("with pillars down, a foe comes from anywhere")
	# map, [pillar, angle of its fall] each, where the hero stands, the foe, where it starts, how often the rim has fallen
	var cases := [
		["hollow", [[3, 4.91], [0, 4.49], [2, 3.09]], Vector3(12.1, 0, -5.4), "hexcaster", Vector3(-20.0, 0, -2.2)],
		["hollow", [[2, 4.02], [3, 5.72]], Vector3(18.7, 0, -8.9), "shieldbearer", Vector3(8.1, 0, -0.5)],
		["pit", [[0, 5.54], [1, 2.24]], Vector3(16.8, 0, 5.1), "gnawer", Vector3(-3.1, 0, -11.7)],
		["pit", [[1, 2.09], [0, 3.52]], Vector3(-13.9, 0, 2.4), "drummer", Vector3(-6.4, 0, -15.9)],
		["pit", [[1, 1.48], [2, 3.57], [0, 0.79]], Vector3(-18.0, 0, 5.4), "drummer", Vector3(9.5, 0, -16.0)],
		["pit", [[0, 3.29], [1, 2.61], [2, 5.43]], Vector3(-4.0, 0, 19.1), "gnawer", Vector3(-14.3, 0, -8.1)],
		["pit", [[0, 4.28], [1, 4.32]], Vector3(0.4, 0, -3.3), "drummer", Vector3(10.3, 0, -11.7)],
		["pit", [[2, 0.4]], Vector3(13.9, 0, -13.8), "hexcaster", Vector3(1.3, 0, 20.1)],
		["pit", [[0, 1.51], [1, 2.1]], Vector3(-19.2, 0, -1.2), "gnawer", Vector3(-0.1, 0, -8.5)],
		["pit", [[2, 3.05], [0, 2.18], [1, 2.87]], Vector3(-2.8, 0, 18.6), "gnawer", Vector3(-1.4, 0, 7.2)],
		["pit", [[2, 4.28]], Vector3(-3.0, 0, 10.4), "gnawer", Vector3(15.1, 0, -6.5)],
		["pit", [[1, 5.73]], Vector3(15.0, 0, 5.1), "pit_brute", Vector3(12.8, 0, -15.9)],
		["pit", [[0, 4.01]], Vector3(0.9, 0, -10.4), "pit_brute", Vector3(-12.7, 0, -6.9)],
		["hollow", [[1, 0.05], [2, 4.63], [3, 0.5]], Vector3(-12.3, 0, -13.0), "pit_brute", Vector3(-1.3, 0, -20.4)],
		["hollow", [[0, 2.72], [4, 1.41], [3, 1.28]], Vector3(-17.2, 0, -7.2), "warden", Vector3(7.3, 0, -10.1)],
		["pit", [[1, 4.26]], Vector3(5.9, 0, 4.9), "shieldbearer", Vector3(9.2, 0, -9.9), 2],
		["pit", [[1, 4.28]], Vector3(-4.6, 0, 10.4), "ironhulk", Vector3(8.9, 0, -10.8), 2],
		["pit", [], Vector3(-11.2, 0, -7.8), "ironhulk", Vector3(12.0, 0, 2.3), 2],
	]
	for i in cases.size():
		var c: Array = cases[i]
		var r := Run.new()
		r.setup("vanguard", 5, Modes.config("classic", "normal", {"map": c[0]}))
		get_tree().root.add_child(r)
		r.weather.pin("clear")
		await get_tree().process_frame
		start_wave(r)
		kill_all(r)
		r.phase = "wave"
		r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
		for f in c[1]:
			r.arena.topple(f[0], Vector3(cos(f[1]), 0, sin(f[1])), null)
		for k in 60:
			r._step(1.0 / 30.0)
		for k in (c[5] if c.size() > 5 else 0):
			r.arena.warn_r = DB.RIM_STEPS[k]
			r.arena._fall()
		r.hero.pos = r.resolve_pos(r.hero, c[2], Vector3.ZERO)
		var at: Vector3 = r.hero.pos
		var e := r.spawn_enemy(c[3], c[4], 5)
		e.max_hp = 1e9
		e.hp = 1e9
		var t := 0.0
		var near_by := func() -> bool: return e.edge_dist(r.hero) < (8.0 if e.support else maxf(e.atk_range + 1.0, 2.5))
		while t < 25.0 and not near_by.call():
			r.hero.hp = r.hero.max_hp
			r.hero.stun_t = 1.0
			r.hero.pos = at
			r._step(1.0 / 30.0)
			t += 1.0 / 30.0
		check(near_by.call(), "%d: a %s gets to the hero" % [i, c[3]], "stuck at %s" % e.pos)
		await free_run(r)
	Maps.use("pit")


# --- With the rim down to its last step, a stump and its rubble closed off a corner, and a boss in it stayed there ---
func test_nobody_is_walled_in() -> void:
	section("nobody stays walled in behind a stump")
	var r := make_run("vanguard", 20)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	r.arena.topple(1, Vector3(cos(1.49), 0, sin(1.49)), null)
	for k in 60:
		r._step(1.0 / 30.0)
	var corner := Vector3(12.4, 0, -2.7)
	r.hero.pos = Vector3(-3, 0, 2)
	var e := r.spawn_enemy("pit_brute", corner, 20)
	var free := r.spawn_enemy("shieldbearer", Vector3(-8, 0, 3), 20)
	for step in DB.RIM_STEPS:
		r.arena.warn_r = step
		r.arena._fall()
	check(r.arena._walled_in(corner, e.radius), "the corner has no way out")
	check(e.alive and not r.arena._walled_in(e.pos, e.radius), "the boss in it climbed out", "at %s" % e.pos)
	check(free.pos.distance_to(Vector3(-8, 0, 3)) < 0.1, "the other one stays put", "at %s" % free.pos)
	await free_run(r)


# --- A crowd pressed its front row through the barrels; a foe among them was held from all sides for ten seconds and more ---
func test_nobody_sticks_in_the_barrels() -> void:
	section("nobody is squeezed into a barrel stack, and a foe that lands in one gets out")
	seed(5)
	var r := make_run("vanguard", 14)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	var f := r.barrels
	var st: Dictionary = f.stacks[0]
	var lane: Array = st["lane"]
	var among := func(u: Unit) -> bool:     # even the gap between four barrels is narrower than a gnawer
		return f.barrel_at(BarrelField.cell_of(u.pos)) != null
	# the hero at the end of a dug corridor, forty foes before the stack
	for i in 4:
		f.smash(f.barrel_at(lane[i]))
	r.hero.pos = BarrelField.cell_pos(lane[3])
	var out := Vector3(-float(st["sx"]), 0, 0)
	for i in 40:
		r.spawn_enemy(["gnawer", "gnawer", "gnawer", "veilwraith"][i % 4], st["front"] + out * (0.6 + 0.7 * (i / 8)) + Vector3(0, 0, 0.7 * (i % 8 - 4)), 14)
	var crowd := r.enemies.size()
	var pressed := {}
	for k in 480:
		r.hero.hp = r.hero.max_hp
		r._step(1.0 / 60.0)
		for e in r.enemies:
			if e.alive and among.call(e):
				pressed[e] = pressed.get(e, 0) + 1
	var longest: int = 0 if pressed.is_empty() else pressed.values().max()
	check(crowd == 40 and pressed.is_empty(), "a crowd of forty stays out of the stack", "%d of %d went in, one for %d steps" % [pressed.size(), crowd, longest])
	# thrown foes stop at the barrels
	kill_all(r)
	r.phase = "wave"
	f.reset()
	r.hero.pos = Vector3(0, 0, 5)
	var thrown := r.spawn_enemy("gnawer", st["front"] + out, 14)
	thrown.stun_t = 5.0
	thrown.knock = -out * 25.0
	var went_in := false
	for k in 60:
		r._step(1.0 / 60.0)
		went_in = went_in or among.call(thrown)
	check(not went_in and thrown.pos.distance_to(st["front"]) < 1.5, "a thrown foe stops at the barrels", str(thrown.pos))
	# whoever lands in the middle of a stack (a burrower coming up, a pull) isn't held there
	for row in [0, 2]:
		var e := r.spawn_enemy("gnawer", BarrelField.cell_pos(lane[row]) + Vector3(0.3, 0, 0.35), 14)
		e.max_hp = 1e6
		e.hp = 1e6
		var t := 0.0
		while t < 12.0 and among.call(e):
			r.hero.hp = r.hero.max_hp
			r._step(1.0 / 60.0)
			t += 1.0 / 60.0
		check(t < 3.0, "a foe %d rows deep gets out" % (row + 1), "%.1f s" % t)
	await free_run(r)


## Foes ask the barrel field "am I touching a barrel" and "is the way clear" every step, so both have shortcuts.
func test_barrel_lookups() -> void:
	section("barrel lookups agree with a full search")
	var r := make_run("vanguard", 8)
	await get_tree().process_frame
	start_wave(r)
	kill_all(r)
	r.phase = "wave"
	r.spawn_queue.assign([{"t": 999.0, "kind": "gnawer", "gate": Vector3.ZERO}])
	var f := r.barrels
	var g := RandomNumberGenerator.new()
	g.seed = 7
	var e := r.spawn_enemy("gnawer", Vector3.ZERO, 8)
	for step in ["a full field", "after some were smashed", "after a reset"]:
		if step == "after some were smashed":
			for i in 60:
				f.smash(f.all[g.randi() % f.all.size()])
		elif step == "after a reset":
			f.reset()
		var bad := 0
		var bad_line := 0
		var hits := 0
		for i in 500:
			var a := g.randf() * TAU
			var p := Vector3(cos(a), 0, sin(a)) * 23.0 * sqrt(g.randf())
			e.radius = [0.4, 0.5, 0.8, 1.3, 2.2][i % 5]
			var ur: float = e.radius + (f.WIDE_PAD if e.radius > f.WIDE_R else 0.0)
			var k := ceili((ur + DB.BARREL_R) / DB.BARREL_GRID)
			var c := f.cell_of(p)
			var want := p
			for slot in f._grid.size():
				var b = f._grid[slot]
				var d: Vector2i = f._cell2(slot) - c
				if b != null and b.alive and absi(d.x) <= k and absi(d.y) <= k:
					want = f._push(e, want, b, ur)
			hits += int(want != p)
			bad += int(not f.resolve(e, p).is_equal_approx(want))
			# the way is clear when no barrel comes within a body's width of the segment
			var q := Vector3(g.randf_range(-15, 15), 0, g.randf_range(-15, 15))
			var gap := 99.0
			for b in f.all:
				if b.alive and Vector2(b.pos.x - q.x, b.pos.z - q.z).length() > 0.9:
					gap = minf(gap, (b.pos - Run.seg_closest(b.pos, p, q)).length() - 0.5 - DB.BARREL_R)
			var clear := f.clear_line(p, q, 0.5)
			if (gap > 0.0 and not clear) or (gap < -0.1 and clear):
				bad_line += 1
		check(hits > 50 and bad == 0, "%s: bodies are pushed out the same way" % step, "%d of 500 differ, %d touch" % [bad, hits])
		check(bad_line == 0, "%s: blocked ways are found" % step, "%d of 500 wrong" % bad_line)
	free_run(r)
	await get_tree().process_frame


## Bones that don't move are not written again. The pose on screen must still be the pose the animation asked for.
func test_poses_reach_the_skeleton() -> void:
	section("animated poses reach the skeleton")
	var holder := Node3D.new()
	add_child(holder)
	for k in ["gnawer", "ironhulk", "skyspear", "hexcaster", "bloater"]:
		var u: Node3D = Art.create_unit(k)
		holder.add_child(u)
		u.set_process(false)
		var q := []
		var p := []
		var s := []
		for i in u.bnames.size():
			q.append(u.skel.get_bone_pose_rotation(i))
			p.append(u.skel.get_bone_pose_position(i))
			s.append(u.skel.get_bone_pose_scale(i))
		var worst := 0.0
		var moved := 0.0
		for f in 240:
			match f:
				0: u.set_state("idle")
				40: u.set_state("run")
				100: u.set_state("attack")
				160: u.set_state("idle")
			u.t += 1.0 / 60.0
			if u.one_shot != "":
				u.os_t += 1.0 / 60.0
				if u.os_t >= u.os_dur:
					u.one_shot = ""
			u._compute_pose()
			u._apply_pose(0.25)
			for i in u.bnames.size():
				var n: String = u.bnames[i]
				var q0: Quaternion = q[i]
				q[i] = q0.slerp(Quaternion.from_euler(u.R.get(n, Vector3.ZERO)), 0.25)
				p[i] = p[i].lerp(u.rest[i] + u.PO.get(n, Vector3.ZERO), 0.25)
				s[i] = s[i].lerp(u.S.get(n, Vector3.ONE), 0.25)
				moved = maxf(moved, q0.angle_to(q[i]))
				var qs: Quaternion = u.skel.get_bone_pose_rotation(i)
				worst = maxf(worst, maxf(minf((q[i] - qs).length(), (q[i] + qs).length()),
					maxf(p[i].distance_to(u.skel.get_bone_pose_position(i)), s[i].distance_to(u.skel.get_bone_pose_scale(i)))))
		check(moved > 0.05 and worst < 0.003, "%s: every bone where the animation puts it" % k, "off by %.4f" % worst)
	var sky: Node3D = Art.create_unit("skyspear")
	holder.add_child(sky)
	sky.set_process(false)
	var wi: int = sky.bi["weapon_r"]
	for on in [false, true]:
		sky.show_weapon(on)
		sky._compute_pose()
		sky._apply_pose(1.0)
		check((sky.skel.get_bone_pose_scale(wi).x > 0.5) == on, "the spear is %s" % ("in hand" if on else "gone"))
	holder.queue_free()
	await get_tree().process_frame


## A tablet or an unfolded phone is squarer than 16:9. It used to lose the sides of the arena, and the hero by the title's fire.
func test_square_screens_see_as_much() -> void:
	section("tablets see as much of the arena as phones")
	var was := get_tree().root.size
	var wide := {}
	for sz in [Vector2i(2400, 1080), Vector2i(1920, 1080), Vector2i(2048, 1536), Vector2i(2200, 1840)]:
		get_tree().root.size = sz
		await get_tree().process_frame
		var r := make_run("vanguard", 2)
		await get_tree().process_frame
		r._update_camera(0.016)
		var view := get_viewport().get_visible_rect().size
		wide[sz] = view.x / view.y * tan(deg_to_rad(r.camera.fov * 0.5))
		check(wide[sz] > 0.735, "%d x %d: the sides stay in view" % [sz.x, sz.y], "%.2f" % wide[sz])
		free_run(r)
		await get_tree().process_frame
		var main: Node = load("res://scenes/main.tscn").instantiate()
		get_tree().root.add_child(main)
		for i in 4:
			await get_tree().process_frame
		var cam: Camera3D = main.backdrop_cam
		var at := cam.unproject_position(main.SEAT_POS + Vector3(-1.0, 1.0, 0))   # the back of the cloak
		check(at.x > view.x * 0.01, "%d x %d: the hero by the fire is on screen" % [sz.x, sz.y], "x %.0f of %.0f" % [at.x, view.x])
		main.queue_free()
		await get_tree().process_frame
	check(near(wide[Vector2i(2048, 1536)], wide[Vector2i(1920, 1080)], 0.01), "a 4:3 screen is as wide as a 16:9 one")
	get_tree().root.size = was
	await get_tree().process_frame


## Normal went from "gentle" to "nothing can hurt you" by wave 10. It now starts gentle and closes in on Hard.
func test_normal_grows_into_the_waves() -> void:
	section("Normal starts gentle and gets close to Hard by the last wave")
	var share := {}
	for w in [3, 12, 20]:
		var foe := {}
		for tier in ["normal", "hard"]:
			var r := Run.new()
			r.setup("vanguard", w, Modes.config("classic", tier))
			get_tree().root.add_child(r)
			await get_tree().process_frame
			var e := r.spawn_enemy("gnawer", Vector3(5, 0, 0))
			var c := r.spawn_enemy("ironhulk", Vector3(-5, 0, 0))
			c.make_captain()
			foe[tier] = [e.max_hp, e.atk_dmg, c.max_hp, c.atk_dmg]
			await free_run(r)
		share[w] = []
		for i in 4:
			share[w].append(foe["normal"][i] / foe["hard"][i])
	var t: Dictionary = Modes.TIERS["normal"]
	for i in 4:
		var what: String = ["foe health", "foe damage", "captain health", "captain damage"][i]
		check(near(share[3][i], float(t["hp"]) if i % 2 == 0 else float(t["dmg"]), 0.005), "%s on wave 3 is the tier's (%.2f of Hard)" % [what, share[3][i]])
		check(share[12][i] > share[3][i] + 0.05 and share[12][i] < share[20][i] - 0.05, "%s grows on the way (%.2f on wave 12)" % [what, share[12][i]])
		check(share[20][i] >= 0.9 and share[20][i] < 1.0, "%s on wave 20 is a notch below Hard (%.2f)" % [what, share[20][i]])


## From depth 7 on nothing in Delve could hurt a built hero, and the last boss was weaker than its own guards: the hero
## brings relics and streak levels down with them, the foes brought nothing.
func test_deeper_is_meaner() -> void:
	section("the deeper, the meaner: Delve foes and bosses keep up with the hero")
	var foe := func(r: Run, kind: String, w: int, cap := false) -> Array:
		var e := r.spawn_enemy(kind, Vector3(5, 0, 0), w)
		if cap:
			e.make_captain()
		return [e.max_hp, e.atk_dmg]
	var arena := {}
	for w in [6, 20]:
		var r := make_run("vanguard", w)
		await get_tree().process_frame
		arena[w] = [foe.call(r, "gnawer", w), foe.call(r, "ironhulk", w, true)]
		await free_run(r)
	for w in [6, 20]:
		var r := make_delve("vanguard", w)
		await get_tree().process_frame
		start_wave(r)
		var got := [foe.call(r, "gnawer", w), foe.call(r, "ironhulk", w, true)]
		for i in 2:
			var hp: float = got[i][0] / arena[w][i][0]
			var dmg: float = got[i][1] / arena[w][i][1]
			var who: String = ["a Gnawer", "a captain"][i]
			if w == 6:
				check(near(hp, 1.0) and near(dmg, 1.0), "%s on depth 3 is the one from Survival (%.2f health, %.2f damage)" % [who, hp, dmg])
			else:
				check(hp >= 1.15 and dmg >= 1.3, "%s on depth 10 is meaner than in Survival (%.2f health, %.2f damage)" % [who, hp, dmg])
		r.hero.pos = r.delve.lair_pos
		for i in 40:
			r.hero.hp = r.hero.max_hp
			r._step(0.05)
			if not r.delve.guardians.is_empty():
				break
		check(not r.delve.guardians.is_empty(), "the guardian of depth %d appears" % (w / 2))
		if not r.delve.guardians.is_empty():
			var b: Enemy = r.delve.guardians[0]
			var home: int = Delve.BOSS_HOME[b.kind]
			var hp: float = b.max_hp / float(DB.ENEMIES[b.kind]["hp"])
			check(hp >= 0.99 * DB.hp_mult(w) / DB.hp_mult(home), "%s has the health of depth %d, not of wave %d (%.2f of home)" % [b.kind, w / 2, home, hp])
		await free_run(r)


## Every depth had packs of 3 to 6, so a built hero met five foes at a time where Survival throws thirty.
func test_deep_packs_are_bigger() -> void:
	section("deep packs are bigger, the first depths stay as they were")
	for w in [2, 6, 16, 20]:
		var r := make_delve("vanguard", w)
		await get_tree().process_frame
		start_wave(r)
		var sizes := []
		var used := {}
		for pk in r.delve.packs:
			if not pk.get("lair", false):
				sizes.append(pk["units"].size())
				for i in r.delve.rooms.size():
					if (r.delve.rooms[i]["rect"] as Rect2i).has_point(Delve.cell_of(pk["units"][0].pos)):
						used[i] = true
		sizes.sort()
		var mid: int = sizes[sizes.size() / 2]
		if w <= 6:
			check(mid <= 4, "depth %d: packs of %d" % [w / 2, mid], str(sizes))
		else:
			check(mid >= w / 2, "depth %d: packs of %d" % [w / 2, mid], str(sizes))
		check(used.size() * 2 >= sizes.size(), "no room holds more than two packs (%d packs in %d rooms)" % [sizes.size(), used.size()])
		await free_run(r)


## A new player who tapped + before the coach asked was left on "Learn a skill" with no point to spend.
func test_training_never_gets_stuck() -> void:
	section("training goes on when the player is ahead of the coach")
	var r := Run.new()
	r.setup("ashwarden", 1, Modes.config("training"))
	get_tree().root.add_child(r)
	await get_tree().process_frame
	await get_tree().process_frame
	var t = r.tutorial
	r.rank_up(0)                       # the + button is there from the start
	t._on_action()
	await steps(r, 40)
	r.hero.pos = t.MOVE_SPOT
	await steps(r, 80)
	check(t.step_id() == "cast", "a skill learned early counts: the coach moves on to casting", t.step_id())
	await free_run(r)


## Practice and Training have no lives to lose: the HUD shows that, the shop said 99.
func test_endless_lives_in_the_shop() -> void:
	section("lives read the same in the shop and on the HUD")
	for mode in ["training", "practice", "classic"]:
		var r := Run.new()
		r.setup("ashwarden", 1, Modes.config(mode))
		get_tree().root.add_child(r)
		await get_tree().process_frame
		r.hud.open_shop()
		await get_tree().process_frame
		await get_tree().process_frame
		var want: String = r.hud.lives_label.text
		var got: String = (r.hud.shop.inv_row.get_children().back() as Label).text   # the line after the bag
		check(got.strip_edges().ends_with(" " + want), "%s: %s lives in both" % [mode, want], got)
		await free_run(r)


func near(a: float, b: float, eps := 0.01) -> bool:
	return absf(a - b) <= eps

## Stone between the camera and the hero is cut away around the hero, not around the middle of the screen: near a wall
## the view leans to the centre of the arena, so a hero behind a pillar there stayed hidden.
func test_stone_opens_over_the_hero() -> void:
	section("Pillars and walls open up over the hero, not over the screen's middle")
	var r: Run = await quiet_arena("vanguard", 3)
	r.hero.pos = Vector3(3, 0, 14)
	await steps(r, 90)
	await get_tree().process_frame
	await get_tree().process_frame
	var lean := Vector2(r.cam_focus.x - r.hero.pos.x, r.cam_focus.z - r.hero.pos.z).length()
	check(lean > 1.5, "the view leans to the centre here", "lean %.2f" % lean)
	var m: ShaderMaterial = Art.SH.occluder_mats[0]
	var at: Vector3 = m.get_shader_parameter("occ_b")
	var off := Vector2(at.x - r.hero.pos.x, at.z - r.hero.pos.z).length()
	check(off < 0.3, "the opening is on the hero", "off by %.2f m" % off)
	await free_run(r)


## Between the lessons of the training (and while a cleared wave fades out) the HUD counted "0 left".
func test_hud_counts_only_real_foes() -> void:
	section("the HUD counts foes only while there are some")
	var r: Run = await quiet_arena("vanguard", 3)
	await get_tree().process_frame
	check(r.hud.left_label.text == L.f("%d left", [1]), "one foe still to come", r.hud.left_label.text)
	r.spawn_queue.clear()
	r.phase = "clear"
	r.hud._process(0.0)
	check(r.phase == "clear" and r.hud.left_label.text == "", "none left: no counter", "%s: %s" % [r.phase, r.hud.left_label.text])
	await free_run(r)


## Icons and models are drawn by code when they are first asked for. All the shop's icons at once froze its first opening,
## and three new kinds of foe the start of a wave. The title screen gets them ready now, a few at a time.
func test_drawn_ahead() -> void:
	section("icons and foes are ready before anybody asks for them")
	Art.Icons._cache.clear()
	Art.Rigs._cache.clear()
	UIK._icons.clear()
	Art.WarmUp.done = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	for i in 600:
		if Art._ahead.is_empty():
			break
		await get_tree().process_frame
	var missing := DB.ENEMIES.keys().filter(func(k): return not Art.Rigs._cache.has(k))
	check(missing.is_empty(), "every kind of foe is built", str(missing))
	var ready: Array = Art.Icons._cache.keys()
	for open in [main.show_play, main.show_hero_select, main.show_gallery, main.show_records, main.show_altar.bind(main.show_title), main.show_title,
			main.start_run.bind("gunsmith", 3, Modes.config("classic", "normal"))]:
		open.call()
		await get_tree().process_frame
	var hud = Game.run.hud
	for open in [hud.open_shop, hud.close_shop, main.pause_game, main.resume_game, main.show_skill_info]:
		open.call()
		await get_tree().process_frame
	var late: Array = Art.Icons._cache.keys().filter(func(id): return not ready.has(id))
	check(late.is_empty(), "no screen has to draw an icon", "%d late: %s" % [late.size(), str(late.slice(0, 12))])
	main.queue_free()
	await get_tree().process_frame


## Two equal heroes are a coin toss, and nobody climbs a ladder of eight on coin tosses: on Normal the average player got to
## the top with 3 heroes of 18, and with five of them never won a single duel. The first rivals are a warm-up now.
func test_ladder_starts_gentle() -> void:
	section("the Duel Ladder starts with a warm-up")
	var hit := {}
	for tier in ["normal", "hard", "extreme"]:
		for w in [1, Duel.LADDER_ROUNDS]:
			var r := Run.new()
			r.setup("vanguard", w, Modes.config("duels", tier))
			get_tree().root.add_child(r)
			r.weather.pin("clear")
			await get_tree().process_frame
			r.duel.accept()
			r.hero.invuln_t = 0.0
			hit[tier + str(w)] = r.damage(r.hero, 10.0, r.rival, "test", "pure")
			check(r.brains[r.rival].casual == (tier == "normal"), "%s, rival %d: %s" % [tier, w, "plays like an average person" if tier == "normal" else "plays well"])
			free_run(r)
			await get_tree().process_frame
		check(hit[tier + "1"] < hit[tier + "8"] * 0.9, tier + ": the last rival hits harder than the first", str(hit))
	check(hit["normal1"] < hit["hard1"] and hit["hard1"] < hit["extreme1"] and hit["normal8"] < hit["hard8"] and hit["hard8"] < hit["extreme8"], "a harder tier, harder rivals", str(hit))
