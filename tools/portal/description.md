## What it is

Castra Prime adds a military planet where the enemy does its own research. As it unlocks better weapons, it adds stronger turrets to its bases, all the way up to railgun turrets and artillery. Fly there for battlefield science and the Forge, which gives military crafting productivity and quality bonuses by default.

You can reach Castra from Vulcanus or Gleba. This is a fork of [Castra](https://mods.factorio.com/mod/castra) by Bartz24, with settings for enemy research speed and defenses.

## Before you install

**Requires:** Factorio 2.1, [Space Age](https://mods.factorio.com/mod/space-age), [Castra Prime Assets](https://mods.factorio.com/mod/castra-prime-assets)

If you install through the game, Factorio also downloads Castra Prime Assets for the graphics.

Back up your save if you're adding the mod to a game in progress. By default, Castra Prime adds battlefield science to some Space Age research, including railguns, so you'll need the planet for technologies you could reach without it before.

## How it plays

To discover Castra, first research Military science pack and Space platform thruster. The enemy can start researching once Castra's surface exists in your save, even before you land.

Smelt millerite into nickel plates, mine gunpowder and tap hydrogen sulfide vents to unlock the Forge. You can still make military gear in your existing machines or by hand wherever you could before. As you set up radars and other buildings, they give off data pollution that enemy collectors absorb. With little data around, a collector drops far fewer items. Data pollution also speeds up enemy evolution and research.

Pick up battlefield data packets around active collectors and get them to your Forge before they spoil. On Castra, you combine the packets with tanks and uranium rounds to make battlefield science packs.

By default, you need that science for railguns and their damage upgrades, Refined flammables, Follower robot count, Personal battery MK3, promethium science and the atomic bomb. The packs open new gear too, such as the combat roboport, and repeatable productivity research for engines and ammo.

In Peaceful mode, collectors still drop items. They also spawn tanks once the enemy researches them, but the tanks don't attack first. With the "No enemies" map option, collectors drop no battlefield data packets, so you can't make the science. Later, you can take over a collector with a powered jammer radar of at least the same quality. Capture collectors instead of destroying them if you want a steady supply of packets. A jammed collector can produce packets for you. Without a powered jammer radar in range, it runs out of fuel and starts to lose health. When it breaks down, an enemy collector appears in its place.

The enemy also expands. Once evolution on Castra reaches 0.4, a base with a roboport can found another one nearby. Roaming tanks can start bases farther away. Together they add at most 30% to the bases the map created, and they keep at least 56 tiles away from your buildings, not counting captured data collectors. In Peaceful mode and with the "No enemies" map option the enemy doesn't start new bases. By default it also doesn't when Enemy expansion is turned off for the map.

## Settings

Turn off "Castra Gates Late-Game Progression" to keep the cost of Space Age research and recipes and make Castra optional. The atomic bomb has its own setting, "Nauvis Nuclear Weapons".

To make the enemy easier or harder, change "Enemy Research Rate Multiplier", which also works during a game. Two more map settings limit enemy research: 5 levels of each repeatable technology, and 2 levels of artillery range in total. "New enemy bases on Castra" turns new bases on or off for Castra alone and works during a game. You can keep artillery, land mines or nuclear ammo out of enemy bases, each with its own setting. "Technologies the enemy can't research" takes a list of technologies and works during a game. None of them removes what the enemy has already built or loaded. An admin can clear blocked artillery turrets and land mines with `/castra-remove-banned confirm`. "Reduce enemy base toughness by 50%." weakens enemy data collectors.

Messages about enemy research are hidden by default. Turn off "Hide messages about enemy research" in the map settings to see what the enemy completes.

"Buffed Forge" makes the Forge faster and more productive, but it loses its quality bonus. "Buff Castra equipment" strengthens the energy shield MK3 and personal battery MK3, and "Extend data packet spoilage time" gives you longer to use a packet.

Enemy bases used to pile up turrets and combat roboports without a limit. In an older save, an admin can run `/castra-trim-turrets` to see how many are above the limit and `/castra-trim-turrets confirm` to remove them.

The [README](https://github.com/GreenTech-Solutions/castra-prime#settings) lists every setting with its default and exact numbers.

## Coming from Castra?

Castra Prime takes over the data of the original Castra on Factorio 2.1.18 or newer. I tested the switch on a small Factorio 2.0 save with Castra 0.5.4 and no other mods: buildings, items and research carried over. Try the switch on a copy of your save: disable Castra, enable Castra Prime and load the copy on Factorio 2.1. The two mods can't be enabled together. Check that your production lines still run and that both sides' research carried over.

## Changes from Castra

New maps give you starter deposits of Castra's resources except uranium. You can research the Forge without Quality module 2, and tank expansion no longer leaves vanilla biter nests on the planet.

## Compatibility

Use [Castra Krastorio Compatibility+](https://mods.factorio.com/mod/castra-krastorio-compatibility-plus) with Krastorio 2 Spaced Out. Castra Prime includes built-in adjustments for Muluna, Cerys and modules-t4.

If a mod adds Cargo landing pad capacity research, by default it requires battlefield science. With Maraxsis and Landing Pad Research installed together, it also requires hydraulic science.

Igrys can load alongside Castra Prime.

Enemy bases use a fixed set of turrets, and the enemy's vehicle is its own tank. Turrets and vehicles from other mods don't appear there.

If you make mods, set `castra_prime_ignore = true` on a recipe in `data.lua` to keep it out of the Forge.

## Bugs and feedback

**GitHub:** [Source](https://github.com/GreenTech-Solutions/castra-prime) · [Issues](https://github.com/GreenTech-Solutions/castra-prime/issues)

Bug reports and feedback are also welcome in the Discussion tab.

## Credits

- [Bartz24](https://mods.factorio.com/user/Bartz24), the author of Castra, and LogicDolphin
- erronius, who started Castra Prime and maintained it through 0.9.5
- LeifOlsson, who ported the mod to Factorio 2.1
- [Hurricane](https://mods.factorio.com/user/Hurricane046) for the Forge, data collector and combat roboport graphics
- [Gencris](https://mods.factorio.com/user/Gencris) for technology and item icons
- Google Material Design for the enemy research shortcut icon (Apache License 2.0)
- Fr-dae (French), rlcyyg1108 (Chinese), neuro1984 (Russian) and Schlumpf8 (German) for translations

English and Russian are maintained by me. The other translations were made by players and may be incomplete.
