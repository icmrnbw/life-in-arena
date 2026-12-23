extends "res://tests/test_regressions.gd"
## Every screen in every language at phone size: nothing past the edge of the screen, no button on top of another,
## no word cut, broken in half or spilling out of its card, nothing left in English.
##   godot --headless --path . res://tests/test_layout.tscn [-- --langs=ru,de --sizes=2400x1080 --only=shop]
## Exit code 0 = all pass, 1 = failures.

const Minimap := preload("res://scripts/ui/minimap.gd")
const SIZES := [Vector2i(2400, 1080), Vector2i(1920, 1080)]   # a 20:9 phone, and the narrowest one: 16:9
const TOL := 2.0
const WEATHERS := ["clear", "rain", "storm", "fog", "gale", "emberfall", "bloodmoon"]

const OWN_SCRIPT := ["ru", "th", "ar", "ja", "ko", "zh_CN", "zh_TW"]   # no Latin letters: English text stands out
const LATIN_OK := ["Emberpit", "EMBERPIT", "HP", "XP", "AI", "Lv"]      # besides hero names

var _latin := RegEx.create_from_string("[A-Za-z]{2,}[A-Za-z' ]*")
var sv: Window
var view := Rect2()
var only := ""
var problems := {}      # text of the problem -> where it shows


func _main() -> void:
	await get_tree().process_frame
	Engine.time_scale = 1.0
	Profile.use_paths("user://test_layout_profile.json", "user://test_layout_run.json")
	Profile.reset()
	sv = get_tree().root
	only = Game.arg("only", "")
	var langs := []
	for l in L.LANGS:
		langs.append(l[0])
	if Game.args.has("langs"):
		langs = Array(Game.arg("langs", "").split(","))
	var sizes := SIZES
	if Game.args.has("sizes"):
		var p := Game.arg("sizes", "").split("x")
		sizes = [Vector2i(int(p[0]), int(p[1]))]
	for sz in sizes:
		for lang in langs:
			section("%s at %dx%d" % [lang, sz.x, sz.y])
			L.set_lang(lang)
			UIK.theme()
			sv.size = sz
			await get_tree().process_frame
			view = sv.get_visible_rect()
			problems.clear()
			await _all_screens()
			for k in problems:
				print("    ", k, "   @ ", ", ".join((problems[k] as Array).slice(0, 4)), " (%d)" % problems[k].size() if problems[k].size() > 4 else "")
			check(problems.is_empty(), "every screen fits", "%d problems" % problems.size())
	L.set_lang("en")
	Profile.reset()
	_end_section()
	print("\n==== RESULT: %d passed, %d failed" % [passed, failed])
	for f in fails:
		print("FAILED: ", f)
	OS.remove_logger(_log)
	get_tree().quit(0 if failed == 0 else 1)


func _all_screens() -> void:
	var no := func(_a = null, _b = null, _c = null): pass
	# a brand-new player, then one who has everything
	for veteran in [false, true]:
		Profile.reset()
		var who := "new" if not veteran else "veteran"
		if veteran:
			_fill_profile()
		if _want("title"):
			var snap := {} if not veteran else {"hero": "stoneshaper", "wave": 14, "cfg": Modes.config("delve", "extreme", {"heat": 10})}
			await _shot("title " + who, Menus.title_screen(no, no, no, no, snap, no, no, no))
		if _want("records"):
			await _shot("records " + who, PlayMenu.records(no))
		if _want("altar"):
			await _shot("altar " + who, AltarUI.create(no))
		if _want("play"):
			for id in Modes.MAIN_MODES + Modes.OTHER_MODES:
				await _shot("play %s %s" % [id, who], PlayMenu.create(no, no, no, id, no))
		if _want("hero_select"):
			await _hero_select(who, no)
	if _want("settings"):
		await _shot("settings", Menus.settings_panel(no))
		await _shot("credits", Menus.credits(no))
	if _want("languages"):
		await _shot("languages", Menus.language_picker(no, no))
	if _want("offer"):
		await _shot("offer", PlayMenu.training_offer(no, no))
	if _want("pause"):
		await _shot("pause", Menus.pause_menu(no, no))
	if _want("gallery"):
		await _gallery(no)
	if _want("relics"):
		await _choices(no)
	if _want("hud") or _want("shop") or _want("end") or _want("skills") or _want("coach"):
		await _run_screens(no)


