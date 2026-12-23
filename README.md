# Emberpit

A hero arena survival game for Android. Pick one of 18 heroes, hold the arena for 20 waves or delve into the dark
Undercroft, shop between fights, and come back stronger. It runs offline, with no ads, no purchases and no accounts.
Built with Godot 4.6; every model, icon, effect, sound and tune is made by the code in this repository.

**[Download the latest version](https://github.com/icmrnbw/life-in-arena/releases/latest)** (Android 7.0 or newer,
arm64). On the phone, open the link, download the APK, and allow installing from your browser when Android asks.

## The game

- **Survival**: 20 waves, each with a name and a twist you can read in camp before it starts. A captain leads every
  regular wave, and bosses hold waves 5, 10, 15 and 20. Each boss you beat offers a boon for the rest of the run.
- **Delve**: ten depths of crypts, flooded caves and the Abyss, seen by the light of your lantern. Light the beacons,
  time the traps, pray at shrines, break into sealed vaults for relics, then press on or rest.
- **More modes**: Endless, Random Hero, Daily Run, Duel Ladder, Practice and a guided Training.
- **18 heroes**, each with four skills of their own: a parrying duelist, a summoner with a brood, a spear thrower who
  has to fetch the spear, an alchemist who throws money at the problem, a chronomancer who rewinds time.
- **35 items** with recipes, plus Training ranks for spare gold. The shop recommends a full build for every hero.
- **Damage types**: armor stops weapons, magic resist stops spells, and some foes shrug off one of them.
- **The arena fights too**: barrel stacks to dig into, powder kegs, pillars that topple under a boss, weather that
  changes the rules.
- **AI companions and rivals**: up to three allies in the arena, and duels against heroes who play by your rules.
- **Reasons to return**: Souls and the Altar's permanent upgrades, ten levels of Heat, hero Mastery, daily and weekly
  Bounties, skins.
- Three difficulty tiers, 16 languages, touch controls with a floating joystick, tap-to-cast and drag-to-aim.

## Develop

Open the folder in Godot 4.6. The renderer is GL Compatibility.

| Path | What it holds |
| --- | --- |
| `scripts/` | game code; `data.gd` has every hero, skill, item, foe and wave, `run.gd` the simulation, `kits/` one file per hero, `ui/` the screens |
| `art/` | procedural models, shaders, effects and icons |
| `audio/` | rendered sounds and music (made by `tools/make_sfx.py` and `tools/compose_music.py`) |
| `locale/` | 15 translations and the bundled fonts |
| `tests/` | test suites, see below |
| `tools/` | export, localization, sound, music and soak scripts |
| `store/` | texts and pictures for the Play listing |
| `CONTRACT.md` | the API between game code and art, and all test hooks |

### Tests

`tests/run_all.sh` runs everything headless in a few minutes:

- `test_logic`: rules, numbers, items, skills, modes, saves.
- `test_regressions` and `test_release`: one test per bug that reached a phone or was found before release.
- `test_party`: allies, rivals and duels.
- `test_layout`: every screen in all 16 languages at phone size, looking for text that is cut, leaves its frame, covers
  something or was never translated.
- `test_flows`: the real scenes driven by touches, menu to end screen (needs a display; the script uses xvfb).

`tools/soak.py` plays the bot through heroes and scenarios and looks for crashes, hangs, script errors, leaks and stuck
phases (`--full` for every hero in every scenario). GitHub Actions runs the tests and a short soak on every push.

### Text and languages

UI text is English in the code, wrapped in `L.t("...")` or `L.f("... %d", [n])`. After changing text run
`python3 tools/l10n.py extract`, then `check` to see what each language in `locale/` is missing, and `fonts` when a
translation brings new characters.

### Builds

- `tools/setup_env.sh` installs Godot, the export templates and a minimal Android SDK.
- `tools/export_android.sh` exports the APK for direct installs, `build/emberpit.apk`. It needs the permanent signing
  key, which is not in this repository: `EMBERPIT_KEYSTORE=<file> EMBERPIT_KEY_PASS=<password> tools/export_android.sh`.
  Android only installs an update that carries the same signature, so every release must use this key.
  `tools/export_android.sh debug` makes a debug build with a throwaway key.
- An APK pushed to `builds/` as `emberpit-<version>.apk` is published as release `v<version>` by the `release-apk`
  workflow, with that version's section of [CHANGELOG.md](CHANGELOG.md) as its notes.
- The `release-aab` workflow builds the app bundle for Google Play. It signs with the `ANDROID_KEYSTORE_BASE64`,
  `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` secrets, or with a throwaway test key when they are missing.

## Licences

The game's code, art, sounds and music are original. It includes the Godot Engine (MIT) and fonts under the SIL Open
Font License: [art/fonts/OFL.txt](art/fonts/OFL.txt) lists them, and the game shows every licence under Settings >
Credits.
Privacy policy: [PRIVACY.md](PRIVACY.md).
