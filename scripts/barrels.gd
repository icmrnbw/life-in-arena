class_name BarrelField
extends Node3D
## Barrel stacks and powder kegs in the arena (Maps.stacks() / Maps.kegs()).
## A stack is a solid block of barrels on a square grid filling a corner of the arena. Smash your way in to dig a
## corridor and fight from the end of it: foes follow the corridor single file, so only the front one reaches you.
## Foes path over the same grid (A*): a sealed corridor costs them a barrel to break, so they smash in; wide foes
## don't fit a one-barrel corridor and chew it wider; bosses crash straight through. Kegs blow up after a short fuse,
## hurting everything nearby (the hero too) and breaking barrels around them.
## Everything is restored at the start of each wave.

const MK := preload("res://art/mesh_kit.gd")
const SH := preload("res://art/shaders.gd")
const WOOD := Color(0.62, 0.42, 0.24)
const KEG_GLOW := Color(1.0, 0.55, 0.15)
const N := 39                  # grid cells per side (N * BARREL_GRID covers the arena)
const ORIGIN := -22.0
const WIDE_R := 0.58           # foes wider than this (Shieldbearers, Bloaters, big elites) don't fit a corridor:
const WIDE_PAD := 0.15         # they bump barrels as if this much wider
const NARROW_COST := 30.0      # path cost of a barrel cell: breaking one is worth a long walk round
const WIDE_COST := 4.0         # wide foes smash through rather than squeeze
const DIG_DEPTH := 4           # barrels the bot digs into a stack
const EASE_OUT := 4.0          # m/s: how fast a body that landed among the barrels slides out
const PAD := 0.3               # paths keep this far off pillars and the rubble of fallen ones
const PAD_WIDE := 0.9
const PAD_BOSS := 1.9
const PAD_RIM := 0.2           # and this much farther off the rim
const PATHS_PER_STEP := 6      # when a barrel breaks every foe wants a new path: they take turns

var run: Run
## Stack: {sx, sz, t, cells: Array[Vector2i], lane: Array[Vector2i] (a row from the face to the wall),
## front: Vector3 (just outside lane[0]), step: Vector2i (dig direction)}.
var stacks: Array = []
var kegs: Array = []
var all: Array = []
var _loose: Array = []    # kegs standing on their own
var _boxes: Array = []    # per stack: [low corner, high corner] of the ground its barrels can stick out to
var _strip := 1e9         # no stack reaches closer than this to the middle on both axes
var ver := 0              # bumps whenever a barrel breaks or the field resets (path caches key on it)

var _grid: Array = []     # N * N: Barrel or null
var _near := PackedInt32Array()   # N * N: intact barrels at most two cells away; 0 = nothing to bump into here
var _astar: AStarGrid2D   # regular foes, the hero side
var _astar_w: AStarGrid2D # wide foes
var _astar_b: AStarGrid2D # bosses, once there is rubble: barrels don't stop them
var _paths := {}          # unit instance id -> {cells, i, t, ver, goal}
var _rubble: Array = []   # [a, b] per pillar lying across the floor
var _closed: Array = []   # [path grid, cell]: closed by rubble or by a fallen rim
var _tight := false       # there is rubble or the rim has fallen: a swerve round a pillar can end nowhere
var _asked_t := -1.0      # the step in which ...
var _asked := 0           # ... so many foes have asked for a new path
var _bump := {}           # unit instance id -> [Barrel, run_time]: last barrel a foe walked into
var _mm: MultiMesh
var _kmm: MultiMesh
var _dirty := true
var _t := 0.0