func _want(what: String) -> bool:
	return only == "" or what in only.split(",")


func _fill_profile() -> void:
	var p := Profile.d()
	p["souls"] = 12345
	p["souls_total"] = 98765
	p["totals"] = {"runs": 128, "wins": 31, "waves": 1504, "bosses": 288, "kills": 54321, "time": 345678.0}
	for t in Modes.TIER_ORDER:
		p["tier_best"][t] = 20
	p["endless_best"] = 47
	p["delve_best"] = 10
	p["heat"] = {"classic": 10, "delve": 10}
	p["heat_best"] = {"classic": 10, "delve": 10}
	p["last_heat"] = {"classic": 10, "delve": 10}
	p["last_tier"] = "extreme"
	p["training_done"] = true
	for id in DB.HERO_ORDER:
		p["heroes"][id] = {"runs": 23, "best_wave": 20, "wins": 11, "mxp": 999999}


## Puts a screen up, lets it settle, writes down what doesn't fit and takes it away again.
func _shot(what: String, c: Control) -> void:
	sv.add_child(c)
	await _settle()
	_audit(c, what)
	c.queue_free()
	await get_tree().process_frame


func _settle(n := 4) -> void:
	for i in n:
		await get_tree().process_frame


func _hero_select(who: String, no: Callable) -> void:
	var c := Menus.hero_select(no, no, Modes.config("delve", "extreme", {"heat": 10}))
	sv.add_child(c)
	await _settle()
	for b in _tiles(c):
		b.pressed.emit()
		await _settle(2)
		_audit(c, "hero_select %s %s" % [who, b.tooltip_text])
	c.queue_free()
	await get_tree().process_frame


func _tiles(n: Node) -> Array:
	var out := []
	if n is Button and DB.HERO_ORDER.any(func(id): return DB.HEROES[id]["name"] == n.tooltip_text):
		out.append(n)
	for k in n.get_children():
		out.append_array(_tiles(k))
	return out


func _gallery(no: Callable) -> void:
	var g := HeroGallery.create(no)
	sv.add_child(g)
	await _settle()
	for id in DB.HERO_ORDER:
		for tab in ["skills", "skins"]:
			g.tab = tab
			g._select(id)
			await _settle(2)
			_audit(g, "gallery %s %s" % [id, tab])
	g.queue_free()
	await get_tree().process_frame


func _choices(no: Callable) -> void:
	var ids := DelveLore.RELICS.keys()
	for i in range(0, ids.size(), 3):
		var opts := []
		for k in 3:
			var id: String = ids[(i + k) % ids.size()]
			var rd: Dictionary = DelveLore.RELICS[id]
			opts.append({"id": id, "name": rd["name"], "desc": rd["desc"], "icon": rd["icon"], "color": rd["color"]})
		await _shot("relics", Menus.delve_choice({"title": L.t("The vault is yours"), "sub": L.t("Choose a relic. It lasts the whole run."), "options": opts, "reroll": 2}, no))
	await _shot("stairs", Menus.delve_choice({"title": L.f("Depth %d cleared", [9]), "sub": L.t("The stairs lead down. Press on, or rest?"), "options": [
		{"id": "descend", "name": "Press on", "desc": L.f("Straight down to depth %d. No shop, no healing. Foes give +%d%% gold and xp while the streak lasts.", [10, 60]), "icon": "speed", "color": Color.WHITE},
		{"id": "camp", "name": "Rest in camp", "desc": L.t("Back up to the camp: shop, fountain, full health. The streak ends."), "icon": "shop", "color": Color.WHITE}]}, no))


