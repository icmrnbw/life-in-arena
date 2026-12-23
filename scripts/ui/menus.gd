class_name Menus
extends RefCounted
## Builders for the title screen, hero select, end screen and pause menu. Each returns a full-rect Control.


static func _base() -> Control:
	var c := Control.new()
	c.theme = UIK.theme()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c


static func _outlined(l: Label, size := 8) -> Label:
	l.add_theme_constant_override("outline_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02))
	return l


static func _toggle(text: String, key: String) -> CheckButton:
	var t := CheckButton.new()
	t.text = text
	t.focus_mode = Control.FOCUS_NONE
	t.custom_minimum_size = Vector2(0, 64)
	t.button_pressed = Game.settings.get(key, true)
	t.toggled.connect(func(v): Game.settings[key] = v; Game.save_settings())
	return t


# ---------------------------------------------------------------- title
static func title_screen(on_play: Callable, on_heroes := Callable(), on_continue := Callable(), on_records := Callable(), snap := {}, on_language := Callable(), on_altar := Callable(), on_settings := Callable()) -> Control:
	var root := _base()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# darken the right side only: the bonfire scene stays bright on the left
	var shade := TextureRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.42, 0.7])
	g.colors = PackedColorArray([Color(0.03, 0.02, 0.01, 0.7), Color(0.03, 0.02, 0.01, 0.45), Color(0.03, 0.02, 0.01, 0.0)])
	gt.gradient = g
	gt.fill_from = Vector2(1, 0.5)
	gt.fill_to = Vector2(0, 0.5)
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var center := CenterContainer.new()
	center.anchor_left = 0.54
	center.anchor_right = 1.0
	center.anchor_top = 0.0
	center.anchor_bottom = 1.0
	center.offset_right = -UIK.safe_margins((Engine.get_main_loop() as SceneTree).root).z
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	shrink_to_fit(v, center)
	var t := TextureRect.new()
	t.name = "Logo"
	t.texture = load("res://art/logo.png")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(620, 162)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var sub := _outlined(UIK.label("Hero Arena Survival", "", 30, UIK.col("text", Color(0.95, 0.92, 0.85))), 8)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap)
	if on_continue.is_valid() and not snap.is_empty():
		# the run saved in camp: hero, mode and wave on the button
		var cont := UIK.button("Continue", "PrimaryButton", Vector2(360, 96))
		cont.add_theme_font_size_override("font_size", 34)
		cont.pressed.connect(on_continue)
		cont.name = "ContinueButton"
		var cc := CenterContainer.new()
		cc.add_child(cont)
		v.add_child(cc)
		var delve: bool = snap.get("cfg", {}).get("mode", "") == "delve"
		var what := _outlined(UIK.label("%s  ·  %s  ·  %s" % [DB.HEROES[String(snap["hero"])]["name"], L.f("Depth %d", [Delve.depth_of(int(snap.get("wave", 2)))]) if delve
			else L.f("Wave %d", [int(snap.get("wave", 1))]), Modes.label(snap.get("cfg", {}))], "SmallLabel", 18, UIK.col("dim", Color(0.75, 0.7, 0.62))), 6)
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(what)
	var play := UIK.button(L.t("Play") if snap.is_empty() else L.t("New Run"), "" if not snap.is_empty() else "PrimaryButton", Vector2(360, 104 if snap.is_empty() else 76))
	play.add_theme_font_size_override("font_size", 40 if snap.is_empty() else 30)
	play.pressed.connect(on_play)
	play.name = "PlayButton"
	var pc := CenterContainer.new()
	pc.add_child(play)
	v.add_child(pc)
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 12)
	if on_heroes.is_valid():
		var heroes := UIK.button("Heroes", "", Vector2(174, 72))
		heroes.add_theme_font_size_override("font_size", 28)
		heroes.pressed.connect(on_heroes)
		heroes.name = "HeroesButton"
		row2.add_child(heroes)
	if on_records.is_valid():
		var rec := UIK.button("Records", "", Vector2(174, 72))
		rec.add_theme_font_size_override("font_size", 28)
		rec.pressed.connect(on_records)
		rec.name = "RecordsButton"
		row2.add_child(rec)
	if on_language.is_valid():
		var lb := UIK.button(L.lang_name(L.lang), "", Vector2(174, 72))
		lb.add_theme_font_size_override("font_size", 24)
		lb.pressed.connect(on_language)
		lb.name = "LanguageButton"
		lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row2.add_child(lb)
	v.add_child(row2)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	if on_settings.is_valid():
		var sb := UIK.button("Settings", "", Vector2(174, 64))
		sb.name = "SettingsButton"
		sb.add_theme_font_size_override("font_size", 24)
		sb.pressed.connect(on_settings)
		row.add_child(sb)
	var fb := UIK.button("Feedback", "", Vector2(174, 64))
	fb.name = "FeedbackButton"
	fb.add_theme_font_size_override("font_size", 24)
	fb.pressed.connect(func(): OS.shell_open(Game.feedback_url()))
	row.add_child(fb)
	if not OS.has_feature("mobile"):
		var q := UIK.button("Quit", "", Vector2(140, 64))
		q.pressed.connect(func(): Game.quit_game())
		row.add_child(q)
	v.add_child(row)
	if on_altar.is_valid() and (Meta.souls() > 0 or int(Profile.d()["totals"]["runs"]) > 0):
		var alt := UIK.button(L.f("Altar · %d Souls", [Meta.souls()]), "", Vector2(360, 60))
		alt.name = "AltarButton"
		alt.add_theme_color_override("font_color", PlayMenu.SOUL_COL)
		alt.pressed.connect(on_altar)
		var ac := CenterContainer.new()
		ac.add_child(alt)
		v.add_child(ac)
	else:
		var tip := _outlined(UIK.label("Survive 20 waves in the Pit. 3 lives. Shop between waves.", "SmallLabel", 20, UIK.col("dim", Color(0.75, 0.7, 0.62))), 6)
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.custom_minimum_size = Vector2(620, 0)
		v.add_child(tip)
	if not Game.prev_crash.is_empty():
		v.add_child(_crash_notice())
	return root


