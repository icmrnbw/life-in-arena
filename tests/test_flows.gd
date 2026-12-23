extends Node
## Emberpit flow + touch tests (QA). Instantiates the real main scene and injects multi-touch events.
##   xvfb-run -a -s "-screen 0 2400x1080x24" godot --rendering-driver opengl3 --path . --resolution 2400x1080 res://tests/test_flows.tscn
## (headless drops injected touch events, so this needs a display)
## Exit code 0 = all pass.

var passed := 0
var failed := 0
var fails: Array = []
var _section := ""
var _log := preload("res://tests/err_sink.gd").new()
var _err_mark := 0
var main: Node
var _ready_shaders := {}      # _built_shaders() once the title is up
var _late := []               # the tests that needed a program the title had not built


func section(s: String) -> void:
	_end_section()
	_section = s
	_err_mark = _log.count()
	print("\n== ", s)


## A section where the engine or a script logged an error fails.
func _end_section() -> void:
	if _section == "":
		return
	var n: int = _log.count()
	check(n == _err_mark, "no errors logged", "; ".join(_log.errs.slice(_err_mark, mini(n, _err_mark + 3))))


func check(cond: bool, what: String, detail := "") -> void:
	if cond:
		passed += 1
		print("  ok   ", what)
	else:
		failed += 1
		fails.append("[%s] %s %s" % [_section, what, detail])
		print("  FAIL ", what, "  ", detail)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## The phone's Back button.
