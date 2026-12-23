extends CanvasLayer
## In-run HUD: bars, wave/prep info, gold & lives, boss bar, toasts, banner, item slots, shop, touch controls.

signal pause_requested
signal skills_info_requested

const ShopUi := preload("res://scripts/ui/shop_ui.gd")   # comes in with the HUD, so the first visit doesn't wait for it

var run: Run
var root: Control
var controls: Control
var world_bars: Control
var minimap: Control = null   # Delve only (scripts/ui/minimap.gd)
var shop: Control = null

var hp_bar: ProgressBar
var hp_label: Label
var mana_bar: ProgressBar
var mana_label: Label
var xp_bar: ProgressBar
var level_label: Label
var meter_bar: ProgressBar
var meter_fill: StyleBoxTexture
var meter_label: Label
var meter_box: Control
var wave_label: Label
var status: BoxContainer      # under the wave: what's left and the weather, on two lines where that doesn't fit
var left_label: Label         # foes left, the way to the lair, a duel's seconds
var prep_box: Control
var prep_label: Label
var fight_btn: Button
var shop_btn: Button
var duel_btn: Button
var party_rows: Array = []   # [{hero, bar, level, row}] for each AI ally
var preview_duel: Label
var boss_box: Control
var preview_box: Control
var preview_name: Label
var preview_rule: Label
var preview_desc: Label
var preview_weather: Label
var preview_foes: Label
var weather_label: Label
var _preview_wave := ""
var boss_bar: ProgressBar
var boss_label: Label
var boss_holder: Control
var _top_shown := []          # what the wave line says and the width it was fitted to
var gold_label: Label
var lives_label: Label
var pause_btn: Button
var info_btn: Button
var toast_box: VBoxContainer      # short feedback ("Not enough mana"), just above the item slots
var hint_pill: PanelContainer     # a longer hint, one at a time, under the hero
var hint_label: Label
var _hints: Array = []            # [text, color] waiting for their turn
var _hint_t := 0.0
var banner_box: VBoxContainer
var banner_label: Label
var banner_sub: Label
var banner_tween: Tween
var slots_box: HBoxContainer
var slot_nodes: Array = []
var slot_overlay: Control
var left_col: VBoxContainer   # portrait and bars, then the camp's wave intel
var top_left: Control
var top_right: Control
var top_center: Control
var right_col: VBoxContainer
var sp_label: Label
var sp_badge: Control
var level_badge: Control
var _near_shop_dismissed := false
var _last_gold := -1
var danger: TextureRect        # red screen edges: a heavy blow, or health running out
var _sting := 0.0
var _last_hp := 1.0
var _beat_t := 0.0
var _trails: Array = []        # [bar, the pale bar behind it that follows a loss, seconds before it starts to move]


func setup(r: Run) -> void:
	run = r
	layer = 5
	root = Control.new()
	root.name = "HudRoot"
	root.theme = UIK.theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_build_danger()
	world_bars = load("res://scripts/ui/world_bars.gd").new()
	world_bars.run = run
	root.add_child(world_bars)

	controls = load("res://scripts/ui/touch_controls.gd").new()
	root.add_child(controls)
	controls.setup(run, self)

	_build_top_left()
	_build_top_center()
	_build_top_right()
	_build_slots()
	_build_banner_toasts()
	if run.delve:
		minimap = load("res://scripts/ui/minimap.gd").new()
		minimap.name = "Minimap"
		minimap.setup(run)
		minimap.size_flags_horizontal = Control.SIZE_SHRINK_END
		right_col.add_child(minimap)
		minimap.visible = false

	controls.blockers = [top_right, fight_btn, shop_btn, duel_btn, slots_box, pause_btn, info_btn, prep_box]
	run.toast_requested.connect(show_toast)
	run.banner_requested.connect(show_banner)
	root.resized.connect(_apply_safe_area)
	_apply_safe_area()


func _apply_safe_area() -> void:
	var m := UIK.safe_margins(root.get_viewport())
	var g := 16.0
	left_col.position = Vector2(m.x + g, m.y + 12.0)
	banner_box.offset_top = m.y + BANNER_Y
	toast_box.offset_bottom = -m.w - SLOT_PX - 18.0
	toast_box.offset_top = toast_box.offset_bottom
	right_col.offset_left = -right_col.get_combined_minimum_size().x - m.z - g
	right_col.offset_right = -m.z - g
	right_col.offset_top = m.y + 12.0
	top_center.offset_top = m.y + 8.0
	slots_box.offset_bottom = -m.w - 8.0
	slots_box.offset_top = slots_box.offset_bottom - SLOT_PX


const SLOT_PX := 84.0
const BANNER_Y := 148.0   # below the wave line and the boss bar
const BOSS_W := 420.0
const BARS_W := 330.0
const METER_BAR_W := 100.0
const DUEL_W := 402.0
const HINT_W := 800.0
const HINT_LEN := 40      # longer texts need reading time: they queue up as hints
const TOASTS_H := 70.0    # room for two short toasts