func setup(r: Run) -> void:
	run = r
	name = "Barrels"
	_grid.resize(N * N)
	_near.resize(N * N)
	for si in Maps.stacks().size():
		var d: Dictionary = Maps.stacks()[si]
		var st := {"sx": int(d["sx"]), "sz": int(d["sz"]), "t": float(d["t"]), "cells": [], "lane": []}
		for j in N:
			for i in N:
				var c := cell_pos(Vector2i(i, j))
				if st["sx"] * c.x >= st["t"] and st["sz"] * c.z >= st["t"] and Vector2(c.x, c.z).length() <= DB.STACK_R:
					_add(Vector2i(i, j), si, false)
					st["cells"].append(Vector2i(i, j))
		for kp in d.get("kegs", []):
			var kc := cell_of(kp)
			if _grid[_idx(kc)] != null:
				_grid[_idx(kc)].keg = true
		_make_lane(st)
		stacks.append(st)
	for kp in Maps.kegs():
		var kc := cell_of(kp)
		if _grid[_idx(kc)] == null:
			_add(kc, -1, true)
	for b in all:
		if b.keg:
			kegs.append(b)
	_loose = kegs.filter(func(k): return k.pen < 0)
	for st in stacks:
		var x := Vector2(minf(st["sx"] * st["t"], st["sx"] * 22.0), maxf(st["sx"] * st["t"], st["sx"] * 22.0))
		var z := Vector2(minf(st["sz"] * st["t"], st["sz"] * 22.0), maxf(st["sz"] * st["t"], st["sz"] * 22.0))
		_boxes.append([Vector2(x.x, z.x) - Vector2(1.2, 1.2), Vector2(x.y, z.y) + Vector2(1.2, 1.2)])
		_strip = minf(_strip, st["t"] - 1.2)
	_astar = _make_astar(PAD)
	_astar_w = _make_astar(PAD_WIDE)
	_astar_b = _make_astar(PAD_BOSS)
	_build_visuals()
	reset()


func _add(c: Vector2i, si: int, keg: bool) -> void:
	var b := Barrel.new()
	b.run = run
	b.pen = si
	b.slot = _idx(c)
	b.keg = keg
	b.pos = cell_pos(c)
	b.yaw = randf() * TAU
	_grid[_idx(c)] = b
	all.append(b)


## The dig lane: a row of cells from the middle of the stack's x face, straight in towards the wall.
func _make_lane(st: Dictionary) -> void:
	var t: float = st["t"]
	var face_len := sqrt(DB.STACK_R * DB.STACK_R - t * t) - t
	var z := float(st["sz"]) * (t + face_len * 0.45)
	var x := float(st["sx"]) * (t + DB.BARREL_GRID * 0.5)
	var c := cell_of(Vector3(x, 0, z))
	var step := Vector2i(int(st["sx"]), 0)
	# start at the first barrel of the row
	while not _in_grid(c) or _grid[_idx(c)] == null or _grid[_idx(c)].pen < 0:
		c += step
		if not _in_grid(c):
			return
	var lane := []
	while _in_grid(c) and _grid[_idx(c)] != null:
		lane.append(c)
		c += step
	st["lane"] = lane
	st["step"] = step
	st["front"] = cell_pos(lane[0] - step)


func _make_astar(pad: float) -> AStarGrid2D:
	var a := AStarGrid2D.new()
	a.region = Rect2i(0, 0, N, N)
	a.cell_size = Vector2(DB.BARREL_GRID, DB.BARREL_GRID)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	a.update()
	for j in N:
		for i in N:
			var c := Vector2i(i, j)
			var p := cell_pos(c)
			var solid := Vector2(p.x, p.z).length() > DB.ARENA_R - pad - PAD_RIM and _grid[_idx(c)] == null
			for pl in Maps.pillars():
				if _flat(p - pl).length() < DB.PILLAR_R + pad:
					solid = true
			if solid:
				a.set_point_solid(c, true)
	return a


func reset() -> void:
	for b in all:
		b.alive = true
		b.lit = false
		b.hp = DB.BARREL_HP
		b.wob = 0.0
		_set_cost(b)
		_count(b)
	ver += 1
	_paths.clear()
	_bump.clear()
	_dirty = true


## A pillar fell, the rim crumbled, or the arena is whole again: paths keep to the floor that's left.
func ground_changed() -> void:
	for x in _closed:
		x[0].set_point_solid(x[1], false)
	_closed.clear()
	_rubble.clear()
	for pl in run.arena.pillars:
		if not pl["up"]:
			_rubble.append([pl["a"], pl["b"]])
	_tight = not _rubble.is_empty() or run.arena.radius < DB.ARENA_R
	for g in [[_astar, PAD], [_astar_w, PAD_WIDE], [_astar_b, PAD_BOSS]]:
		for w in _rubble:
			var d: float = DB.RUBBLE_W + g[1]
			var lo := cell_of(Vector3(minf(w[0].x, w[1].x) - d, 0, minf(w[0].z, w[1].z) - d))
			var hi := cell_of(Vector3(maxf(w[0].x, w[1].x) + d, 0, maxf(w[0].z, w[1].z) + d))
			for j in range(lo.y, hi.y + 1):
				for i in range(lo.x, hi.x + 1):
					var p := cell_pos(Vector2i(i, j))
					if _flat(p - Run.seg_closest(p, w[0], w[1])).length() < d:
						_close(g[0], Vector2i(i, j))
		if run.arena.radius < DB.ARENA_R:
			for i in N * N:
				if cell_pos(_cell2(i)).length() > run.arena.radius - g[1] - PAD_RIM:
					_close(g[0], _cell2(i))
	ver += 1


