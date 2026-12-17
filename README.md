# GearMaster

**Gear sets and automatic gear swaps for Final Fantasy XI (Ashita v4) – no Lua required.**

By Holyfreaky · Version 2.0.4 · Free and open source (GPL-3.0)

GearMaster is for players who want the precision of LuAshitacast without writing code. Build your sets with clicks, tell GearMaster when to wear them, and it swaps your gear in the right order – precast before the action, midcast right after it.

## Guides

| Language | File |
|---|---|
| English | [GUIDE_EN.md](GUIDE_EN.md) |
| Deutsch | [GUIDE_DE.md](GUIDE_DE.md) |
| Español | [GUIDE_ES.md](GUIDE_ES.md) |
| Français | [GUIDE_FR.md](GUIDE_FR.md) |

## Features

- **Set Maker** with all 16 slots, item catalog from your inventory and wardrobes, "Import equipped", "Take off" slots, swap order, wrong-slot protection.
- **Automatic swaps** for Idle, TP, Resting, weaponskills, spells (precast & midcast), job abilities, ranged attacks (preshot & midshot) and items.
- **Precision mode** like LuAshitacast: gear → action → midcast in a guaranteed packet order.
- **Late midcast with interim set** – the cast time is measured automatically.
- **Pets**: idle/TP sets while a pet is out (also per pet), delay gear for all Blood Pacts or Ready moves, gear while the pet performs its move.
- **Situations**: a sentence builder with 35 conditions – HP/MP/TP, buffs, target, distance, weather (several elements), day, time, moon, pet, party, zone, level sync, your own modes – with live yes/no for every condition.
- **Buff sets**, **modes** for macros, **TP variants**, **slot locks**, **layered sets**, **lockstyle**.
- **Smart cast** `/gm cast Cure IV <t>` – steps down a tier if MP, recast or level sync do not allow it.
- HP/MP-safe swap order, encumbrance detection, automatic backups, debug log.

## Installation

1. Download the release ZIP and extract it.
2. Copy the `GearMaster` folder to `Ashita\addons\`.
3. In game: `/addon load gearmaster`, then `/gm`.

When updating, keep your `data` folder – it holds your sets and rules.

## Commands (short)

`/gm` · `/gm help` · `/gm status` · `/gm auto on|off` · `/gm set <set> [seconds]` · `/gm mode <name> [value]` · `/gm tp next` · `/gm lock <slot>` · `/gm lockstyle <set>` · `/gm cast <spell> <target>` · `/gm check` · `/gm log on|off`

The full list with explanations is in the guides.

## Compatibility

Mainly tested on a private server with Ashita v4. Retail and other servers may behave differently. Do not run GearMaster and LuAshitacast at the same time.

## Notes for server staff

GearMaster only changes equipment. It never starts an action by itself:
- **Precision mode** holds back the player's *own* action packet for a moment, sends the equipment packets, then sends the same, unchanged action packet. No action is added, repeated or changed. It can be switched off with `/gm precision off` (classic timing).
- **Smart cast** (`/gm cast`) runs only when the player presses it: one command gives at most one spell, a lower tier of the spell the player named.
- **Memory reads**: the Vana'diel clock and the weather are read from the client's memory (read-only, signatures from LuAshitacast). Nothing is written to game memory.
- **Packet volume**: equipment packets (0x50/0x51) are capped at 80 per second; a full set is one packet or up to 16. GearMaster only sends packets for items the player actually has in inventory or wardrobes.
- **Files and network**: GearMaster only reads and writes files in its own `data` folder and never connects to the internet. Profile files are size- and structure-checked before they are used.

## License and credits

- GNU GPL-3.0 – see [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt).
- Augment decoding adapted from [Packer](https://github.com/ThornyFFXI/Packer) by ThornyFFXI (GPL-3.0).
- Timing behaviour follows [LuAshitacast](https://github.com/ThornyFFXI/LuAshitacast) by ThornyFFXI (MIT).
- Developed by Holyfreaky with AI assistance (ChatGPT up to 1.5, Claude by Anthropic from 1.6).

GearMaster is an unofficial community addon, not affiliated with or endorsed by Square Enix or the Ashita team. Third-party tools are not officially permitted by the FFXI terms of service – use at your own risk.