## Scales `c` (the child of the CenterContainer `center`) down when it is taller than the screen or wider than its
## column, and keeps it centred.
static func shrink_to_fit(c: Control, center: Container) -> void:
	var fit := func():
		if not is_instance_valid(c) or not c.is_inside_tree():
			return
		# the column's own width: `center` itself grows with a child that is too wide
		var col := (center.anchor_right - center.anchor_left) * center.get_parent_area_size().x + center.offset_right - center.offset_left
		var room := Vector2(col, c.get_viewport_rect().size.y) - Vector2(8, 8)
		c.pivot_offset = c.size * 0.5
		var k := minf(1.0, minf(room.x / maxf(1.0, c.size.x), room.y / maxf(1.0, c.size.y)))
		c.scale = Vector2(k, k)
		if k < 1.0:   # larger than its place: the container can't centre it, so do it here
			c.position = (room + Vector2(8, 8) - c.size) * 0.5
	c.resized.connect(fit)
	center.sort_children.connect(fit)
	c.ready.connect(func():
		var tree := c.get_tree()
		for i in 3:
			await tree.process_frame
			if not is_instance_valid(c):   # closed again before it settled
				return
			fit.call())


## Shown after a session that closed unexpectedly: copies the crash trail so the player can paste it to us.
static func _crash_notice() -> Control:
	var p := UIK.panel()
	p.name = "CrashNotice"
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var l := UIK.label("The last game closed unexpectedly.", "SmallLabel", 20, UIK.col("text", Color(0.95, 0.92, 0.85)))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	var copy := UIK.button("Copy report", "", Vector2(200, 64))
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(Game.crash_report_text())
		copy.text = L.t("Copied"))
	h.add_child(copy)
	var dismiss := UIK.button("Dismiss", "", Vector2(160, 64))
	dismiss.pressed.connect(func():
		Game.prev_crash = {}
		p.queue_free())
	h.add_child(dismiss)
	var c := CenterContainer.new()
	c.add_child(p)
	return c


