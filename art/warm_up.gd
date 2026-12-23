extends Node3D
## The GL renderer builds the program for a material when it first draws with it. On a phone that takes a tenth of a
## second or more, so the first fight after an install froze for a moment on its first gold, its first telegraph and its
## first boss. This node draws one of everything during the title screen's first frames instead, where it only makes the
## splash stay a little longer. The driver's programs are cached on disk, so later launches hardly notice.
## test_flows.gd (shader_warm_up) fails when a fight needs a program that is missing here.

const SH := preload("res://art/shaders.gd")
const Fx := preload("res://art/fx.gd")
const WeatherFx := preload("res://art/weather_fx.gd")
const ArenaFx := preload("res://art/arena_fx.gd")
const Dungeon := preload("res://art/dungeon.gd")

const FRAMES := 4            # drawn frames before it goes: shadows and particles can miss the first
static var done := false
static var _kept := []       # a program goes when the last material that uses it does

var _left := FRAMES


func setup(fx: RefCounted) -> void:
	done = true
	name = "WarmUp"
	for m in [SH.mat("floor"), SH.mat("water"), SH.mat("water_fall"), SH.new_decal_mat(true), SH.new_decal_mat(false),
			SH.orb_mat_shared(Color.WHITE, Color.WHITE), SH.add_mat_shared(Color.WHITE, Color.WHITE, 0),
			SH.new_ghost_mat(Color.WHITE, 1.0), ArenaFx.crack_mat(), ArenaFx.void_mat(), WeatherFx.bolt_mat()]:
		_one(m)
	for m in [SH.mat("unit"), SH.mat("world"), Fx._coin_mat()]:
		_one(m, true)
	for m in [SH.mat("particle_add"), SH.mat("particle_mix"), SH.mat("shadow"), WeatherFx.streak_mat(),
			ArenaFx.debris_mat(), Dungeon.eyes_mat()]:
		_many(m)
	for m in [SH.mat("debris"), SH.mat("debris_glow"), SH.mat("unit")]:
		_many(m, true)
	for fixed in [false, true]:   # "+12" over a coin, and damage numbers, which keep their size on the screen
		var l: Label3D = fx._label(self, "0", Color(1, 1, 1, 0.01), 8)   # labels show through the ground
		l.outline_modulate.a = 0.01
		l.fixed_size = fixed
		if fixed:
			l.pixel_size = 0.0007


func _one(m: Material, shadow := false) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh()
	_add(mi, m, shadow)


func _many(m: Material, shadow := false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mesh()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color.WHITE)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	_add(mi, m, shadow)


func _add(mi: GeometryInstance3D, m: Material, shadow: bool) -> void:
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_kept.append(m)


static func _mesh() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(0.02, 0.02)
	return q


func _process(_dt: float) -> void:
	_left -= 1
	if _left < 0:
		queue_free()