func _new_run(hero: String, wave: int, cfg := {}) -> Run:
	var r := Run.new()
	r.setup(hero, wave, cfg)
	sv.add_child(r)
	r.set_process(false)
	# two items to use: the buttons for them stand next to the skills
	for id in DB.ITEM_ORDER.filter(func(i): return DB.ITEMS[i].has("active")).slice(0, 2):
		r.hero.items.append({"id": id, "cd": 0.0, "charges": 1})
	return r


func _run_screens(no: Callable) -> void:
	Profile.reset()
	_fill_profile()
	var r := _new_run("twinhide", 4, Modes.config("classic", "hard", {"allies": 3}))
	r.weather.pin("clear")
	await _settle()
	var hud = r.hud
	if _want("hud"):
		for w in range(1, DB.TOTAL_WAVES + 1):
			r.wave = w
			r.weather.pin(WEATHERS[w % WEATHERS.size()])
			r.duel.offer = {"hero": "chronomancer", "level": 18, "gold": 450} if w % 4 == 0 else {}
			hud._preview_wave = ""
			hud.show_banner("Prepare", "Wave %d begins soon" % w)
			await _settle(3)
			hud._process(0.0)
			await _settle(1)
			_audit(hud.root, "camp wave %d" % w)
			_overlaps(hud, "camp wave %d" % w)
		await _hints(hud)
		await free_run(r)
		await _fights()
		r = _new_run("twinhide", 4, Modes.config("classic", "hard", {"allies": 3}))
		await _settle()
		hud = r.hud
	if _want("skills"):
		r.hero.ranks = [2, 1, 0, 1]
		await _shot("skill info twinhide", Menus.skill_info(r.hero, no))
	if _want("shop"):
		await _shop(r)
	if _want("end"):
		await _ends(r, no)
	await free_run(r)
	if _want("coach"):
		r = _new_run("ashwarden", 1, Modes.config("training"))
		await _settle()
		for i in r.tutorial.STEPS.size():
			r.tutorial.step = i
			var s: Dictionary = r.tutorial.STEPS[i]
			r.tutorial.title_label.text = L.t(s["title"])
			r.tutorial.text_label.text = L.t(s["text"])
			r.tutorial.action_btn.text = L.t(s.get("button", ""))
			r.tutorial.action_btn.visible = s.has("button")
			await _settle(2)
			_audit(r.hud.root, "coach %s" % s["id"])
		await free_run(r)


## The HUD while fighting: every boss, a captain with the longest name, a duel, and Delve with a streak and a blessing.
func _fights() -> void:
	for w in [5, 10, 15, 20, 13]:
		var r := _new_run("duelist", w, Modes.config("classic", "hard", {"allies": 3}))
		r.weather.pin("bloodmoon")
		await _settle()
		start_wave(r)
		if r.boss_kind() != "":
			wait_bosses(r, 1)
		else:
			for i in 400:
				r._step(1.0 / 30.0)
				if r.captain != null and r.captain.alive:
					break
		await _fight_shot(r, "fight wave %d" % w)
		await free_run(r)
	if view.size.x < 1300.0:      # the narrow screen: every hero's own meter next to the wave line
		for id in DB.HERO_ORDER:
			var hr := _new_run(id, 1)
			await _settle()
			start_wave(hr)
			await _fight_shot(hr, "fight " + id)
			await free_run(hr)
	var d := _new_run("chronomancer", 4, Modes.config("classic", "hard"))
	await _settle()
	d.duel.offer = {"hero": "chronomancer", "level": 18, "gold": 450}
	d.duel.accept()
	for i in 90:
		d._step(1.0 / 30.0)
	await _fight_shot(d, "duel")
	await free_run(d)
	var u := _new_run("gravekeeper", 6, Modes.config("delve", "hard", {"allies": 3}))
	await _settle()
	start_wave(u)
	u.delve.streak = 3
	u.hero.blessing = {"armor": 5}
	for id in DelveLore.SHRINES:
		u.delve.blessing_kind = id
		await _fight_shot(u, "delve " + id)
	await free_run(u)