func _badge_box(bg: Color, border: Color, radius: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _build_top_left() -> void:
	left_col = VBoxContainer.new()
	left_col.add_theme_constant_override("separation", 14)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left_col)
	top_left = HBoxContainer.new()
	top_left.add_theme_constant_override("separation", 10)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(top_left)
	# portrait with level badge
	var pframe := UIK.panel("FramePanel")
	pframe.custom_minimum_size = Vector2(84, 84)
	pframe.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # square, however many bars and allies are listed next to it
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(pframe)
	var pstack := Control.new()
	pstack.custom_minimum_size = Vector2(72, 72)
	pstack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(pstack)
	var portrait := UIK.icon_rect("portrait_" + run.hero_id, 72)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pstack.add_child(portrait)
	# level: round dark badge on the portrait's bottom-left corner
	level_badge = _badge_box(Color(0.07, 0.05, 0.03, 0.95), UIK.col("gold", Color(0.95, 0.76, 0.3)), 18)
	level_badge.custom_minimum_size = Vector2(36, 34)
	level_badge.position = Vector2(-14, 50)
	pstack.add_child(level_badge)
	level_label = UIK.label("1", "", 22, Color(1, 0.95, 0.8))
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_badge.add_child(level_label)
	# unspent skill points: gold pill on the bottom-right corner, pulses
	sp_badge = _badge_box(UIK.col("gold", Color(0.95, 0.76, 0.3)), Color(0.2, 0.12, 0.04), 12)
	sp_badge.position = Vector2(42, 50)
	sp_badge.custom_minimum_size = Vector2(40, 32)
	sp_badge.visible = false
	pstack.add_child(sp_badge)
	sp_label = UIK.label("", "HeadLabel", 22, Color(0.16, 0.09, 0.03))
	sp_label.add_theme_constant_override("outline_size", 0)
	sp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sp_badge.add_child(sp_label)

	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 4)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(bars)
	var hp_stack := _bar_with_label("HpBar", UIK.col("hp", Color(0.85, 0.23, 0.23)), Vector2(BARS_W, 28))
	hp_bar = hp_stack[0]
	hp_label = hp_stack[1]
	bars.add_child(hp_stack[2])
	var mana_stack := _bar_with_label("ManaBar", UIK.col("mana", Color(0.23, 0.48, 0.85)), Vector2(BARS_W, 20))
	mana_bar = mana_stack[0]
	mana_label = mana_stack[1]
	bars.add_child(mana_stack[2])
	mana_stack[2].visible = not run.hero.data.get("no_mana", false)
	xp_bar = UIK.bar("XpBar", UIK.col("xp", Color(0.65, 0.36, 0.88)), Vector2(BARS_W, 10))
	bars.add_child(xp_bar)
	meter_box = HBoxContainer.new()
	meter_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter_box.add_theme_constant_override("separation", 8)
	bars.add_child(meter_box)
	meter_label = UIK.label("", "", 20, Color(1.0, 0.95, 0.86))
	meter_label.add_theme_constant_override("outline_size", 7)
	meter_label.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01))
	meter_bar = UIK.bar("MeterBar", Color.WHITE, Vector2(METER_BAR_W, 15))
	meter_fill = UIK.theme().get_stylebox("fill", "MeterBar").duplicate()
	meter_bar.add_theme_stylebox_override("fill", meter_fill)
	meter_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # what the word leaves of the bars' width
	meter_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meter_box.add_child(meter_label)
	meter_box.add_child(meter_bar)
	var m := run.hero.kit.hud_meter()
	meter_box.visible = not m.is_empty()
	meter_bar.visible = m.get("type", "") in ["flow", "bar"]
	# AI allies: one chip each (portrait, level, health) in a row under the player's bars
	if not run.companions.is_empty():
		var party := HBoxContainer.new()
		party.add_theme_constant_override("separation", 10)
		party.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bars.add_child(party)
		for c in run.companions:
			var chip := VBoxContainer.new()
			chip.add_theme_constant_override("separation", 2)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			party.add_child(chip)
			var ic := UIK.icon_rect("portrait_" + c.hero_id, 48)
			chip.add_child(ic)
			var cl := UIK.label("", "", 17)
			cl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			cl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			cl.grow_vertical = Control.GROW_DIRECTION_BEGIN
			ic.add_child(cl)
			var cb := UIK.bar("FlowBar", Color(0.3, 0.85, 0.75), Vector2(56, 11))
			chip.add_child(cb)
			party_rows.append({"hero": c, "bar": cb, "level": cl, "row": chip})


func _bar_with_label(variation: String, color: Color, sz: Vector2) -> Array:
	var holder := Control.new()
	holder.custom_minimum_size = sz
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := _trailed_bar(holder, variation, color, sz)
	var l := UIK.label("", "SmallLabel", int(sz.y * 0.62) + 2)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	holder.add_child(l)
	return [b, l, holder]