## Settings: music and sound volume, screen shake, vibration, graphics quality, plus feedback and privacy links.
static func settings_panel(on_close: Callable) -> Control:
	var root := _base()
	root.name = "SettingsPanel"
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var frame := UIK.panel("FramePanel")
	frame.custom_minimum_size = Vector2(720, 0)
	center.add_child(frame)
	shrink_to_fit(frame, center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	frame.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var t := _outlined(UIK.label("Settings", "TitleLabel", 40, UIK.col("gold", Color.GOLD)))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UIK.button("Close", "", Vector2(150, 64))
	close.name = "CloseButton"
	close.pressed.connect(on_close)
	head.add_child(close)
	for pair in [["Music", "music", "music_vol"], ["Sound", "sound", "sound_vol"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		var tg := _toggle(pair[0], pair[1])
		tg.custom_minimum_size = Vector2(200, 64)
		h.add_child(tg)
		var sl := HSlider.new()
		sl.name = "Slider_" + String(pair[2])
		sl.min_value = 0
		sl.max_value = 100
		sl.step = 5
		sl.value = float(Game.settings.get(pair[2], 100))
		sl.focus_mode = Control.FOCUS_NONE
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.custom_minimum_size = Vector2(0, 48)
		var pct := UIK.label("%d%%" % int(sl.value), "", 22, UIK.col("text", Color(0.95, 0.9, 0.82)))
		pct.custom_minimum_size = Vector2(80, 0)
		var key: String = pair[2]
		sl.value_changed.connect(func(x):
			Game.settings[key] = int(x)
			Game.save_settings()
			pct.text = "%d%%" % int(x))
		h.add_child(sl)
		h.add_child(pct)
		v.add_child(h)
	var tg_row := HBoxContainer.new()
	tg_row.add_theme_constant_override("separation", 14)
	for pair in [["Screen shake", "shake"], ["Vibration", "vibrate"]]:
		var tg2 := _toggle(pair[0], pair[1])
		tg2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tg_row.add_child(tg2)
	v.add_child(tg_row)
	v.add_child(_toggle("Open shop when near", "auto_shop"))
	v.add_child(UIK.label("Graphics", "", 24, UIK.col("gold", Color.GOLD)))
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 10)
	v.add_child(qrow)
	var qbtns := {}
	var qnames := {"high": L.t("High"), "balanced": L.t("Balanced"), "saver": L.t("Battery saver")}
	for qid in Game.QUALITY_ORDER:
		var qb := UIK.button(String(qnames.get(qid, qid)), "PrimaryButton" if Game.settings.get("quality", "high") == qid else "", Vector2(210, 64))
		qb.name = "Quality_" + qid
		qb.add_theme_font_size_override("font_size", 22)
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qrow.add_child(qb)
		qbtns[qid] = qb
	for qid in qbtns:
		var q_id: String = qid
		(qbtns[qid] as Button).pressed.connect(func():
			Game.settings["quality"] = q_id
			Game.save_settings()
			Game.apply_settings()
			for k in qbtns:
				(qbtns[k] as Button).theme_type_variation = "PrimaryButton" if k == q_id else "")
	var qh := UIK.label("Lower settings run cooler and save battery on older phones.", "SmallLabel", 18, UIK.col("dim", Color(0.75, 0.7, 0.62)))
	qh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(qh)
	var links := HBoxContainer.new()
	links.alignment = BoxContainer.ALIGNMENT_CENTER
	links.add_theme_constant_override("separation", 14)
	v.add_child(links)
	var fb := UIK.button("Send feedback", "", Vector2(260, 64))
	fb.name = "FeedbackButton"
	fb.pressed.connect(func(): OS.shell_open(Game.feedback_url()))
	links.add_child(fb)
	var pv := UIK.button("Privacy policy", "", Vector2(260, 64))
	pv.name = "PrivacyButton"
	pv.pressed.connect(func(): OS.shell_open(Game.PRIVACY_URL))
	links.add_child(pv)
	var cr := UIK.button("Credits", "", Vector2(180, 64))
	cr.name = "CreditsButton"
	cr.pressed.connect(func():
		var hold := {}
		hold["p"] = credits(func(): (hold["p"] as Control).queue_free())
		root.add_child(hold["p"]))
	links.add_child(cr)
	var vs := String(ProjectSettings.get_setting("application/config/version", "?"))
	var ver := UIK.label(L.f("Version %s", [vs]), "SmallLabel", 16, UIK.col("dim", Color(0.75, 0.7, 0.62)))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ver)
	return root


const FONT_NOTICES := """Alegreya SC (titles): Copyright 2011 The Alegreya Project Authors (https://github.com/huertatipografica/Alegreya)
New Rocker (logo): Copyright (c) 2012 Pablo Impallari, Brenda Gallo, Rodrigo Fuenzalida, with Reserved Font Name New Rocker
Noto Sans, Noto Sans Thai, Noto Sans Arabic: Copyright 2015-2020 Google LLC
Noto Sans CJK: Copyright 2014-2021 Adobe (http://www.adobe.com/)
All of them under the SIL Open Font License 1.1, printed below."""


## What the game is made with. The engine, its libraries and the fonts are free to use as long as these notices come along.
static func credits(on_close: Callable) -> Control:
	var root := _base()
	root.name = "CreditsPanel"
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var frame := UIK.panel("FramePanel")
	frame.custom_minimum_size = Vector2(1000, 660)
	center.add_child(frame)
	shrink_to_fit(frame, center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	frame.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := _outlined(UIK.label("Credits", "TitleLabel", 40, UIK.col("gold", Color.GOLD)))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UIK.button("Close", "", Vector2(150, 64))
	close.name = "CloseButton"
	close.pressed.connect(on_close)
	head.add_child(close)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	sc.add_child(list)
	# legal texts stay in English, word for word
	var para := func(txt: String, size: int, color: Color, variation := "") -> void:
		var l := UIK.label(txt, variation, size, color)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(l)
	var gold: Color = UIK.col("gold", Color.GOLD)
	var body: Color = UIK.col("text", Color(0.95, 0.9, 0.82))
	var dim: Color = UIK.col("dim", Color(0.75, 0.7, 0.62))
	para.call("Emberpit %s" % String(ProjectSettings.get_setting("application/config/version", "")), 28, gold, "HeadLabel")
	para.call("Models, effects, music and sounds are made in code for this game.", 20, body)
	para.call("Godot Engine", 26, gold, "HeadLabel")
	para.call("This game uses Godot Engine, available under the following license:\n\n" + Engine.get_license_text().strip_edges(), 17, body)
	para.call("Fonts", 26, gold, "HeadLabel")
	para.call(FONT_NOTICES, 17, body)
	para.call("Libraries inside Godot Engine", 26, gold, "HeadLabel")
	var libs := []
	for x in Engine.get_copyright_info():
		for p in x["parts"]:
			libs.append("%s: (c) %s. %s" % [x["name"], "; ".join(p["copyright"]), p["license"]])
	for i in range(0, libs.size(), 12):    # short blocks: only those on screen are drawn
		para.call("\n".join(libs.slice(i, i + 12)), 15, dim)
	var lic := Engine.get_license_info()
	for k in lic:
		para.call(k, 20, gold)
		var block := ""
		for part in String(lic[k]).split("\n\n"):
			block += ("\n\n" if block != "" else "") + part
			if block.length() > 1500:
				para.call(block, 15, dim)
				block = ""
		if block != "":
			para.call(block, 15, dim)
	UIK.pass_touch(sc)
	return root


## Every language in its own name, the current one highlighted. on_pick(code) applies it.
static func language_picker(on_pick: Callable, on_close: Callable) -> Control:
	var root := _base()
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var frame := UIK.panel("FramePanel")
	center.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	frame.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var t := _outlined(UIK.label("Language", "TitleLabel", 36, UIK.col("gold", Color.GOLD)))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UIK.button("Close", "", Vector2(150, 64))
	close.pressed.connect(on_close)
	head.add_child(close)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for l in L.LANGS:
		var code: String = l[0]
		var b := UIK.button(l[1], "PrimaryButton" if code == L.lang else "", Vector2(250, 64))
		b.name = "Lang_" + code
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func(): on_pick.call(code))
		grid.add_child(b)
	return root


# ---------------------------------------------------------------- hero select
static func hero_select(on_start: Callable, on_back: Callable, cfg := {}) -> Control:
	var any_hero: bool = cfg.get("mode", "classic") == "practice"
	var root := _base()
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.02, 0.01, 0.55)
	root.add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := UIK.safe_margins((Engine.get_main_loop() as SceneTree).root)
	margin.add_theme_constant_override("margin_left", int(16 + m.x))
	margin.add_theme_constant_override("margin_right", int(16 + m.z))
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	root.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	margin.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	v.add_child(head)
	var back := UIK.button("Back", "", Vector2(140, 64))
	back.pressed.connect(on_back)
	head.add_child(back)
	var title := _outlined(UIK.label("Choose your hero", "TitleLabel", 40, UIK.col("gold", Color.GOLD)))
	if not cfg.is_empty():
		title.text = L.t("Choose your hero") + "  ·  " + Modes.label(cfg)
		title.add_theme_font_size_override("font_size", 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.custom_minimum_size = Vector2(100, 0)
	title.resized.connect(func(): UIK.fit_words(title, title.size.x, 2 if title.size.x < 560.0 else 1, false))
	head.add_child(title)
	var start := UIK.button("Begin Run", "PrimaryButton", Vector2(220, 72))
	start.add_theme_font_size_override("font_size", 28)
	head.add_child(start)
	# roster grid on the left (scrolls once the roster outgrows it), details of the selected hero on the right
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var narrow := _narrow()
	var cols := 4 if narrow else 5
	scroll.custom_minimum_size = Vector2(cols * TILE_W + (cols - 1) * 8 + 12, 0)
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	# the card scrolls on its own: a long hero in a long language never pushes the screen past the bottom edge
	var detail_holder := ScrollContainer.new()
	detail_holder.name = "DetailScroll"
	detail_holder.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(detail_holder)
	var state := {"sel": DB.HERO_ORDER[0], "tiles": {}}
	var can := func(id: String) -> bool: return any_hero or Profile.is_unlocked(id)
	var refresh := func():
		for id in state["tiles"]:
			var tile: Control = state["tiles"][id]
			(tile.get_meta("ring") as Control).visible = id == state["sel"]
		for c in detail_holder.get_children():
			if not c is ScrollBar:
				c.queue_free()
		var card := _hero_detail(state["sel"], can.call(state["sel"]), narrow)
		UIK.pass_touch(card)
		detail_holder.add_child(card)
		detail_holder.scroll_vertical = 0
		start.disabled = not can.call(state["sel"])
	var order: Array = DB.STARTERS.duplicate()
	for id in DB.HERO_ORDER:
		if not id in order:
			order.append(id)
	for id in order:
		var tile := _hero_tile(id, can.call(id))
		grid.add_child(tile)
		state["tiles"][id] = tile
		var hid: String = id
		var btn: Button = tile.get_meta("button")
		btn.pressed.connect(func():
			if state["sel"] == hid:
				if can.call(hid):
					on_start.call(hid)
				return
			state["sel"] = hid
			Audio.play("click")
			refresh.call())
	start.pressed.connect(func():
		if can.call(state["sel"]):
			on_start.call(state["sel"]))
	refresh.call()
	return root


const TILE_W := 136.0


## Places a square icon at the left (0), middle (0.5) or right (1) of its parent, y px from the top.
static func _pin(ic: TextureRect, side: float, y: float) -> TextureRect:
	var w := ic.custom_minimum_size.x
	ic.anchor_left = side
	ic.anchor_right = side
	ic.offset_left = -w * side
	ic.offset_right = w * (1.0 - side)
	ic.offset_top = y
	ic.offset_bottom = y + w
	return ic


static func _fit(l: Label) -> Label:
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.custom_minimum_size = Vector2(60, 0)
	l.resized.connect(_shrink.bind(l))
	return l


static func _shrink(l: Label) -> void:
	UIK.fit_font(l, l.size.x)


## "Physical" / "Magic" / "Mixed" in its colour, so a team can see who covers armored and warded foes.
static func _dmg_label(id: String, size: int, long := false, trim := true) -> Label:
	var dt: Dictionary = DB.DMG_TYPES[DB.hero_dmg_type(id)]
	var txt: String = L.t({"phys": "Deals physical damage", "magic": "Deals magic damage", "mixed": "Deals mixed damage"}[DB.hero_dmg_type(id)]) if long else L.t(dt["name"])
	var l := UIK.label(txt, "SmallLabel", size, dt["color"])
	if trim:
		_fit(l)
	l.name = "DmgType"
	return l


static func difficulty_name(n: int) -> String:
	return L.t(["Easy", "Easy", "Medium", "Hard"][clampi(n, 0, 3)])


## The narrowest phones (16:9) get smaller text in the wide cards.
static func _narrow() -> bool:
	return (Engine.get_main_loop() as SceneTree).root.get_visible_rect().size.x < 1420.0


## True while a new player (fewer than DB.STARTER_RUNS finished runs) should see this hero marked as an easy first pick.
static func starter_badge(id: String) -> bool:
	return id in DB.STARTERS and int(Profile.d()["totals"]["runs"]) < DB.STARTER_RUNS


## Small roster tile: portrait, name, playstyle tag; a star on easy first picks, the damage type in the corner.
## The whole tile is a button.
static func _hero_tile(id: String, open := true) -> Control:
	var d: Dictionary = DB.HEROES[id]
	var holder := MarginContainer.new()
	holder.custom_minimum_size = Vector2(TILE_W, 0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := UIK.panel("CardPanel")
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(0, 82)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pic)
	var por := _pin(UIK.icon_rect("portrait_" + id, 82), 0.5, 0.0)
	pic.add_child(por)
	if not open:
		por.modulate = Color(0.4, 0.38, 0.36)
		pic.add_child(_pin(UIK.icon_rect("lock", 40), 0.5, 20.0))
	if starter_badge(id):
		var badge := _pin(UIK.icon_rect("star", 26), 0.0, 0.0)
		badge.name = "StarterBadge"
		pic.add_child(badge)
	var kinds: Array = {"phys": ["attack"], "magic": ["spark"]}.get(DB.hero_dmg_type(id), ["spark", "attack"])
	for i in kinds.size():
		var dt := _pin(UIK.icon_rect(kinds[i], 22), 1.0, i * 25.0)
		dt.name = "DmgType%d" % i
		pic.add_child(dt)
	var n := _fit(UIK.label(d["name"], "HeadLabel", 17, UIK.col("ember", Color(1, 0.55, 0.25)) if open else Color(0.62, 0.58, 0.52)))
	n.add_theme_constant_override("outline_size", 4)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var t := _fit(UIK.label(L.t(d.get("tag", "")) if open else L.t("Locked"), "SmallLabel", 16, UIK.col("gold", Color.GOLD) if open else Color(0.62, 0.58, 0.52)))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	# selection ring: a bright frame drawn over the tile
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = UIK.col("gold", Color.GOLD)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(10)
	ring.add_theme_stylebox_override("panel", sb)
	holder.add_child(ring)
	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.tooltip_text = d["name"]
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		btn.add_theme_stylebox_override(st, empty)
	holder.add_child(btn)
	holder.set_meta("button", btn)
	holder.set_meta("ring", ring)
	return holder


## Details of one hero: who they are, how they play, and their skills.
static func _hero_detail(id: String, open := true, narrow := false) -> Control:
	var d: Dictionary = DB.HEROES[id]
	var px := 0 if narrow else 2   # text size step
	var card := UIK.panel("FramePanel")
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	var pic := UIK.icon_rect("portrait_" + id, 112 if narrow else 136)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(pic)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(names)
	names.add_child(_fit(_outlined(UIK.label(d["name"], "TitleLabel", 34 + px, UIK.col("ember", Color(1, 0.55, 0.25))), 6)))
	names.add_child(_fit(UIK.label(L.t(d["title"]), "", 20 + px, UIK.col("text", Color(0.95, 0.9, 0.82)))))
	var stat_names := {"str": "Strength", "agi": "Agility", "int": "Intellect"}
	var role := UIK.label("%s · %s · %s" % [L.t(d.get("tag", "")), L.t(d["role"]), L.t(stat_names[d["primary"]])], "SmallLabel", 17 + px, UIK.col("dim", Color(0.75, 0.7, 0.62)))
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role.custom_minimum_size = Vector2(120, 0)
	names.add_child(role)
	var facts := HFlowContainer.new()
	facts.add_theme_constant_override("h_separation", 22)
	facts.add_theme_constant_override("v_separation", 0)
	names.add_child(facts)
	facts.add_child(UIK.label(L.f("Difficulty: %s", [difficulty_name(int(d.get("difficulty", 1)))]), "SmallLabel", 17 + px, UIK.col("gold", Color.GOLD)))
	facts.add_child(_dmg_label(id, 17 + px, true, false))
	var mp := Meta.mastery_progress(id)
	var ml := UIK.label(L.f("Mastery %d", [Meta.mastery(id)]) + ("  ·  %d / %d" % [mp[0], mp[1]] if int(mp[1]) > 0 else "  ·  " + L.t("Master")), "SmallLabel", 17 + px, PlayMenu.SOUL_COL)
	ml.name = "MasteryLabel"
	ml.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	facts.add_child(ml)
	if starter_badge(id):
		facts.add_child(UIK.label("Good first pick", "SmallLabel", 17 + px, Color(0.55, 0.95, 0.55)))
	if not open:
		var pr := Profile.progress(id)
		var lk := UIK.label(L.f("Locked: %s (%d / %d)", [L.t(Modes.UNLOCKS.get(id, {}).get("text", "")), pr[0], pr[1]]), "SmallLabel", 17 + px, UIK.col("danger", Color(1, 0.45, 0.4)).lightened(0.2))
		lk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lk.custom_minimum_size = Vector2(120, 0)
		lk.name = "LockLabel"
		names.add_child(lk)
	var ps := UIK.label(L.t(d["playstyle"]), "", 18 + px, UIK.col("text", Color(0.95, 0.9, 0.82)))
	ps.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ps.custom_minimum_size = Vector2(200, 0)
	v.add_child(ps)
	v.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for sk in hero_skills(id):
		var sid: String = sk[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(row)
		var sic := UIK.icon_rect(sid, 48 if narrow else 58)
		sic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(sic)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tv)
		var sn := UIK.label(UIK.skill_title(sid, sk[1], sk[2]), "HeadLabel", 18 + px, UIK.col("gold", Color.GOLD))
		sn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sn.custom_minimum_size = Vector2(150, 0)
		tv.add_child(sn)
		var dl := UIK.label(L.t(DB.SKILLS[sid]["desc"]), "SmallLabel", 16 + px, UIK.col("text", Color(0.9, 0.86, 0.8)))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(150, 0)
		tv.add_child(dl)
	return card


## [skill id, slot, form] of every skill a hero has; a second set ("beast") comes right after the first two.
static func hero_skills(id: String) -> Array:
	var d: Dictionary = DB.HEROES[id]
	var sk: Array = d["skills"]
	var out := [[sk[0], 0, ""], [sk[1], 1, ""]]
	if d.has("beast_skills"):
		out.append([d["beast_skills"][0], 0, "beast"])
		out.append([d["beast_skills"][1], 1, "beast"])
	out.append([sk[2], 2, ""])
	out.append([sk[3], 3, ""])
	return out


# ---------------------------------------------------------------- end screen
static func end_screen(run: Run, on_again: Callable, on_title: Callable) -> Control:
	var root := _base()
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var win := run.result == "victory" or run.result == "training"
	shade.color = Color(0.06, 0.03, 0.0, 0.42) if win else Color(0.02, 0.01, 0.01, 0.6)
	root.add_child(shade)
	if win:
		root.add_child(_ember_rain())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var frame := UIK.panel("FramePanel")
	frame.custom_minimum_size = Vector2(1080, 0)
	center.add_child(frame)
	# a long summary (rewards, unlocks, bounties) never pushes the buttons off a phone screen: the card shrinks to fit
	shrink_to_fit(frame, center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	frame.add_child(v)
	var gold := UIK.col("gold", Color(1.0, 0.8, 0.3))
	if run.result == "training":
		return _training_end(root, v, on_again, on_title)
	var hd: Dictionary = DB.HEROES[run.hero_id]
	# headline: the hero's portrait beside the verdict
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 22)
	v.add_child(top)
	var pic := UIK.icon_rect("portrait_" + run.hero_id, 124)
	if not win:
		pic.modulate = Color(0.62, 0.58, 0.58)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(pic)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tv)
	var t := _outlined(UIK.label(L.t("Victory!") if win else L.t("Defeat"), "TitleLabel", 68 if win else 60, gold.lightened(0.15) if win else UIK.col("danger", Color(0.9, 0.3, 0.3))), 12)
	if win:
		t.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.1, 0.7))
		t.add_theme_constant_override("shadow_outline_size", 22)
	tv.add_child(t)
	if win:
		tv.add_child(_outlined(UIK.label("Champion of the Pit", "HeadLabel", 30, UIK.col("ember", Color(1, 0.55, 0.25))), 7))
	var sub_text: String = L.f("%s survived all 20 waves." if win else "%s fell in the Pit.", [hd["name"]])
	if run.mode == "endless":
		sub_text = L.f("%s held out until wave %d.", [hd["name"], run.max_wave_reached])
	elif run.duel.ladder():
		sub_text = L.f("%s beat all %d rivals.", [hd["name"], Duel.LADDER_ROUNDS]) if win else L.f("%s fell on duel %d of %d.", [hd["name"], run.wave, Duel.LADDER_ROUNDS])
	elif run.mode == "delve":
		sub_text = L.f("%s cleared all %d depths of the Undercroft." if win else "%s fell on depth %d of the Undercroft.", [hd["name"],
			Delve.DEPTHS if win else Delve.depth_of(run.max_wave_reached)])
	if not win and run.slain_by != "":
		sub_text += " " + L.f("Slain by: %s.", [run.slain_by])
	if not run.companions.is_empty():
		sub_text += " " + L.f("Allies: %s.", [", ".join(run.companions.map(func(c): return c.data["name"]))])
	var sub := UIK.label(sub_text, "", 22, UIK.col("text", Color(0.95, 0.9, 0.82)))
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(620, 0)
	tv.add_child(sub)
	v.add_child(_run_summary(run))
	v.add_child(HSeparator.new())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 44)
	v.add_child(body)
	var left := GridContainer.new()
	left.columns = 2
	left.add_theme_constant_override("h_separation", 24)
	left.add_theme_constant_override("v_separation", 2)
	body.add_child(left)
	var rows := [
		["Duels won", "%d / %d" % [run.max_wave_reached, Duel.LADDER_ROUNDS]] if run.duel.ladder() else
		["Depth reached", "%d / %d" % [Delve.depth_of(run.max_wave_reached), Delve.DEPTHS]] if run.mode == "delve" else
			["Wave reached", ("%d" % run.max_wave_reached) if run.mode == "endless" else ("%d / %d" % [run.max_wave_reached, DB.TOTAL_WAVES])],
		["Level", str(run.hero.level)],
		["Kills", str(run.stats["kills"])],
		["Gold earned", str(run.stats["gold_earned"])],
		["Deaths", str(run.stats["deaths"])],
		["Time", UIK.fmt_time(run.run_time)],
	]
	for r in rows:
		left.add_child(UIK.label(L.t(r[0]), "", 22, UIK.col("dim", Color(0.75, 0.7, 0.62)).lightened(0.1)))
		var val := UIK.label(r[1], "", 22, UIK.col("text", Color(0.95, 0.9, 0.82)))
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		left.add_child(val)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 2)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	right.add_child(UIK.label("Damage dealt", "HeadLabel", 22, UIK.col("gold", Color.GOLD)))
	var db: Dictionary = run.stats["damage_by"]
	var keys := db.keys()
	keys.sort_custom(func(x, y): return db[x] > db[y])
	# names, bars and numbers line up in columns; each bar is drawn against the strongest source
	var dmg := GridContainer.new()
	dmg.name = "DamageGrid"
	dmg.columns = 3
	dmg.add_theme_constant_override("h_separation", 14)
	dmg.add_theme_constant_override("v_separation", 0)
	right.add_child(dmg)
	for i in mini(6, keys.size()):
		var k: String = keys[i]
		dmg.add_child(UIK.label(source_name(k), "SmallLabel", 20, UIK.col("text", Color(0.95, 0.9, 0.82))))
		var b := UIK.bar("FlowBar" if i > 0 else "XpBar", UIK.col("ember", Color(1, 0.5, 0.2)), Vector2(200, 18))
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grow_bar(b, db[k] / maxf(1.0, db[keys[0]]), 0.25 + 0.08 * i)
		dmg.add_child(b)
		var n := UIK.label(_short(db[k]), "SmallLabel", 20, UIK.col("dim", Color(0.75, 0.7, 0.62)).lightened(0.1))
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		dmg.add_child(n)
	if keys.is_empty():
		right.add_child(UIK.label("-", "SmallLabel", 18))
	v.add_child(_end_buttons("Play Again", on_again, on_title))
	return root