func _fight_shot(r: Run, where: String) -> void:
	r.hud.banner_box.visible = false
	r.hud.controls._process(0.0)
	r.hud._process(0.0)
	await _settle(3)
	r.hud._process(0.0)
	await _settle(1)
	_audit(r.hud.root, where)
	_overlaps(r.hud, where)
	var frame: Control = r.hud.top_left.get_child(0)
	if absf(frame.size.x - frame.size.y) > 8.0:
		_note("portrait frame stretched to %dx%d" % [frame.size.x, frame.size.y], where)


## Every hint and tip of the game in its pill, with two short toasts up at the same time.
func _hints(hud) -> void:
	hud.banner_box.visible = false
	var keys: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://locale/keys.json"))
	var texts: Array = DB.BOSS_HINTS.values()
	for k in keys:
		if keys[k] in ["scripts/run.gd", "scripts/enemy.gd", "scripts/arena.gd", "scripts/delve.gd", "scripts/duel.gd"] and not k.contains("%"):
			texts.append(k)
	for t in texts:
		if not hud._is_hint(L.t(t)):
			continue
		hud._hints.clear()
		hud.hint_pill.visible = false
		hud.show_toast(t, Color.GOLD)
		hud.show_toast("Inventory full (sell something)", Color.WHITE)
		hud.show_toast("Learn it first (tap +)", Color.WHITE)
		hud.controls._process(0.0)
		hud.tick_hints(0.01)
		hud.hint_pill.modulate.a = 1.0
		await _settle(2)
		_audit(hud.root, "hint \"%s\"" % t.left(24))
		_overlaps(hud, "hint \"%s\"" % t.left(24))
	hud.hint_pill.visible = false


func _shop(r: Run) -> void:
	r.wave = 12
	r.gold = 99999
	r.phase = "prep"
	r.hud.open_shop()
	await _settle()
	var sh = r.hud.shop
	if sh == null:
		check(false, "the shop opens")
		return
	for tab in ["basic", "advanced", "consumable", "upgrades"]:
		sh._set_tab(tab)
		await _settle(2)
		_audit(sh, "shop " + tab)
		var ids: Array = DB.UPGRADE_ORDER if tab == "upgrades" else DB.ITEM_ORDER.filter(func(id): return DB.ITEMS[id]["kind"] == tab)
		for id in ids:
			if tab == "upgrades":
				sh._select_upgrade(id)
			else:
				sh._select(id)
			await _settle(1)
			_audit(sh, "shop %s" % id)
	r.hero.items = [{"id": "phoenix_feather", "cd": 0.0}]
	sh._select_slot(0)
	await _settle(2)
	_audit(sh, "shop sell")
	r.hud.close_shop()
	await _settle(2)


func _ends(r: Run, no: Callable) -> void:
	r.stats["damage_by"] = {}
	for id in DB.SKILLS:
		if r.stats["damage_by"].size() < 8:
			r.stats["damage_by"][DB.SKILLS[id]["name"]] = 25000.0 / (1 + r.stats["damage_by"].size())
	r.stats["damage_by"]["Attack"] = 40000.0
	r.stats["kills"] = 1234
	r.stats["gold_earned"] = 34567
	r.max_wave_reached = 20
	r.cfg["counts"] = true
	r.end_info = {"score": 123456, "best": true, "souls": 1234, "mastery": [4, 5, 100], "heat_opened": 10, "unlocks": ["Extreme"]}
	r.bounties_done = [{"souls": 60}, {"souls": 200}]
	for res in ["victory", "defeat"]:
		r.result = res
		await _shot("end " + res, Menus.end_screen(r, no, no))
	r.result = "training"
	await _shot("end training", Menus.end_screen(r, no, no))
	r.result = ""


# ------------------------------------------------------------------ the audit
func _rect(c: Control) -> Rect2:
	return c.get_global_transform() * Rect2(Vector2.ZERO, c.size)


