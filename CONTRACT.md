# How Emberpit fits together

The API between the game code and the art, the rules new content has to follow, and every test hook. Numbers and texts
live in `scripts/data.gd` and `scripts/modes.gd`; where this page and the code disagree, the code wins.

## Setup

- Godot 4.6, GDScript only, **GL Compatibility** renderer (OpenGL ES 3 on phones). What Compatibility lacks (SDFGI,
  volumetric fog, SSAO) is off the table; use CPUParticles3D rather than GPUParticles3D.
- `tools/setup_env.sh` installs Godot, the export templates and a minimal Android SDK on a fresh Linux machine.
- After adding files: `godot --headless --path . --import`.
- With pictures: `xvfb-run -a -s "-screen 0 2400x1080x24" godot --rendering-driver opengl3 --resolution 2400x1080 --path . -- <hooks>`.
  Logic only: `godot --headless --path . -- <hooks>`.
- Runs that go at the same time need their own save folder: set `XDG_DATA_HOME` to a different directory for each.
- The canvas is 1280×720, `canvas_items` + `expand`, landscape. A 20:9 phone sees 1600×720, a 4:3 tablet 1280×960.
  Panels must fit a height of 720, anchor to the edges and stay inside the safe area (`UIK`, `Hud._apply_safe_area`).
- Frame budget: 60 fps on a mid-range 2021 phone with 60-80 foes. Share meshes and materials, no real-time shadows on
  foes, few lights.

## World (metres, y up, forward is −Z)

- Arena: a circle of radius 22 around (0, 0), wall ring outside it. Pillars, gates, barrel stacks and kegs come from the
  layout in `scripts/maps.gd` (`Maps.cur`); read them from there.
- Camp: a circle of radius 9 around (0, 40), reached only by teleport.
- Delve: `scripts/delve.gd` builds a dungeon instead of the arena. `Run` hides the difference:
  `solid_at`, `blocks_shot`, `in_sight`, `nearest_in_sight`, `resolve_pos`, `steer_dir`, and `HeroKit.dash_end` work in
  both. A hero kit or a foe must use these and never `run.arena` directly, or it breaks underground.
- The camera looks at the hero from a fixed angle with a 45° field of view. `Game.fit_camera` widens it on screens
  squarer than 16:9, so they see as much to the sides as a phone.

## Simulation

- `Run` steps the world in slices of at most 1/30 s, so `--timescale=20` headless plays the same game as real time.
- One file per hero in `scripts/kits/` extends `HeroKit`. A summon strikes with its hero as the damage source.
- Every hero's `"build"` in `data.gd` has to end in six finished items; `test_release` checks it.
- A run is saved on every return to camp (`Profile.save_run`). Practice and training are not.

## `Art` (autoload, `art/art.gd`)

Every call survives an unknown name and falls back to a generic look.

```gdscript
func setup_environment(parent: Node, theme := "ember")     # sky, fog, glow, tonemap, sun
func build_world(parent: Node3D) -> Dictionary             # arena and camp; returns {"shop": Node3D, "fountain": Node3D}
func build_dungeon(delve: Node3D) -> Node3D                # a Delve depth
func create_unit(kind: String) -> Node3D                   # hero, foe, boss, summon or prop, see UnitVisual below
func create_projectile(kind: String) -> Node3D             # visual only, faces −Z; the code moves it
func set_fx_root(root: Node3D)                             # call before fx()
func warm_up(parent: Node3D, pos: Vector3)                 # title screen, once: shaders, icons and foes get ready
func fx(name: String, opts: Dictionary) -> Node            # effects; the names are the cases in art/fx.gd
func icon(id: String) -> Texture2D                         # 128 px, cached; skills, items, "portrait_<hero>", misc
func make_theme() -> Theme
var palette: Dictionary                                    # "ember", "gold", "hp", "mana", "xp", "danger", "text", ...
```

`UnitVisual` (what `create_unit` returns; origin at the feet, facing −Z):

```gdscript
var radius: float; var height: float
func set_state(s: String)            # "idle", "run", "attack", "cast", "hit", "death", "spawn"
func flash(c: Color)                 # a brief tint for damage or healing
func set_tint(c: Color)              # a lasting tint for elites and twins; Color.WHITE = none
func show_weapon(on: bool)           # Skyspear's empty hand
```