func _close(a: AStarGrid2D, c: Vector2i) -> void:
	if _in_grid(c) and not a.is_point_solid(c):
		a.set_point_solid(c, true)
		_closed.append([a, c])


## The path grid for a body of this size.
func _grid_of(u: Unit) -> AStarGrid2D:
	if u.is_boss and u.team == 1:
		return _astar_b
	return _astar_w if u.radius > WIDE_R else _astar


## Keeps _near in step after `b` broke or came back.
func _count(b: Barrel) -> void:
	if b.alive == b.counted:
		return
	b.counted = b.alive
	var by := 1 if b.alive else -1
	var c := _cell2(b.slot)
	for j in range(maxi(0, c.y - 2), mini(N, c.y + 3)):
		for i in range(maxi(0, c.x - 2), mini(N, c.x + 3)):
			_near[j * N + i] += by


func _set_cost(b: Barrel) -> void:
	var c := _cell2(b.slot)
	if _astar == null or _astar.is_point_solid(c):
		return
	_astar.set_point_weight_scale(c, NARROW_COST if b.alive else 1.0)
	_astar_w.set_point_weight_scale(c, WIDE_COST if b.alive else 1.0)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


# ---------------------------------------------------------------- grid
static func _idx(c: Vector2i) -> int:
	return c.y * N + c.x


static func _cell2(i: int) -> Vector2i:
	return Vector2i(i % N, i / N)


static func _in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < N and c.y < N


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - ORIGIN) / DB.BARREL_GRID), floori((p.z - ORIGIN) / DB.BARREL_GRID))


static func cell_pos(c: Vector2i) -> Vector3:
	return Vector3(ORIGIN + DB.BARREL_GRID * (c.x + 0.5), 0, ORIGIN + DB.BARREL_GRID * (c.y + 0.5))


## The intact barrel (or keg) in cell c, or null.
func barrel_at(c: Vector2i) -> Barrel:
	if not _in_grid(c):
		return null
	var b = _grid[_idx(c)]
	return b if b != null and b.alive else null


## How many of the four cells around p hold an intact barrel (4 = sealed in, 3 = the end of a corridor).
func cover(p: Vector3) -> int:
	var c := cell_of(p)
	var n := 0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if barrel_at(c + d) != null:
			n += 1
	return n


func intact(si: int) -> int:
	var n := 0
	for c in stacks[si]["cells"]:
		if barrel_at(c) != null:
			n += 1
	return n


# ---------------------------------------------------------------- queries
## True when a unit of radius r can walk straight from a to b without bumping an intact barrel
## (barrels right at b don't count: that's where it's going) or the rubble of a fallen pillar. With `pillars` the
## pillars themselves count too; without `barrels` only what stops a boss.
func clear_line(a: Vector3, b: Vector3, r: float, pillars := false, barrels := true) -> bool:
	var ab := _flat(b - a)
	var len := ab.length()
	if len < 0.01:
		return true
	for w in _rubble:
		var gap := Geometry2D.get_closest_points_between_segments(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(w[0].x, w[0].z), Vector2(w[1].x, w[1].z))
		if gap[0].distance_to(gap[1]) < DB.RUBBLE_W + r - 0.05:
			return false
	if pillars:
		for pl: Vector3 in Maps.pillars():
			if _flat(Run.seg_closest(pl, a, b) - pl).length() < DB.PILLAR_R + r - 0.05:
				return false
	if not barrels:
		return true
	var reach := r + DB.BARREL_R - 0.02
	# only sample where the segment crosses a stack's box (or passes a loose keg). The stacks fill the corners:
	# a segment that stays in one of the two strips between them can't touch any
	var t0 := 1.0
	var t1 := 0.0
	if not ((absf(a.x) < _strip and absf(b.x) < _strip) or (absf(a.z) < _strip and absf(b.z) < _strip)):
		for box in _boxes:
			var span := _clip(Vector2(a.x, a.z), Vector2(ab.x, ab.z), box[0], box[1])
			if span.x <= span.y:
				t0 = minf(t0, span.x)
				t1 = maxf(t1, span.y)
	for k: Barrel in _loose:
		if not k.alive:
			continue
		var kx := k.pos.x - a.x
		var kz := k.pos.z - a.z
		var tk := clampf((kx * ab.x + kz * ab.z) / (len * len), 0.0, 1.0)
		if absf(ab.x * tk - kx) < reach and absf(ab.z * tk - kz) < reach and _flat(a + ab * tk - k.pos).length() < reach \
				and _flat(k.pos - b).length() > 0.9:
			return false
	if t0 > t1:
		return true
	var steps := maxi(1, ceili((t1 - t0) * len / 0.35))
	for s in steps + 1:
		var q := a + ab * lerpf(t0, t1, float(s) / steps)
		var c := cell_of(q)
		if _in_grid(c) and _near[c.y * N + c.x] == 0:
			continue
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var br := barrel_at(c + Vector2i(di, dj))
				if br != null and _flat(br.pos - q).length() < reach and _flat(br.pos - b).length() > 0.9:
					return false
	return true