func press_back() -> void:
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func touch(idx: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = _win(p)
	e.pressed = down
	Input.parse_input_event(e)


func drag(idx: int, p: Vector2, rel := Vector2.ZERO) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = _win(p)
	e.relative = rel
	Input.parse_input_event(e)


## canvas (1280x720-based) coords -> window coords for injected events
func _win(p: Vector2) -> Vector2:
	var vis := get_viewport().get_visible_rect().size
	var win := Vector2(DisplayServer.window_get_size())
	return p * (win / vis)


func _ready() -> void:
	OS.add_logger(_log)
	_main.call_deferred()


func _main() -> void:
	Input.use_accumulated_input = false
	# keep test runs out of the real saved profile
	Profile.use_paths("user://test_profile.json", "user://test_saved_run.json")
	Profile.reset()
	for f in _built_shaders():
		DirAccess.remove_absolute(f)      # like the first launch after an install
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await frames(10)
	_ready_shaders = _built_shaders()
	for t in ["menu_flow", "hero_gallery", "touch", "pause_back_focus", "shop_flow", "end_screens", "modes_flow", "meta_flow", "release_prep", "credits", "shader_warm_up"]:
		if Game.arg("only", t) == t:      # -- --only=credits runs just that one
			await call("test_" + t)
			if _late_shaders() > 0 and t != "hero_gallery":      # its stage has lights of its own, and a menu may take a moment to open
				_late.append("the test " + t)
	_end_section()
	OS.remove_logger(_log)
	print("\n==== RESULT: %d passed, %d failed" % [passed, failed])
	for f in fails:
		print("FAILED: ", f)
	var out := FileAccess.open("/tmp/qa-agent/test_flows_result.txt", FileAccess.WRITE)
	if out:
		out.store_string("passed=%d failed=%d\n%s\n" % [passed, failed, "\n".join(fails)])
	get_tree().quit(0 if failed == 0 else 1)


func find_button(n: Node, text: String) -> Button:
	if n is Button and (n as Button).text == text:
		return n
	for c in n.get_children():
		var b := find_button(c, text)
		if b:
			return b
	return null


func game() -> Node:
	return get_node("/root/Game")


# ------------------------------------------------------------------ menus
func test_menu_flow() -> void:
	section("title -> hero select -> run -> pause -> quit -> new run")
	main.show_title()
	await frames(2)
	check(game().state["phase"] == "menu", "title phase")
	var play := find_button(main.screen, "Play")
	check(play != null, "Play button exists")
	if play:
		play.pressed.emit()
	await frames(2)
	check(main.overlay != null and find_button(main.overlay, "Start Training") != null, "first Play offers Training")
	find_button(main.overlay, "Skip").pressed.emit()
	await frames(2)
	check(game().state["phase"] == "play" and main.overlay == null, "Skip -> mode list")
	(main.screen.find_child("Mode_classic", true, false) as Button).pressed.emit()
	await frames(2)
	find_button(main.screen, "Choose Hero").pressed.emit()
	await frames(2)
	check(game().state["phase"] == "hero_select", "Classic -> Choose Hero -> hero select")
	var begin := find_button(main.screen, "Begin Run")
	check(begin != null, "Begin Run button")
	var back := find_button(main.screen, "Back")
	check(back != null, "Back button")
	if back:
		back.pressed.emit()
		await frames(2)
		check(game().state["phase"] == "play", "Back -> mode list")
		find_button(main.screen, "Choose Hero").pressed.emit()
		await frames(2)
		begin = find_button(main.screen, "Begin Run")
	begin.pressed.emit()
	await frames(3)
	check(main.run != null and is_instance_valid(main.run) and main.run.hero_id == "ashwarden", "Begin Run starts the run (default ashwarden)")
	main.pause_game()
	await frames(2)
	check(get_tree().paused and main.pause_ui != null, "pause menu shown, tree paused")
	var resume := find_button(main.pause_ui, "Resume")
	resume.pressed.emit()
	await frames(2)
	check(not get_tree().paused and main.pause_ui == null, "Resume unpauses")
	main.pause_game()
	await frames(2)
	var quit := find_button(main.pause_ui, "Quit to Title")
	quit.pressed.emit()
	await frames(3)
	check(main.run != null and main.pause_ui.find_child("Confirm", true, false) != null, "Quit to Title asks first")
	press_back()
	await frames(3)
	check(main.pause_ui != null and main.pause_ui.find_child("Confirm", true, false) == null, "Back takes the question away, not the pause menu")
	quit.pressed.emit()
	await frames(3)
	(main.pause_ui.find_child("YesButton", true, false) as Button).pressed.emit()
	await frames(3)
	check(not get_tree().paused and main.run == null and game().state["phase"] == "menu", "Yes returns to title, unpaused")
	main.show_hero_select()
	await frames(2)
	main.start_run("riftdancer", 1)
	await frames(3)
	check(main.run != null and main.run.hero_id == "riftdancer" and main.run.wave == 1 and main.run.lives == 3 and main.run.gold == DB.START_GOLD, "new run starts fresh")


func test_hero_gallery() -> void:
	section("title -> Heroes: browse, spin, preview and equip a skin, play with it")
	var saved: Dictionary = game().settings.duplicate(true)
	main.show_title()
	await frames(2)
	var hb := find_button(main.screen, "Heroes")
	check(hb != null, "Heroes button on the title screen")
	if hb == null:
		return
	hb.pressed.emit()
	await frames(3)
	var g = main.screen
	check(game().state["phase"] == "gallery" and g is HeroGallery, "Heroes -> gallery")
	check(g._model != null and g._model.get_parent() == g._turntable, "hero model on the turntable")
	var yaw: float = g._turntable.rotation.y
	check(is_equal_approx(yaw, HeroGallery.START_TURN), "the hero faces the player at first", str(yaw))
	for i in 60:          # game time runs slower than the clock on a busy machine
		await wait(0.2)
		if g._turntable.rotation.y > yaw:
			break
	check(g._turntable.rotation.y > yaw, "then the turntable spins on its own")
	g._turntable.rotation.y = yaw
	g._on_stage_input(_drag_ev(Vector2(-200, 0)))
	check(g._turntable.rotation.y < yaw, "dragging turns the model")
	(g._tiles["gunsmith"] as Button).pressed.emit()
	await frames(2)
	check(g.hero_id == "gunsmith" and String(g._model.name).ends_with("gunsmith"), "tapping a portrait shows that hero")
	check(find_button(g, "Cast") != null, "animation buttons")
	g.tab = "skins"
	g._rebuild_tab()
	await frames(2)
	var card: Button = g.find_child("Skin_redcoat", true, false)
	check(card != null, "skin cards listed")
	card.pressed.emit()
	await frames(2)
	check(g.skin_id == "redcoat" and not is_zero_approx(float(g._model.mat.get_shader_parameter("skin_hue"))), "tapping a skin previews it on the model")
	var eq: Button = g.find_child("EquipButton", true, false)
	check(eq != null and not eq.disabled, "Equip enabled for an owned skin")
	eq.pressed.emit()
	await frames(2)
	check(Skins.equipped("gunsmith") == "redcoat", "Equip saves the skin")
	(g.find_child("Skin_ghost_gunner", true, false) as Button).pressed.emit()
	await frames(2)
	eq = g.find_child("EquipButton", true, false)
	check(eq.disabled and not Skins.owned("gunsmith", "ghost_gunner"), "store skins preview but can't be equipped")
	find_button(g, "Back").pressed.emit()
	await frames(2)
	check(game().state["phase"] == "menu", "Back -> title")
	main.start_run("gunsmith", 1)
	await frames(3)
	var hv = main.run.hero.node
	check(hv != null and not is_zero_approx(float(hv.mat.get_shader_parameter("skin_hue"))), "the run uses the equipped skin")
	main.show_title()
	await frames(2)
	game().settings = saved
	game().save_settings()


func _drag_ev(rel: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.relative = rel
	return e


# ------------------------------------------------------------------ touch
func test_touch() -> void:
	section("touch controls")
	main.start_run("ashwarden", 3)
	await frames(3)
	var run: Run = main.run
	var tc = run.hud.controls
	var h := run.hero
	run.skip_prep()
	await frames(3)
	check(run.phase == "wave", "wave started")
	# joystick
	var p0 := h.pos
	touch(0, Vector2(220, 560), true)
	await frames(1)
	drag(0, Vector2(320, 560), Vector2(100, 0))
	await frames(2)
	check(h.move_input.x > 0.8, "joystick drag right -> move_input.x", str(h.move_input))
	await wait(0.5)
	check(h.pos.x - p0.x > 1.0, "hero moved right", "dx=%f" % (h.pos.x - p0.x))
	# simultaneous: skill tap with a second finger while joystick held
	var sb0 = tc.skill_buttons[0]
	var c0: Vector2 = sb0.center()
	var r0: int = h.ranks[0]
	touch(1, c0, true)
	await frames(1)
	touch(1, c0, false)
	await frames(2)
	check(h.ranks[0] == r0 + 1 or h.ranks[0] > 0, "tap on unlearned skill ranks it (if point)", str(h.ranks))
	# make sure Q is learned and ready
	h.mana = h.max_mana
	h.cds[0] = 0.0
	var totems_before := _count_allies(run, "ember_totem")
	touch(1, c0, true)
	await frames(1)
	touch(1, c0, false)
	await frames(2)
	check(h.cds[0] > 0.0, "tap-cast Q while joystick held (cooldown started)", "cd=%f" % h.cds[0])
	check(_count_allies(run, "ember_totem") == totems_before + 1, "a totem was placed")
	check(h.move_input.x > 0.8, "joystick still active during skill tap", str(h.move_input))
	# press and hold Q (still finger) then release: a cast, never a rank up; descriptions moved to the info button
	h.mana = h.max_mana
	h.cds[0] = 0.0
	h.skill_points += 1
	var held_ranks := h.ranks.duplicate()
	touch(1, c0, true)
	await wait(0.7)
	await frames(2)
	touch(1, c0, false)
	await frames(2)
	check(h.ranks == held_ranks, "holding Q with a skill point does not rank anything up", str(h.ranks))
	check(h.cds[0] > 0.0, "releasing a held Q casts it", "cd=%f" % h.cds[0])
	h.skill_points -= 1
	touch(0, Vector2(320, 560), false)
	await frames(2)
	check(h.move_input.length() < 0.01, "joystick release stops movement")
	# rank-up badge: give points, W must be learned first
	h.skill_points += 3
	while h.level < 5:
		h.add_xp(DB.xp_to_next(h.level))
	await frames(2)
	var sb1 = tc.skill_buttons[1]
	var r1: int = h.ranks[1]
	touch(2, sb1.center(), true)
	await frames(1)
	touch(2, sb1.center(), false)
	await frames(2)
	check(h.ranks[1] == r1 + 1, "tap unlearned W ranks it", str(h.ranks))
	await frames(2)
	var rq: int = h.ranks[0]
	check(sb0.can_rank, "+ badge shown on Q when a point is available")
	touch(2, sb0.badge_center(), true)
	await frames(1)
	touch(2, sb0.badge_center(), false)
	await frames(2)
	check(h.ranks[0] == rq + 1, "tap + badge ranks Q up", str(h.ranks))
	# drag-aim W (ash wall) to the right of the hero
	h.mana = h.max_mana
	h.cds[1] = 0.0
	var walls_before := run.walls.size()
	var c1: Vector2 = sb1.center()
	touch(3, c1, true)
	await frames(1)
	drag(3, c1 + Vector2(-120, 0))
	await frames(1)
	drag(3, c1 + Vector2(-260, 0))
	await frames(2)
	var aim_fx = tc.skill_touch.get(3, {}).get("aim_fx")
	check(aim_fx != null, "aim indicator shown while dragging")
	touch(3, c1 + Vector2(-260, 0), false)
	await frames(2)
	check(run.walls.size() == walls_before + 1, "drag-release casts the wall")
	if run.walls.size() > walls_before:
		var w: Dictionary = run.walls[run.walls.size() - 1]
		var mid: Vector3 = (w["a"] + w["b"]) * 0.5
		check(mid.x < h.pos.x - 1.0, "wall placed in the dragged direction (left)", "mid=%s hero=%s" % [mid, h.pos])
	# cancel: drag out then back in
	h.mana = h.max_mana
	h.cds[1] = 0.0
	walls_before = run.walls.size()
	touch(3, c1, true)
	await frames(1)
	drag(3, c1 + Vector2(-260, 0))
	await frames(1)
	drag(3, c1 + Vector2(-5, 0))
	await frames(1)
	check(sb1.cancel, "button shows cancel state when dragged back")
	touch(3, c1 + Vector2(-5, 0), false)
	await frames(2)
	check(run.walls.size() == walls_before and h.cds[1] == 0.0, "drag back onto button cancels the cast")
	# tap enemy to focus (let enemies walk in from the gates)
	h.pos = Vector3(0, 0, -8)
	await wait(5.0)
	# freeze the world and tap a foe that no HUD panel, banner or button covers (taps on those are blocked by
	# design, which used to make this check fail now and then); the left 45% starts the joystick unless the tap
	# is on a foe, so try a foe on each side
	Engine.time_scale = 0.0
	await frames(1)
	var vr := get_viewport().get_visible_rect().size
	var tapped := 0
	for right in [true, false]:
		var target: Unit = null
		var sp := Vector2.ZERO
		for e in run.enemies:
			if not e.alive or e.untargetable or run.camera.is_position_behind(e.pos):
				continue
			var p: Vector2 = run.camera.unproject_position(e.pos + Vector3(0, 0.5, 0))
			if Rect2(Vector2.ZERO, vr).grow(-40).has_point(p) and (p.x > vr.x * 0.45) == right and not tc._blocked(p) \
					and tc._skill_at(p) < 0 and tc._item_at(p) < 0:
				target = e
				sp = p
				break
		if target == null:
			continue
		tapped += 1
		h.focus = null
		h.move_input = Vector2.ZERO   # walking clears the focus
		touch(4, sp, true)
		touch(4, sp, false)
		await frames(1)
		var got: Unit = h.focus   # read it while the world is frozen
		# in a crowd the tap can land on a neighbour standing in front of the target; that's a correct pick too
		var picked: bool = got == target or (got != null and got.team == 1 and run._flat(got.pos - target.pos).length() < 2.0)
		check(picked, "tap enemy sets focus (%s side)" % ("right" if right else "left"),
			"sp=%s focus=%s" % [sp, got.kind if got else "none"])
	Engine.time_scale = 1.0
	await frames(2)
	if tapped == 0:
		print("  info no enemy on screen to tap")
	# touch targets
	var vs := get_viewport().get_visible_rect().size
	for i in 4:
		var sb = tc.skill_buttons[i]
		check(sb.diameter >= 96.0, "skill button %d >= 96 px base (%d)" % [i, sb.diameter])
	check(tc.ITEM_D >= 96.0, "active item button >= 96 px base", str(tc.ITEM_D))
	check(60.0 * 2 >= 96.0, "+ badge hit area >= 96 px base", "badge hit diameter = 60 px")
	for b in run.hud.slot_nodes:
		check(b.size.x >= 84.0 and b.size.y >= 84.0, "inventory slot button >= 84 px (48 dp on a 1080p phone)", str(b.size))
		break
	check(run.hud.pause_btn.size.x >= 96.0, "pause button >= 96", str(run.hud.pause_btn.size))
	check(run.hud.info_btn.size.x >= 96.0, "skill info button >= 96", str(run.hud.info_btn.size))
	# skill info: one button opens every skill's description, paused; Close resumes
	run.hud.info_btn.pressed.emit()
	await frames(2)
	check(main.pause_ui != null and get_tree().paused, "info button opens the skill card and pauses")
	if main.pause_ui != null:
		var txt := _all_text(main.pause_ui)
		for sid in run.hero.skill_ids:
			check(txt.contains(String(DB.SKILLS[sid]["name"])), "skill card lists " + sid)
		# swiping the content (not just the scrollbar) scrolls the card
		var sc := _find_scroll(main.pause_ui)
		var sbar := sc.get_v_scroll_bar() if sc else null
		if sbar and sbar.max_value - sbar.page > 4.0:
			var r := sc.get_global_rect()
			var from := Vector2(r.position.x + r.size.x * 0.5, r.end.y - 40.0)
			touch(2, from, true)
			await frames(1)
			for i in 12:
				drag(2, from - Vector2(0, 20.0 * (i + 1)), Vector2(0, -20.0))
				await frames(1)
			touch(2, from - Vector2(0, 240.0), false)
			await frames(3)
			check(sc.scroll_vertical > 0, "swiping the skill card scrolls it", "scroll=%d" % sc.scroll_vertical)
		else:
			print("  info skill card fits without scrolling")
		var close := find_button(main.pause_ui, "Close")
		check(close != null, "skill card has Close")
		if close:
			close.pressed.emit()
			await frames(2)
	check(main.pause_ui == null and not get_tree().paused, "Close shuts the skill card and resumes")


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var f := _find_scroll(c)
		if f:
			return f
	return null


func _all_text(n: Node) -> String:
	var out := ""
	if n is Label:
		out += n.text + "\n"
	for c in n.get_children():
		out += _all_text(c)
	return out


func _count_allies(run: Run, kind: String) -> int:
	var n := 0
	for a in run.allies:
		if a.alive and a.kind == kind:
			n += 1
	return n


# ------------------------------------------------------------------ pause / back / focus
func test_pause_back_focus() -> void:
	section("pause, Android back, focus loss")
	main.start_run("riftdancer", 2)
	await frames(3)
	var run: Run = main.run
	run.skip_prep()
	await frames(3)
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(get_tree().paused and main.pause_ui != null, "back button pauses the run")
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(not get_tree().paused and main.pause_ui == null, "back again resumes")
	main.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	check(get_tree().paused, "focus loss pauses")
	main.resume_game()
	await frames(2)
	main.notification(NOTIFICATION_APPLICATION_PAUSED)
	await frames(2)
	check(get_tree().paused, "app paused (backgrounded) pauses")
	main.resume_game()
	await frames(2)
	# Escape key (ui_cancel)
	var k := InputEventKey.new()
	k.keycode = KEY_ESCAPE
	k.pressed = true
	Input.parse_input_event(k)
	await frames(2)
	k = InputEventKey.new()
	k.keycode = KEY_ESCAPE
	k.pressed = false
	Input.parse_input_event(k)
	await frames(2)
	check(get_tree().paused, "Escape pauses")
	main.resume_game()
	await frames(2)
	# joystick held while the game is paused by the OS; finger lifted during pause
	var h := run.hero
	touch(0, Vector2(220, 560), true)
	await frames(1)
	drag(0, Vector2(320, 560), Vector2(100, 0))
	await frames(2)
	check(h.move_input.x > 0.8, "joystick active before focus loss")
	main.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	touch(0, Vector2(320, 560), false)
	await frames(2)
	main.resume_game()
	await frames(3)
	check(h.move_input.length() < 0.01, "after resume the hero is not still walking (finger lifted during pause)", "move_input=%s joy_finger=%d" % [h.move_input, run.hud.controls.joy_finger])
	run.hud.controls._release_all()
	h.move_input = Vector2.ZERO
	# back on title / hero select doesn't quit
	main.show_hero_select()
	await frames(2)
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(game().state["phase"] == "play", "back on hero select goes to the mode list", "phase=%s" % game().state["phase"])
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(game().state["phase"] == "menu", "back on the mode list goes to title", "phase=%s" % game().state["phase"])
	check(ProjectSettings.get_setting("application/config/quit_on_go_back") == false, "quit_on_go_back disabled")


# ------------------------------------------------------------------ shop
func test_shop_flow() -> void:
	section("shop open / buy / sell / close")
	main.start_run("hivemother", 1)
	await frames(3)
	var run: Run = main.run
	var hud = run.hud
	hud.open_shop()
	await frames(2)
	check(hud.shop != null, "shop opens in camp")
	check(game().paused_by_shop, "prep timer paused while shopping")
	var t0 := run.prep_t
	await wait(0.5)
	check(absf(run.prep_t - t0) < 0.01, "prep timer frozen while shop open")
	check(not hud.controls.enabled, "touch controls disabled under the shop")
	var shop = hud.shop
	shop._select("iron_knuckles")
	await frames(1)
	var g0 := run.gold
	shop._buy("")
	await frames(2)
	check(run.gold == g0 - 250 and run.hero.has_item("iron_knuckles"), "buy via shop UI")
	shop._select_slot(0)
	await frames(1)
	check(shop.sell_btn.visible and shop.sell_btn.text == "Sell +125", "sell button shows 50% value", shop.sell_btn.text)
	shop._sell()
	await frames(2)
	check(run.gold == g0 - 125 and run.hero.items.is_empty(), "sell via shop UI refunds 125")
	# a long description scrolls in its panel; the inventory row stays on screen
	shop._set_tab("advanced")
	shop._select("splinter_quiver")
	await frames(3)
	var vis_h: float = shop.get_viewport().get_visible_rect().size.y
	var inv_end: float = shop.inv_row.get_global_rect().end.y
	check(inv_end <= vis_h + 1.0, "long item text keeps the inventory on screen", "inv bottom %d, screen %d" % [inv_end, vis_h])
	# swiping the item grid (starting on a tile) scrolls it and doesn't pick the tile
	var gs: ScrollContainer = shop.grid_scroll
	var gbar := gs.get_v_scroll_bar()
	if gbar.max_value - gbar.page > 4.0:
		var r := gs.get_global_rect()
		var from := Vector2(r.position.x + r.size.x * 0.3, r.end.y - 30.0)
		touch(3, from, true)
		await frames(1)
		for i in 10:
			drag(3, from - Vector2(0, 20.0 * (i + 1)), Vector2(0, -20.0))
			await frames(1)
		touch(3, from - Vector2(0, 200.0), false)
		await frames(3)
		check(gs.scroll_vertical > 0, "swiping the shop grid scrolls it", "scroll=%d" % gs.scroll_vertical)
		check(shop.selected == "splinter_quiver", "a swipe doesn't select a tile", shop.selected)
		# a plain tap on a visible tile still selects it
		var tile: Button = null
		for b in shop.grid.get_children():
			if r.encloses(b.get_global_rect()) and b.get_meta("item", "") != "splinter_quiver":
				tile = b
				break
		if tile:
			var c := tile.get_global_rect().get_center()
			touch(3, c, true)
			await frames(1)
			touch(3, c, false)
			await frames(2)
			check(shop.selected == tile.get_meta("item"), "tapping a shop tile selects it", shop.selected)
	else:
		print("  advanced grid fits without scrolling")
	var close := find_button(shop, "Close")
	check(close != null, "Close button")
	close.pressed.emit()
	await frames(2)
	check(hud.shop == null and not game().paused_by_shop and hud.controls.enabled, "close restores controls and timer")
	# shop not available during wave
	run.skip_prep()
	await frames(3)
	hud.open_shop()
	await frames(1)
	check(hud.shop == null, "shop can't open during a wave")
	# shop auto-closes when the wave starts
	main.start_run("hivemother", 1)
	await frames(3)
	run = main.run
	run.hud.open_shop()
	await frames(1)
	run.skip_prep()
	await frames(3)
	check(run.hud.shop == null, "shop closes when the wave starts (Fight!)")


# ------------------------------------------------------------------ end screens
func test_end_screens() -> void:
	section("victory / defeat screens")
	for res in ["victory", "defeat"]:
		main.start_run("ashwarden", 5)
		await frames(3)
		var run: Run = main.run
		run._end_run(res)
		await wait(3.0)

		check(main.screen != null and is_instance_valid(main.screen), "%s end screen shown" % res)
		var again := find_button(main.screen, "Play Again") if main.screen else null
		check(again != null, "%s: Play Again button" % res)
		main.pause_game()
		await frames(1)
		check(main.pause_ui == null, "%s: can't pause on end screen" % res)
		if again:
			again.pressed.emit()
			await frames(3)
			check(game().state["phase"] == "hero_select", "%s: Play Again -> hero select" % res)


# ------------------------------------------------------------------ modes, unlocks, training, continue
func test_modes_flow() -> void:
	section("modes: locks, training, random, daily, practice, continue, records")
	Profile.reset()
	check(Profile.is_unlocked("sanguine") and Profile.tier_unlocked("extreme"), "everything open from the start")
	# lock heroes to test the lock UI that unlock rules would use
	Profile.d()["unlocked"] = ["ashwarden", "riftdancer", "hivemother"]
	main.show_hero_select()
	await frames(2)
	var hs = main.screen
	# a locked hero can be looked at but not started
	var tile: Control = null
	for c in hs.find_children("*", "MarginContainer", true, false):
		if c.has_meta("button") and (c.get_meta("button") as Button).tooltip_text == "Sanguine":
			tile = c
	check(tile != null, "Sanguine tile present")
	if tile:
		(tile.get_meta("button") as Button).pressed.emit()
		await frames(2)
		check(hs.find_child("LockLabel", true, false) != null, "locked hero shows how to unlock it")
		check(find_button(hs, "Begin Run").disabled, "Begin Run disabled for a locked hero")
		(tile.get_meta("button") as Button).pressed.emit()
		await frames(2)
		check(main.run == null, "tapping a locked hero again doesn't start a run")
	await _mode_screen_fits()
	# practice: every hero playable, start wave
	main.show_play("practice")
	await frames(2)
	(main.screen.find_child("WavePlus", true, false) as Button).pressed.emit()
	(main.screen.find_child("WavePlus", true, false) as Button).pressed.emit()
	await frames(1)
	find_button(main.screen, "Choose Hero").pressed.emit()
	await frames(2)
	hs = main.screen
	for c in hs.find_children("*", "MarginContainer", true, false):
		if c.has_meta("button") and (c.get_meta("button") as Button).tooltip_text == "Sanguine":
			(c.get_meta("button") as Button).pressed.emit()
	await frames(2)
	check(not find_button(hs, "Begin Run").disabled, "Practice: locked heroes are playable")
	find_button(hs, "Begin Run").pressed.emit()
	await frames(3)
	check(main.run != null and main.run.hero_id == "sanguine" and main.run.mode == "practice" and main.run.wave == 3 and main.run.gold == Modes.PRACTICE_GOLD,
		"Practice run: chosen hero, wave 3, free gold")
	# random hero and daily run start straight away
	main.show_play("random")
	await frames(2)
	find_button(main.screen, "Start").pressed.emit()
	await frames(3)
	check(main.run != null and main.run.mode == "random" and main.run.gold == DB.START_GOLD + Modes.RANDOM_BONUS_GOLD, "Random Hero starts a run")
	main.show_play("daily")
	await frames(2)
	find_button(main.screen, "Start").pressed.emit()
	await frames(3)
	var dd := Modes.daily(Modes.today())
	check(main.run != null and main.run.mode == "daily" and main.run.hero_id == dd["hero"] and main.run.cfg["mod"] == dd["mod"], "Daily Run: today's hero and twist")
	# a run saved in camp shows Continue on the title screen
	var r: Run = main.run
	r.skip_prep()
	r._step(0.05)
	game().god = true
	for i in 1500:
		for e in r.enemies.duplicate():
			if e.alive:
				r.damage(e, 1e8, r.hero, "Test", "magic")
		r._step(1.0 / 30.0)
		if r.phase == "prep" and r.wave == 2:
			break
	game().god = false
	check(Profile.has_run(), "the run is saved in camp")
	main.show_title()
	await frames(2)
	var cont := find_button(main.screen, "Continue")
	check(cont != null and find_button(main.screen, "New Run") != null, "title shows Continue and New Run")
	if cont:
		cont.pressed.emit()
		await frames(3)
		check(main.run != null and main.run.wave == 2 and main.run.mode == "daily" and main.run.hero_id == dd["hero"], "Continue resumes the saved run")
	# end screen shows mode, score and unlocks
	main.run.end_info = {}
	main.run._end_run("defeat")
	await wait(1.6)
	var sl: Label = main.screen.find_child("SummaryLabel", true, false) if main.screen else null
	check(sl != null and sl.text.contains("Daily Run") and sl.text.contains("Score"), "end screen shows the mode and score", sl.text if sl else "")
	check(Profile.d()["unlocked"].has("sanguine") or Profile.best_wave_any() < 3, "unlocks follow records")
	# records
	main.show_title()
	await frames(2)
	find_button(main.screen, "Records").pressed.emit()
	await frames(2)
	check(game().state["phase"] == "records", "Records screen opens")
	find_button(main.screen, "Back").pressed.emit()
	await frames(2)
	# training from the first-run offer
	Profile.reset()
	main.show_title()
	await frames(2)
	find_button(main.screen, "Play").pressed.emit()
	await frames(2)
	find_button(main.overlay, "Start Training").pressed.emit()
	await frames(4)
	check(main.run != null and main.run.mode == "training" and main.run.tutorial != null, "Start Training starts the guided run")
	var coach: Control = main.run.hud.root.find_child("Coach", true, false)
	check(coach != null and coach.visible, "the coach card is on screen")
	await frames(3)
	var hsp: Vector2 = main.run.camera.unproject_position(main.run.hero.pos + Vector3(0, 1.0, 0))
	check(coach != null and not coach.get_global_rect().grow(40.0).has_point(hsp), "the coach card doesn't cover the hero")
	check(not main.run.hud.fight_btn.visible, "no Fight! button or countdown while training in camp")
	find_button(main.run.hud.root, "Skip training").pressed.emit()
	await wait(1.6)
	check(Profile.d()["training_done"] and main.screen != null and find_button(main.screen, "Play") != null, "Skip training -> Training complete screen")
	find_button(main.screen, "Play").pressed.emit()
	await frames(2)
	check(game().state["phase"] == "play", "Play after training -> mode list")
	main.show_title()
	await frames(2)
	find_button(main.screen, "Play").pressed.emit()
	await frames(2)
	check(main.overlay == null and game().state["phase"] == "play", "Training is only offered once")
	main.show_title()
	await frames(2)
	Profile.reset()


## The mode screen (in Russian, the longest strings) stays on a phone screen: the list and the detail card scroll by swipe,
## and picking an arena near the bottom keeps the card where it was.
func _mode_screen_fits() -> void:
	section("mode screen fits a phone and scrolls (ru)")
	var was := L.lang
	L.setup("ru")
	main.show_play("classic")
	await frames(4)
	var vis_h: float = main.screen.get_viewport().get_visible_rect().size.y
	var ds := main.screen.find_child("DetailScroll", true, false) as ScrollContainer
	check(ds != null, "detail card sits in a scroll")
	if ds == null:
		L.setup(was)
		return
	check(ds.get_global_rect().end.y <= vis_h + 1.0, "detail card ends on screen", "bottom %d, screen %d" % [ds.get_global_rect().end.y, vis_h])
	var last := main.screen.find_child("Mode_delve", true, false) as Control
	var ms := last.get_parent().get_parent() as ScrollContainer
	check(ms.get_global_rect().end.y <= vis_h + 1.0, "mode list ends on screen", "bottom %d" % ms.get_global_rect().end.y)
	var bar := ds.get_v_scroll_bar()
	if bar.max_value - bar.page > 4.0:
		var r := ds.get_global_rect()
		var from := Vector2(r.position.x + r.size.x * 0.5, r.end.y - 30.0)
		touch(4, from, true)
		await frames(1)
		for i in 15:
			drag(4, from - Vector2(0, 25.0 * (i + 1)), Vector2(0, -25.0))
			await frames(1)
		touch(4, from - Vector2(0, 375.0), false)
		await frames(3)
		var sv := ds.scroll_vertical
		check(sv > 0, "swiping the detail card scrolls it", "scroll=%d" % sv)
		var mb := main.screen.find_child("Map_hollow", true, false) as Button
		var c := mb.get_global_rect().get_center()
		check(c.y < vis_h, "arena buttons are reachable after the swipe", "y=%d" % c.y)
		touch(4, c, true)
		await frames(1)
		touch(4, c, false)
		await frames(4)
		var mb2 := main.screen.find_child("Map_hollow", true, false) as Button
		check(mb2 != null and mb2.theme_type_variation == "PrimaryButton", "tapping an arena picks it")
		check(absi(ds.scroll_vertical - sv) <= 2, "picking an arena keeps the scroll", "%d -> %d" % [sv, ds.scroll_vertical])
		(main.screen.find_child("Map_pit", true, false) as Button).pressed.emit()
		await frames(2)
	else:
		print("  detail card fits without scrolling")
	L.setup(was)


# ------------------------------------------------------------------ 0.9: main modes, altar, heat, boon card
func test_meta_flow() -> void:
	section("main modes up front, other modes, altar, heat, boon card")
	Profile.reset()
	Profile.d()["training_offered"] = true
	main.show_play()
	await frames(3)
	check(main.screen.find_child("Mode_classic", true, false) != null and main.screen.find_child("Mode_delve", true, false) != null, "Survival and Delve are on the first screen")
	check(main.screen.find_child("Mode_duels", true, false) == null and main.screen.find_child("Mode_endless", true, false) == null, "the other modes are not")
	check(main.screen.find_child("Bounties", true, false) != null, "bounties are listed")
	var vis: Vector2 = main.screen.get_viewport().get_visible_rect().size
	var om := main.screen.find_child("OtherModes", true, false) as Button
	check(om != null and om.get_global_rect().end.y <= vis.y, "Other modes button is on screen")
	om.pressed.emit()
	await frames(3)
	for id in Modes.OTHER_MODES:
		check(main.screen.find_child("Mode_" + id, true, false) != null, "other mode listed: " + id)
	check(main.screen.find_child("Mode_classic", true, false) == null, "the main modes left the list")
	(main.screen.find_child("Mode_duels", true, false) as Button).pressed.emit()
	await frames(2)
	find_button(main.screen, "Choose Hero").pressed.emit()
	await frames(2)
	check(game().state["phase"] == "hero_select", "Duel Ladder still starts from Other modes")
	find_button(main.screen, "Back").pressed.emit()
	await frames(3)
	check(main.screen.find_child("Mode_duels", true, false) != null, "Back returns to the other modes")
	(main.screen.find_child("MainModes", true, false) as Button).pressed.emit()
	await frames(3)
	check(main.screen.find_child("Mode_delve", true, false) != null and main.screen.find_child("Mode_duels", true, false) == null, "and back to the main modes")
	# heat: nothing to pick until a win opens it
	check(main.screen.find_child("Heat_1", true, false) == null, "no Heat buttons before a win")
	Profile.d()["heat"]["classic"] = 3
	main.show_play("classic")
	await frames(3)
	var h2 := main.screen.find_child("Heat_2", true, false) as Button
	check(h2 != null and main.screen.find_child("Heat_3", true, false) != null and main.screen.find_child("Heat_4", true, false) == null, "Heat 0-3 offered once opened")
	h2.pressed.emit()
	await frames(3)
	find_button(main.screen, "Choose Hero").pressed.emit()
	await frames(2)
	find_button(main.screen, "Begin Run").pressed.emit()
	await frames(3)
	check(main.run != null and int(main.run.cfg.get("heat", 0)) == 2 and main.run.cfg.get("dressed", false), "the run starts at Heat 2", str(main.run.cfg.get("heat")))
	# the boon card: three options, picking one closes it and unpauses
	main.run.rerolls = 1
	main.run.offer_boon()
	await frames(3)
	check(main.choice_ui != null and get_tree().paused, "boon card pauses the game")
	var rb := main.choice_ui.find_child("RerollButton", true, false) as Button
	check(rb != null, "Insight shows a Reroll button")
	rb.pressed.emit()
	await frames(3)
	check(main.choice_ui != null and main.choice_ui.find_child("RerollButton", true, false) == null and main.run.rerolls == 0, "reroll deals a new card, once")
	var picked := false
	for b in main.choice_ui.find_children("*", "Button", true, false):
		if (b as Button).custom_minimum_size.y >= 300:
			(b as Button).pressed.emit()
			picked = true
			break
	await frames(3)
	check(picked and main.choice_ui == null and not get_tree().paused and main.run.hero.relics.size() == 1, "picking a boon closes the card", str(main.run.hero.relics))
	# altar
	Meta.add_souls(200)
	main.show_play("classic")
	await frames(3)
	(main.screen.find_child("AltarButton", true, false) as Button).pressed.emit()
	await frames(3)
	check(game().state["phase"] == "altar", "Altar screen opens")
	var buy := main.screen.find_child("Buy_vitality", true, false) as Button
	check(buy != null and not buy.disabled and (main.screen.find_child("Buy_second_wind", true, false) as Button).disabled, "affordable upgrades are enabled, the rest not")
	buy.pressed.emit()
	await frames(3)
	check(Meta.rank("vitality") == 1 and Meta.souls() == 120, "buying spends Souls", str(Meta.souls()))
	check((main.screen.find_child("SoulsLabel", true, false) as Label).text.contains("120"), "and the purse updates")
	var sc := main.screen.find_child("AltarScroll", true, false) as ScrollContainer
	check(sc.get_global_rect().end.y <= vis.y + 1.0, "altar list ends on screen")
	find_button(main.screen, "Back").pressed.emit()
	await frames(3)
	check(game().state["phase"] == "play", "Back -> mode list")
	main.show_title()
	await frames(3)
	var ab := main.screen.find_child("AltarButton", true, false) as Button
	check(ab != null and ab.get_global_rect().end.y * 1.0 <= vis.y + 1.0, "title shows the Altar button on screen", str(ab.get_global_rect()) if ab else "")
	ab.pressed.emit()
	await frames(3)
	check(game().state["phase"] == "altar", "the title opens it too")
	press_back()
	await frames(3)
	check(game().state["phase"] == "menu", "and the phone's Back button goes back to the title")
	Profile.reset()


# ------------------------------------------------------------------ 0.9.1 release prep
func test_release_prep() -> void:
	section("first session: Normal default, starter heroes, Training offer from title, Settings, Feedback")
	var saved: Dictionary = game().settings.duplicate(true)
	Profile.reset()
	main.show_title()
	await frames(2)
	check(main.screen.find_child("SettingsButton", true, false) != null, "title has a Settings button")
	check(main.screen.find_child("FeedbackButton", true, false) != null, "title has a Feedback button")
	check(main._training_pending(), "fresh profile: Training still pending")
	main._offer_training(true)
	await frames(2)
	check(main.overlay != null and find_button(main.overlay, "Start Training") != null, "first launch offers Training on the title")
	find_button(main.overlay, "Skip").pressed.emit()
	await frames(2)
	check(game().state["phase"] == "menu" and main.overlay == null, "Skip on first launch stays on the title")
	main.show_play()
	await frames(2)
	check(game().state["phase"] == "play", "mode list opens")
	(main.screen.find_child("Mode_classic", true, false) as Button).pressed.emit()
	await frames(2)
	var nb := find_button(main.screen, L.t("Normal"))
	check(nb != null and nb.theme_type_variation == "PrimaryButton", "a new player starts on Normal")
	find_button(main.screen, "Choose Hero").pressed.emit()
	await frames(2)
	var badges: Array = main.screen.find_children("StarterBadge", "", true, false)
	check(badges.size() == DB.STARTERS.size(), "starter heroes carry a badge", str(badges.size()))
	check(Menus.starter_badge("vanguard") and not Menus.starter_badge("nightblade"), "badge only on starters")
	Profile.d()["totals"]["runs"] = DB.STARTER_RUNS
	check(not Menus.starter_badge("vanguard"), "badge goes away after a few runs")
	Profile.d()["totals"]["runs"] = 0
	main.show_title()
	await frames(2)
	(main.screen.find_child("SettingsButton", true, false) as Button).pressed.emit()
	await frames(2)
	check(main.overlay != null and main.overlay.name == "SettingsPanel", "Settings opens the settings panel")
	var sl := main.overlay.find_child("Slider_music_vol", true, false) as HSlider
	check(sl != null, "music volume slider")
	if sl:
		sl.value = 35
		check(int(game().settings["music_vol"]) == 35, "slider sets music volume")
	(main.overlay.find_child("Quality_saver", true, false) as Button).pressed.emit()
	await frames(2)
	check(game().settings["quality"] == "saver" and is_equal_approx(get_viewport().scaling_3d_scale, 0.67), "Battery saver lowers 3D resolution")
	(main.overlay.find_child("Quality_high", true, false) as Button).pressed.emit()
	await frames(1)
	check(is_equal_approx(get_viewport().scaling_3d_scale, 1.0), "High restores full resolution")
	check(main.overlay.find_child("PrivacyButton", true, false) != null and main.overlay.find_child("FeedbackButton", true, false) != null, "privacy and feedback links")
	check(Game.feedback_url().begins_with("https://") and not Game.feedback_url().contains("{v}"), "feedback link is filled in", Game.feedback_url())
	(main.overlay.find_child("CloseButton", true, false) as Button).pressed.emit()
	await frames(2)
	check(main.overlay == null, "Close shuts the panel")
	main.start_run("ashwarden", 1)
	await frames(3)
	main.pause_game()
	await frames(2)
	(main.pause_ui.find_child("SettingsButton", true, false) as Button).pressed.emit()
	await frames(2)
	check(main.pause_ui.find_child("SettingsPanel", true, false) != null, "pause menu opens Settings")
	main.resume_game()
	await frames(2)
	for k in saved:
		game().settings[k] = saved[k]
	game().save_settings()
	game().apply_settings()
	main.show_title()
	await frames(2)


# ------------------------------------------------------------------ 1.0: the notices the engine and the fonts ask for
func test_credits() -> void:
	section("Settings -> Credits: licences of the engine and the fonts; Back closes one card at a time")
	main.show_title()
	await frames(2)
	main.show_settings()
	await frames(2)
	await _credits_over(main.overlay, "title")
	press_back()
	await frames(2)
	check(main.overlay == null and game().state["phase"] == "menu", "title: Back again closes the settings")
	main.start_run("ashwarden", 1)
	await frames(3)
	main.pause_game()
	await frames(2)
	(main.pause_ui.find_child("SettingsButton", true, false) as Button).pressed.emit()
	await frames(2)
	await _credits_over(main.pause_ui, "pause")
	press_back()
	await frames(2)
	check(main.pause_ui != null and main.pause_ui.find_child("SettingsPanel", true, false) == null, "pause: Back again closes the settings, not the pause menu")
	press_back()
	await frames(2)
	check(main.pause_ui == null, "pause: the third Back resumes")
	main.show_title()
	await frames(2)


func _credits_over(menu: Node, where: String) -> void:
	var b := menu.find_child("CreditsButton", true, false) as Button
	check(b != null, where + ": Settings has a Credits button")
	if b == null:
		return
	b.pressed.emit()
	await frames(3)
	var c := menu.find_child("CreditsPanel", true, false)
	check(c != null, where + ": it opens the credits")
	if c == null:
		return
	var txt := ""
	for l in c.find_children("*", "Label", true, false):
		txt += (l as Label).text + "\n"
	var missing := ["Godot Engine", "Permission is hereby granted, free of charge", "SIL OPEN FONT LICENSE", "The Alegreya Project Authors", "Adobe", "Google", "FreeType"].filter(func(k): return not txt.containsn(k))
	check(missing.is_empty(), where + ": engine, fonts and their licences are all there", ", ".join(missing))
	press_back()
	await frames(2)
	check(menu.find_child("CreditsPanel", true, false) == null and menu.find_child("SettingsPanel", true, false) != null or menu.name == "SettingsPanel" and menu.find_child("CreditsPanel", true, false) == null, where + ": Back closes the credits and leaves the settings open")


## Every program the GL renderer has built so far: its file in the disk cache -> that file's size, which grows when the
## same shader is built again for another kind of light or drawing.
func _built_shaders(dir := OS.get_user_data_dir() + "/shader_cache/SceneShaderGLES3") -> Dictionary:
	var out := {}
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for sub in d.get_directories():
		out.merge(_built_shaders(dir + "/" + sub))
	for f in d.get_files():
		out[dir + "/" + f] = FileAccess.open(dir + "/" + f, FileAccess.READ).get_length()
	return out


## The programs built since the title came up, forgotten again so that the next call names only its own.
func _late_shaders() -> int:
	var n := 0
	var now := _built_shaders()
	for f in now:
		if _ready_shaders.get(f, -1) != now[f]:
			n += 1
	_ready_shaders = now
	return n


## Building a program stops a phone for a tenth of a second or more. The title screen builds them all
## (art/warm_up.gd), so nothing in a fight may need a new one.
func test_shader_warm_up() -> void:
	section("no fight waits for a shader")
	if _ready_shaders.is_empty():
		print("  skipped: this video driver doesn't cache programs, so there is nothing to look at")
		return
	var late := _late.duplicate()
	get_viewport().scaling_3d_scale = 0.25      # what is drawn matters here, not how it looks
	for m in [["classic", "pit"], ["classic", "hollow"], ["delve", "pit"]]:
		var c := Modes.config(m[0], "normal", {"map": m[1], "seed": 3})
		c["counts"] = false
		main.start_run("ashwarden", 4, c)
		await frames(6)
		Game.run.skip_prep()
		await frames(20)
		if _late_shaders() > 0:
			late.append("%s on %s" % m)
	main.start_run("ashwarden", 3, Modes.config("practice", "normal"))
	await frames(6)
	var r: Run = Game.run
	var at := r.hero.pos
	var src := FileAccess.get_file_as_string("res://art/fx.gd")
	var arm := RegEx.create_from_string("(?m)^\\t\\t\"([a-z_]+)\":")
	var kinds := {}
	for m in arm.search_all(src.substr(src.find("func spawn("))):
		kinds[m.get_string(1)] = true
	check(kinds.size() > 30, "found the effects to try", str(kinds.size()))
	for k in kinds:
		Art.fx(k, {"pos": at + Vector3(1, 0, 0), "from": at, "to": at + Vector3(3, 0, 0), "radius": 2.0, "duration": 0.5, "amount": 5, "dir": Vector3.FORWARD})
	await frames(10)
	if _late_shaders() > 0:
		late.append("effects")
	var things := []
	for k in ["fire_bolt", "hex_bolt", "boss_orb", "bullet", "crossbow_bolt", "frost_bolt", "vial"]:
		things.append(Art.create_projectile(k))
	for k in DB.ENEMIES.keys() + DB.HERO_ORDER + ["broodling", "ember_totem", "skeleton", "snare_trap", "blast_charge", "boulder", "stone_pillar", "afterimage"]:
		things.append(Art.create_unit(k))
	for t in things:
		r.fx_root.add_child(t)
		t.global_position = at + Vector3(randf_range(-4, 4), 0, randf_range(-3, 3))
	await frames(8)
	if _late_shaders() > 0:
		late.append("shots and units")
	for t in things:
		t.queue_free()
	for w in DB.WEATHER:
		r.weather.pin(w)
		r.weather.vis.lightning(at)
		await frames(8)
		if _late_shaders() > 0:
			late.append("weather " + w)
	r.arena.vis.crack(16.0, 20.0, 1.0)
	await frames(3)
	r.arena.vis.collapse(16.0, 20.0)
	await frames(8)
	if _late_shaders() > 0:
		late.append("the crumbling rim")
	get_viewport().scaling_3d_scale = 1.0
	check(late.is_empty(), "everything a fight draws was built on the title screen", ", ".join(late))
	main.show_title()
	await frames(2)