## A damage source of Run.stats["damage_by"] in the player's language.
static func source_name(tag: String) -> String:
	return L.f("%s (ally)", [tag.trim_suffix(" (ally)")]) if tag.ends_with(" (ally)") else L.t(tag)


static func _end_buttons(go: String, on_go: Callable, on_title: Callable) -> Control:
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 20)
	var again := UIK.button(go, "PrimaryButton", Vector2(300, 88))
	again.name = "AgainButton"
	again.add_theme_font_size_override("font_size", 30)
	again.pressed.connect(on_go)
	btns.add_child(again)
	var tt := UIK.button("Title", "", Vector2(210, 88))
	tt.pressed.connect(on_title)
	btns.add_child(tt)
	var fb := UIK.button("Feedback", "", Vector2(210, 88))
	fb.name = "FeedbackButton"
	fb.pressed.connect(func(): OS.shell_open(Game.feedback_url()))
	btns.add_child(fb)
	return btns


## The bar fills from empty when the screen opens.
static func _grow_bar(b: ProgressBar, to: float, delay: float) -> void:
	b.value = 0.0
	b.ready.connect(func():
		var tw := b.create_tween()
		tw.tween_interval(delay)
		tw.tween_property(b, "value", to, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))


## A label whose number runs up from zero when the screen opens. fmt takes the number: func(n) -> String.
static func _count_up(l: Label, to: int, fmt: Callable, delay := 0.3) -> Label:
	l.text = fmt.call(to)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if to <= 0:
		return l
	l.ready.connect(func():
		var last := [0]
		var tw := l.create_tween()
		tw.tween_interval(delay)
		tw.tween_method(func(x: float):
			l.text = fmt.call(int(x))
			if int(x * 12.0 / to) != last[0]:   # a dozen ticks however big the number is
				last[0] = int(x * 12.0 / to)
				Audio.play("count", 0.0, 1.0 + 0.04 * last[0]), 0.0, float(to), 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func(): l.text = fmt.call(to)))
	return l