func _note(what: String, where: String) -> void:
	if not problems.has(what):
		problems[what] = []
	problems[what].append(where)


func _audit(root: Control, where: String) -> void:
	_walk(root, view, view, where)
	_buttons_apart(root, where)


## box: the innermost card, button or screen the control must stay inside. In a scroll area only the width counts.
func _walk(n: Node, box: Rect2, clip: Rect2, where: String) -> void:
	if n is Control:
		var c := n as Control
		if not c.visible or c.modulate.a < 0.02 or c.is_queued_for_deletion():
			return
		var r := _rect(c)
		if c is Label:
			_label(c, r, box, where)
			return
		if c is TextureRect and c.stretch_mode != TextureRect.STRETCH_SCALE and not _in(r, box):   # stretched ones are backgrounds
			_note("picture sticks out %s" % _out(r, box), where)
		if c is ScrollContainer:
			if not _in(r, box):
				_note("scroll area %s sticks out %s" % [c.name, _out(r, box)], where)
			var tall := Rect2(r.position.x, -100000.0, r.size.x, 200000.0)
			for k in c.get_children():
				if not k is ScrollBar:
					_walk(k, tall, tall, where)
			return
		if c is BaseButton or c is PanelContainer:
			if not _in(r, box):
				_note("%s sticks out %s" % [_name_of(c), _out(r, box)], where)
			if c is Button and c.text != "":
				if c.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED:
					_english(c.atr(c.text), where)
				var fnt := c.get_theme_font("font")
				var w := fnt.get_string_size(c.atr(c.text) if c.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED else c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
				if w > c.size.x - 8.0:
					_note("button text cut: \"%s\" %d > %d" % [c.atr(c.text), w, c.size.x - 8.0], where)
			box = r
	for k in n.get_children():
		_walk(k, box, clip, where)


func _label(l: Label, r: Rect2, box: Rect2, where: String) -> void:
	var txt := l.atr(l.text) if l.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED else l.text
	if txt.strip_edges() == "":
		return
	if l.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED:
		_english(txt, where)
	var font := l.get_theme_font("font")
	var px := l.get_theme_font_size("font_size")
	var show_txt := txt.replace("\n", " / ").left(48)
	if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
		var w := 0.0
		for line in txt.split("\n"):
			w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
		if w > l.size.x + 1.0:
			_note("text cut: \"%s\" %d > %d" % [show_txt, w, l.size.x], where)
	else:
		if l.max_lines_visible >= 0 and l.get_line_count() > l.max_lines_visible:
			_note("text cut: \"%s\" %d lines, %d shown" % [show_txt, l.get_line_count(), l.max_lines_visible], where)
		if not L.lang in ["ja", "zh_CN", "zh_TW", "th", "ko"]:
			for word in txt.replace("\n", " ").replace("-", "- ").split(" "):   # a line may also end at a hyphen
				var ww := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				if ww > l.size.x + 1.0:
					_note("word broken: \"%s\" %d > %d" % [word, ww, l.size.x], where)
	if not _in(r, box):
		_note("text sticks out %s: \"%s\"" % [_out(r, box), show_txt], where)


## In a language with its own script, a word in Latin letters is text that nobody translated.
func _english(txt: String, where: String) -> void:
	if not L.lang in OWN_SCRIPT:
		return
	for id in DB.HERO_ORDER:
		txt = txt.replace(DB.HEROES[id]["name"], "")
	for w in LATIN_OK:
		txt = txt.replace(w, "")
	var m := _latin.search(txt)
	if m:
		_note("not translated: \"%s\"" % m.get_string().left(60), where)


func _in(r: Rect2, box: Rect2) -> bool:
	return box.grow(TOL).encloses(r)


func _out(r: Rect2, box: Rect2) -> String:
	var s := []
	for p in [["left", box.position.x - r.position.x], ["top", box.position.y - r.position.y], ["right", r.end.x - box.end.x], ["bottom", r.end.y - box.end.y]]:
		if p[1] > TOL:
			s.append("%s by %d" % [p[0], int(p[1])])
	return ", ".join(s)


func _name_of(c: Control) -> String:
	if c is Button and c.text != "":
		return "button \"%s\"" % c.atr(c.text)
	return "%s %s" % [c.get_class(), c.name if not String(c.name).begins_with("@") else c.tooltip_text]


## No two buttons share a pixel (the ones in a scroll area are laid out by containers, so only the loose ones count).
func _buttons_apart(root: Control, where: String) -> void:
	var bs := []
	_loose_buttons(root, bs)
	for i in bs.size():
		for j in range(i + 1, bs.size()):
			var a := _rect(bs[i]).grow(-2.0)
			var b := _rect(bs[j]).grow(-2.0)
			if a.intersects(b):
				_note("%s on top of %s" % [_name_of(bs[i]), _name_of(bs[j])], where)


func _loose_buttons(n: Node, out: Array) -> void:
	if n is Control and not (n as Control).visible:
		return
	if n is ScrollContainer:
		return
	if n is BaseButton:
		out.append(n)
	for k in n.get_children():
		_loose_buttons(k, out)


## The HUD's blocks float over the scene: nothing one of them draws may lie on another, or on the hero in the middle.
func _overlaps(hud, where: String) -> void:
	var blocks := {"portrait": hud.top_left, "wave card": hud.preview_box, "wave line": hud.top_center, "gold and buttons": hud.right_col,
		"items": hud.slots_box, "banner": hud.banner_box, "hint": hud.hint_pill, "toasts": hud.toast_box}
	for i in 4:
		blocks["skill %d" % i] = hud.controls.skill_buttons[i]
	for i in hud.controls.item_buttons.size():
		blocks["item button %d" % i] = hud.controls.item_buttons[i]
	var drawn := {}
	for k in blocks:
		drawn[k] = []
		_shown(blocks[k], drawn[k])
		if String(k).begins_with("item button") and blocks[k].is_visible_in_tree():   # drawn by the layer behind it
			drawn[k].append_array(_disc(_rect(blocks[k])))
	var hero := Rect2(view.get_center() - Vector2(70, 80), Vector2(140, 170))
	var ks := blocks.keys()
	for i in ks.size():
		if drawn[ks[i]].any(func(r): return r.intersects(hero)):
			_note("%s covers the hero" % ks[i], where)
		for j in range(i + 1, ks.size()):
			if drawn[ks[i]].any(func(a): return drawn[ks[j]].any(func(b): return a.grow(-1.0).intersects(b.grow(-1.0)))):
				_note("%s over %s" % [ks[i], ks[j]], where)


## A round button as three rects, so that two of them may sit corner to corner.
func _disc(r: Rect2) -> Array:
	var out := []
	for s in [Vector2(1.0, 0.38), Vector2(0.71, 0.71), Vector2(0.38, 1.0)]:
		out.append(Rect2(r.get_center() - r.size * s * 0.5, r.size * s))
	return out


## Rects of everything n draws. A label is as wide as its text, not as its box.
func _shown(n: Node, out: Array) -> void:
	if not n is Control or not (n as Control).is_visible_in_tree() or (n as Control).modulate.a < 0.02:
		return
	var c := n as Control
	if c is Label:
		var txt: String = c.atr(c.text)
		if txt.strip_edges() == "":
			return
		var r := _rect(c)
		if c.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var w := 0.0
			for line in txt.split("\n"):
				w = maxf(w, c.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x)
			if c.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
				r.position.x += (r.size.x - w) * 0.5
			elif c.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
				r.position.x += r.size.x - w
			r.size.x = w
		out.append(r)
		return
	if c is SkillButton:
		out.append_array(_disc(_rect(c)))
		return
	if c is BaseButton or c is PanelContainer or c is TextureRect or c is ProgressBar or c is Minimap:
		out.append(_rect(c))
		return
	for k in n.get_children():
		_shown(k, out)