## A bar with a pale one behind it that lags after every loss, so a hit reads at a glance.
func _trailed_bar(holder: Control, variation: String, color: Color, sz: Vector2) -> ProgressBar:
	var trail := UIK.bar(variation, color, sz)
	var pale := StyleBoxFlat.new()
	pale.bg_color = Color(1.0, 0.86, 0.62)
	pale.set_corner_radius_all(4)
	trail.add_theme_stylebox_override("fill", pale)
	var b := UIK.bar(variation, color, sz)
	b.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	for x in [trail, b]:
		x.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.add_child(x)
	_trails.append([b, trail, 0.0])
	return b


func _tick_trails(dt: float) -> void:
	for t in _trails:
		var v: float = t[0].value
		var w: float = t[1].value
		if v >= w:
			t[1].value = v
			t[2] = 0.4
		else:
			t[2] -= dt
			if t[2] <= 0.0:
				t[1].value = move_toward(w, v, dt * maxf(0.25, (w - v) * 3.0))


func _build_danger() -> void:
	danger = TextureRect.new()
	danger.name = "Danger"
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.6, 0.85, 1.0])
	g.colors = PackedColorArray([Color(0.75, 0.03, 0.02, 0.0), Color(0.75, 0.03, 0.02, 0.0), Color(0.75, 0.03, 0.02, 0.32), Color(0.62, 0.02, 0.02, 0.7)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.08, 0.5)
	tex.width = 160
	tex.height = 80
	danger.texture = tex
	danger.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	danger.stretch_mode = TextureRect.STRETCH_SCALE
	danger.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	danger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	danger.visible = false
	root.add_child(danger)


## Red edges and a heartbeat below 30% health; a short red flash when one blow takes a real bite.
func _tick_danger(dt: float) -> void:
	var h := run.hero
	var part := h.hp / maxf(1.0, h.max_hp)
	var up := h.alive and not h.dead and not h.in_camp and run.result == ""
	if up and part < _last_hp - 0.05:
		_sting = minf(0.9, _sting + (_last_hp - part) * 3.0)
	_last_hp = part
	_sting = maxf(0.0, _sting - dt * 2.0)
	var low := clampf((0.3 - part) / 0.18, 0.0, 1.0) if up else 0.0
	var a := _sting
	if low > 0.0:
		_beat_t -= dt
		if _beat_t <= 0.0:
			_beat_t = lerpf(1.1, 0.8, low)
			Audio.play("heartbeat", lerpf(-7.0, 0.0, low))
		a = maxf(a, low * (0.55 + 0.45 * cos((_beat_t - 0.8) * 6.0)))
	else:
		_beat_t = 0.0
	danger.visible = a > 0.02
	danger.modulate.a = a


func _build_top_center() -> void:
	top_center = VBoxContainer.new()
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_center.add_theme_constant_override("separation", 2)
	top_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_center.anchor_left = 0.5
	top_center.anchor_right = 0.5
	top_center.offset_left = -200
	top_center.offset_right = 200
	top_center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(top_center)
	wave_label = UIK.label("Wave 1 / 20", "TitleLabel", 30)
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wave_label.add_theme_constant_override("outline_size", 8)
	wave_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	top_center.add_child(wave_label)
	status = BoxContainer.new()
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_theme_constant_override("separation", 0)
	top_center.add_child(status)
	left_label = UIK.label("", "", 21, Color(1, 0.95, 0.86))
	weather_label = UIK.label("", "", 21, Color(1, 1, 1))
	for l in [left_label, weather_label]:
		l.add_theme_constant_override("outline_size", 7)
		l.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status.add_child(l)
	_build_preview()
	# the camp's buttons live in the right column, under gold & lives: Shop and Fight! with the countdown below, Duel! last
	prep_box = VBoxContainer.new()
	prep_box.add_theme_constant_override("separation", 6)
	prep_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prep_row := HBoxContainer.new()
	prep_row.alignment = BoxContainer.ALIGNMENT_END
	prep_row.add_theme_constant_override("separation", 10)
	prep_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prep_box.add_child(prep_row)
	shop_btn = UIK.icon_button("Shop", "shop", "", Vector2(196, 80), 52.0, 24)
	shop_btn.pressed.connect(toggle_shop)
	prep_row.add_child(shop_btn)
	fight_btn = UIK.button("Fight!", "PrimaryButton", Vector2(196, 80))
	fight_btn.pressed.connect(func(): run.skip_prep())
	prep_row.add_child(fight_btn)
	prep_label = UIK.label("", "", 22, Color(1, 0.95, 0.85))
	prep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prep_box.add_child(prep_label)
	duel_btn = UIK.icon_button("Duel!", "attack", "", Vector2(196, 72), 44.0, 24)
	duel_btn.name = "DuelButton"
	(duel_btn.get_meta("label") as Label).add_theme_color_override("font_color", Color(1.0, 0.62, 0.5))
	duel_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	duel_btn.pressed.connect(func(): run.duel.accept())
	duel_btn.visible = false
	prep_box.add_child(duel_btn)
	preview_duel = UIK.label("", "", 18, Color(1.0, 0.75, 0.66))
	preview_duel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	preview_duel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_duel.custom_minimum_size = Vector2(DUEL_W, 0)
	prep_box.add_child(preview_duel)
	boss_box = VBoxContainer.new()
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_theme_constant_override("separation", 2)
	top_center.add_child(boss_box)
	boss_holder = Control.new()
	boss_holder.custom_minimum_size = Vector2(BOSS_W, 32)
	boss_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	boss_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_child(boss_holder)
	boss_bar = _trailed_bar(boss_holder, "BossBar", UIK.col("danger", Color(0.9, 0.2, 0.2)), Vector2(200, 32))
	# the name goes on the bar: over the fight behind it no colour stays readable
	boss_label = UIK.label("", "", 20, Color(1, 0.96, 0.9))
	boss_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_label.add_theme_constant_override("outline_size", 7)
	boss_label.add_theme_color_override("font_outline_color", Color(0.16, 0.02, 0.02))
	boss_holder.add_child(boss_label)
	boss_box.visible = false


## Camp preview of the next wave: its name, twist and captain, so the shop visit is a decision.
## It sits under the hero's bars, clear of the hero, the banners and the shop buttons.
func _build_preview() -> void:
	preview_box = UIK.panel("DarkPanel")
	preview_box.name = "WaveIntel"
	preview_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.05, 0.035, 0.82)
	sb.border_color = UIK.col("frame", Color(0.54, 0.42, 0.23))
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	preview_box.add_theme_stylebox_override("panel", sb)
	left_col.add_child(preview_box)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 3)
	preview_box.add_child(v)
	preview_name = _intel_line(v, 24, UIK.col("gold", Color.GOLD), "HeadLabel")
	preview_rule = _intel_line(v, 19, Color(1, 1, 1))
	preview_desc = _intel_line(v, 18, Color(1, 0.93, 0.82))
	preview_weather = _intel_line(v, 18, Color(1, 1, 1))
	preview_foes = _intel_line(v, 17, Color(0.86, 0.9, 1.0))
	preview_box.visible = false