## Parametric span [t0, t1] of segment o + d*t (t in 0..1) inside the box lo..hi; t0 > t1 when it misses.
static func _clip(o: Vector2, d: Vector2, lo: Vector2, hi: Vector2) -> Vector2:
	var t0 := 0.0
	var t1 := 1.0
	for ax in 2:
		var oo := o.x if ax == 0 else o.y
		var dd := d.x if ax == 0 else d.y
		var l := lo.x if ax == 0 else lo.y
		var h := hi.x if ax == 0 else hi.y
		if absf(dd) < 0.00001:
			if oo < l or oo > h:
				return Vector2(1, 0)
		else:
			var ta := (l - oo) / dd
			var tb := (h - oo) / dd
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
	return Vector2(t0, t1)


## Where a unit at u.pos should walk next to reach `goal`: straight there when nothing is in the way, else along the
## barrel grid (through dug corridors, or up to the barrel it has to break). A pillar alone is no reason for a path:
## Run.steer_dir swerves round it.
func waypoint(u: Unit, goal: Vector3) -> Vector3:
	var boss := u.is_boss and u.team == 1
	if boss and not _tight:
		return goal   # barrels don't stop it (see _push)
	var id := u.get_instance_id()
	if clear_line(u.pos, goal, u.radius, _tight, not boss):
		_paths.erase(id)
		return goal
	var gc := cell_of(goal)
	var pd: Dictionary = _paths.get(id, {})
	var age := INF if pd.is_empty() else run.run_time - float(pd["t"])
	var fresh: bool = not pd.is_empty() and pd["ver"] == ver and pd["goal"] == gc
	if fresh and age > 0.6:
		# still on its way: it keeps to it. Between two ways of the same length it would turn back and forth
		var i0: int = pd["i"]
		fresh = i0 < pd["cells"].size() and clear_line(u.pos, cell_pos(pd["cells"][i0]), u.radius, true, not boss)
		if fresh:
			pd["i"] = _in_sight(u, pd["cells"], i0)
			pd["t"] = run.run_time
	if not fresh and u.team == 1 and (pd.is_empty() or age < 1.0):
		if _asked_t != run.run_time:
			_asked_t = run.run_time
			_asked = 0
		_asked += 1
		if _asked > PATHS_PER_STEP:       # not its turn: straight on, or along the path it has
			if pd.is_empty():
				return goal
			fresh = true
	if not fresh:
		var a := _grid_of(u)
		var own := cell_of(u.pos)
		if not _in_grid(own) or not _in_grid(gc):
			return goal
		var from := _way_out(a, own, u.pos)
		var cells := a.get_id_path(from, gc, true)
		var reach := 0.45
		if _tight and _short(cells, gc) > 3:
			# no way with room to spare: squeeze through the narrowest gap a small foe would take
			_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
			from = _way_out(_astar, own, u.pos)
			var squeeze := _astar.get_id_path(from, gc, true)
			_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
			if _short(squeeze, gc) < _short(cells, gc):
				cells = squeeze
				reach += maxf(0.0, u.radius - PAD)
		pd = {"cells": cells, "i": _in_sight(u, cells, 1 if cells.is_empty() or cells[0] == own else 0), "reach": reach,
			"t": run.run_time, "ver": ver, "goal": gc}
		_paths[id] = pd
	var cells: Array[Vector2i] = pd["cells"]
	if cells.size() < 2:
		return goal
	var i: int = pd["i"]
	while i < cells.size() - 1 and _flat(cell_pos(cells[i]) - u.pos).length() < float(pd["reach"]):
		i += 1
	pd["i"] = i
	return goal if i >= cells.size() - 1 else cell_pos(cells[i])


