# GearMaster – Complete Guide (English)

**Version 2.0.4 · Ashita v4 · Final Fantasy XI**
By Holyfreaky · Free and open source (GPL-3.0)

GearMaster builds your gear sets and swaps them automatically: idle, TP, weaponskills, spells, abilities, pets, buffs, weather, HP and much more. Everything is done with clicks in an in-game window. You never have to write a single line of Lua.

GearMaster swaps gear as precisely as LuAshitacast: the gear goes to the server **before** the action, the midcast gear **right after** it, in a guaranteed order.

---

## Contents

1. [Requirements](#1-requirements)
2. [Installing, updating, removing](#2-installing-updating-removing)
3. [Quick start in 10 minutes](#3-quick-start-in-10-minutes)
4. [The main window](#4-the-main-window)
5. [Set Maker – building sets](#5-set-maker--building-sets)
6. [Equipment – your items](#6-equipment--your-items)
7. [Saved Sets – managing sets](#7-saved-sets--managing-sets)
8. [Actions – automatic gear swaps](#8-actions--automatic-gear-swaps)
   - [8.1 Overview](#81-overview)
   - [8.2 Idle & TP](#82-idle--tp)
   - [8.3 Weaponskills](#83-weaponskills)
   - [8.4 Spells & Abilities](#84-spells--abilities)
   - [8.5 Pet Actions](#85-pet-actions)
   - [8.6 Ranged & Items](#86-ranged--items)
   - [8.7 Buff Sets](#87-buff-sets)
   - [8.8 Situations](#88-situations)
   - [8.9 Modes](#89-modes)
   - [8.10 Layers & Locks](#810-layers--locks)
   - [8.11 All my rules](#811-all-my-rules)
   - [8.12 Advanced](#812-advanced)
9. [How GearMaster decides what you wear](#9-how-gearmaster-decides-what-you-wear)
10. [Precision mode explained](#10-precision-mode-explained)
11. [All chat commands and macros](#11-all-chat-commands-and-macros)
12. [Settings and status overlay](#12-settings-and-status-overlay)
13. [Backups](#13-backups)
14. [Augments](#14-augments)
15. [Troubleshooting and FAQ](#15-troubleshooting-and-faq)
16. [Coming from LuAshitacast](#16-coming-from-luashitacast)
17. [Limits, legal notes, credits](#17-limits-legal-notes-credits)

---

## 1. Requirements

- Final Fantasy XI with **Ashita v4**.
- Nothing else. GearMaster has no extra libraries to install.
- GearMaster was mainly tested on a private server. Retail and other servers may behave differently in places (see [chapter 17](#17-limits-legal-notes-credits)).

## 2. Installing, updating, removing

### Installing
1. Download the release ZIP.
2. Extract it. You get a folder called `GearMaster`.
3. Copy this folder into your Ashita folder under `addons`, so that the file is here:
   `Ashita\addons\GearMaster\GearMaster.lua`
4. In the game type `/addon load gearmaster`.
5. Type `/gm` to open the window.

To load GearMaster automatically, add `/addon load gearmaster` to your Ashita start script (for example `scripts\default.txt`).

### Updating
1. Type `/addon unload gearmaster` in the game.
2. Replace the old `GearMaster` folder with the new one, **but keep your `data` folder**. It holds all your sets and rules.
3. Type `/addon load gearmaster`. `/gm status` shows the version.

Saved data from all older versions keeps working. Newer data that an older version does not understand is simply ignored by it.

### Where your data is stored
`Ashita\addons\GearMaster\data\<character name>\`

| File | Content |
|---|---|
| `sets.json` | all sets, rules, defaults, situations, modes |
| `sets.json.bak1` … `bak5` | automatic backups of the last five saves |
| `overlay.json` | overlay and timing options |
| `debug.log` | only when you switch on the debug log |

Every character has its own folder. Copy the whole `data` folder now and then to a safe place.

### Removing
`/addon unload gearmaster`, then delete the `GearMaster` folder. Keep the `data` folder if you might come back.

## 3. Quick start in 10 minutes

1. **Open the window:** `/gm`.
2. **Load your items:** tab **EQUIPMENT**, click **RESCAN**. GearMaster now knows everything in your inventory and wardrobes.
3. **Build an idle set:**
   - Tab **SETMAKER**, click **+ CREATE SET**, give it a name, e.g. `Idle`.
   - Click a slot (e.g. Body), pick an item from the catalog on the right, click **Equip selected**.
   - Fill all slots you want, then save.
   - Tip: wear the gear in the game first and click **IMPORT EQUIPPED** – this copies everything you are wearing into a new set.
4. **Build a TP set** the same way, e.g. `TP`.
5. **Assign them:** tab **ACTIONS** → **Idle & TP** in the left side bar. Choose `Idle` for Idle and `TP` for Engaged (TP).
6. **Switch on Auto Equip:** **ACTIONS → Overview** → **AUTO EQUIP: ON** (or type `/gm auto on`).
7. Draw your weapon: your TP set goes on. Put it away: your idle set comes back.
8. **First weaponskill:** build a set `Savage Blade`, then **ACTIONS → Weaponskills**, pick the weaponskill and the set, save.
9. **First spell:** build a `FastCast` set and a `Cure` set. **ACTIONS → Spells & Abilities**, pick the spell `Cure IV`, choose `FastCast` as Precast and `Cure` as Midcast, click **SAVE PRECAST + MIDCAST**.

That is all you need for daily use. Everything below makes GearMaster smarter.

## 4. The main window

`/gm` opens and closes the window. At the top are six tabs:

| Tab | What you do there |
|---|---|
| **SETMAKER** | build and change sets slot by slot |
| **EQUIPMENT** | see all your items, search, read augments |
| **ACTIONS** | all automatic rules (the heart of GearMaster) |
| **SAVED SETS** | all your sets, sorted by job; edit, check, fix |
| **SETTINGS** | overlay, icons, display options |
| **BACKUPS** | restore or create backups |

The header shows your current job. Rules and sets can belong to one job or to **Any** (all jobs).

The window size is yours to choose; GearMaster remembers it. The bottom line shows short status messages (e.g. "Set saved").

## 5. Set Maker – building sets

The Set Maker shows the 16 equipment slots: Main, Sub, Range, Ammo, Head, Neck, Ear1, Ear2, Body, Hands, Ring1, Ring2, Back, Waist, Legs, Feet.

### Toolbar
- **+ CREATE SET** – a new, empty set.
- **DUPLICATE SET** – a copy of the current set, e.g. to make an Accuracy version of your TP set.
- **IMPORT EQUIPPED** – a new set with exactly what you are wearing right now. The fastest way to build sets.

### Filling a slot
1. Click a slot.
2. On the right is the **equipment catalog** with everything you own. With the slot filter on, it only shows items that fit this slot. Use the search field to find items by name.
3. Select an item and click **Equip selected**.

GearMaster checks the game data: an item that cannot be worn in the chosen slot is refused with a message that tells you the right slot (for example, a neck item cannot go into Hands).

### Take off
**Take off** marks a slot as "must be empty". When the set is worn, GearMaster removes the item in that slot. Useful for example for a "naked" weapon slot or to remove a ring that blocks something.

A slot that is simply left empty is different: it means "don't touch" – whatever you wear there stays on.

### Swap order (Early / Normal / Late)
Per slot you can choose when the item is swapped:
- **EARLY** – before the others (e.g. weapons that must change first).
- **NORMAL** – the default.
- **LATE** – after the others.

Normally you do not need this: GearMaster automatically puts weapons first and swaps gear that adds HP/MP before gear that removes it, so you do not lose HP or MP while swapping (see [8.12](#812-advanced)).

### Saving
In the Set Maker every change (**Equip selected**, **Clear slot**, **Take off**, job, category) is saved immediately – there is nothing left unsaved. If you have typed a name for a new set, the job and category you pick are for that new set only; the loaded set stays as it is. In the Saved Sets editor (chapter 7) you edit a draft instead: if you try to leave with unsaved changes, GearMaster asks whether to save, discard or keep editing.

The **[-] Hide / [+] Show equipment catalog** button hides the catalog for a larger view of your set.

## 6. Equipment – your items

- **RESCAN** reads your inventory and all wardrobes again. GearMaster reads everything by itself after login and keeps track of inventory changes; click RESCAN if an item is missing in the list.
- Search by name, filter, and click an item to see its details: location (inventory or wardrobe), level, jobs and **augments** (see [chapter 14](#14-augments)).
- Item icons come directly from your game.

GearMaster finds items in your inventory and in all wardrobes. Items in your Mog Safe, Storage or Locker cannot be equipped; GearMaster reports them as missing.

## 7. Saved Sets – managing sets

All sets are grouped by job (and **Any** for shared sets).

- Click a set to see its 16 slots.
- **EDIT SET** opens the set editor: click a slot, search the item list, replace or **TAKE OFF**, choose the swap order, then **SAVE CHANGES**.
- **ITEM SEARCH / REPLACE** helps you find an item in all sets.
- **Delete** asks for confirmation. A set that is still used (as a base of another set, by a rule, a default or a situation) cannot be deleted – GearMaster lists where it is used so you can change those first.

### Wrong slot warning
If an item is saved in a slot where it cannot be worn, that slot has a **red frame**, a line under the slot grid says **WRONG SLOT: … belongs to …**, and the tooltip names the correct slot. GearMaster never sends such an item to the server. You also cannot save a set with a wrong slot – change or clear the slot first.

You can check all sets at once with `/gm check` or under **ACTIONS → Advanced → SET CHECK**. After loading, GearMaster warns once in the chat if anything is wrong.

## 8. Actions – automatic gear swaps

Here you tell GearMaster **when** to wear **which** set. On the left is a side bar with all pages:

| Group | Pages |
|---|---|
| EVERY DAY | Overview, Idle & TP, Weaponskills, Spells & Abilities, Pet Actions, Ranged & Items |
| SPECIAL CASES | Buff Sets, Situations, Modes, Layers & Locks |
| TOOLS | All my rules, Advanced |

One click on a page opens it. The current page is marked with `>`.

### 8.1 Overview

- **AUTO EQUIP: ON/OFF** – master switch for all automatic swaps.
- **PRECISION: ON/OFF** – the packet order like LuAshitacast (recommended: ON, see [chapter 10](#10-precision-mode-explained)).
- **RIGHT NOW**
  - *State*: Idle, Engaged or Resting.
  - *Wearing*: the set GearMaster wants you to wear now.
  - *Because*: why – for example "Normal Idle set", "Situation …", "Buff …", "Pet out (Carbuncle)", "Pet move Predator Claws".
  - *Gear*: whether the server confirmed all slots.
  - *Last action*: what you did last and what GearMaster equipped.
- **Cards** – one per area with a short summary. A click opens the page.
- **NEEDS ATTENTION** – everything you should fix: items in a wrong slot (with **Open set**, which opens the set directly in Saved Sets), gear problems, Auto Equip off.

### 8.2 Idle & TP

- **Idle** – worn when you stand around.
- **Engaged (TP)** – worn when your weapon is drawn.
- **Resting** – worn while healing (`/heal`). Only used if you choose one.

**TP variants:** register several TP sets (e.g. `TP Normal`, `TP Accuracy`, `TP Hybrid`) and switch between them with one macro: `/gm tp next`. **Use** activates one, **Remove** removes it from the list. `/gm tp list` shows all, `/gm tp <set name>` picks one directly.

**ADVANCED / Commands & aftercast** (collapsed): a list of commands, the last aftercast information, **Equip current default now** and **Reset pending action** for emergencies.

### 8.3 Weaponskills

1. Choose the weaponskill (or "All weaponskills").
2. Choose the set and the job (your job or Any).
3. Save.

A rule with a specific name always wins over "all". Several rules for different weaponskills are normal: one for Savage Blade, one for Requiescat, one for everything else.

### 8.4 Spells & Abilities

Choose the type: **Spell**, **Job Ability** or **Pet Ability**.

#### Spells: Precast and Midcast
- **Precast** is worn while the spell is being started: Fast Cast, Quick Magic.
- **Midcast** is worn while the spell is cast and its effect is calculated: potency, magic attack, accuracy, healing power, enhancing duration …

1. **Rule scope**: a **specific spell** (e.g. `Cure IV`) or a **spell group** (a magic skill: Healing, Enhancing, Enfeebling, Elemental, Dark, Divine, Blue Magic, Summoning, Ninjutsu, Singing, Geomancy).
2. Choose the **Precast set** and the **Midcast set**. Leave a phase at *None* to clear it.
3. Click **SAVE PRECAST + MIDCAST**.

A rule for a specific spell wins over a group rule. Example: group *Healing Magic* → `Cure Potency`, but `Cursna` → `Cursna Set`.

**Fast Cast automatically:** if you have a set named `FastCast` (or `Fast Cast`, `Fast_Cast`), GearMaster uses it as Precast for every spell without its own Precast rule. `/gm fastcast rules` limits this to spells with rules; `/gm fastcast all` turns it back on.

#### Late midcast with interim set
Under the Midcast set you find **Swap Midcast just before the spell finishes**. Then:
- During the cast you wear the Precast set – or an **Interim set** you choose (for example damage taken −, spell interruption rate −).
- Shortly before the spell finishes, the Midcast set goes on.

GearMaster **measures** the real cast time of every spell itself (start → finish, the shortest of the last five casts). Fast Cast, buffs and your connection are therefore already included. The **first** cast of a spell after loading uses the normal timing while it measures; from the second cast on the swap is late. How many seconds before the end is set under **Advanced** (default 0.8 s). In the debug log, `CAST TIME … (midcast on)` confirms that it worked.

Fast Cast still counts fully: the Precast set goes to the server **before** the spell, the Interim set right after it.

#### Job Abilities and Pet Abilities
**Rule scope**: a **specific action** or **All actions of this type**. Choose set and job, click **SAVE RULE**.

For Blood Pacts and Ready moves there is a simpler way on the **Pet Actions** page.

### 8.5 Pet Actions

For SMN, BST, PUP, GEO, DRG – everything about pets on one page.

**Status line** at the top: which pet is out, which move it is doing right now (and the set worn for it), and the last move seen.

#### While a pet is out
- **Idle (any pet)** – your idle set while any pet is out (e.g. perpetuation gear).
- **Engaged (any pet)** – your TP set while a pet is out.
- **Idle with <pet>** – appears when a pet is out: its own idle set (e.g. one for Carbuncle). All per-pet sets are listed below, **x** removes one.
- *(normal set)* switches the item off again.

When the pet is released or dies, your normal sets come back within about 0.3 seconds.

#### Box 1 – When you use the command
Delay gear for your own command:
- SMN: **All Blood Pacts: Rage** and **All Blood Pacts: Ward**.
- BST: **All Ready moves**.

Pick a set – done. GearMaster recognises the group from the game data of the ability (like LuAshitacast), so you do not have to add every Blood Pact. Release, Assault, Retreat and similar commands do **not** get the delay set. A specific rule under Spells & Abilities (e.g. Elemental Siphon) still wins.

#### Box 2 – While the pet performs the move
Gear that improves the pet's move: Blood Pact damage, magic Blood Pacts, Ready damage, automaton or luopan gear.
1. **All moves** or **One move**.
2. For one move: type the name, or click **Last** to take the last move your pet used.
3. Choose the set and the job, click **+ ADD RULE**.

GearMaster sees in the game data when your pet **starts** the move and wears the set until the pet is done (or at most 4 seconds for abilities, cast time + 1 second for pet spells).

#### Rule table
On the right all pet rules: *When* (your command / pet performs), *Move*, *Set*, *Job*. The rule in use right now is green with `>`. **Edit** loads a rule into box 2: **SAVE CHANGES**, **REMOVE** or **CANCEL**.

A typical SMN setup:
| What | Set |
|---|---|
| Idle (any pet) | Perpetuation |
| Idle with Carbuncle | Perpetuation + Carbuncle gear |
| All Blood Pacts: Rage | BP Delay |
| All Blood Pacts: Ward | BP Delay |
| Pet performs: all moves | BP Physical |
| Pet performs: Flaming Crush | BP Hybrid |

### 8.6 Ranged & Items

**Ranged attack**
- **Preshot** – worn when you start shooting: Snapshot, Rapid Shot.
- **Midshot** – worn while the shot flies: ranged accuracy, ranged attack, damage.

Choose both and click **SAVE RANGED SETS**.

**Items**
Gear that is worn while you use an item – e.g. a Holy Water set, or gear that improves potions. Type the item name, or tick **All items** for a rule that covers every item. **ADD ITEM RULE**, **Remove**. **EDIT RULE** in *All my rules* fills this form with the chosen rule.

### 8.7 Buff Sets

A set that is worn as long as a buff (or debuff) is on you – for example **Doom** → your Doom set, **Sleep** → a set that wakes you, **Sublimation** → a refresh piece.

1. Search the buff by name (the numeric ID is filled in automatically; you can also type the ID).
2. Choose the set and the job (or shared for all jobs).
3. **Add buff rule**.

Buff sets apply between actions; precast and midcast still happen normally.

### 8.8 Situations

Situations are the most powerful part of GearMaster: "When **this** happens and **that** is true, wear **this** set." This replaces everything that LuAshitacast users write as `if … then` in Lua.

#### The list (left)
Every situation is shown as a sentence, for example:
> When I am Idle
> and HP% < 50
> wear PDT

- **ACTIVE NOW** (green) – this situation is the one being worn right now.
- **conditions met** – its conditions are true, but another situation wins or the state (Idle/Engaged …) does not fit.
- **waiting** – the conditions are not met right now.
- **OFF** – switched off with the check box.
- The importance (Low/Normal/High) is shown next to it.
- **Edit** loads the situation into the builder on the right.
- **+ NEW** starts a new one.

#### The builder (right) – three steps

**1 WHEN** – choose what starts the check:
| Button | Meaning |
|---|---|
| Idle / Engaged / Resting | your state |
| Any state | always |
| Weaponskill | when you use a weaponskill |
| Ability | when you use a job ability |
| Spell start | spell precast |
| Spell midcast | spell midcast |
| More… → Pet Ability, Pet Action, Ranged Preshot, Ranged Midshot, Item | |

For actions you can type a name under **Which one** (empty = all). For spells you can also type a group, e.g. `Elemental Magic`. For *Pet Action* it is the name of the move your pet uses.

**2 AND ALSO** – add only the conditions you need. Each group has its own **+** menu:

| Group | Conditions |
|---|---|
| **+ Me** | My HP % below/above · My MP % below/above · My TP below/above · MP % after this spell below · My level below (level sync) · My subjob is · Buff active · Buff missing · Buff stacks (name + at least) · Main weapon contains |
| **+ Target** | Target HP % below/above · Distance below/above · Target name contains · Action is used on (Self / Ally / Enemy) |
| **+ Weather & Day** | Weather is (one button per element, several at once, "double only") · Day is · Spell element matches (weather or day – for Obis and similar) |
| **+ Time & Moon** | Time of day (day / night) · Vana'diel hours from–to · Moon phase · Moon % below/above |
| **+ Pet** | Pet is (active / none) · Pet HP % below/above · Pet TP above |
| **+ Party & Zone** | Party members below/above · Zone name contains |
| **+ Mode** | Mode is (your own switches, see [8.9](#89-modes)) |

Every condition line shows immediately **now … yes/no** – so you see at once whether it is true right now. **X** removes it.

With two or more conditions you choose **all of them** (AND) or **any one** (OR).

Notes:
- *Hours* use the Vana'diel clock; "from 20 to 4" goes over midnight.
- *Action is used on* and *MP % after this spell* only work with action triggers (spells, abilities, items).
- *Weather is*: e.g. Fire + Ice + Thunder for your nuke set; **None** = no weather; **double only** = only double weather.

**3 THEN WEAR** – choose the set and the importance **Low / Normal / High**. When several situations match, the more important one wins; with equal importance, the one with more conditions wins. Old situations with a custom priority number keep it (shown as "custom").

For *Spell midcast* you also get **Swap Midcast just before the spell finishes** with an interim set (see [8.4](#84-spells--abilities)).

At the bottom the whole sentence is shown again with **Conditions right now: yes/no**. **SAVE SITUATION** / **SAVE CHANGES**, **Cancel**, **Delete** (asks "Really delete?"). Every condition you added needs a value – an empty one is refused (remove it with **X**). If you change job while editing, the draft is dropped so it can never overwrite a situation of the other job.

#### Examples
| Goal | WHEN | AND ALSO | THEN WEAR |
|---|---|---|---|
| Damage-taken set at low HP | Idle | My HP % below 50 | PDT · High |
| Obi for nukes in matching weather or day | Spell midcast, `Elemental Magic` | Spell element matches: Weather or day | Nuke + Obi |
| Movement speed in town | Idle | Zone name contains `Jeuno` | Town |
| Accuracy TP when a mode is on | Engaged | Mode is `Accuracy=High` | TP Acc |
| Refresh at night only | Idle | Time of day: Night · My MP % below 80 | Refresh |
| Cure potency on others, cure-received on yourself | Spell midcast, `Cure IV` | Action is used on: Self | Cure Self |
| Sync gear | Engaged | My level below 76 | TP Sync |

### 8.9 Modes

A mode is your own switch, for example *Accuracy* with the values *Normal, Mid, High*, or *Weapon* with *Sword, Club*. You use it in Situations as the condition **Mode is**.

- **NEW MODE**: name (letters, digits, - and _, no spaces) and values separated by commas, e.g. `Normal, Mid, High`. **ADD MODE**.
- Click a value to switch.
- Macros: `/gm mode Accuracy` (next value) or `/gm mode Accuracy High` (a fixed value).
- Modes start at their first value after a reload or a job change.
- Up to 20 modes per job, 2–12 values each.

### 8.10 Layers & Locks

**Slot locks** – a locked slot keeps its current item; automatic swaps skip it until you unlock it. Click a slot button to lock or unlock, **UNLOCK ALL** frees everything. Commands: `/gm lock <slot>`, `/gm unlock <slot|all>`, `/gm locks`. Slot names: main, sub, range, ammo, head, neck, ear1, ear2, body, hands, ring1, ring2, back, waist, legs, feet, and the groups ears, rings, weapons, armor, all.

Typical use: lock your ring slot while you use a teleport ring or an experience ring.

**Encumbrance** – slots that the game seals right now (e.g. by an encumbrance effect) are shown in red. GearMaster skips them automatically until the seal is gone.

**Layered sets** – give a set a **base**. The set then only needs the slots it changes. Example: base `TP`, layer `TP Acc` only changes neck, rings and feet. When you change something in `TP`, `TP Acc` follows automatically. The base can also *follow your active default* (whatever is worn as Idle/TP right now). **RESULT WHEN EQUIPPED** shows the final 16 slots. GearMaster prevents loops (a set cannot be its own base).

### 8.11 All my rules

All rules of your job and the shared rules in one list, as tiles. Click a tile for details, **EDIT RULE** opens it on its page (with **< BACK TO ALL MY RULES**), **DELETE** asks for confirmation.

### 8.12 Advanced

- **Precision mode** (recommended ON) – see [chapter 10](#10-precision-mode-explained).
- **Late midcast: seconds before the end** – 0.3 to 2.5 s, default 0.8 s. Higher = safer with lag.
- **HP/MP-safe swap order** (recommended ON) – weapons first, then gear that adds HP/MP before gear that removes it.
- **Set packet (0x51)** – how many slots are sent in one packet. The default is right for almost everyone. Command: `/gm batch on|off|all`.
- **SET CHECK** – lists every item saved in a slot where it cannot be worn.
- **TP variants**, **diagnostics** (last action, spell, buff scan) – information for troubleshooting.

## 9. How GearMaster decides what you wear

Between actions (from highest to lowest):
1. A **set hold** (`/gm set <set> <seconds>`) – rules pause.
2. Your **pet's move** (Pet Actions, box 2).
3. **Situations** whose conditions match (High > Normal > Low; more conditions win ties).
4. **Resting** set while healing.
5. **Buff sets**.
6. **Pet out** sets (Idle/Engaged with pet).
7. Your normal **Idle** / **TP** set (or the active TP variant).

During an action:
1. Situations with an action trigger (e.g. *Spell midcast* + conditions).
2. A rule for the specific name (e.g. `Cure IV`).
3. Groups (Blood Pact: Rage/Ward, Ready; spell groups like Healing Magic).
4. "All actions of this type".
5. For spells without a Precast rule: the `FastCast` set.

On top of everything: **locked slots** and **sealed slots** are never touched, and **layers** are resolved to their final 16 slots.

After the action (when the server reports it finished or interrupted) GearMaster returns to the set from the first list.

## 10. Precision mode explained

Without special care, an addon swaps gear when it *sees* that you use an action. That is often too late – the server already calculated Fast Cast or the weaponskill with your old gear.

With **precision mode ON**, GearMaster does it like LuAshitacast:
1. It holds back your action packet for a moment.
2. It sends the precast gear.
3. It sends your action.
4. It sends the midcast gear (or the interim set for late midcast).

The server receives everything in exactly this order. Fast Cast counts fully, spells start 0.3–0.4 s earlier than with the classic method, and instant spells already have their midcast gear on.

GearMaster never "half-blocks" a packet: it decides first, then blocks, so no spell gets lost. If the same packet arrives twice within 1.5 seconds (e.g. you spam a macro), the duplicate is ignored.

`/gm precision on|off` switches it. With OFF you get the classic timing of version 1.5.

## 11. All chat commands and macros

All commands start with `/gm`. They work in macros.

| Command | What it does |
|---|---|
| `/gm` | open / close the window |
| `/gm help` | short command list in the chat |
| `/gm status` | version, job, state, active set, Auto Equip, precision |
| `/gm auto on` · `off` · (empty = toggle) | Auto Equip |
| `/gm precision on` · `off` | precision mode |
| `/gm set <set>` | wear a set now |
| `/gm set <set> <seconds>` | wear a set and hold it (rules pause), e.g. `/gm set Movement 30`. A set whose name ends in a number (e.g. `Alpha 2`) is found by its full name first. `/gm set <set>` during a hold swaps the held set for the rest of the time. |
| `/gm set off` | end the hold |
| `/gm equip <slot> <item>` | wear one item now; item `remove` empties the slot |
| `/gm naked` | take everything off (Auto Equip turns off) |
| `/gm lockstyle <set>` · `off` | lockstyle from a saved set (Main to Feet) |
| `/gm tp next` · `list` · `<set>` | TP variants |
| `/gm mode` | list your modes |
| `/gm mode <name>` | next value |
| `/gm mode <name> <value>` | set a value |
| `/gm lock <slot>` · `/gm unlock <slot\|all>` · `/gm locks` | slot locks |
| `/gm cast <spell> <target>` | smart cast, see below |
| `/gm prepare <spell>` | put on the precast set of a spell in advance |
| `/gm cancel` | cancel a waiting precast hold |
| `/gm fastcast rules` · `all` | automatic FastCast set only for spells with rules, or for all |
| `/gm check` | find items saved in a slot where they cannot be worn |
| `/gm env` | everything GearMaster sees right now (weather, day, HP, target …) |
| `/gm overlay` | status overlay on/off |
| `/gm log on` · `off` · `clear` | debug log (`data\<character>\debug.log`) |
| `/gm batch on` · `off` · `all` | set packet behaviour (experts) |

### Smart cast: `/gm cast`
Write this in your macro instead of `/ma "Cure IV" <t>`:

```
/gm cast Cure IV <t>
```

GearMaster goes down from the tier you name and casts the first one that is:
1. learned,
2. allowed at your **current** level (main or sub job – also under **level sync**),
3. ready (no recast),
4. affordable with your MP.

Example: Cure IV → Cure III → Cure II → Cure. The chat tells you why a tier was skipped, e.g. `Cure III instead (Cure IV: needs 88 MP)` or `Thunder III instead (Thunder IV: needs level 74 (you are 70))`. If nothing is possible, nothing is sent and you see `Nothing to cast …`.

- Works with all spells that have tiers (Cure, Curaga, Fire, Stone, Protect, Dia, Raise …).
- Quotes do not matter: `/gm cast "Cure IV" <me>` also works.
- Targets: `<t>`, `<me>`, `<st>`, `<stpc>`, `<stnpc>`, `<stal>`, `<stpt>`, `<bt>`, `<lastst>`, `<ht>`, `<ft>`, `<scan>`, `<p0>`–`<p5>`, `<a10>`–`<a25>`. Without a target `<t>` is used. Player names as targets are deliberately not allowed.
- Under Manafont or Manawell MP is not checked.
- Job point spells (e.g. Thunder VI) only at level 99.
- GearMaster uses the MP cost from the game data. If gear or buffs lower your costs (Light Arts, Conserve MP …), it may step down one tier too early.
- After that your normal precast/midcast rules apply as usual.

### Macro examples
```
/gm mode Accuracy
/gm set Movement 30
/gm tp next
/gm lock rings
/gm lockstyle Glamour
/gm cast Curaga III <stpc>
```

## 12. Settings and status overlay

**Overlay** – a small text display (job, state, active set). It is click-through during play.
- *Show overlay* on/off (also `/gm overlay`).
- Colour presets or your own RGB colour, text size **Larger / Smaller**.
- Position with **Left / Right / Up / Down** or move mode: drag the box, then *Finish moving overlay*.
- **Reset overlay defaults**.

**Equipment icons** – *Slot symbols* (drawn symbols) or *FFXI item icons* (the real icons from your game).

Overlay settings are saved separately from your sets (`overlay.json`).

## 13. Backups

- Every successful save keeps up to **five** previous versions automatically.
- **BACKUPS** lists them (newest first) with the number of sets in each. **Restore** → **Confirm restore** replaces your sets, rules, buff rules and defaults with that version.
- Before a restore, GearMaster keeps an emergency copy: `data\<character>\sets.json.pre-restore`.
- **Create backup now** makes a backup by hand – do this before big changes.
- **Import legacy sets into THIS character** – takes over sets from old GearMaster versions that stored data without a character folder.
- Keep your own copy of the `data` folder too.

Damaged files are never loaded: GearMaster checks every file before it uses it and sets broken files aside.

## 14. Augments

GearMaster shows the augments of your items (e.g. "STR+10 Attack+15") in the equipment details. It uses augment definitions adapted from Packer and needs no extra installation. Unknown or server-specific augments may show as unidentified – their effect is then not assumed.

## 15. Troubleshooting and FAQ

**Nothing swaps automatically.**
Check **ACTIONS → Overview**: Auto Equip must be ON. *Because* shows what GearMaster wants. Under NEEDS ATTENTION you see problems. `/gm status` helps too.

**A slot is not swapped.**
- Is it locked (`/gm locks`)? Is it sealed by the game (shown under Layers & Locks)?
- Is the item in the Mog Safe or Storage? Only inventory and wardrobes work. Click RESCAN.
- Is the item saved in the wrong slot? `/gm check`.
- Is your level high enough for the item (level sync)?

**"PARTIAL" or "waiting for server" in the log.**
"waiting for server" means the swap was sent and the confirmation from the server has not arrived yet (normal for a fraction of a second). PARTIAL lists the slots that did not arrive – usually wrong slot, missing item or a locked slot.

**My midcast set seems to be too late / too early.**
With precision ON, midcast is sent right after the action. For "late midcast" check the debug log: `CAST TIME … (midcast on)` is good; `NOT on yet` → raise the seconds under Advanced.

**A spell did not go off.**
That should not happen with 2.0. If it does: `/gm log on`, repeat, and send the `debug.log`.

**I want to see what GearMaster is doing.**
`/gm log on` writes every step with milliseconds into `data\<character>\debug.log`. `/gm log clear` empties it, `/gm log off` stops it. `/gm env` shows weather, day, moon, HP/MP/TP, target, buffs.

**Do I need LuAshitacast as well?**
No. Do not run both at the same time – they would fight over your gear.

**Does GearMaster send anything to the internet?**
No. It only reads and writes files in its own folder and talks to the game through Ashita.

**Can I share my sets?**
The file `data\<character>\sets.json` contains everything. Another player needs the same items, of course.

## 16. Coming from LuAshitacast

| LuAshitacast | GearMaster |
|---|---|
| `sets.Idle`, `sets.TP` | sets in Set Maker, assigned in Idle & TP |
| `HandleDefault` | Idle & TP + Situations with Idle/Engaged/Resting |
| `HandlePrecast` / `HandleMidcast` | Spells & Abilities (Precast/Midcast) |
| `HandleWeaponskill`, `HandleAbility`, `HandleItem` | Weaponskills, Spells & Abilities, Ranged & Items |
| `HandlePreshot` / `HandleMidshot` | Ranged & Items |
| `if gData.GetPlayer().HPP < 50` | Situation with "My HP % below 50" |
| `gData.GetEnvironment().Weather` | Situation "Weather is" / "Spell element matches" |
| `gFunc.EquipSet` with priority | swap order Early/Normal/Late + HP/MP-safe order |
| `gFunc.SetMidDelay` + `InterimEquipSet` | "Swap Midcast just before the spell finishes" + Interim set (measured automatically) |
| `gData.GetPetAction()` | Pet Actions |
| `action.Type == 'Blood Pact: Rage'` | Pet Actions → box 1 |
| variables toggled by `/lac fwd` | Modes + `/gm mode` |
| `gFunc.LockSet`, `/lac disable` | `/gm set <set> <seconds>`, slot locks |
| `/lac addset` | IMPORT EQUIPPED |
| `gFunc.ChangeActionId` (lower tier) | `/gm cast` |

## 17. Limits, legal notes, credits

- GearMaster was mainly tested on a private server with Ashita v4. Retail and other servers may differ (packets, resources).
- The automatic swaps depend on your rules, your items and the game state; GearMaster cannot equip items you do not carry.
- Third-party tools are not officially permitted by the Final Fantasy XI terms of service. You use Ashita and its addons at your own risk.
- GearMaster is an unofficial community addon. It is not affiliated with or endorsed by Square Enix or the Ashita team.

**Credits**
- Author: **Holyfreaky** – idea, design, in-game testing.
- Developed with AI assistance (ChatGPT up to 1.5, Claude by Anthropic from 1.6).
- Augment decoding adapted from **Packer** by ThornyFFXI (GPL-3.0).
- Timing behaviour and small data tables follow **LuAshitacast** by ThornyFFXI (MIT).

**License:** GNU General Public License v3.0 – see `LICENSE` and `THIRD_PARTY_NOTICES.txt`. You may use, share and change GearMaster freely; changed versions must stay under GPL-3.0 and keep the credits.