const INTEL_W := 396.0


func _intel_line(v: Control, size: int, color: Color, variation := "") -> Label:
	var l := UIK.label("", variation, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(INTEL_W, 0)
	v.add_child(l)
	return l


func _refresh_preview() -> void:
	var off: Dictionary = run.duel.offer
	var key := "%d|%s|%s" % [run.wave, run.weather.id, off.get("hero", "")]
	if _preview_wave == key:
		return
	_preview_wave = key
	if not off.is_empty():
		var rn: String = DB.HEROES[off["hero"]]["name"]
		var dt: String = DB.HEROES[off["hero"]].get("dmg_type", "mixed")
		var dts: String = L.t({"phys": "physical", "magic": "magic"}.get(dt, "mixed"))
		preview_duel.text = L.f("Challenger: %s (level %d, %s)", [rn, int(off["level"]), dts])
		if int(off.get("gold", 0)) > 0:
			preview_duel.text += "\n" + L.f("Win: +%d gold, +%d all stats", [int(off["gold"]), int(Duel.WIN_STATS)])
		UIK.fit_words(preview_duel, DUEL_W, 3)   # a fourth line would reach the skill buttons on 16:9
	if run.duel.ladder():
		preview_name.text = L.f("Duel %d / %d", [run.wave, Duel.LADDER_ROUNDS])
		preview_rule.visible = false
		preview_desc.text = L.f("Shop, then fight. Your hero reaches level %d for this duel.", [int(off.get("level", 1))])
		preview_weather.visible = false
		preview_foes.visible = false
		return
	var info := run.wave_info()
	preview_name.text = L.f("Next: %s", [L.t(info.get("name", ""))])
	var bits := []
	var rule: String = info.get("rule", "")
	if rule != "":
		if DB.WAVE_RULES[rule]["name"] != info.get("name", ""):   # some waves are named after their twist
			bits.append(L.t(DB.WAVE_RULES[rule]["name"]))
		preview_rule.add_theme_color_override("font_color", DB.WAVE_RULES[rule]["color"])
	else:
		preview_rule.add_theme_color_override("font_color", Color(1, 0.85, 0.55))
	var cap: String = info.get("captain", "")
	if cap != "":
		bits.append(L.f("Captain: %s", [L.t(DB.CAPTAIN_NAMES.get(cap, cap))]))
	elif run.boss_kind() != "":
		bits.append(L.t("Boss wave"))
	preview_rule.text = "  ·  ".join(bits)
	preview_rule.visible = not bits.is_empty()
	preview_desc.text = L.t(info.get("desc", ""))
	var wi: Dictionary = run.weather.info()
	preview_weather.text = L.f("Weather: %s. %s", [L.t(wi["name"]), L.t(wi["desc"])]) if run.weather.id != "clear" else ""
	preview_weather.add_theme_color_override("font_color", (wi["color"] as Color).lerp(Color.WHITE, 0.25))
	preview_weather.visible = run.weather.id != "clear"
	preview_foes.text = DB.matchup_line(run.wave)
	preview_foes.visible = preview_foes.text != ""


func _build_top_right() -> void:
	right_col = VBoxContainer.new()
	right_col.add_theme_constant_override("separation", 8)
	right_col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.z_index = 2
	root.add_child(right_col)
	top_right = HBoxContainer.new()
	top_right.add_theme_constant_override("separation", 10)
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_child(top_right)
	right_col.add_child(prep_box)
	var info := UIK.panel("DarkPanel")
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# near-opaque so world numbers / bars behind never muddle gold & lives
	var isb := StyleBoxFlat.new()
	isb.bg_color = Color(0.07, 0.05, 0.035, 0.93)
	isb.border_color = UIK.col("frame", Color(0.54, 0.42, 0.23))
	isb.set_border_width_all(2)
	isb.set_corner_radius_all(8)
	isb.content_margin_left = 12
	isb.content_margin_right = 12
	isb.content_margin_top = 8
	isb.content_margin_bottom = 8
	info.add_theme_stylebox_override("panel", isb)
	top_right.add_child(info)
	var ib := HBoxContainer.new()
	ib.add_theme_constant_override("separation", 6)
	ib.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(ib)
	ib.add_child(UIK.icon_rect("gold", 34))
	gold_label = UIK.label("0", "", 24, UIK.col("gold", Color.GOLD))
	gold_label.custom_minimum_size = Vector2(70, 0)
	ib.add_child(gold_label)
	ib.add_child(UIK.icon_rect("life", 34))
	lives_label = UIK.label("3", "", 24, Color(1, 0.6, 0.55))
	lives_label.custom_minimum_size = Vector2(28, 0)
	ib.add_child(lives_label)
	# one button for every skill's description (holding a skill button used to show it, and ranked it up by accident)
	info_btn = UIK.button("", "SkillButton", Vector2(96, 96))
	info_btn.icon = UIK.icon("info")
	info_btn.expand_icon = true
	info_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info_btn.add_theme_constant_override("icon_max_width", 56)
	info_btn.pressed.connect(func(): skills_info_requested.emit())
	top_right.add_child(info_btn)
	pause_btn = UIK.button("", "SkillButton", Vector2(96, 96))
	pause_btn.icon = UIK.icon("pause")
	pause_btn.expand_icon = true
	pause_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_btn.add_theme_constant_override("icon_max_width", 56)
	pause_btn.pressed.connect(func(): pause_requested.emit())
	top_right.add_child(pause_btn)


func _build_slots() -> void:
	slots_box = HBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 6)
	slots_box.alignment = BoxContainer.ALIGNMENT_CENTER
	slots_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	slots_box.anchor_left = 0.5
	slots_box.anchor_right = 0.5
	# shifted left of centre so the row clears the item / skill ring on the right
	slots_box.offset_left = -360
	slots_box.offset_right = 260
	slots_box.offset_top = -8 - SLOT_PX
	slots_box.offset_bottom = -8
	slots_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(slots_box)
	for i in 6:
		var b := Button.new()
		b.theme_type_variation = "ShopItemButton"
		b.custom_minimum_size = Vector2(SLOT_PX, SLOT_PX)
		b.size = Vector2(SLOT_PX, SLOT_PX)
		b.focus_mode = Control.FOCUS_NONE
		var idx := i
		b.pressed.connect(func(): run.use_item(idx))
		slots_box.add_child(b)
		slot_nodes.append(b)
	# icons + counts for all six slots drawn by one overlay, after the frames, so they batch
	slot_overlay = Control.new()
	slot_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slot_overlay.draw.connect(_draw_slot_overlay)
	root.add_child(slot_overlay)