## End of Training: what's next instead of run stats.
static func _training_end(root: Control, v: VBoxContainer, on_play: Callable, on_title: Callable) -> Control:
	v.add_theme_constant_override("separation", 14)
	var t := _outlined(UIK.label("Training complete!", "TitleLabel", 60, UIK.col("gold", Color(1.0, 0.8, 0.3)).lightened(0.15)), 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	# the two main modes and the sandbox, one card each
	for m in ["classic", "delve", "practice"]:
		var md: Dictionary = Modes.MODES[m]
		var card := UIK.panel("CardPanel")
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)
		var ic := UIK.icon_rect(md["icon"], 84)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(ic)
		var nm := UIK.label(L.t(md["name"]), "HeadLabel", 26, UIK.col("ember", Color(1, 0.55, 0.25)))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(nm)
		var ds := UIK.label(L.t(md["desc"]), "SmallLabel", 18, UIK.col("text", Color(0.95, 0.9, 0.82)))
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.custom_minimum_size = Vector2(300, 0)
		cv.add_child(ds)
	v.add_child(_end_buttons("Play", on_play, on_title))
	return root


## Mode, tier, score and anything newly unlocked, under the end screen's headline.
static func _run_summary(run: Run) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var info: Dictionary = run.end_info
	var line := Modes.label(run.cfg)
	var l := UIK.label(line, "HeadLabel", 24, UIK.col("gold", Color.GOLD))
	if run.cfg.get("counts", false):
		var best: String = "  " + L.t("(new best!)") if info.get("best", false) else ""
		_count_up(l, int(info.get("score", run.score())), func(n: int): return line + "  ·  " + L.f("Score %d", [n]) + best)
	elif run.mode == "practice":
		l.text = line + "  ·  " + L.t("not recorded")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.name = "SummaryLabel"
	v.add_child(l)
	if info.has("souls"):
		# what the run paid toward the Altar and the hero's mastery
		var ms: Array = info.get("mastery", [1, 1, 0])
		var hn: String = DB.HEROES[run.hero_id]["name"]
		var mastery := L.f("%s Mastery %d", [hn, int(ms[1])]) + (" ▲" if int(ms[1]) > int(ms[0]) else "")
		var rl := _count_up(UIK.label("", "HeadLabel", 24, PlayMenu.SOUL_COL), int(info["souls"]) + int(ms[2]),
			func(n: int): return L.f("+%d Souls", [n]) + "  ·  " + mastery, 0.8)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rl.name = "RewardLabel"
		v.add_child(rl)
		var extra := []
		if int(ms[1]) > int(ms[0]) and int(ms[0]) < Meta.MASTERY_SKIN and int(ms[1]) >= Meta.MASTERY_SKIN:
			extra.append(L.f("Legendary skin unlocked for %s!", [hn]))
		if int(info.get("heat_opened", 0)) > 0:
			extra.append(L.f("Heat %d opened!", [int(info["heat_opened"])]))
		for b in run.bounties_done:
			extra.append(L.f("Bounty complete: +%d Souls", [int(b["souls"])]))
		if not extra.is_empty():
			var el := _outlined(UIK.label("  ·  ".join(extra.slice(0, 3)), "", 20, UIK.col("ember", Color(1, 0.55, 0.25))), 5)
			el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			el.custom_minimum_size = Vector2(800, 0)
			el.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			v.add_child(el)
	for u in info.get("unlocks", []):
		var ul := _outlined(UIK.label(L.f("Unlocked: %s!", [L.t(u)]), "", 24, UIK.col("ember", Color(1, 0.55, 0.25))), 6)
		ul.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(ul)
	return v


