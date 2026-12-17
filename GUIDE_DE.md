# GearMaster – Vollständige Anleitung (Deutsch)

**Version 2.0.4 · Ashita v4 · Final Fantasy XI**
Von Holyfreaky · Kostenlos und quelloffen (GPL-3.0)

GearMaster baut deine Gear-Sets und wechselt sie automatisch: Idle, TP, Weaponskills, Zauber, Fähigkeiten, Begleiter, Buffs, Wetter, HP und vieles mehr. Alles geht per Klick in einem Fenster im Spiel. Du musst keine einzige Zeile Lua schreiben.

GearMaster wechselt so genau wie LuAshitacast: Das Gear geht **vor** der Aktion zum Server, das Midcast-Gear **direkt danach**, in garantierter Reihenfolge.

Die Bedienoberfläche von GearMaster ist auf Englisch. In dieser Anleitung stehen Knöpfe und Seiten deshalb mit ihrem englischen Namen, so wie du sie im Spiel siehst.

---

## Inhalt

1. [Voraussetzungen](#1-voraussetzungen)
2. [Installieren, aktualisieren, entfernen](#2-installieren-aktualisieren-entfernen)
3. [Schnellstart in 10 Minuten](#3-schnellstart-in-10-minuten)
4. [Das Hauptfenster](#4-das-hauptfenster)
5. [Set Maker – Sets bauen](#5-set-maker--sets-bauen)
6. [Equipment – deine Items](#6-equipment--deine-items)
7. [Saved Sets – Sets verwalten](#7-saved-sets--sets-verwalten)
8. [Actions – automatische Wechsel](#8-actions--automatische-wechsel)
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
9. [Wie GearMaster entscheidet, was du trägst](#9-wie-gearmaster-entscheidet-was-du-trägst)
10. [Der Präzisionsmodus erklärt](#10-der-präzisionsmodus-erklärt)
11. [Alle Chat-Befehle und Makros](#11-alle-chat-befehle-und-makros)
12. [Einstellungen und Status-Overlay](#12-einstellungen-und-status-overlay)
13. [Backups](#13-backups)
14. [Augments](#14-augments)
15. [Fehlersuche und häufige Fragen](#15-fehlersuche-und-häufige-fragen)
16. [Umstieg von LuAshitacast](#16-umstieg-von-luashitacast)
17. [Grenzen, rechtliche Hinweise, Danksagung](#17-grenzen-rechtliche-hinweise-danksagung)

---

## 1. Voraussetzungen

- Final Fantasy XI mit **Ashita v4**.
- Sonst nichts. GearMaster braucht keine zusätzlichen Bibliotheken.
- GearMaster wurde vor allem auf einem privaten Server getestet. Retail und andere Server können sich stellenweise anders verhalten (siehe [Kapitel 17](#17-grenzen-rechtliche-hinweise-danksagung)).

## 2. Installieren, aktualisieren, entfernen

### Installieren
1. Lade die Release-ZIP herunter.
2. Entpacke sie. Du bekommst einen Ordner `GearMaster`.
3. Kopiere diesen Ordner in deinen Ashita-Ordner unter `addons`, sodass die Datei hier liegt:
   `Ashita\addons\GearMaster\GearMaster.lua`
4. Gib im Spiel `/addon load gearmaster` ein.
5. Mit `/gm` öffnest du das Fenster.

Damit GearMaster automatisch startet, schreib `/addon load gearmaster` in dein Ashita-Startskript (z. B. `scripts\default.txt`).

### Aktualisieren
1. Gib im Spiel `/addon unload gearmaster` ein.
2. Ersetze den alten `GearMaster`-Ordner durch den neuen, **behalte aber deinen `data`-Ordner**. Darin liegen alle deine Sets und Regeln.
3. Gib `/addon load gearmaster` ein. `/gm status` zeigt die Version.

Gespeicherte Daten aus allen älteren Versionen funktionieren weiter. Neuere Daten, die eine ältere Version nicht kennt, ignoriert sie einfach.

### Wo deine Daten liegen
`Ashita\addons\GearMaster\data\<Charaktername>\`

| Datei | Inhalt |
|---|---|
| `sets.json` | alle Sets, Regeln, Standardsets, Situationen, Modi |
| `sets.json.bak1` … `bak5` | automatische Backups der letzten fünf Speicherungen |
| `overlay.json` | Overlay- und Timing-Optionen |
| `debug.log` | nur, wenn du das Debug-Log einschaltest |

Jeder Charakter hat seinen eigenen Ordner. Kopiere den ganzen `data`-Ordner ab und zu an einen sicheren Ort.

### Entfernen
`/addon unload gearmaster`, dann den Ordner `GearMaster` löschen. Behalte den `data`-Ordner, falls du zurückkommen möchtest.

## 3. Schnellstart in 10 Minuten

1. **Fenster öffnen:** `/gm`.
2. **Items einlesen:** Reiter **EQUIPMENT**, auf **RESCAN** klicken. GearMaster kennt jetzt alles in deinem Inventar und in deinen Wardrobes.
3. **Ein Idle-Set bauen:**
   - Reiter **SETMAKER**, auf **+ CREATE SET** klicken, einen Namen geben, z. B. `Idle`.
   - Einen Slot anklicken (z. B. Body), rechts im Katalog ein Item wählen, auf **Equip selected** klicken.
   - Alle gewünschten Slots füllen, dann speichern.
   - Tipp: Zieh das Gear im Spiel zuerst an und klick auf **IMPORT EQUIPPED** – damit wird alles, was du trägst, in ein neues Set übernommen.
4. **Ein TP-Set** genauso bauen, z. B. `TP`.
5. **Zuweisen:** Reiter **ACTIONS** → links in der Seitenleiste **Idle & TP**. Bei Idle `Idle` wählen, bei Engaged (TP) `TP`.
6. **Auto Equip einschalten:** **ACTIONS → Overview** → **AUTO EQUIP: ON** (oder `/gm auto on`).
7. Waffe ziehen: dein TP-Set kommt. Waffe wegstecken: dein Idle-Set kommt zurück.
8. **Erster Weaponskill:** ein Set `Savage Blade` bauen, dann **ACTIONS → Weaponskills**, Weaponskill und Set wählen, speichern.
9. **Erster Zauber:** ein Set `FastCast` und ein Set `Cure` bauen. **ACTIONS → Spells & Abilities**, den Zauber `Cure IV` wählen, `FastCast` als Precast und `Cure` als Midcast, dann **SAVE PRECAST + MIDCAST**.

Mehr brauchst du für den Alltag nicht. Alles Weitere macht GearMaster noch schlauer.

## 4. Das Hauptfenster

`/gm` öffnet und schließt das Fenster. Oben sind sechs Reiter:

| Reiter | Was du dort machst |
|---|---|
| **SETMAKER** | Sets Slot für Slot bauen und ändern |
| **EQUIPMENT** | alle deine Items ansehen, suchen, Augments lesen |
| **ACTIONS** | alle automatischen Regeln (das Herz von GearMaster) |
| **SAVED SETS** | alle Sets nach Job sortiert; bearbeiten, prüfen, korrigieren |
| **SETTINGS** | Overlay, Icons, Anzeige |
| **BACKUPS** | Backups wiederherstellen oder anlegen |

Die Kopfzeile zeigt deinen aktuellen Job. Regeln und Sets gehören entweder zu einem Job oder zu **Any** (alle Jobs).

Die Fenstergröße bestimmst du selbst; GearMaster merkt sie sich. Die unterste Zeile zeigt kurze Statusmeldungen (z. B. „Set saved“).

## 5. Set Maker – Sets bauen

Der Set Maker zeigt die 16 Ausrüstungsslots: Main, Sub, Range, Ammo, Head, Neck, Ear1, Ear2, Body, Hands, Ring1, Ring2, Back, Waist, Legs, Feet.

### Werkzeugleiste
- **+ CREATE SET** – ein neues, leeres Set.
- **DUPLICATE SET** – eine Kopie des aktuellen Sets, z. B. um eine Accuracy-Version deines TP-Sets zu machen.
- **IMPORT EQUIPPED** – ein neues Set mit genau dem, was du gerade trägst. Der schnellste Weg, Sets zu bauen.

### Einen Slot füllen
1. Einen Slot anklicken.
2. Rechts ist der **Equipment-Katalog** mit allem, was du besitzt. Ist der Slot-Filter an, siehst du nur Items, die in diesen Slot passen. Mit dem Suchfeld findest du Items nach Namen.
3. Ein Item wählen und auf **Equip selected** klicken.

GearMaster prüft dabei die Spieldaten: Ein Item, das im gewählten Slot nicht getragen werden kann, wird abgelehnt. Die Meldung nennt dir den richtigen Slot (ein Hals-Item kann z. B. nicht unter Hands).

### Take off (ausziehen)
**Take off** markiert einen Slot als „muss leer sein“. Wird das Set angezogen, nimmt GearMaster das Item in diesem Slot ab. Praktisch z. B. für einen leeren Waffenslot oder um einen Ring abzulegen, der etwas blockiert.

Ein einfach leer gelassener Slot ist etwas anderes: Er bedeutet „nicht anfassen“ – was du dort trägst, bleibt an.

### Wechselreihenfolge (Early / Normal / Late)
Pro Slot kannst du wählen, wann das Item gewechselt wird:
- **EARLY** – vor den anderen (z. B. Waffen, die zuerst wechseln müssen).
- **NORMAL** – der Standard.
- **LATE** – nach den anderen.

Meist brauchst du das nicht: GearMaster wechselt Waffen automatisch zuerst und Gear, das HP/MP gibt, vor Gear, das HP/MP wegnimmt. So verlierst du beim Wechseln keine HP oder MP (siehe [8.12](#812-advanced)).

### Speichern
Im Set Maker wird jede Änderung (**Equip selected**, **Clear slot**, **Take off**, Job, Kategorie) sofort gespeichert – es bleibt nichts ungespeichert. Hast du einen Namen für ein neues Set eingetippt, gelten Job und Kategorie nur für dieses neue Set; das geladene Set bleibt unverändert. Im Saved-Sets-Editor (Kapitel 7) bearbeitest du dagegen einen Entwurf: Willst du mit ungespeicherten Änderungen weg, fragt GearMaster, ob du speichern, verwerfen oder weiter bearbeiten willst.

Der Knopf **[-] Hide / [+] Show equipment catalog** blendet den Katalog aus, damit du dein Set größer siehst.

## 6. Equipment – deine Items

- **RESCAN** liest dein Inventar und alle Wardrobes neu ein. GearMaster liest nach dem Einloggen von selbst alles ein und verfolgt Änderungen am Inventar; klick auf RESCAN, wenn ein Item in der Liste fehlt.
- Nach Namen suchen, filtern und ein Item anklicken, um Details zu sehen: Ort (Inventar oder Wardrobe), Level, Jobs und **Augments** (siehe [Kapitel 14](#14-augments)).
- Die Item-Icons kommen direkt aus deinem Spiel.

GearMaster findet Items im Inventar und in allen Wardrobes. Items im Mog Safe, im Storage oder im Locker kann man nicht anziehen; GearMaster meldet sie als fehlend.

## 7. Saved Sets – Sets verwalten

Alle Sets sind nach Job gruppiert (und **Any** für gemeinsame Sets).

- Ein Set anklicken zeigt seine 16 Slots.
- **EDIT SET** öffnet den Set-Editor: Slot anklicken, in der Itemliste suchen, ersetzen oder **TAKE OFF**, Wechselreihenfolge wählen, dann **SAVE CHANGES**.
- **ITEM SEARCH / REPLACE** hilft, ein Item in allen Sets zu finden.
- **Delete** fragt vorher nach. Ein Set, das noch benutzt wird (als Basis eines anderen Sets, von einer Regel, einem Standard-Set oder einer Situation), lässt sich nicht löschen – GearMaster zeigt, wo es benutzt wird, damit du das zuerst änderst.

### Warnung bei falschem Slot
Ist ein Item in einem Slot gespeichert, in dem man es nicht tragen kann, hat dieser Slot einen **roten Rahmen**. Unter dem Slot-Raster steht **WRONG SLOT: … belongs to …**, und der Tooltip nennt den richtigen Slot. GearMaster schickt so ein Item nie an den Server. Ein Set mit falschem Slot lässt sich auch nicht speichern – ändere oder leere den Slot vorher.

Alle Sets auf einmal prüfst du mit `/gm check` oder unter **ACTIONS → Advanced → SET CHECK**. Nach dem Laden warnt GearMaster einmal im Chat, wenn etwas nicht stimmt.

## 8. Actions – automatische Wechsel

Hier sagst du GearMaster, **wann** es **welches** Set tragen soll. Links ist eine Seitenleiste mit allen Seiten:

| Gruppe | Seiten |
|---|---|
| EVERY DAY | Overview, Idle & TP, Weaponskills, Spells & Abilities, Pet Actions, Ranged & Items |
| SPECIAL CASES | Buff Sets, Situations, Modes, Layers & Locks |
| TOOLS | All my rules, Advanced |

Ein Klick öffnet eine Seite. Die aktuelle Seite ist mit `>` markiert.

### 8.1 Overview

- **AUTO EQUIP: ON/OFF** – Hauptschalter für alle automatischen Wechsel.
- **PRECISION: ON/OFF** – die Paketreihenfolge wie bei LuAshitacast (empfohlen: ON, siehe [Kapitel 10](#10-der-präzisionsmodus-erklärt)).
- **RIGHT NOW**
  - *State*: Idle, Engaged oder Resting.
  - *Wearing*: das Set, das GearMaster dir gerade anziehen will.
  - *Because*: warum – z. B. „Normal Idle set“, „Situation …“, „Buff …“, „Pet out (Carbuncle)“, „Pet move Predator Claws“.
  - *Gear*: ob der Server alle Slots bestätigt hat.
  - *Last action*: was du zuletzt gemacht hast und was GearMaster angezogen hat.
- **Karten** – je Bereich eine mit kurzer Zusammenfassung. Ein Klick öffnet die Seite.
- **NEEDS ATTENTION** – alles, was du beheben solltest: Items im falschen Slot (mit **Open set**, das das Set direkt in Saved Sets öffnet), Gear-Probleme, Auto Equip aus.

### 8.2 Idle & TP

- **Idle** – wird getragen, wenn du herumstehst.
- **Engaged (TP)** – wird getragen, wenn deine Waffe gezogen ist.
- **Resting** – wird beim Heilen (`/heal`) getragen. Nur, wenn du eins wählst.

**TP-Varianten:** Registriere mehrere TP-Sets (z. B. `TP Normal`, `TP Accuracy`, `TP Hybrid`) und schalte mit einem Makro zwischen ihnen um: `/gm tp next`. **Use** aktiviert eins, **Remove** nimmt es aus der Liste. `/gm tp list` zeigt alle, `/gm tp <Setname>` wählt eins direkt.

**ADVANCED / Commands & aftercast** (eingeklappt): eine Befehlsliste, die letzte Aftercast-Info, **Equip current default now** und **Reset pending action** für Notfälle.

### 8.3 Weaponskills

1. Den Weaponskill wählen (oder „alle Weaponskills“).
2. Set und Job wählen (dein Job oder Any).
3. Speichern.

Eine Regel mit einem bestimmten Namen gewinnt immer gegen „alle“. Mehrere Regeln für verschiedene Weaponskills sind normal: eine für Savage Blade, eine für Requiescat, eine für alle anderen.

### 8.4 Spells & Abilities

Wähle die Art: **Spell** (Zauber), **Job Ability** oder **Pet Ability**.

#### Zauber: Precast und Midcast
- **Precast** wird getragen, während der Zauber gestartet wird: Fast Cast, Quick Magic.
- **Midcast** wird getragen, während der Zauber gewirkt und seine Wirkung berechnet wird: Potency, Magic Attack, Accuracy, Heilkraft, Enhancing-Dauer …

1. **Rule scope**: ein **bestimmter Zauber** (z. B. `Cure IV`) oder eine **Zaubergruppe** (eine Magie-Fertigkeit: Healing, Enhancing, Enfeebling, Elemental, Dark, Divine, Blue Magic, Summoning, Ninjutsu, Singing, Geomancy).
2. **Precast-Set** und **Midcast-Set** wählen. Eine Phase auf *None* lassen, um sie zu löschen.
3. Auf **SAVE PRECAST + MIDCAST** klicken.

Eine Regel für einen bestimmten Zauber gewinnt gegen eine Gruppenregel. Beispiel: Gruppe *Healing Magic* → `Cure Potency`, aber `Cursna` → `Cursna Set`.

**Fast Cast automatisch:** Hast du ein Set mit dem Namen `FastCast` (oder `Fast Cast`, `Fast_Cast`), nimmt GearMaster es als Precast für jeden Zauber ohne eigene Precast-Regel. `/gm fastcast rules` beschränkt das auf Zauber mit Regel; `/gm fastcast all` schaltet es wieder für alle ein.

#### Später Midcast mit Zwischen-Set
Unter dem Midcast-Set gibt es **Swap Midcast just before the spell finishes**. Dann gilt:
- Während des Zauberns trägst du das Precast-Set – oder ein **Interim set** (Zwischen-Set), das du wählst (z. B. weniger erlittener Schaden, weniger Zauberunterbrechung).
- Kurz bevor der Zauber fertig ist, kommt das Midcast-Set.

GearMaster **misst** die echte Zauberzeit jedes Zaubers selbst (Start → fertig, die kürzeste der letzten fünf). Fast Cast, Buffs und deine Verbindung sind damit schon eingerechnet. Der **erste** Zauber nach dem Laden nutzt das normale Timing, während gemessen wird; ab dem zweiten wird spät getauscht. Wie viele Sekunden vor dem Ende, stellst du unter **Advanced** ein (Standard 0,8 s). Im Debug-Log bestätigt `CAST TIME … (midcast on)`, dass es geklappt hat.

Fast Cast zählt trotzdem voll: Das Precast-Set geht **vor** dem Zauber zum Server, das Zwischen-Set direkt danach.

#### Job Abilities und Pet Abilities
**Rule scope**: eine **bestimmte Aktion** oder **All actions of this type** (alle dieser Art). Set und Job wählen, **SAVE RULE** klicken.

Für Blood Pacts und Ready-Moves gibt es einen einfacheren Weg auf der Seite **Pet Actions**.

### 8.5 Pet Actions

Für SMN, BST, PUP, GEO, DRG – alles zu Begleitern auf einer Seite.

**Statuszeile** oben: welcher Begleiter draußen ist, welchen Move er gerade macht (und welches Set dafür sitzt) und der zuletzt gesehene Move.

#### Solange ein Begleiter draußen ist
- **Idle (any pet)** – dein Idle-Set, solange irgendein Begleiter draußen ist (z. B. Perpetuation-Gear).
- **Engaged (any pet)** – dein TP-Set, solange ein Begleiter draußen ist.
- **Idle with <Begleiter>** – erscheint, wenn ein Begleiter draußen ist: sein eigenes Idle-Set (z. B. eins für Carbuncle). Alle Sets pro Begleiter stehen darunter, **x** entfernt eins.
- *(normal set)* schaltet den Punkt wieder aus.

Wird der Begleiter entlassen oder stirbt er, kommen deine normalen Sets innerhalb von etwa 0,3 Sekunden zurück.

#### Box 1 – Wenn du den Befehl drückst
Delay-Gear für deinen eigenen Befehl:
- SMN: **All Blood Pacts: Rage** und **All Blood Pacts: Ward**.
- BST: **All Ready moves**.

Set wählen – fertig. GearMaster erkennt die Gruppe an den Spieldaten der Fähigkeit (wie LuAshitacast), du musst also nicht jede Blood Pact einzeln anlegen. Release, Assault, Retreat und ähnliche Befehle bekommen **kein** Delay-Set. Eine eigene Regel unter Spells & Abilities (z. B. Elemental Siphon) gewinnt weiterhin.

#### Box 2 – Während der Begleiter den Move ausführt
Gear, das den Move des Begleiters verbessert: Blood-Pact-Schaden, magische Blood Pacts, Ready-Schaden, Automaten- oder Luopan-Gear.
1. **All moves** (alle) oder **One move** (einer).
2. Bei einem Move: Namen eintippen oder **Last** klicken, um den zuletzt gesehenen Move zu übernehmen.
3. Set und Job wählen, **+ ADD RULE** klicken.

GearMaster sieht in den Spieldaten, wann dein Begleiter den Move **beginnt**, und trägt das Set, bis er fertig ist (höchstens 4 Sekunden bei Fähigkeiten, Zauberzeit + 1 Sekunde bei Begleiter-Zaubern).

#### Regeltabelle
Rechts stehen alle Pet-Regeln: *When* (dein Befehl / Begleiter führt aus), *Move*, *Set*, *Job*. Die gerade aktive Regel ist grün mit `>`. **Edit** lädt eine Regel in Box 2: **SAVE CHANGES**, **REMOVE** oder **CANCEL**.

Eine typische SMN-Einrichtung:
| Was | Set |
|---|---|
| Idle (any pet) | Perpetuation |
| Idle with Carbuncle | Perpetuation + Carbuncle-Gear |
| All Blood Pacts: Rage | BP Delay |
| All Blood Pacts: Ward | BP Delay |
| Begleiter führt aus: alle Moves | BP Physical |
| Begleiter führt aus: Flaming Crush | BP Hybrid |

### 8.6 Ranged & Items

**Fernkampf**
- **Preshot** – wird getragen, wenn du zu schießen beginnst: Snapshot, Rapid Shot.
- **Midshot** – wird getragen, während der Schuss fliegt: Fernkampf-Genauigkeit, Fernkampf-Angriff, Schaden.

Beide wählen und **SAVE RANGED SETS** klicken.

**Items**
Gear, das getragen wird, während du ein Item benutzt – z. B. ein Holy-Water-Set oder Gear, das Tränke verbessert. Item-Namen eintippen oder **All items** anhaken für eine Regel, die für alle Items gilt. **ADD ITEM RULE**, **Remove**. **EDIT RULE** in *All my rules* füllt dieses Formular mit der gewählten Regel.

### 8.7 Buff Sets

Ein Set, das getragen wird, solange ein Buff (oder Debuff) auf dir liegt – z. B. **Doom** → dein Doom-Set, **Sleep** → ein Set, das dich weckt, **Sublimation** → ein Refresh-Teil.

1. Den Buff nach Namen suchen (die Nummer wird automatisch eingetragen; du kannst auch die Nummer eintippen).
2. Set und Job wählen (oder gemeinsam für alle Jobs).
3. **Add buff rule**.

Buff-Sets gelten zwischen Aktionen; Precast und Midcast laufen ganz normal.

### 8.8 Situations

Situationen sind der mächtigste Teil von GearMaster: „Wenn **das** passiert und **jenes** stimmt, trag **dieses** Set.“ Das ersetzt alles, was LuAshitacast-Nutzer als `if … then` in Lua schreiben.

#### Die Liste (links)
Jede Situation steht als Satz da, z. B.:
> When I am Idle
> and HP% < 50
> wear PDT

- **ACTIVE NOW** (grün) – diese Situation wird gerade getragen.
- **conditions met** – die Bedingungen stimmen, aber eine andere Situation gewinnt oder der Zustand (Idle/Engaged …) passt nicht.
- **waiting** – die Bedingungen stimmen gerade nicht.
- **OFF** – mit dem Haken ausgeschaltet.
- Daneben steht die Wichtigkeit (Low/Normal/High).
- **Edit** lädt die Situation rechts in den Baukasten.
- **+ NEW** beginnt eine neue.

#### Der Baukasten (rechts) – drei Schritte

**1 WHEN** – was die Prüfung auslöst:
| Knopf | Bedeutung |
|---|---|
| Idle / Engaged / Resting | dein Zustand |
| Any state | immer |
| Weaponskill | wenn du einen Weaponskill nutzt |
| Ability | wenn du eine Job-Fähigkeit nutzt |
| Spell start | Zauber-Precast |
| Spell midcast | Zauber-Midcast |
| More… → Pet Ability, Pet Action, Ranged Preshot, Ranged Midshot, Item | |

Bei Aktionen kannst du unter **Which one** einen Namen eintragen (leer = alle). Bei Zaubern geht auch eine Gruppe, z. B. `Elemental Magic`. Bei *Pet Action* ist es der Name des Moves, den dein Begleiter nutzt.

**2 AND ALSO** – nur die Bedingungen hinzufügen, die du brauchst. Jede Gruppe hat ihr eigenes **+**-Menü:

| Gruppe | Bedingungen |
|---|---|
| **+ Me** (ich) | My HP % below/above · My MP % below/above · My TP below/above · MP % after this spell below · My level below (Level Sync) · My subjob is · Buff active · Buff missing · Buff stacks (Name + mindestens) · Main weapon contains |
| **+ Target** (Ziel) | Target HP % below/above · Distance below/above · Target name contains · Action is used on (Self / Ally / Enemy) |
| **+ Weather & Day** | Weather is (ein Knopf pro Element, mehrere gleichzeitig, „double only“) · Day is · Spell element matches (Wetter oder Tag – für Obis u. Ä.) |
| **+ Time & Moon** | Time of day (Tag / Nacht) · Vana'diel hours von–bis · Moon phase · Moon % below/above |
| **+ Pet** | Pet is (active / none) · Pet HP % below/above · Pet TP above |
| **+ Party & Zone** | Party members below/above · Zone name contains |
| **+ Mode** | Mode is (deine eigenen Schalter, siehe [8.9](#89-modes)) |

Jede Bedingungszeile zeigt sofort **now … yes/no** – so siehst du gleich, ob sie gerade stimmt. **X** entfernt sie.

Ab zwei Bedingungen wählst du **all of them** (alle, UND) oder **any one** (eine reicht, ODER).

Hinweise:
- *Hours* nutzen die Vana'diel-Uhr; „von 20 bis 4“ geht über Mitternacht.
- *Action is used on* und *MP % after this spell* funktionieren nur bei Aktions-Auslösern (Zauber, Fähigkeiten, Items).
- *Weather is*: z. B. Fire + Ice + Thunder für dein Nuke-Set; **None** = kein Wetter; **double only** = nur Doppelwetter.

**3 THEN WEAR** – Set wählen und die Wichtigkeit **Low / Normal / High**. Passen mehrere Situationen, gewinnt die wichtigere; bei gleicher Wichtigkeit die mit mehr Bedingungen. Alte Situationen mit eigener Prioritätszahl behalten sie (angezeigt als „custom“).

Bei *Spell midcast* gibt es zusätzlich **Swap Midcast just before the spell finishes** mit Zwischen-Set (siehe [8.4](#84-spells--abilities)).

Unten steht der ganze Satz noch einmal mit **Conditions right now: yes/no**. **SAVE SITUATION** / **SAVE CHANGES**, **Cancel**, **Delete** (fragt „Really delete?“). Jede hinzugefügte Bedingung braucht einen Wert – eine leere wird abgelehnt (mit **X** entfernen). Wechselst du beim Bearbeiten den Job, wird der Entwurf verworfen, damit er nie eine Situation des anderen Jobs überschreibt.

#### Beispiele
| Ziel | WHEN | AND ALSO | THEN WEAR |
|---|---|---|---|
| Schadensreduzierung bei wenig HP | Idle | My HP % below 50 | PDT · High |
| Obi für Nukes bei passendem Wetter oder Tag | Spell midcast, `Elemental Magic` | Spell element matches: Weather or day | Nuke + Obi |
| Laufgeschwindigkeit in der Stadt | Idle | Zone name contains `Jeuno` | Town |
| Accuracy-TP, wenn ein Modus an ist | Engaged | Mode is `Accuracy=High` | TP Acc |
| Refresh nur nachts | Idle | Time of day: Night · My MP % below 80 | Refresh |
| Cure auf dich selbst | Spell midcast, `Cure IV` | Action is used on: Self | Cure Self |
| Sync-Gear | Engaged | My level below 76 | TP Sync |

### 8.9 Modes

Ein Modus ist dein eigener Schalter, z. B. *Accuracy* mit den Werten *Normal, Mid, High* oder *Weapon* mit *Sword, Club*. Du nutzt ihn in Situationen als Bedingung **Mode is**.

- **NEW MODE**: Name (Buchstaben, Ziffern, - und _, keine Leerzeichen) und Werte mit Komma getrennt, z. B. `Normal, Mid, High`. **ADD MODE**.
- Auf einen Wert klicken, um umzuschalten.
- Makros: `/gm mode Accuracy` (nächster Wert) oder `/gm mode Accuracy High` (fester Wert).
- Modi beginnen nach einem Reload oder Jobwechsel mit ihrem ersten Wert.
- Bis zu 20 Modi pro Job, je 2–12 Werte.

### 8.10 Layers & Locks

**Slot-Sperren** – ein gesperrter Slot behält sein aktuelles Item; automatische Wechsel lassen ihn aus, bis du ihn entsperrst. Auf einen Slot-Knopf klicken sperrt oder entsperrt, **UNLOCK ALL** gibt alles frei. Befehle: `/gm lock <Slot>`, `/gm unlock <Slot|all>`, `/gm locks`. Slotnamen: main, sub, range, ammo, head, neck, ear1, ear2, body, hands, ring1, ring2, back, waist, legs, feet sowie die Gruppen ears, rings, weapons, armor, all.

Typischer Einsatz: den Ring-Slot sperren, während du einen Teleport- oder EXP-Ring benutzt.

**Encumbrance (Siegel)** – Slots, die das Spiel gerade versiegelt (z. B. durch einen Encumbrance-Effekt), werden rot angezeigt. GearMaster lässt sie automatisch aus, bis das Siegel weg ist.

**Layered sets (geschichtete Sets)** – gib einem Set eine **Basis**. Das Set braucht dann nur die Slots, die es ändert. Beispiel: Basis `TP`, Schicht `TP Acc` ändert nur Hals, Ringe und Füße. Änderst du etwas in `TP`, zieht `TP Acc` automatisch mit. Die Basis kann auch *deinem aktiven Standardset folgen* (was gerade als Idle/TP getragen wird). **RESULT WHEN EQUIPPED** zeigt die endgültigen 16 Slots. GearMaster verhindert Schleifen (ein Set kann nicht seine eigene Basis sein).

### 8.11 All my rules

Alle Regeln deines Jobs und die gemeinsamen Regeln in einer Liste als Kacheln. Eine Kachel anklicken zeigt Details, **EDIT RULE** öffnet sie auf ihrer Seite (mit **< BACK TO ALL MY RULES**), **DELETE** fragt nach.

### 8.12 Advanced

- **Precision mode** (empfohlen ON) – siehe [Kapitel 10](#10-der-präzisionsmodus-erklärt).
- **Late midcast: seconds before the end** – 0,3 bis 2,5 s, Standard 0,8 s. Höher = sicherer bei Lag.
- **HP/MP-safe swap order** (empfohlen ON) – Waffen zuerst, dann Gear mit HP/MP vor Gear, das HP/MP wegnimmt.
- **Set packet (0x51)** – wie viele Slots in einem Paket gesendet werden. Der Standard passt für fast alle. Befehl: `/gm batch on|off|all`.
- **SET CHECK** – listet jedes Item, das in einem Slot gespeichert ist, in dem man es nicht tragen kann.
- **TP-Varianten**, **Diagnose** (letzte Aktion, Zauber, Buff-Scan) – Informationen zur Fehlersuche.

## 9. Wie GearMaster entscheidet, was du trägst

Zwischen Aktionen (vom Höchsten zum Niedrigsten):
1. Ein **gehaltenes Set** (`/gm set <Set> <Sekunden>`) – Regeln pausieren.
2. Der **Move deines Begleiters** (Pet Actions, Box 2).
3. **Situationen**, deren Bedingungen passen (High > Normal > Low; bei Gleichstand gewinnt die mit mehr Bedingungen).
4. **Resting**-Set beim Heilen.
5. **Buff-Sets**.
6. **Begleiter-Sets** (Idle/Engaged mit Begleiter).
7. Dein normales **Idle**- / **TP**-Set (oder die aktive TP-Variante).

Während einer Aktion:
1. Situationen mit Aktions-Auslöser (z. B. *Spell midcast* + Bedingungen).
2. Eine Regel für den genauen Namen (z. B. `Cure IV`).
3. Gruppen (Blood Pact: Rage/Ward, Ready; Zaubergruppen wie Healing Magic).
4. „Alle Aktionen dieser Art“.
5. Bei Zaubern ohne Precast-Regel: das `FastCast`-Set.

Über allem gilt: **gesperrte** und **versiegelte Slots** werden nie angefasst, und **Schichten** werden zu ihren endgültigen 16 Slots aufgelöst.

Nach der Aktion (wenn der Server sie als fertig oder unterbrochen meldet) kehrt GearMaster zum Set aus der ersten Liste zurück.

## 10. Der Präzisionsmodus erklärt

Ohne besondere Vorkehrung wechselt ein Addon das Gear, wenn es *sieht*, dass du eine Aktion nutzt. Das ist oft zu spät – der Server hat Fast Cast oder den Weaponskill schon mit deinem alten Gear berechnet.

Mit **Präzisionsmodus ON** macht GearMaster es wie LuAshitacast:
1. Es hält dein Aktionspaket einen Moment zurück.
2. Es schickt das Precast-Gear.
3. Es schickt deine Aktion.
4. Es schickt das Midcast-Gear (oder das Zwischen-Set beim späten Midcast).

Der Server bekommt alles genau in dieser Reihenfolge. Fast Cast zählt voll, Zauber starten 0,3–0,4 s früher als mit der klassischen Methode, und Sofortzauber haben ihr Midcast-Gear schon an.

GearMaster blockiert ein Paket nie „halb“: Es entscheidet zuerst und blockiert dann, so geht kein Zauber verloren. Kommt dasselbe Paket zweimal innerhalb von 1,5 Sekunden (z. B. wenn du ein Makro mehrfach drückst), wird das doppelte ignoriert.

`/gm precision on|off` schaltet ihn um. Mit OFF bekommst du das klassische Timing von Version 1.5.

## 11. Alle Chat-Befehle und Makros

Alle Befehle beginnen mit `/gm`. Sie funktionieren in Makros.

| Befehl | Was er tut |
|---|---|
| `/gm` | Fenster öffnen / schließen |
| `/gm help` | kurze Befehlsliste im Chat |
| `/gm status` | Version, Job, Zustand, aktives Set, Auto Equip, Präzision |
| `/gm auto on` · `off` · (leer = umschalten) | Auto Equip |
| `/gm precision on` · `off` | Präzisionsmodus |
| `/gm set <Set>` | ein Set jetzt anziehen |
| `/gm set <Set> <Sekunden>` | ein Set anziehen und halten (Regeln pausieren), z. B. `/gm set Movement 30`. Ein Set, dessen Name auf eine Zahl endet (z. B. `Alpha 2`), wird zuerst über den vollen Namen gefunden. `/gm set <Set>` während eines Holds tauscht das gehaltene Set für die restliche Zeit. |
| `/gm set off` | das Halten beenden |
| `/gm equip <Slot> <Item>` | ein einzelnes Item jetzt anziehen; Item `remove` leert den Slot |
| `/gm naked` | alles ausziehen (Auto Equip geht aus) |
| `/gm lockstyle <Set>` · `off` | Lockstyle aus einem gespeicherten Set (Main bis Feet) |
| `/gm tp next` · `list` · `<Set>` | TP-Varianten |
| `/gm mode` | deine Modi auflisten |
| `/gm mode <Name>` | nächster Wert |
| `/gm mode <Name> <Wert>` | einen Wert setzen |
| `/gm lock <Slot>` · `/gm unlock <Slot\|all>` · `/gm locks` | Slot-Sperren |
| `/gm cast <Zauber> <Ziel>` | schlauer Zauber, siehe unten |
| `/gm prepare <Zauber>` | das Precast-Set eines Zaubers schon vorher anziehen |
| `/gm cancel` | ein wartendes Precast-Halten abbrechen |
| `/gm fastcast rules` · `all` | automatisches FastCast-Set nur für Zauber mit Regel oder für alle |
| `/gm check` | Items finden, die in einem falschen Slot gespeichert sind |
| `/gm env` | alles, was GearMaster gerade sieht (Wetter, Tag, HP, Ziel …) |
| `/gm overlay` | Status-Overlay an/aus |
| `/gm log on` · `off` · `clear` | Debug-Log (`data\<Charakter>\debug.log`) |
| `/gm batch on` · `off` · `all` | Verhalten des Set-Pakets (für Fortgeschrittene) |

### Schlauer Zauber: `/gm cast`
Schreib statt `/ma "Cure IV" <t>` in dein Makro:

```
/gm cast Cure IV <t>
```

GearMaster geht von der genannten Stufe abwärts und wirkt die erste, die
1. gelernt ist,
2. auf deiner **aktuellen** Stufe erlaubt ist (Haupt- oder Unterjob – auch bei **Level Sync**),
3. bereit ist (kein Recast),
4. mit deinem MP bezahlbar ist.

Beispiel: Cure IV → Cure III → Cure II → Cure. Im Chat steht, warum eine Stufe übersprungen wurde, z. B. `Cure III instead (Cure IV: needs 88 MP)` oder `Thunder III instead (Thunder IV: needs level 74 (you are 70))`. Geht gar nichts, wird nichts gesendet und du siehst `Nothing to cast …`.

- Funktioniert mit allen Zaubern mit Stufen (Cure, Curaga, Fire, Stone, Protect, Dia, Raise …).
- Anführungszeichen sind egal: `/gm cast "Cure IV" <me>` geht auch.
- Ziele: `<t>`, `<me>`, `<st>`, `<stpc>`, `<stnpc>`, `<stal>`, `<stpt>`, `<bt>`, `<lastst>`, `<ht>`, `<ft>`, `<scan>`, `<p0>`–`<p5>`, `<a10>`–`<a25>`. Ohne Ziel gilt `<t>`. Spielernamen als Ziel gehen bewusst nicht.
- Unter Manafont oder Manawell wird MP nicht geprüft.
- Job-Point-Zauber (z. B. Thunder VI) nur auf Stufe 99.
- GearMaster rechnet mit den MP-Kosten aus den Spieldaten. Senken Gear oder Buffs deine Kosten (Light Arts, Conserve MP …), geht es eventuell eine Stufe zu früh runter.
- Danach greifen deine normalen Precast-/Midcast-Regeln wie gewohnt.

### Makro-Beispiele
```
/gm mode Accuracy
/gm set Movement 30
/gm tp next
/gm lock rings
/gm lockstyle Glamour
/gm cast Curaga III <stpc>
```

## 12. Einstellungen und Status-Overlay

**Overlay** – eine kleine Textanzeige (Job, Zustand, aktives Set). Im Spiel klickst du durch sie hindurch.
- *Show overlay* an/aus (auch `/gm overlay`).
- Farbvorlagen oder eigene RGB-Farbe, Textgröße **Larger / Smaller**.
- Position mit **Left / Right / Up / Down** oder im Verschiebemodus: Box ziehen, dann *Finish moving overlay*.
- **Reset overlay defaults**.

**Equipment icons** – *Slot symbols* (gezeichnete Symbole) oder *FFXI item icons* (die echten Icons aus deinem Spiel).

Die Overlay-Einstellungen werden getrennt von deinen Sets gespeichert (`overlay.json`).

## 13. Backups

- Jede erfolgreiche Speicherung hebt automatisch bis zu **fünf** frühere Versionen auf.
- **BACKUPS** listet sie (neueste zuerst) mit der Anzahl der Sets. **Restore** → **Confirm restore** ersetzt deine Sets, Regeln, Buff-Regeln und Standardsets durch diese Version.
- Vor dem Wiederherstellen legt GearMaster eine Notfallkopie an: `data\<Charakter>\sets.json.pre-restore`.
- **Create backup now** legt ein Backup von Hand an – mach das vor großen Änderungen.
- **Import legacy sets into THIS character** – übernimmt Sets aus alten GearMaster-Versionen, die ohne Charakterordner gespeichert haben.
- Bewahre zusätzlich eine eigene Kopie des `data`-Ordners auf.

Beschädigte Dateien werden nie geladen: GearMaster prüft jede Datei, bevor es sie nutzt, und legt kaputte Dateien beiseite.

## 14. Augments

GearMaster zeigt die Augments deiner Items (z. B. „STR+10 Attack+15“) in den Item-Details. Es nutzt Augment-Definitionen, die von Packer übernommen wurden, und braucht keine zusätzliche Installation. Unbekannte oder serverspezifische Augments können als „nicht erkannt“ erscheinen – ihre Wirkung wird dann nicht angenommen.

## 15. Fehlersuche und häufige Fragen

**Es wechselt nichts automatisch.**
Schau in **ACTIONS → Overview**: Auto Equip muss ON sein. *Because* zeigt, was GearMaster will. Unter NEEDS ATTENTION siehst du Probleme. Auch `/gm status` hilft.

**Ein Slot wird nicht gewechselt.**
- Ist er gesperrt (`/gm locks`)? Ist er vom Spiel versiegelt (siehe Layers & Locks)?
- Liegt das Item im Mog Safe oder Storage? Nur Inventar und Wardrobes funktionieren. RESCAN klicken.
- Ist das Item im falschen Slot gespeichert? `/gm check`.
- Ist deine Stufe hoch genug für das Item (Level Sync)?

**„PARTIAL“ oder „waiting for server“ im Log.**
„waiting for server“ heißt, der Wechsel ist gesendet und die Bestätigung des Servers ist noch nicht da (für Sekundenbruchteile normal). PARTIAL nennt die Slots, die nicht angekommen sind – meist falscher Slot, fehlendes Item oder ein gesperrter Slot.

**Mein Midcast-Set kommt zu spät / zu früh.**
Mit Präzision ON wird Midcast direkt nach der Aktion gesendet. Beim „späten Midcast“ schau ins Debug-Log: `CAST TIME … (midcast on)` ist gut; `NOT on yet` → unter Advanced die Sekunden erhöhen.

**Ein Zauber ging nicht los.**
Das sollte mit 2.0 nicht passieren. Falls doch: `/gm log on`, wiederholen und die `debug.log` schicken.

**Ich will sehen, was GearMaster macht.**
`/gm log on` schreibt jeden Schritt mit Millisekunden in `data\<Charakter>\debug.log`. `/gm log clear` leert es, `/gm log off` stoppt es. `/gm env` zeigt Wetter, Tag, Mond, HP/MP/TP, Ziel, Buffs.

**Brauche ich zusätzlich LuAshitacast?**
Nein. Lass nicht beide gleichzeitig laufen – sie würden sich um dein Gear streiten.

**Schickt GearMaster etwas ins Internet?**
Nein. Es liest und schreibt nur Dateien in seinem eigenen Ordner und spricht über Ashita mit dem Spiel.

**Kann ich meine Sets teilen?**
Die Datei `data\<Charakter>\sets.json` enthält alles. Ein anderer Spieler braucht natürlich dieselben Items.

## 16. Umstieg von LuAshitacast

| LuAshitacast | GearMaster |
|---|---|
| `sets.Idle`, `sets.TP` | Sets im Set Maker, zugewiesen unter Idle & TP |
| `HandleDefault` | Idle & TP + Situationen mit Idle/Engaged/Resting |
| `HandlePrecast` / `HandleMidcast` | Spells & Abilities (Precast/Midcast) |
| `HandleWeaponskill`, `HandleAbility`, `HandleItem` | Weaponskills, Spells & Abilities, Ranged & Items |
| `HandlePreshot` / `HandleMidshot` | Ranged & Items |
| `if gData.GetPlayer().HPP < 50` | Situation mit „My HP % below 50“ |
| `gData.GetEnvironment().Weather` | Situation „Weather is“ / „Spell element matches“ |
| `gFunc.EquipSet` mit Priorität | Wechselreihenfolge Early/Normal/Late + HP/MP-sichere Reihenfolge |
| `gFunc.SetMidDelay` + `InterimEquipSet` | „Swap Midcast just before the spell finishes“ + Interim set (automatisch gemessen) |
| `gData.GetPetAction()` | Pet Actions |
| `action.Type == 'Blood Pact: Rage'` | Pet Actions → Box 1 |
| Variablen, umgeschaltet mit `/lac fwd` | Modes + `/gm mode` |
| `gFunc.LockSet`, `/lac disable` | `/gm set <Set> <Sekunden>`, Slot-Sperren |
| `/lac addset` | IMPORT EQUIPPED |
| `gFunc.ChangeActionId` (niedrigere Stufe) | `/gm cast` |

## 17. Grenzen, rechtliche Hinweise, Danksagung

- GearMaster wurde vor allem auf einem privaten Server mit Ashita v4 getestet. Retail und andere Server können abweichen (Pakete, Ressourcen).
- Die automatischen Wechsel hängen von deinen Regeln, deinen Items und dem Spielzustand ab; GearMaster kann keine Items anziehen, die du nicht dabeihast.
- Zusatzprogramme sind laut den Nutzungsbedingungen von Final Fantasy XI offiziell nicht erlaubt. Du nutzt Ashita und seine Addons auf eigenes Risiko.
- GearMaster ist ein inoffizielles Community-Addon. Es hat nichts mit Square Enix oder dem Ashita-Team zu tun und wird von ihnen nicht unterstützt.

**Danksagung**
- Autor: **Holyfreaky** – Idee, Gestaltung, Tests im Spiel.
- Entwickelt mit KI-Unterstützung (ChatGPT bis 1.5, Claude von Anthropic ab 1.6).
- Augment-Auswertung übernommen aus **Packer** von ThornyFFXI (GPL-3.0).
- Das Timing-Verhalten und kleine Datentabellen folgen **LuAshitacast** von ThornyFFXI (MIT).

**Lizenz:** GNU General Public License v3.0 – siehe `LICENSE` und `THIRD_PARTY_NOTICES.txt`. Du darfst GearMaster frei nutzen, teilen und verändern; veränderte Versionen müssen unter GPL-3.0 bleiben und die Danksagungen behalten.