- One-shot effects free themselves. Lasting ones return a node with `stop()` and `set_params(opts)`; auto-stop ones take
  a `duration`.
- Projectiles need a solid body: pale colours in additive blending burn out against the lit floor.
- In Delve only real lights shine (emission in UV.x of 0.9 or more); everything else follows the lantern.
- A material that a fight draws belongs in art/warm_up.gd too: building its program in the middle of a fight stops a
  phone for a tenth of a second or more. `test_flows.gd` (shader_warm_up) names the ones that are missing.
- Never leave a CPUParticles3D visible before it first emits: Mali GPUs draw it as a black disc.

## UI

Screens are built in code (`scripts/ui/`) with `Art.make_theme()` on the root. Theme variations: `FramePanel`, `DarkPanel`;
`PrimaryButton`, `SkillButton`, `ShopItemButton`; `TitleLabel`, `BannerLabel`, `SmallLabel`; `HpBar`, `ManaBar`, `XpBar`,
`BossBar`, `FlowBar`. Touch targets are at least 96 px on the 1280×720 canvas where the layout allows it. Every list
scrolls by swiping its content (`UIK.pass_touch`). Text goes through `L.t` / `L.f`; see README for the languages.

## Hooks (after `--` on the command line)

Runs:

| Hook | What it does |
| --- | --- |
| `--hero=<id>` | start a run with this hero right away |
| `--wave=<n>` | start at wave n with the level and gold a player would have |
| `--mode=<id>` `--tier=normal\|hard\|extreme` `--heat=<n>` | as on the Play screen; ids in `scripts/modes.gd` |
| `--map=pit\|hollow` `--seed=<n>` `--date=YYYY-MM-DD` | arena, Delve layout seed, Daily Run's day |
| `--weather=<id>` | one weather for the whole run (`DB.WEATHER`) |
| `--arena=topple\|crumble` | force the boss-fight arena changes in any wave |
| `--allies=<n>` / `--ally=<id>,<id>` | bring n picked allies, or exactly these |
| `--duel=<id>` `--duels` | offer this rival every prep; let the bot accept duels |
| `--tune=hp:0.85,dmg:0.9,gold:1.1,xp:1.1` | try other tier numbers without touching `Modes.TIERS` |
| `--god` | the hero can't be hurt |
| `--profile` | let a `--hero` run write to the saved profile (off by default) |

Bot and reports:

| Hook | What it does |
| --- | --- |
| `--autoplay` | the bot plays: shops the recommended build, kites, dodges, digs into barrel stacks |
| `--autoplay=casual` | the same plans, but slow to react and forgetful; stands in for an average player |
| `--autoplay=passive` | walks at the nearest foe and taps skills; for difficulty floors |
| `--noshop=<n>` `--pens=0` | buy nothing before wave n+1; no barrel corridors |
| `--timescale=<x>` `--quit-after=<s>` | game speed; stop after s real seconds |
| `--report=<file>` | JSON at the end: result, deaths, items, damage by skill, every wave with its lowest HP |
| `--soak` `--soak-freeze-ms=<ms>` `--soak-wave-limit=<s>` | the crash and leak monitor, driven by `tools/soak.py` |

Pictures:

| Hook | What it does |
| --- | --- |
| `--screenshot-dir=<dir>` `--screenshot-every=<s>` `--shots-only` | save the screen as PNG |
| `--scene=<name>` | open one screen: menu, hero_select, play, records, altar, languages, settings, credits, offer, training, heroes, shop, pause, skills, end, victory, hud, camp, duel, relic, stairs |
| `--tab=` `--item=` `--skin=` `--menu-hero=` | details of that screen |
| `--lang=<code>` `--nohud` `--touch` | language, hide the HUD, touch controls on a computer |

## IP rules

No Blizzard or Warcraft names, assets, icons, fonts, sounds or frame layouts, and no recognisable character designs.
Everything is original and made by code. The look: chunky stylised fantasy with saturated colours, readable silhouettes
and warm ember light, smooth on a phone.