## Rising embers across the whole screen (victory).
static func _ember_rain() -> Control:
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := CPUParticles2D.new()
	p.amount = 90
	p.lifetime = 4.0
	p.preprocess = 2.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(700, 10)
	p.position = Vector2(640, 760)
	p.direction = Vector2(0, -1)
	p.spread = 25.0
	p.gravity = Vector2(0, -20)
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 220.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	p.color_ramp = g
	holder.add_child(p)
	holder.resized.connect(func():
		p.position = Vector2(holder.size.x * 0.5, holder.size.y + 40.0)
		p.emission_rect_extents = Vector2(holder.size.x * 0.55, 10))
	return holder


static func _short(v: float) -> String:
	if v >= 10000.0:
		return "%.1fk" % (v / 1000.0)
	return str(int(v))


# ---------------------------------------------------------------- pause
## Buttons on the left, switches and a controls reminder on the right. keeps: leaving now can be continued later.
static func pause_menu(on_resume: Callable, on_quit: Callable, keeps := true) -> Control:
	var root := _base()
	root.name = "PauseMenu"
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var frame := UIK.panel("FramePanel")
	center.add_child(frame)
	shrink_to_fit(frame, center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	frame.add_child(v)
	var t := _outlined(UIK.label("Paused", "TitleLabel", 48, UIK.col("gold", Color.GOLD)))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 14)
	cols.add_child(left)
	var r := UIK.button("Resume", "PrimaryButton", Vector2(380, 104))
	r.name = "ResumeButton"
	r.add_theme_font_size_override("font_size", 32)
	r.pressed.connect(on_resume)
	left.add_child(r)
	var more := UIK.button("Settings", "", Vector2(380, 80))
	more.name = "SettingsButton"
	more.add_theme_font_size_override("font_size", 26)
	more.pressed.connect(func():
		var hold := {}
		hold["p"] = settings_panel(func(): (hold["p"] as Control).queue_free())
		root.add_child(hold["p"]))
	left.add_child(more)
	var q := UIK.button("Quit to Title", "", Vector2(380, 80))
	q.name = "QuitButton"
	q.add_theme_font_size_override("font_size", 26)
	q.pressed.connect(func():
		root.add_child(confirm("Leave this run?", "It is saved: Continue on the title screen takes you back to your last camp." if keeps
			else "This run is not saved: leaving ends it.", "Quit to Title", on_quit)))
	left.add_child(q)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.custom_minimum_size = Vector2(460, 0)
	cols.add_child(right)
	var audio_row := HBoxContainer.new()
	audio_row.add_theme_constant_override("separation", 12)
	for pair in [["Sound", "sound"], ["Music", "music"]]:
		var tg := _toggle(pair[0], pair[1])
		tg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		audio_row.add_child(tg)
	right.add_child(audio_row)
	right.add_child(_toggle("Open shop when near", "auto_shop"))
	var help := UIK.label("Left thumb: move.  Tap a skill: quick cast.\nDrag from a skill: aim, release to cast;\ndrag back onto it to cancel.  Tap + to rank up.\nThe (i) button shows what every skill does.", "SmallLabel", 18, UIK.col("dim", Color(0.75, 0.7, 0.62)))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(460, 0)
	right.add_child(help)
	return root


