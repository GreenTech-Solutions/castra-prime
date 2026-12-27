> Players: the description, downloads and discussion are on the [mod portal page](https://mods.factorio.com/mod/castra-prime).

# Castra Prime

Source of the `castra-prime` mod for Factorio 2.1 and Space Age: the military planet Castra, whose enemy researches technologies and builds bases with them. It is a fork of [Castra](https://mods.factorio.com/mod/castra) by Bartz24. The graphics live in [castra-prime-assets](https://github.com/GreenTech-Solutions/castra-prime-assets).

## Layout

| Path | What |
| --- | --- |
| `data.lua`, `data-updates.lua`, `data-final-fixes.lua`, `prototypes/` | Planet, resources, enemy units and turrets, Forge, recipes, technologies. `prototypes/recipe-updates.lua` adds the Forge to military recipes, other machines keep them |
| `control.lua` | Enemy research, base building and expansion on Castra |
| `base-generator.lua`, `base-upgrades.lua`, `wall-geometry.lua` | Enemy base layout and how bases upgrade with enemy research |
| `castra-config.lua`, `castra-cache.lua` | Constants shared by the base generator and upgrades, and a saved list of what the enemy can build |
| `castra-storage.lua` | Storage tables, taking over a save of the original Castra, cleanup of dead references |
| `research-limits.lua` | Limits on repeatable and artillery range technologies for the enemy |
| `base-expansion.lua` | New bases from tanks and cities, their share and distance limits |
| `krastorio-buildings.lua` | Rebuild of Krastorio 2 buildings on Castra |
| `settings.lua` | Startup and map settings |
| `migrations/` | Save migrations, named by version |
| `locale/` | Translations |
| `tools/portal/` | Mod portal page (`description.md`) and the script that publishes it |

The enemy force is `enemy`. Code that removes or replaces entities on Castra filters by that force, since other mods keep their own hidden entities there (Krastorio 2 teleporter and tesla coil turrets).

## Settings

Startup settings need a restart.

| Setting | Type | Default | What it does |
| --- | --- | --- | --- |
| Enemy Research Rate Multiplier | Map | 1 | Multiplies enemy research speed, from 0.01 to 100. The enemy completes at most one technology per minute |
| Enemy limit for repeatable technologies | Map | 5 | How many levels of each repeatable technology the enemy can research. Artillery range has its own limit. 0 means no limit. Levels it already has stay |
| Enemy limit for artillery range | Map | 2 | How many levels of artillery range the enemy can research, counted over all range technologies. 0 means no limit. Levels it already has stay |
| New enemy bases on Castra | Map | Same as Enemy expansion | Whether enemies can build new bases during the game. The default follows the Enemy expansion map option. They never do in Peaceful or "No enemies" mode |
| Hide messages about enemy research | Map | On | Hides the chat messages about enemy research |
| Technologies the enemy can't research | Map | Empty | Internal technology names separated by commas. The enemy loses a listed technology it already has. Later technologies and standing buildings stay. Gun turrets, stone walls and what they require can't be blocked |
| Disable Enemy Artillery | Startup | Off | Blocks the enemy's artillery research and new artillery turrets. Existing turrets stay |
| Enemy bases will not build land mines. | Startup | Off | Blocks the enemy's land mine research and new mines. Existing mines stay |
| Disable Enemy Nuclear Ammo | Startup | Off | Enemy rocket and artillery turrets load conventional ammo instead. Loaded nuclear ammo stays |
| Reduce enemy base toughness by 50%. | Startup | Off | Halves the health, regeneration and physical, explosion and laser resistances of enemy data collectors |
| Castra Gates Late-Game Progression | Startup | On | Late-game research and recipes need Castra: railguns, railgun damage, refined flammables, follower robot count, cargo landing pad capacity (if a mod adds it), personal battery MK3, promethium science and research productivity. Off keeps their cost and requirements as in Space Age |
| Nauvis Nuclear Weapons | Startup | Off | Removes battlefield science from the atomic bomb research |
| Buffed Forge | Startup | Off | Crafting speed 3 (from 2), productivity +50% (from +25%), 2.5 MW (from 3.6 MW), no +10% quality bonus. The Forge can also craft cars, tanks and spidertrons |
| Buff Castra equipment | Startup | Off | Energy shield MK3: 450 HP, 18 HP/s and 300 kW (from 275 HP, 16 HP/s and 800 kW). Personal battery MK3: 300 MJ |
| Extend data packet spoilage time | Startup | Off | Battlefield data packets spoil in 5 minutes (from 1 minute) |
| Forge glow | Startup | On | Lights up the Forge while it crafts |

## Commands

| Command | Who | What it does |
| --- | --- | --- |
| `/castra-trim-turrets` | Admins, server console, RCON | Counts enemy turrets and combat roboports above the limit of 6 of one kind around a data collector. With `confirm`, removes them. Every data collector keeps the 6 closest of each kind |
| `/castra-remove-banned` | Admins, server console, RCON | Counts enemy artillery turrets and land mines on Castra if you have blocked them with a startup setting or in the technology list. With `confirm`, removes them |

## For other mods

A recipe with `castra_prime_ignore = true` (set it in `data.lua`, before Castra Prime runs its `data-updates.lua`) stays out of the Forge.

## Checks and releases

Checks and releases run through [factorio-mod-tools](https://github.com/GreenTech-Solutions/factorio-mod-tools) (`.github/workflows/release.yml`). Run `factorio-mod-check` locally before a pull request. Every pull request loads the mod in Factorio. A pull request with a release-triggering commit needs a `changes/<name>.<type>` fragment or the `no-notes` label (details in the factorio-mod-tools README). The release workflow writes the version and `changelog.txt`, so do not edit them by hand.

`tools/portal/details.sh` sets the portal page from `info.json` and `tools/portal/description.md`. Run it with `gh workflow run portal.yml`, or locally with `--dry-run` to print the fields.

## License

[GPLv3](./LICENSE), the license of the original Castra.

## Credits

- [Bartz24](https://github.com/Bartz24), the author of Castra, and LogicDolphin
- erronius ([pauldennis2](https://github.com/pauldennis2)), who started Castra Prime and maintained it up to 0.9.5
- LeifOlsson, who ported the mod to Factorio 2.1
- [Hurricane](https://mods.factorio.com/user/Hurricane046) for the atom forge and fusion reactor graphics
- [Gencris](https://mods.factorio.com/user/Gencris) for the higher resolution technology and item icons
- Google Material Design for the enemy research shortcut icon (Apache License 2.0)
- Fr-dae (French), rlcyyg1108 (Chinese), neuro1984 (Russian) and Schlumpf8 (German) for translations

English and Russian are maintained by me. The other translations were made by players and may be incomplete.