## How many cells short of the goal a path ends.
static func _short(cells: Array[Vector2i], gc: Vector2i) -> int:
	return 999 if cells.is_empty() else maxi(absi(cells[-1].x - gc.x), absi(cells[-1].y - gc.y))


## How far along a path, from its cell i on, a unit can walk straight. Following every cell would look like walking on
## a chessboard.
func _in_sight(u: Unit, cells: Array[Vector2i], i: int) -> int:
	for ahead in [10, 5, 2]:
		if i + ahead < cells.size() and clear_line(u.pos, cell_pos(cells[i + ahead]), u.radius, true, not (u.is_boss and u.team == 1)):
			return i + ahead
	return i


## Where a path from p, in cell c, starts. Close to a pillar or to rubble the cell itself is closed, and a path can't
## start there: then it's the nearest cell that isn't.
func _way_out(a: AStarGrid2D, c: Vector2i, p: Vector3) -> Vector2i:
	if not a.is_point_solid(c):
		return c
	var best := c
	var bd := 1e9
	for dj in range(-3, 4):
		for di in range(-3, 4):
			var cc := c + Vector2i(di, dj)
			if _in_grid(cc) and not a.is_point_solid(cc) and barrel_at(cc) == null:
				var d := cell_pos(cc).distance_squared_to(p)
				if d < bd:
					bd = d
					best = cc
	return best


## Static collision against intact barrels. Bosses smash whatever they walk into.
func resolve(u: Unit, p: Vector3) -> Vector3:
	if not u.collides:
		return p
	var c := cell_of(p)
	var ur := u.radius + (WIDE_PAD if u.team == 1 and u.radius > WIDE_R else 0.0)
	var k := ceili((ur + DB.BARREL_R) / DB.BARREL_GRID)
	if k <= 2 and _in_grid(c) and _near[c.y * N + c.x] == 0:
		return p
	for dj in range(-k, k + 1):
		for di in range(-k, k + 1):
			var b := barrel_at(c + Vector2i(di, dj))
			if b != null:
				p = _push(u, p, b, ur)
	return p


## A body of radius r at p overlaps the barrel whose cell it is in: it is in among them, not beside them.
func among(p: Vector3, r: float) -> bool:
	var b := barrel_at(cell_of(p))
	return b != null and _flat(b.pos - p).length() < r + DB.BARREL_R - 0.01


## Whoever landed among the barrels (a burrower coming up, a leap that ended there) slides out to the nearest free
## spot. The barrels round it used to push it back and forth, and it stuck there until somebody broke them.
func ease_out(u: Unit, dt: float) -> void:
	if not u.collides or (u.is_boss and u.team == 1) or not among(u.pos, u.radius):
		return
	var c := cell_of(u.pos)
	var lim := run.arena_r() - u.radius - 0.3
	for ring in range(1, 10):
		var best := Vector3.INF
		var bd := 1e9
		for dj in range(-ring, ring + 1):
			for di in range(-ring, ring + 1):
				var cc := c + Vector2i(di, dj)
				if maxi(absi(di), absi(dj)) != ring or not _in_grid(cc) or barrel_at(cc) != null or _astar.is_point_solid(cc):
					continue
				var q := cell_pos(cc)
				var d := q.distance_squared_to(u.pos)
				if d < bd and q.length() < lim:
					bd = d
					best = q
		if bd < 1e9:
			u.pos = u.pos.move_toward(best, EASE_OUT * dt)
			return


func _push(u: Unit, p: Vector3, b: Barrel, ur: float) -> Vector3:
	var off := _flat(p - b.pos)
	var minr := ur + DB.BARREL_R
	var d := off.length()
	if d >= minr:
		return p
	if u.is_boss and u.team == 1:
		smash(b, u)
		return p
	if u.team == 1:
		_bump[u.get_instance_id()] = [b, run.run_time]
	if d < 0.001:
		off = Vector3(1, 0, 0)
		d = 1.0
	var q := b.pos + off / d * minr
	return Vector3(q.x, 0, q.z)