## A small "are you sure?" card over whatever is open. Its first button does it, Cancel (or Back) closes the card.
static func confirm(title: String, text: String, yes: String, on_yes: Callable) -> Control:
	var root := _base()
	root.name = "Confirm"
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var frame := UIK.panel("FramePanel")
	center.add_child(frame)
	shrink_to_fit(frame, center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	frame.add_child(v)
	var t := _outlined(UIK.label(title, "TitleLabel", 40, UIK.col("gold", Color.GOLD)))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := UIK.label(text, "", 22, UIK.col("text", Color(0.95, 0.9, 0.82)))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(620, 0)
	v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	v.add_child(row)
	var y := UIK.button(yes, "", Vector2(290, 84))
	y.name = "YesButton"
	y.pressed.connect(on_yes)
	row.add_child(y)
	var no := UIK.button("Cancel", "PrimaryButton", Vector2(290, 84))
	no.name = "CancelButton"
	no.pressed.connect(root.queue_free)
	row.add_child(no)
	return root


# ---------------------------------------------------------------- skill info
## Every skill of the hero on one card: name, key, rank, cost, cooldown and what it does. Opened by the HUD's info button.
static func skill_info(h: Hero, on_close: Callable) -> Control:
	var root := _base()
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, 0.6)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var frame := UIK.panel("FramePanel")
	center.add_child(frame)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	frame.add_child(outer)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	outer.add_child(head)
	var t := _outlined(UIK.label(L.f("%s skills", [DB.HEROES[h.hero_id]["name"]]), "TitleLabel", 36, UIK.col("gold", Color.GOLD)))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UIK.button("Close", "PrimaryButton", Vector2(150, 72))
	close.pressed.connect(on_close)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(1000, 520)
	outer.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for slot in 4:
		list.add_child(_skill_row(h, slot, h.skill_ids[slot]))
	# the other form's skills (Twinhide): shown too, so switching isn't the only way to read them
	for slot in 4:
		for sk in hero_skills(h.hero_id):
			if sk[1] == slot and sk[0] != h.skill_ids[slot]:
				list.add_child(_skill_row(h, slot, sk[0], true))
	UIK.pass_touch(list)   # swipe anywhere on the rows to scroll, not just the bar
	# fit the card to the screen (phones are ~720 px tall at base size)
	root.resized.connect(func():
		var s := root.size
		scroll.custom_minimum_size = Vector2(minf(1000.0, s.x - 120.0), minf(560.0, s.y - 200.0)))
	return root