func _draw_slot_overlay() -> void:
	if run == null:
		return
	var h := run.hero
	var font := slot_overlay.get_theme_default_font()
	var o := slot_overlay.get_global_rect().position
	var texts := []
	for i in mini(6, h.items.size()):
		var b: Button = slot_nodes[i]
		var r := Rect2(b.get_global_rect().position - o, b.size)
		var it: Dictionary = h.items[i]
		var cool := float(it.get("cd", 0.0)) > 0.0
		slot_overlay.draw_texture_rect(UIK.icon(it["id"]), Rect2(r.get_center() - Vector2(30, 30), Vector2(60, 60)), false, Color(0.55, 0.55, 0.55) if cool else Color(1, 1, 1))
		if DB.ITEMS[it["id"]].get("kind") == "consumable":
			texts.append([r.position + Vector2(SLOT_PX - 40, SLOT_PX - 10), "x%d" % int(it.get("charges", 1))])
	for t in texts:
		slot_overlay.draw_string_outline(font, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0))
	for t in texts:
		slot_overlay.draw_string(font, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1))


func _build_banner_toasts() -> void:
	banner_box = VBoxContainer.new()
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_box.offset_top = BANNER_Y
	banner_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	banner_box.add_theme_constant_override("separation", 2)
	root.add_child(banner_box)
	banner_label = UIK.label("", "BannerLabel", 54, UIK.col("gold", Color.GOLD))
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_constant_override("outline_size", 10)
	banner_label.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02))
	banner_box.add_child(banner_label)
	banner_sub = UIK.label("", "", 24, Color(1, 0.93, 0.82))
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.add_theme_constant_override("outline_size", 7)
	banner_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	banner_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_box.add_child(banner_sub)
	banner_box.modulate.a = 0.0
	banner_box.visible = false
	toast_box = VBoxContainer.new()
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast_box.offset_left = -320
	toast_box.offset_right = 320
	toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_box.alignment = BoxContainer.ALIGNMENT_END
	toast_box.add_theme_constant_override("separation", 0)
	root.add_child(toast_box)
	hint_pill = PanelContainer.new()
	hint_pill.name = "HintPill"
	hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.035, 0.03, 0.78)
	sb.border_color = Color(0.72, 0.52, 0.28, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 7
	hint_pill.add_theme_stylebox_override("panel", sb)
	hint_label = UIK.label("", "", 20)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_pill.add_child(hint_label)
	hint_pill.visible = false
	root.add_child(hint_pill)


## The free stretch at this height, from the block left of the screen's middle to the one right of it.
func _span(top: float, bottom: float) -> Vector2:
	var c := root.size.x * 0.5
	var free := Vector2(16.0, root.size.x - 16.0)
	for b in [top_left, preview_box, top_right, prep_box, minimap] + controls.skill_buttons + controls.item_buttons:
		# the item buttons keep their place: they show up the moment the hero leaves camp
		if b == null or not b.is_visible_in_tree() and not b in controls.item_buttons:
			continue
		var r: Rect2 = b.get_global_rect()
		if r.end.y > top and r.position.y < bottom:
			if r.get_center().x < c:
				free.x = maxf(free.x, r.end.x + 10.0)
			else:
				free.y = minf(free.y, r.position.x - 10.0)
	return free


## How wide a text centred on the screen can be at this height before it runs into a block on the left or the right.
func _room(top: float, bottom: float) -> float:
	var free := _span(top, bottom)
	var c := root.size.x * 0.5
	return maxf(2.0 * minf(c - free.x, free.y - c), 300.0)


## The wave, what's left of it and the boss's name sit between the portrait and the gold: smaller letters where that is narrow.
func _set_top(title: String, left: String, extra: String, tint: Color) -> void:
	var room := _room(0.0, 100.0)
	var key := [title, left, extra, room]
	if key == _top_shown:
		return
	_top_shown = key
	wave_label.text = title
	UIK.fit_font(wave_label, room)
	var sep := "  ·  " if left != "" and extra != "" else ""
	status.vertical = left_label.get_theme_font("font").get_string_size(left + sep + extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x > room
	left_label.text = left + ("" if status.vertical else sep)
	weather_label.text = extra
	weather_label.add_theme_color_override("font_color", tint.lerp(Color.WHITE, 0.2))
	left_label.visible = left != ""
	weather_label.visible = extra != ""
	for l in [left_label, weather_label]:
		UIK.fit_font(l, room)
	boss_holder.custom_minimum_size.x = minf(BOSS_W, room)


## A long banner on a narrow screen gets smaller letters and a second line, not the wave card behind it.
func _fit_banner() -> void:
	var room := minf(_room(banner_box.position.y, banner_box.position.y + 120.0), 1000.0)
	banner_label.add_theme_font_size_override("font_size", 54)
	UIK.fit_font(banner_label, room)
	banner_sub.custom_minimum_size.x = room
	banner_sub.size.x = room
	banner_box.reset_size()
	banner_box.position.x = (root.size.x - banner_box.size.x) * 0.5


func show_banner(text: String, sub: String) -> void:
	banner_label.text = L.t(text)
	banner_sub.text = L.t(sub)
	_fit_banner()
	_fit_banner.call_deferred()   # the first one comes before the HUD has been laid out
	if banner_tween:
		banner_tween.kill()
	banner_box.modulate.a = 0.0
	banner_box.scale = Vector2.ONE
	banner_box.visible = true
	banner_tween = create_tween()
	banner_tween.tween_property(banner_box, "modulate:a", 1.0, 0.25)
	banner_tween.tween_interval(1.8)
	banner_tween.tween_property(banner_box, "modulate:a", 0.0, 0.6)
	banner_tween.tween_callback(func(): banner_box.visible = false)   # out of the draw list once faded


## Short feedback pops up at once above the item slots. Anything longer is a hint: it waits for the banner and for the
## hint before it, and stays up for as long as it takes to read.
func show_toast(text: String, color: Color) -> void:
	text = L.t(text)
	if text == "":
		return
	if shop != null:          # the shop covers the HUD: it says it in its own header
		shop.say(text, color)
		return
	if _is_hint(text):
		if (hint_pill.visible and hint_label.text == text) or _hints.any(func(h): return h[0] == text):
			return
		_hints.append([text, color])
		if _hints.size() > 3:
			_hints.pop_front()
		return
	for c in toast_box.get_children():
		if c is Label and c.text == text:
			return
	while toast_box.get_child_count() >= 2:
		var old := toast_box.get_child(0)
		toast_box.remove_child(old)
		old.queue_free()
	var l := UIK.label(text, "", 24, UIK.readable(color))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01))
	toast_box.add_child(l)
	UIK.fit_font(l, _toast_room())
	var tw := l.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)