## Intact barrel nearest to p within max_d (ground distance to its edge). Kegs included.
func barrel_near(p: Vector3, max_d: float) -> Barrel:
	var best: Barrel = null
	var bd := max_d
	var c := cell_of(p)
	var k := ceili((max_d + DB.BARREL_R) / DB.BARREL_GRID)
	for dj in range(-k, k + 1):
		for di in range(-k, k + 1):
			var b := barrel_at(c + Vector2i(di, dj))
			if b == null:
				continue
			var d := _flat(b.pos - p).length() - DB.BARREL_R
			if d < bd:
				bd = d
				best = b
	return best


## The barrel a foe has to break on its way to `t`: the next cell of its path when that's a barrel (a sealed way in),
## or, for foes too wide for the corridor, the barrel it keeps walking into. Otherwise `t` unchanged.
func detour(e: Unit, t: Unit) -> Unit:
	if t == null or t is Barrel or not e.collides or e.is_boss:
		return t
	var id := e.get_instance_id()
	# a wide foe finishes the barrel it started on
	if e.radius > WIDE_R and e is Enemy and (e as Enemy).target is Barrel and (e as Enemy).target.alive and e.edge_dist((e as Enemy).target) < 0.5:
		return (e as Enemy).target
	if e.radius > WIDE_R and _bump.has(id):
		var bb: Array = _bump[id]
		if bb[0].alive and run.run_time - float(bb[1]) < 0.5:
			return bb[0]
	var pd: Dictionary = _paths.get(id, {})
	if pd.is_empty() or pd["ver"] != ver:
		return t
	var cells: Array[Vector2i] = pd["cells"]
	var i: int = pd["i"]
	for j in range(i, mini(i + 2, cells.size())):
		var b := barrel_at(cells[j])
		if b != null and e.edge_dist(b) < 1.6:
			return b
	return t


# ---------------------------------------------------------------- damage
func hit(b: Barrel, src: Unit) -> float:
	if not b.alive:
		return 0.0
	var dmg := 1.0
	if src != null and src == run.hero:
		dmg = DB.BARREL_HERO_HIT
	elif src is Enemy and ((src as Enemy).kind in ["shieldbearer", "bloater"] or (src as Enemy).elite != ""):
		dmg = 2.0
	b.hp -= dmg
	b.wob = 0.3
	_dirty = true
	run.fx("hit", {"pos": b.pos + Vector3(0, 0.6, 0), "color": KEG_GLOW if b.keg else WOOD})
	if b.hp <= 0.0:
		smash(b, src)
	return dmg


func smash(b: Barrel, _src: Unit = null, fuse := DB.KEG_FUSE) -> void:
	if not b.alive:
		return
	b.alive = false
	b.hp = 0.0
	ver += 1
	_set_cost(b)
	_count(b)
	_dirty = true
	if run.hero.focus == b:
		run.hero.focus = null
	if run.hero.atk_target == b:
		run.hero.atk_target = null
	run.fx("death_burst", {"pos": b.pos, "size": 1.1, "color": WOOD})
	run.sfx("barrel", b.pos)
	if b.keg:
		b.lit = true
		run.fx_timed("telegraph_circle", {"pos": b.pos, "radius": DB.KEG_RADIUS, "duration": fuse, "color": KEG_GLOW}, fuse)
		run.add_hazard({"type": "circle", "pos": b.pos, "r": DB.KEG_RADIUS, "t": fuse + 0.1})
		run.schedule(fuse, _explode.bind(b))
		run.hint_once("keg", "Powder keg! It blows up everything around it. Step back!")


## The floor under `b` fell away (crumbling rim): gone without a blast.
func drop(b: Barrel) -> void:
	if not b.alive:
		return
	b.alive = false
	b.hp = 0.0
	b.lit = false
	ver += 1
	_set_cost(b)
	_count(b)
	_dirty = true
	if run.hero.focus == b:
		run.hero.focus = null
	if run.hero.atk_target == b:
		run.hero.atk_target = null