static func _skill_row(h: Hero, slot: int, sid: String, other_form := false) -> Control:
	var sd: Dictionary = DB.SKILLS[sid]
	var r: int = h.ranks[slot]
	var ri := clampi(r - 1, 0, 3)
	var row := PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.065, 0.045, 0.97)
	bg.border_color = UIK.col("frame", Color(0.54, 0.42, 0.23))
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(10)
	bg.set_content_margin_all(14)
	row.add_theme_stylebox_override("panel", bg)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	row.add_child(hb)
	var ic := UIK.icon_rect(sid, 84)
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if r == 0:
		ic.modulate = Color(0.6, 0.6, 0.6)
	hb.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(v)
	var name_line := UIK.skill_title(sid, slot) + ("  " + L.t("(ultimate)") if slot == 3 else "")
	if other_form:
		name_line += "  ·  " + L.t("other form")
	v.add_child(UIK.label(name_line, "HeadLabel", 26, UIK.col("gold", Color.GOLD)))
	var bits := [L.f("Rank %d/%d", [r, h.max_rank(slot)]) if r > 0 else L.t("Not learned yet")]
	var mana: Array = sd.get("mana", [])
	if not mana.is_empty():
		bits.append(L.f("%d mana", [int(mana[mini(ri, mana.size() - 1)])]))
	var cds: Array = sd.get("cd", [])
	if not cds.is_empty():
		bits.append(L.f("%ss cooldown", [String.num(float(cds[mini(ri, cds.size() - 1)]), 1).trim_suffix(".0")]))
	if h.can_rank_up(slot) and not other_form:
		bits.append(L.t("rank up ready: tap + on its button"))
	v.add_child(UIK.label("  ·  ".join(bits), "SmallLabel", 18, UIK.col("dim", Color(0.75, 0.7, 0.62))))
	var d := UIK.label(L.t(sd.get("desc", "")), "", 20, UIK.col("text", Color(0.95, 0.92, 0.85)))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(600, 0)
	v.add_child(d)
	return row


# ---------------------------------------------------------------- delve choice
## Delve: a card per option (relics: pick 1 of 3; the stairs: press on / rest). on_pick(id) is called once.
static func delve_choice(data: Dictionary, on_pick: Callable) -> Control:
	var root := _base()
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.0, 0.0, 0.9)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var t := _outlined(UIK.label(String(data.get("title", "")), "TitleLabel", 44, UIK.col("gold", Color.GOLD)))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := _outlined(UIK.label(String(data.get("sub", "")), "", 22, Color(0.85, 0.8, 0.72)), 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var done := [false]
	var opts: Array = data.get("options", [])
	var card_w := 330.0 if opts.size() >= 3 else 380.0
	for o in opts:
		var col: Color = o.get("color", Color.WHITE)
		var b := UIK.button("", "", Vector2(card_w, 330))
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.07, 0.07, 0.96)
		sb.border_color = col.darkened(0.2)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(14)
		var sbh := sb.duplicate() as StyleBoxFlat
		sbh.bg_color = Color(0.16, 0.12, 0.1, 0.98)
		sbh.border_color = col.lightened(0.2)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sbh)
		b.add_theme_stylebox_override("pressed", sbh)
		var cv := VBoxContainer.new()
		cv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cv.offset_left = 18
		cv.offset_right = -18
		cv.offset_top = 18
		cv.offset_bottom = -14
		cv.add_theme_constant_override("separation", 10)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cv)
		var ic := UIK.icon_rect(String(o.get("icon", "")), 96)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(ic)
		var nm := _outlined(UIK.label(L.t(String(o.get("name", ""))), "HeadLabel", 28, col.lightened(0.15)), 6)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(nm)
		UIK.fit_words(nm, card_w - 40.0, 2)
		var ds := UIK.label(String(o.get("desc", "")), "", 21, Color(0.9, 0.86, 0.78))
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(ds)
		var id := String(o.get("id", ""))
		b.pressed.connect(func():
			if done[0]:
				return
			done[0] = true
			Audio.play("relic")
			on_pick.call(id))
		row.add_child(b)
	if int(data.get("reroll", 0)) > 0:
		var rb := UIK.button(L.f("Reroll (%d left)", [int(data["reroll"])]), "", Vector2(280, 64))
		rb.name = "RerollButton"
		rb.pressed.connect(func():
			if done[0]:
				return
			done[0] = true
			Audio.play("click")
			on_pick.call("__reroll"))
		var rc := CenterContainer.new()
		rc.add_child(rb)
		v.add_child(rc)
	return root