## Free width next to the skill buttons, just above the item slots.
func _toast_room() -> float:
	var y := root.size.y + toast_box.offset_bottom
	return minf(640.0, _room(y - TOASTS_H, y))


## Too long to read in passing, or (Chinese, Japanese and Korean pack more into a character) too wide for one line.
func _is_hint(text: String) -> bool:
	return text.length() > HINT_LEN or toast_box.get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x > _toast_room() - 8.0


func tick_hints(delta: float) -> void:
	if hint_pill.visible:
		_hint_t -= delta
		if _hint_t > 0.0:
			hint_pill.modulate.a = minf(clampf(_hint_t / 0.4, 0.0, 1.0), hint_pill.modulate.a + delta / 0.2)
			return
		hint_pill.visible = false
		hint_label.text = ""
	if _hints.is_empty() or banner_box.visible or shop != null:
		return
	var h: Array = _hints.pop_front()
	var floor_y := root.size.y + toast_box.offset_bottom - TOASTS_H   # above the item slots and the short toasts
	var free := _span(floor_y - 90.0, floor_y)
	var room := minf(HINT_W, free.y - free.x - 32.0)
	var w := hint_label.get_theme_font("font").get_string_size(h[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var small := w > room * 2.8      # a fourth line would reach the hero
	hint_label.add_theme_font_size_override("font_size", 18 if small else 20)
	hint_label.custom_minimum_size.x = minf(w + 4.0, room)
	hint_label.size.x = hint_label.custom_minimum_size.x   # wrap at this width now, or the pill gets the height of a one-letter column
	hint_label.text = h[0]
	hint_label.add_theme_color_override("font_color", (h[1] as Color).lerp(Color(1, 0.96, 0.88), 0.35))
	hint_pill.reset_size()
	# centred, but a wide one on a narrow screen moves left, away from the item and skill buttons
	hint_pill.position = Vector2(clampf((root.size.x - hint_pill.size.x) * 0.5, free.x, maxf(free.x, free.y - hint_pill.size.x)), floor_y - hint_pill.size.y)
	hint_pill.modulate.a = 0.0
	hint_pill.visible = true
	_hint_t = 2.0 + 0.045 * h[0].length()


func _process(delta: float) -> void:
	if run == null:
		return
	var h := run.hero
	hp_bar.value = h.hp / maxf(1.0, h.max_hp)
	hp_label.text = "%d / %d%s" % [int(ceil(h.hp)), int(ceil(h.max_hp)), ("  +%d" % int(h.shield)) if h.shield > 0.0 else ""]
	mana_bar.value = h.mana / maxf(1.0, h.max_mana)
	mana_label.text = "%d / %d" % [int(h.mana), int(h.max_mana)]
	xp_bar.value = h.xp_frac()
	level_label.text = str(h.level)
	var sp_on := h.skill_points > 0 and h.any_rank_up()
	sp_badge.visible = sp_on
	if sp_on:
		sp_label.text = "+%d" % h.skill_points
		sp_badge.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() / 160.0)
	var m := h.kit.hud_meter()
	var says: String = L.t(m.get("label", ""))
	match m.get("type", ""):
		"flow":
			says = L.f("Flow %d", [int(m["value"])])
			meter_bar.value = float(m["value"]) / float(m["max"])
			meter_fill.modulate_color = Color(0.2, 0.9, 0.84)
		"brood":
			says = L.f("Brood %d / %d", [int(m["count"]), int(m["cap"])])
		"bar":
			meter_bar.value = float(m["value"]) / maxf(0.001, float(m["max"]))
			meter_fill.modulate_color = m.get("color", Color.WHITE)
	if meter_label.text != says:
		meter_label.text = says
		UIK.fit_font(meter_label, BARS_W - (METER_BAR_W + 8.0 if meter_bar.visible else 0.0))
	if run.gold != _last_gold:
		_last_gold = run.gold
		gold_label.text = str(run.gold)
	lives_label.text = run.lives_text()
	var ph := run.phase
	var left := ""
	if ph == "prep":
		prep_box.visible = true
		prep_label.text = L.t("Descend" if run.delve else "Next wave")
		if run.duel.ladder():
			prep_label.text = L.t("Next duel")
		elif run.boss_kind() != "":
			prep_label.text = L.t("BOSS depth" if run.delve else "BOSS wave")
		prep_label.text += "  ·  " + L.f("%d s", [int(ceil(run.prep_t))])
		fight_btn.text = L.t("Duel!") if run.duel.ladder() else L.t("Fight!")
		duel_btn.visible = run.duel.can_accept() and not run.duel.ladder()
		shop_btn.visible = true
		_refresh_preview()
		preview_box.visible = shop == null and run.tutorial == null
		preview_duel.visible = duel_btn.visible
		# Training: the coach decides when to fight, so no countdown or Fight! button
		prep_label.visible = run.tutorial == null
		fight_btn.visible = run.tutorial == null
	else:
		prep_box.visible = false
		preview_box.visible = false
		if run.delve:
			var bits := []
			if not run.delve.lair_open:
				bits.append(L.t("find the lair"))
			if run.delve.streak > 0:
				bits.append(L.f("Streak %d", [run.delve.streak]))
			left = "  ·  ".join(bits)
		elif ph == "wave" or ph == "clear":
			var foes := run.enemies.size() + run.spawn_queue.size()
			left = L.f("%d left", [foes]) if foes > 0 else ""
		elif ph == "duel" or ph == "duel_end":
			left = L.f("%d s", [maxi(0, int(ceil(Duel.TIME_LIMIT - run.duel.t)))])
	if run.delve and run.delve.blessing_name() != "":
		_set_top(_wave_text(), left, L.t(run.delve.blessing_name()), DelveLore.SHRINES[run.delve.blessing_kind]["color"])
	else:
		var wi: Dictionary = run.weather.info()
		_set_top(L.t("Duel") if ph in ["duel", "duel_end"] else _wave_text(), left, L.t(wi["name"]) if run.weather.id != "clear" else "", wi["color"])
	if minimap:
		minimap.visible = ph == "wave" or ph == "clear"
	var bh := run.boss_hp()
	boss_box.visible = run.boss_units.size() > 0 and bh.y > 0.0
	if run.rival != null and (ph == "duel" or ph == "duel_end"):
		boss_box.visible = true
		boss_bar.value = run.rival.hp / maxf(1.0, run.rival.max_hp)
		boss_label.text = "%s  ·  %s  %d%%" % [run.rival.data["name"], L.f("level %d", [run.rival.level]), int(ceil(100.0 * boss_bar.value))]
	elif boss_box.visible:
		boss_bar.value = bh.x / bh.y
		boss_label.text = "%s  %d%%" % [L.t(run.boss_title), int(ceil(100.0 * bh.x / bh.y))]
	elif run.captain != null and run.captain.alive and ph == "wave":
		boss_box.visible = true
		boss_bar.value = run.captain.hp / maxf(1.0, run.captain.max_hp)
		boss_label.text = "%s  %d%%" % [L.t(run.captain.display_name), int(ceil(100.0 * boss_bar.value))]
	if boss_box.visible:
		UIK.fit_font(boss_label, boss_holder.custom_minimum_size.x - 16.0)
	_tick_trails(delta)
	_tick_danger(delta)
	tick_hints(delta)
	for pr in party_rows:
		var c: Hero = pr["hero"]
		(pr["bar"] as ProgressBar).value = 0.0 if c.dead else c.hp / maxf(1.0, c.max_hp)
		(pr["level"] as Label).text = L.t("down") if c.dead else str(c.level)
		(pr["row"] as Control).modulate = Color(1, 1, 1, 0.45) if c.dead else Color(1, 1, 1)
	# inventory (icons are drawn by slot_overlay)
	for i in 6:
		var b: Button = slot_nodes[i]
		if i < h.items.size():
			b.tooltip_text = L.t(DB.ITEMS[h.items[i]["id"]]["name"])
			b.modulate = Color(1, 1, 1)
		else:
			b.tooltip_text = ""
			b.modulate = Color(1, 1, 1, 0.55)
	slot_overlay.queue_redraw()
	# auto-open the shop when walking up to it
	if ph == "prep" and h.in_camp and not Game.autoplay:
		var d := Vector2(h.pos.x - DB.SHOP_POS.x, h.pos.z - DB.SHOP_POS.z).length()
		if d < 3.0 and Game.settings.get("auto_shop", true) and shop == null and not _near_shop_dismissed:
			open_shop()
			_near_shop_dismissed = true
		elif d > 4.5:
			_near_shop_dismissed = false
	if ph != "prep" and shop != null:
		close_shop()
	controls.enabled = shop == null


## "Wave 7 / 20", or "Wave 23 · Endless" past the Warden, or "Training".
func _wave_text() -> String:
	if run.mode == "training":
		return L.t("Training")
	if run.delve:
		return L.f("Depth %d / %d", [Delve.depth_of(run.wave), Delve.DEPTHS])
	if run.mode == "endless":
		return L.f("Wave %d · Endless", [run.wave])
	if run.duel.ladder():
		return L.f("Duel %d / %d", [run.wave, Duel.LADDER_ROUNDS])
	return L.f("Wave %d / %d", [run.wave, DB.TOTAL_WAVES])


func toggle_shop() -> void:
	if shop != null:
		close_shop()
	else:
		open_shop()


func open_shop() -> void:
	if shop != null:
		return
	if not run.shop_open_allowed():
		show_toast("The shop opens between waves", UIK.col("dim", Color.GRAY))
		return
	shop = ShopUi.new()
	shop.z_index = 10   # above the HUD's right column
	root.add_child(shop)
	shop.setup(run, self)
	Game.paused_by_shop = true
	controls._release_all()


func close_shop() -> void:
	if shop != null:
		shop.queue_free()
		shop = null
	Game.paused_by_shop = false