func _explode(b: Barrel) -> void:
	if not b.lit:
		return
	b.lit = false
	_dirty = true
	if not run.in_arena():
		return
	var p := b.pos
	var r := DB.KEG_RADIUS
	run.fx("death_burst", {"pos": p, "size": r * 2.0, "color": KEG_GLOW})
	run.fx("slam", {"pos": p, "radius": r, "snd": "explode"})
	run.shake(0.55)
	for e in run.enemies.duplicate():
		if e.alive and not e.untargetable and _flat(e.pos - p).length() <= r + e.radius:
			var amt: float = e.max_hp * (0.04 if e.is_boss else 0.5) + 60.0 * DB.dmg_mult(run.wave)
			run.damage(e, amt, run.hero, "Powder Keg", "magic", {"color": KEG_GLOW})
	for u in run.hero_side_targets():
		if _flat(u.pos - p).length() <= r + u.radius * 0.5:
			run.damage(u, u.max_hp * 0.22, null, "Powder Keg", "magic")
	for o in all:
		if o.alive and _flat(o.pos - p).length() <= r:
			smash(o, null, DB.KEG_CHAIN_FUSE)


# ---------------------------------------------------------------- visuals
func _build_visuals() -> void:
	_mm = _make_mm(_barrel_mesh(false), all.size() - kegs.size(), "BarrelMesh")
	_kmm = _make_mm(_barrel_mesh(true), kegs.size(), "KegMesh")
	var n := 0
	var nk := 0
	for b in all:
		if b.keg:
			b.idx = nk
			nk += 1
		else:
			b.idx = n
			n += 1


func _make_mm(mesh: Mesh, count: int, nm: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.material_override = SH.mat("world")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-25, -2, -25), Vector3(50, 6, 50))
	add_child(mmi)
	return mm


static func _barrel_mesh(keg: bool) -> Mesh:
	var k := MK.new()
	var wood := Color("6e2a1e") if keg else Color("7a5232")
	var wood_d := Color("3e1a14") if keg else Color("4e3220")
	var band := Color("a8743c") if keg else Color("2e2a2a")
	k.cur_aux = 0.0
	k.cyl(0.45, 0.39, 0.47, Vector3(0, 0.235, 0), wood, Vector3.ZERO, -1, 10, false)
	k.cyl(0.39, 0.45, 0.47, Vector3(0, 0.705, 0), wood, Vector3.ZERO, -1, 10, false)
	k.cyl(0.39, 0.39, 0.04, Vector3(0, 0.95, 0), wood_d, Vector3.ZERO, -1, 10)
	for y in [0.16, 0.8]:
		k.torus(0.4, 0.45, Vector3(0, y, 0), band, Vector3.ZERO, -1, 10, 3)
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		k.box(Vector3(0.035, 0.86, 0.03), Vector3(cos(a) * 0.445, 0.47, sin(a) * 0.445), wood_d, Vector3(0, -rad_to_deg(a), 0))
	if keg:
		k.torus(0.42, 0.47, Vector3(0, 0.47, 0), Color("ff7a2f"), Vector3.ZERO, 2.2, 10, 3)
		for s in [-1.0, 1.0]:
			k.box(Vector3(0.06, 0.34, 0.04), Vector3(0, 0.62, -0.455), Color("ffb040"), Vector3(0, 0, s * 40.0), 1.8)
		k.cyl(0.03, 0.03, 0.22, Vector3(0.12, 1.06, 0), Color("2a1a10"), Vector3(0, 0, -20))
		k.ball(0.06, Vector3(0.16, 1.17, 0), Color("ffcf6a"), Vector3.ONE, Vector3.ZERO, 3.0, 6, 4)
	k.cur_aux = 1.0
	return k.build()


func _process(dt: float) -> void:
	_t += dt
	var any_lit := false
	for b in all:
		if b.wob > 0.0:
			b.wob = maxf(0.0, b.wob - dt)
			_dirty = true
		if b.lit:
			any_lit = true
	if not _dirty and not any_lit:
		return
	_dirty = false
	for b in all:
		var mm := _kmm if b.keg else _mm
		var xf: Transform3D
		if b.alive or b.lit:
			var basis := Basis(Vector3.UP, b.yaw)
			if b.wob > 0.0:
				var w := sin(b.wob / 0.3 * PI) * 0.22
				basis = Basis(Vector3(1, 0, 0), w) * basis
			var s := 1.0
			if b.lit:
				s = 1.0 + 0.08 * sin(_t * 30.0)
			elif b.hp < DB.BARREL_HP:
				basis = Basis(Vector3(0, 0, 1), 0.08) * basis   # cracked: leans a little
			xf = Transform3D(basis.scaled(Vector3(s, s, s)), b.pos)
		else:
			xf = Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), Vector3(b.pos.x, -20.0, b.pos.z))
		mm.set_instance_transform(b.idx, xf)
