# Co-op Debuff Control (Brotato mod)

In co-op, some character debuffs hit the whole team instead of the character that has them:

- **-x% materials dropped** (Farmer, Streamer, Hiker, Survivor, and the "from enemies" variant of Explorer,
  Cryptid, Fisherman, Buccaneer, Archaeologist, plus the Poacher's hunting zone) is **averaged** over all
  players and applied to every drop. Materials are shared out to the players in turn anyway, so everyone
  pays for it.
- **+x% enemy health** (Jack, Chef, Diver) is **summed** over all players: two Divers give every enemy +400%.

This mod lets you choose, per debuff, who pays for it:

| Option | Choices | Default |
|---|---|---|
| -x% materials dropped | Only that character / Whole team (vanilla) / Disabled | Only that character |
| +x% enemy health | Only that character / Whole team (vanilla) / Disabled | Only that character |
| +x% materials dropped (buffs) | Whole team (vanilla) / Only that character | Whole team |
| -x% number of enemies (Jack, Old) | Whole team (vanilla) / Disabled | Whole team |

Languages: English, Deutsch, 简体中文, 繁體中文, 日本語.

## What it changes

- **Materials, "Only that character":** drops are made without the debuff. When a picked up material is
  handed to the character with the debuff, it only counts with the debuff (a Farmer gets half of each
  material handed to them). Fractions are carried over, so nothing is lost to rounding. Harvesting is not
  affected. The Poacher's zone penalty only applies to the Poacher's share of drops from their own zone.
- **Enemy health, "Only that character":** enemies have normal health; that character deals correspondingly
  less damage (+175% health means 1 / 2.75 of the damage), so for them enemies are exactly as tough as before.
  Small hits are rounded randomly so they keep their average damage.
- **Disabled:** the debuff is ignored.
- **Material buffs** stay shared like in vanilla, or can be made personal the same way as the debuffs.
- **Number of enemies, "Disabled":** a player's negative net value is ignored (Jack and Old get the normal
  number of enemies). More enemies (Loud, Explorer, Black Flag) still count.
- **Descriptions:** in the character selection (and anywhere else effects are listed, e.g. items) a disabled
  effect is greyed out, ~~struck through~~ and marked *(disabled)*, a personal one gets the note
  *(co-op: only this character)*. Only shown in co-op (co-op switch on in the character selection, or 2+
  players); solo shows the vanilla text. Each line is judged by the sign of its own value.

Everything only applies with 2+ players: solo always plays exactly like vanilla, whatever the settings.
Effects are judged by each player's net value, so this also covers items with the same effects. Enemy
damage and every other effect stay untouched.

## Settings

With [ModOptions](https://steamcommunity.com/sharedfiles/filedetails/?id=3598984651) installed:
**Options → Mods → Co-op Debuff Control**. Without it, the defaults above apply. Changes to enemy health and
number of enemies apply to enemies spawned after the change.

## Install

- **Steam:** subscribe on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3854144723). The Steam mod loader only reads subscribed Workshop items and
  ignores the `mods` folder.
- **GOG / Epic / non-Steam:** build `Local-CoopDebuffControl.zip` with `python build.py` and put it into the
  `mods` folder next to `Brotato.exe`.

`workshop/upload.gd` publishes the Workshop item: build into `workshop/content/` with
`python build.py workshop/content/Local-CoopDebuffControl.zip`, then run from the game folder with `SteamAppId=1942280`:
`GodotWorkshopUtility.exe --no-window -s <repo>/workshop/upload.gd` (logs to `workshop/upload.log`). The first run
creates the item and writes `workshop/item_id.txt` (commit it); later runs update that item. Title, tags and
visibility are set in `upload.gd`, the text in `workshop/description.txt` and `workshop/changenote.txt`, the
image is `art/preview.png` (rendered by `python art/make_preview.py`).

`modloader.log` (in `%APPDATA%\Brotato\logs`) shows `Local-CoopDebuffControl: All hooks active` when everything
is hooked in.

## How it works

| Script | Hook |
|---|---|
| `main.gd` | `get_gold_value` computes drops with the shared effects only and remembers the kind of drop; `spawn_gold` binds it to the drop position; `on_gold_picked_up` marks the hand-out |
| `items/materials/gold.gd` | `drop` stores the kind of drop (enemy, tree, poacher zone) on the material |
| `singletons/run_data.gd` | `sum_all_player_effects` returns the shared material / enemy count values; `add_gold` applies each player's personal factor during the hand-out |
| `singletons/utils.gd` | `sum_all_player_stats(enemy_health)` leaves out the debuff for the enemy health factor |
| `entities/units/unit/unit.gd` | `get_damage_value` scales hits from a character with a personal enemy health debuff |
| `singletons/text.gd` | `text` strikes through or annotates the description lines of the handled effects |

Every hook calls the original, so it works next to other mods that extend the same scripts.

## Translations

`mods-unpacked/Local-CoopDebuffControl/translations/coop_debuff_control.csv` is loaded at startup: first column is
the key, the header row names the locales (Brotato uses `en`, `de`, `zh`, `zh_TW`, `ja`, `ko`, `fr`, `ru`,
`pl`, `es`, `pt`, `tr`, `it`). Add a column to add a language.

## Compatibility

Tested with Brotato 1.2.0.6 and mod loader 6.3.0 (loads without errors, all hooks active). Not yet
play-tested in a full co-op run.

## License

MIT
