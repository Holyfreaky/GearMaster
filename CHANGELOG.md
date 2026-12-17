# Changelog

## 2.0.4 — Fixes from two full defect reviews (72 findings)
Saved data
- Editors are tied to the job and the exact rule they opened. Changing job, restoring a backup or deleting elsewhere drops the draft or the pending "confirm delete" instead of hitting another job's rule (situations, rule library, buff rules).
- Editing a rule under the name of another existing rule (spells, actions, buffs) is refused instead of silently replacing it.
- Set Maker saves every change at once. A typed new set name keeps the loaded set's job and category untouched.
- Ranged & Items: EDIT RULE fills the form with the chosen rule and job; "All items" must be ticked explicitly; the form reloads after a restore.
- A set that is still used (base, rule, default, situation) cannot be deleted; GearMaster lists where it is used.
- Saved Sets editor: a change of augments only now counts as unsaved; failed saves show the real reason.
- One normalisation for load, restore and legacy import (duplicate Ability / Job Ability rules choose the same winner everywhere).
- Backups: the oldest generation is kept as `.bak.outgoing` until a save is complete, and can be restored. Profile migration and overlay.json are replaced only when the new file is complete. overlay.json is only written for the logged-in character.
- Profiles: rule lists must be lists; a situation condition that is unknown or has a wrong value type never matches (it used to match always, or could stop the Situations page) – only that situation is affected, the rest of the profile loads; the structure limit was raised (large profiles with hundreds of sets load). Augment data with spaces is accepted.
Gear and actions
- `/gm equip` and retries respect locks, sealed slots and slot fit before anything is taken off. A slot is only freed after the wanted item was checked live; RESCAN refreshes the equip lookup.
- A running set hold is never replaced by automatic swaps (action completion, classic ranged/items). `/gm set <set>` during a hold swaps the held set for the remaining time.
- Classic mode: a held FastCast spell is checked again with its original target, so a valid spell is no longer cancelled with "rule changed". Repeating `/gm auto on` keeps a held spell.
- A set whose base belongs to another job is not used; rules with such a set no longer block a fitting fallback.
- Late midcast never fires after a time-out or job change. No automatic handling during zoning or without a confirmed character (the player's action passes untouched).
- An incomplete default set is retried when the inventory changes. "Verified" is re-checked after any save or unlock. An unreadable slot no longer counts as empty; unreadable augment data no longer counts as identical.
- Precision mode reports honestly when no gear could be sent. Same name with a different character ID counts as a character change.
Commands and interface
- `/gm set Alpha 2` uses the set "Alpha 2" if it exists. A set with no available item reports the failure and starts no hold.
- `/gm cast` refuses unknown tiers (e.g. "Cure VII") instead of casting the base spell; it reads buffs like the rest of GearMaster (Manafont/Manawell).
- `/gm tp list` prints to chat. TP variants register correctly; a failed selection is taken back. Lockstyle checks the send result. Modes start at their first value after a job change.
- Situations: "ACTIVE NOW" only for the situation really worn ("conditions met" otherwise); equal importance counts real conditions; an added condition without a value cannot be saved.
- Title-bar X behaves like Close (unsaved check, cursor). The Set Maker column scrolls if the window is small. The current job's group starts open in Saved Sets. An empty catalog after login fills itself.
- Overlapping actions (checked with a real game log): while your own spell is being cast, a second spell, ability or item pressed in between is refused by the game – GearMaster now leaves gear and the running spell alone instead of swapping to the other action's sets mid-cast and giving it the first spell's end. A spell that never starts (refused by the game, e.g. still on recast) returns to your default set after 3 s instead of 6 s. The debug log shows the game's action ID at cast start, end and interrupt.
- Package: 38 images from older interface versions that were never loaded anymore were removed (no visual change). The `data` folder is created automatically on first save.
- Final pre-release check: the Backups page and the legacy-import check read files at most every 2 seconds instead of every frame (no stutter with large profiles); rolled-back edits (modes, pet sets, removals, situation on/off) now say "Nothing was changed"; `/gm cast` only passes plain spell names to the game; `/gm set <set> <seconds>` reports the real hold time (max. 3600 s); the item rule text matches the "All items" box.
Second review (follow-up of the 2.0.4 candidate)
- Fixed four regressions of the first round: leaving a buff edit with Back or another page now ends that edit (Add buff rule no longer deletes the earlier buff); a one-frame character-ID glitch no longer throws away unsaved work – a real change is only accepted after about one second, and until then nothing is saved or equipped; saving something unrelated (e.g. picking another TP set) no longer cancels a held FastCast spell when its set did not change; a set literally named "@default" no longer skips the job check (names starting with @ are reserved now).
- Restoring or loading a profile empties all open rule forms. Renaming a rule, item rule or pet rule onto another existing one is refused ("edit that rule, or delete it first"), also when the action type was changed. A pet group ("All Ready") and the single move "Ready" are separate rules. EDIT RULE in the library opens exactly that pet rule.
- Backups: a "Confirm restore" only restores the version that was chosen (it is cancelled if the backup changed); every older generation pushed out by failed saves is kept (`.bak.outgoing`, `.bak.outgoing2` …). overlay.json is never deleted when it cannot be replaced in one step. Failed set imports, TP removals and default-set choices are taken back; a new empty set is saved at once. A too-large profile names the reason instead of "generated JSON is invalid".
- Rules: a base chain that would be too deep to resolve is refused when you build it; a situation keeps conditions this version cannot edit (and never matches them); "Buff stacks" without a buff name never matches; modes stored under names in old profiles are converted; a literal "*" item name is refused (tick "All items").
- Gear: a missing item is retried after the inventory changes even if the first lookup happened during the update; a slot you just emptied is put back on when a set needs it; `/gm equip <slot> remove` and `/gm naked` leave sealed slots alone and only report what was really sent; a slot answer without an index is "unreadable", not "empty"; an old set without augment data no longer silently accepts a different worn copy.
- Actions: `/gm set <set> <seconds>` decides a waiting spell at once and its midcast no longer replaces the hold; a cast start that arrives after the time limit or after a job change is ignored; precision mode says so when the midcast gear is missing; start, end and interrupt events that the game marks with a different spell ID no longer finish the spell GearMaster is waiting for; switching to the timing mode that is already on changes nothing.
- Commands and interface: `/gm auto` with an unknown word only shows the usage; `/gm lockstyle off` only when "off" is the whole argument (a set named "Off Duty" works); `/gm set` refuses a set with nothing to put on; smart cast says when it fell back to a lower tier or the game refused the command; the Overview shows the held set during `/gm set … <seconds>` and "ACTIVE NOW" is not shown during a hold or with Auto Equip off; closing the menu ends overlay moving; a TP set chosen for another job cannot be registered; a refused job change in Saved Sets resets the picker; a "Confirm delete" in the library is cancelled by any save.

## 2.0.3 — Fixes from an external code review
- Ranged & Items: saving Preshot or Midshot no longer erases the other one. The form now shows what is saved for the chosen job, both phases are saved together, and saved ranged rules can be removed.
- Augmented items: IMPORT EQUIPPED and the Saved Sets editor now keep the augment identity of the chosen copy, so the right copy is equipped. The editor list shows the augments of each copy. Identical copies without saved augment data (older sets) are no longer treated as ambiguous.
- Spells & Abilities: the "Save rules" button (it saved without taking over the current selection) was removed; "SAVE RULE" stores the selection.
- Backups: repeated failed saves can no longer push older backups out of the history.
- "Ability" and "Job Ability" are one rule type now; duplicate rules in older profiles are merged when loading (the later rule wins).
- README: notes for server staff (what precision mode, smart cast and memory reads do).
- Hardening after a full security review: equipment packets are capped at 80 per second (normal play needs far less), memory pointers are range-checked before reading, and overlay.json is checked for size and nesting before it is read.

## 2.0.2 — Public release
- First public release. Full guides in English, German, Spanish and French (GUIDE_*.md).
- Cleaned package: internal test notes and unused graphics removed; license notices collected in `licenses/`.
- Last German button label translated; clearer text about slot symbols.

## 2.0.1 — Several weather elements in one condition
- Situations > "Weather is": one toggle per element plus "None", several at once (e.g. Fire + Ice + Thunder), and "double only". Old single-weather rules keep working.

## 2.0.0 — New Action Manager layout and Situations builder
- Action Manager: side navigation (Every day / Special cases / Tools) instead of tiles; new overview with Auto Equip / Precision toggles, RIGHT NOW (state, worn set, reason, gear check, last action), one summary card per area and NEEDS ATTENTION (wrong slots with "Open set", gear issues, auto equip off).
- Situations: rules listed as readable sentences (green = matches now, on/off, Edit); a three-step builder (WHEN / AND ALSO / THEN WEAR) that shows only the conditions you add, each with a live yes/no, importance Low/Normal/High, a sentence preview and delete with confirmation.
- Saved data is unchanged; all 1.x profiles keep working.

## 1.9.1 — Smart cast respects level sync
- `/gm cast` checks the spell level for the current main and sub job level, so Level Sync and level caps step down too (Thunder IV at sync 70 → Thunder III). Job point spells only at level 99.

## 1.9.0 — Smart cast for macros
- `/gm cast <spell> <target>` casts the highest tier from the named one downwards that is learned, off recast and affordable with current MP (e.g. Cure IV → III → II → Cure), and reports what it skipped. MP is ignored under Manafont/Manawell. The resulting `/ma` command uses the normal precast/midcast rules. Targets: `<t>`, `<me>`, `<st>`, `<stpc>`, `<bt>`, `<p1>` …

## 1.8.2 — Idle / Engaged while a pet is out
- PET ACTIONS > "WHILE A PET IS OUT": an Idle set and an Engaged set used while any pet is out (e.g. perpetuation gear), plus an own Idle set per pet (e.g. Carbuncle). Buff sets, Situations and Resting still win; when the pet is gone the normal sets return.

## 1.8.1 — Blood Pact groups, new PET ACTIONS page
- Delay gear for command groups: "All Blood Pacts: Rage", "All Blood Pacts: Ward" (SMN) and "All Ready moves" (BST), detected from the ability's recast timer like LuAshitacast. A rule with a specific name (e.g. Elemental Siphon) wins.
- PET ACTIONS rebuilt: status line (pet, current move, last move seen), box 1 for your own command, box 2 for gear while the pet performs a move, a rule table that marks the rule in use, removal only via Edit, collapsible help.
- Removed the misleading hint to create a "Blood Pact: Rage" Job Ability rule.

## 1.8.0 — Slot Check, Pet Actions, Late Midcast
- Slot check: an item saved in a slot where it cannot be worn (e.g. a neck item under Hands) is never sent. Reported once after loading, with `/gm check`, in Actions > Advanced > SET CHECK and as a red frame in Saved Sets. Saving such a set is blocked; the Set Maker refuses the assignment.
- Pet actions (Actions > PET ACTIONS): wear a set while the pet performs a move (Blood Pacts, Ready moves, automaton and luopan/wyvern actions), per move name or for all moves. Also available as the Situation trigger "Pet Action". Ends on the pet's completion packet, an interrupt, or a timer (4 s for abilities, cast time + 1 s for spells).
- Late midcast: "Swap Midcast just before the spell finishes" (spell editor and Situations), with an optional interim set worn during the cast. GearMaster measures each spell's real cast time (shortest of the last five) and swaps a configurable lead time before the end (Actions > Advanced, default 0.8 s). The first cast after loading uses normal timing while it measures.
- New command: `/gm check`.

## 1.7.0 — Order, Empty Slots, Conditions, Encumbrance
- "Take off" set entries (empty a slot when the set is worn), in Set Maker and Saved Sets editor.
- Swap order: weapons first, then HP/MP gains before losses (option in Actions > Advanced); per-slot Early/Late override.
- Encumbrance (packet 0x1B): sealed slots are skipped automatically.
- New Situation conditions: moon phase / moon %, hour range, action target, MP% after cast, main weapon, buff stacks, party size, pet HP%/TP, and OR logic.
- Situations are re-checked every 0.3 s (was 1 s).
- Fix (classic mode): spells were lost when the FastCast set was already fully on (packet blocked, then un-blocked). Fix: precision mode blocks only after the copy is queued. Fix: no premature "VERIFIED after 0 ms".

## 1.6.1 — Hotfix
- Fixed a crash when opening Actions > RANGED & ITEMS (`BeginChild` needs ImGuiChildFlags, not a boolean).
- Precision mode resend guard narrowed from 3 s to 1.5 s.

## 1.6.0 — Precision & Options Update
- Precision mode (default on): actions with a rule are held back briefly; gear is sent first, then the action, then the Midcast/Midshot set — the same packet order principle as LuAshitacast. Toggle with `/gm precision on|off` or in Actions > Advanced.
- Ranged attacks (Preshot/Midshot) and item use as new triggers (Actions > RANGED & ITEMS, Situations).
- Items already worn in the right slot stay on; an item worn in another slot is unequipped first, then moved.
- Modes: user-defined switches (Actions > MODES), `/gm mode`, usable as a Situation condition, shown in the overlay.
- New Situation conditions: element matches weather/day, buff active/missing, target HP%, distance, level below, mode.
- Macro commands: `/gm help`, `/gm status`, `/gm auto`, `/gm set <set> [seconds]`, `/gm set off`, `/gm equip <slot> <item>`, `/gm mode`, `/gm naked`, `/gm lockstyle <set>|off`, `/gm precision`.
- Precision and set-packet options are saved per character. Weather changes take effect immediately.

## 1.0.3 — Stability & Data Integrity Update
- Clear Royal Set Editor drafts, pending confirmations, selection state and cached inventory on character changes.
- Bind set-editor drafts to the originating character to prevent cross-profile edits.
- Keep Auto Equip disabled after character switching; rescan inventory when the new player job is available.
- Prevent backup-manager nil-path crashes while waiting for login.
- Check previously ignored save results and avoid false save-success messages.
- Roll back selected failed deletions; retain other unsaved edits in memory for retry.
- Verify overlay temporary writes and attempt recovery when replacement fails.
- Improve sets.json recovery messages and preserve existing backup history.
- Retain v1.0.2 buff detection, backup restoration and Royal UI.
- Block backup creation/restoration while logged out, with a waiting-for-login message.
- Character-switching, logout backup guard, backup restore and Mighty Guard behavior tested in Ashita v4 by a user.
- Simulated save-failure error reporting and exhaustive backup rotation remain unverified.

## 1.0.0 — First release
- Beginner-friendly visual equipment and set management
- Royal UI with consistent equipment and catalog tiles
- Action Manager and saved equipment sets
- Embedded augment decoder and definitions adapted from Packer
- English, German, Spanish and French user guides
- Author: Holyfreaky

### GitHub packaging update
- Added top-level GPL-3.0 LICENSE
- Updated Packer attribution and modification notice
- Added third-party notices and GitHub README
- No changes to GearMaster.lua or gameplay logic

## 1.0.2 — Stability Update
- Character-specific profile directories in `data/<character>/`, created automatically.
- Legacy character data copied safely on migration; original files retained.
- Improved character profile switching and safer save-result handling.
- Backup restoration now preserves buff rules.
- Fixed active buff detection on Ashita v4, including Mighty Guard.
- Buff sets return to the applicable idle/TP set after buff expiration.
- Release archive includes an empty `data/` directory, without player profiles.
