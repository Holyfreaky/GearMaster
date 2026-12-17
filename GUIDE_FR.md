# GearMaster – Guide complet (Français)

**Version 2.0.4 · Ashita v4 · Final Fantasy XI**
Par Holyfreaky · Gratuit et open source (GPL-3.0)

GearMaster crée tes sets d'équipement et les change automatiquement : idle, TP, weaponskills, sorts, capacités, familiers, buffs, météo, HP et bien plus. Tout se fait par clics dans une fenêtre en jeu. Tu n'as jamais besoin d'écrire une seule ligne de Lua.

GearMaster change l'équipement avec la même précision que LuAshitacast : l'équipement part vers le serveur **avant** l'action, l'équipement de midcast **juste après**, dans un ordre garanti.

L'interface de GearMaster est en anglais. Dans ce guide, les boutons et les pages portent donc leur nom anglais, tel que tu les vois en jeu.

---

## Sommaire

1. [Prérequis](#1-prérequis)
2. [Installer, mettre à jour, supprimer](#2-installer-mettre-à-jour-supprimer)
3. [Démarrage rapide en 10 minutes](#3-démarrage-rapide-en-10-minutes)
4. [La fenêtre principale](#4-la-fenêtre-principale)
5. [Set Maker – créer des sets](#5-set-maker--créer-des-sets)
6. [Equipment – tes objets](#6-equipment--tes-objets)
7. [Saved Sets – gérer les sets](#7-saved-sets--gérer-les-sets)
8. [Actions – changements automatiques](#8-actions--changements-automatiques)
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
9. [Comment GearMaster décide ce que tu portes](#9-comment-gearmaster-décide-ce-que-tu-portes)
10. [Le mode précision expliqué](#10-le-mode-précision-expliqué)
11. [Toutes les commandes et macros](#11-toutes-les-commandes-et-macros)
12. [Réglages et overlay d'état](#12-réglages-et-overlay-détat)
13. [Sauvegardes](#13-sauvegardes)
14. [Augments](#14-augments)
15. [Dépannage et questions fréquentes](#15-dépannage-et-questions-fréquentes)
16. [Si tu viens de LuAshitacast](#16-si-tu-viens-de-luashitacast)
17. [Limites, mentions légales, crédits](#17-limites-mentions-légales-crédits)

---

## 1. Prérequis

- Final Fantasy XI avec **Ashita v4**.
- Rien d'autre. GearMaster n'a besoin d'aucune bibliothèque supplémentaire.
- GearMaster a surtout été testé sur un serveur privé. Retail et d'autres serveurs peuvent se comporter différemment par endroits (voir [chapitre 17](#17-limites-mentions-légales-crédits)).

## 2. Installer, mettre à jour, supprimer

### Installer
1. Télécharge le ZIP de la version.
2. Décompresse-le. Tu obtiens un dossier `GearMaster`.
3. Copie ce dossier dans le dossier d'Ashita, sous `addons`, pour que le fichier se trouve ici :
   `Ashita\addons\GearMaster\GearMaster.lua`
4. En jeu, tape `/addon load gearmaster`.
5. Tape `/gm` pour ouvrir la fenêtre.

Pour charger GearMaster automatiquement, ajoute `/addon load gearmaster` à ton script de démarrage d'Ashita (par exemple `scripts\default.txt`).

### Mettre à jour
1. Tape `/addon unload gearmaster` en jeu.
2. Remplace l'ancien dossier `GearMaster` par le nouveau, **mais garde ton dossier `data`**. Il contient tous tes sets et toutes tes règles.
3. Tape `/addon load gearmaster`. `/gm status` affiche la version.

Les données enregistrées par toutes les anciennes versions continuent de fonctionner. Les données plus récentes qu'une ancienne version ne connaît pas sont simplement ignorées par celle-ci.

### Où sont stockées tes données
`Ashita\addons\GearMaster\data\<nom du personnage>\`

| Fichier | Contenu |
|---|---|
| `sets.json` | tous les sets, règles, sets par défaut, situations, modes |
| `sets.json.bak1` … `bak5` | sauvegardes automatiques des cinq derniers enregistrements |
| `overlay.json` | options de l'overlay et du timing |
| `debug.log` | seulement si tu actives le journal de débogage |

Chaque personnage a son propre dossier. Copie de temps en temps tout le dossier `data` dans un endroit sûr.

### Supprimer
`/addon unload gearmaster`, puis supprime le dossier `GearMaster`. Garde le dossier `data` si tu risques de revenir.

## 3. Démarrage rapide en 10 minutes

1. **Ouvre la fenêtre :** `/gm`.
2. **Charge tes objets :** onglet **EQUIPMENT**, clique sur **RESCAN**. GearMaster connaît maintenant tout ce qui se trouve dans ton inventaire et tes wardrobes.
3. **Crée un set d'idle :**
   - Onglet **SETMAKER**, clique sur **+ CREATE SET**, donne-lui un nom, par exemple `Idle`.
   - Clique sur un slot (par exemple Body), choisis un objet dans le catalogue à droite, clique sur **Equip selected**.
   - Remplis tous les slots voulus, puis enregistre.
   - Astuce : équipe d'abord le matériel en jeu et clique sur **IMPORT EQUIPPED** – tout ce que tu portes est copié dans un nouveau set.
4. **Crée un set de TP** de la même façon, par exemple `TP`.
5. **Attribue-les :** onglet **ACTIONS** → **Idle & TP** dans la barre latérale gauche. Choisis `Idle` pour Idle et `TP` pour Engaged (TP).
6. **Active Auto Equip :** **ACTIONS → Overview** → **AUTO EQUIP: ON** (ou tape `/gm auto on`).
7. Sors ton arme : ton set de TP s'équipe. Range-la : ton set d'idle revient.
8. **Premier weaponskill :** crée un set `Savage Blade`, puis **ACTIONS → Weaponskills**, choisis le weaponskill et le set, enregistre.
9. **Premier sort :** crée un set `FastCast` et un set `Cure`. **ACTIONS → Spells & Abilities**, choisis le sort `Cure IV`, `FastCast` comme Precast et `Cure` comme Midcast, puis clique sur **SAVE PRECAST + MIDCAST**.

C'est tout ce qu'il te faut au quotidien. Tout le reste rend GearMaster encore plus malin.

## 4. La fenêtre principale

`/gm` ouvre et ferme la fenêtre. En haut se trouvent six onglets :

| Onglet | Ce que tu y fais |
|---|---|
| **SETMAKER** | créer et modifier des sets slot par slot |
| **EQUIPMENT** | voir tous tes objets, chercher, lire les augments |
| **ACTIONS** | toutes les règles automatiques (le cœur de GearMaster) |
| **SAVED SETS** | tous tes sets triés par job ; modifier, vérifier, corriger |
| **SETTINGS** | overlay, icônes, affichage |
| **BACKUPS** | restaurer ou créer des sauvegardes |

L'en-tête affiche ton job actuel. Les règles et les sets appartiennent à un job ou à **Any** (tous les jobs).

Tu choisis toi-même la taille de la fenêtre ; GearMaster la mémorise. La ligne du bas affiche de courts messages d'état (par exemple « Set saved »).

## 5. Set Maker – créer des sets

Le Set Maker affiche les 16 slots d'équipement : Main, Sub, Range, Ammo, Head, Neck, Ear1, Ear2, Body, Hands, Ring1, Ring2, Back, Waist, Legs, Feet.

### Barre d'outils
- **+ CREATE SET** – un nouveau set vide.
- **DUPLICATE SET** – une copie du set actuel, par exemple pour faire une version Accuracy de ton set de TP.
- **IMPORT EQUIPPED** – un nouveau set avec exactement ce que tu portes en ce moment. Le moyen le plus rapide de créer des sets.

### Remplir un slot
1. Clique sur un slot.
2. À droite se trouve le **catalogue d'équipement** avec tout ce que tu possèdes. Avec le filtre de slot activé, il n'affiche que les objets qui vont dans ce slot. Utilise le champ de recherche pour trouver des objets par nom.
3. Sélectionne un objet et clique sur **Equip selected**.

GearMaster vérifie les données du jeu : un objet qui ne peut pas être porté dans le slot choisi est refusé, avec un message qui t'indique le bon slot (par exemple, un objet de cou ne peut pas aller dans Hands).

### Take off (retirer)
**Take off** marque un slot comme « doit être vide ». Quand le set est équipé, GearMaster retire l'objet de ce slot. Pratique par exemple pour un slot d'arme vide ou pour retirer un anneau qui bloque quelque chose.

Un slot simplement laissé vide, c'est autre chose : il signifie « ne pas toucher » – ce que tu portes à cet endroit reste en place.

### Ordre de changement (Early / Normal / Late)
Pour chaque slot, tu peux choisir quand l'objet est changé :
- **EARLY** – avant les autres (par exemple les armes qui doivent changer en premier).
- **NORMAL** – la valeur par défaut.
- **LATE** – après les autres.

Normalement, tu n'en as pas besoin : GearMaster met automatiquement les armes en premier et change l'équipement qui donne des HP/MP avant celui qui en retire, pour que tu ne perdes ni HP ni MP pendant le changement (voir [8.12](#812-advanced)).

### Enregistrer
Dans le Set Maker, chaque modification (**Equip selected**, **Clear slot**, **Take off**, job, catégorie) est enregistrée tout de suite – rien ne reste non enregistré. Si tu as tapé un nom pour un nouveau set, le job et la catégorie choisis valent seulement pour ce nouveau set ; le set chargé ne change pas. Dans l'éditeur de Saved Sets (chapitre 7), tu modifies un brouillon : si tu veux quitter avec des modifications non enregistrées, GearMaster te demande si tu veux enregistrer, abandonner ou continuer à modifier.

Le bouton **[-] Hide / [+] Show equipment catalog** masque le catalogue pour voir ton set en plus grand.

## 6. Equipment – tes objets

- **RESCAN** relit ton inventaire et toutes les wardrobes. GearMaster lit tout lui-même après la connexion et suit les changements de l'inventaire ; clique sur RESCAN si un objet manque dans la liste.
- Cherche par nom, filtre et clique sur un objet pour voir ses détails : emplacement (inventaire ou wardrobe), niveau, jobs et **augments** (voir [chapitre 14](#14-augments)).
- Les icônes des objets viennent directement de ton jeu.

GearMaster trouve les objets dans l'inventaire et dans toutes les wardrobes. Les objets du Mog Safe, du Storage ou du Locker ne peuvent pas être équipés ; GearMaster les signale comme manquants.

## 7. Saved Sets – gérer les sets

Tous les sets sont regroupés par job (et **Any** pour les sets partagés).

- Clique sur un set pour voir ses 16 slots.
- **EDIT SET** ouvre l'éditeur de set : clique sur un slot, cherche dans la liste des objets, remplace ou utilise **TAKE OFF**, choisis l'ordre de changement, puis **SAVE CHANGES**.
- **ITEM SEARCH / REPLACE** t'aide à trouver un objet dans tous les sets.
- **Delete** demande une confirmation. Un set encore utilisé (comme base d'un autre set, par une règle, un set par défaut ou une situation) ne peut pas être supprimé – GearMaster indique où il est utilisé pour que tu changes cela d'abord.

### Avertissement de mauvais slot
Si un objet est enregistré dans un slot où il ne peut pas être porté, ce slot a un **cadre rouge**, une ligne sous la grille des slots indique **WRONG SLOT: … belongs to …** et l'infobulle donne le bon slot. GearMaster n'envoie jamais un tel objet au serveur. Tu ne peux pas non plus enregistrer un set avec un mauvais slot – change ou vide d'abord le slot.

Tu peux vérifier tous les sets en une fois avec `/gm check` ou dans **ACTIONS → Advanced → SET CHECK**. Après le chargement, GearMaster prévient une fois dans le chat si quelque chose ne va pas.

## 8. Actions – changements automatiques

Ici, tu indiques à GearMaster **quand** porter **quel** set. À gauche se trouve une barre latérale avec toutes les pages :

| Groupe | Pages |
|---|---|
| EVERY DAY | Overview, Idle & TP, Weaponskills, Spells & Abilities, Pet Actions, Ranged & Items |
| SPECIAL CASES | Buff Sets, Situations, Modes, Layers & Locks |
| TOOLS | All my rules, Advanced |

Un clic ouvre une page. La page actuelle est marquée par `>`.

### 8.1 Overview

- **AUTO EQUIP: ON/OFF** – interrupteur général de tous les changements automatiques.
- **PRECISION: ON/OFF** – l'ordre des paquets comme dans LuAshitacast (recommandé : ON, voir [chapitre 10](#10-le-mode-précision-expliqué)).
- **RIGHT NOW**
  - *State* : Idle, Engaged ou Resting.
  - *Wearing* : le set que GearMaster veut te faire porter maintenant.
  - *Because* : pourquoi – par exemple « Normal Idle set », « Situation … », « Buff … », « Pet out (Carbuncle) », « Pet move Predator Claws ».
  - *Gear* : si le serveur a confirmé tous les slots.
  - *Last action* : ce que tu as fait en dernier et ce que GearMaster a équipé.
- **Cartes** – une par domaine avec un court résumé. Un clic ouvre la page.
- **NEEDS ATTENTION** – tout ce que tu devrais corriger : objets dans un mauvais slot (avec **Open set**, qui ouvre directement le set dans Saved Sets), problèmes d'équipement, Auto Equip désactivé.

### 8.2 Idle & TP

- **Idle** – porté quand tu restes sans rien faire.
- **Engaged (TP)** – porté quand ton arme est sortie.
- **Resting** – porté pendant le repos (`/heal`). Seulement si tu en choisis un.

**Variantes de TP :** enregistre plusieurs sets de TP (par exemple `TP Normal`, `TP Accuracy`, `TP Hybrid`) et passe de l'un à l'autre avec une seule macro : `/gm tp next`. **Use** en active un, **Remove** le retire de la liste. `/gm tp list` les affiche tous, `/gm tp <nom du set>` en choisit un directement.

**ADVANCED / Commands & aftercast** (replié) : une liste de commandes, la dernière information d'aftercast, **Equip current default now** et **Reset pending action** pour les urgences.

### 8.3 Weaponskills

1. Choisis le weaponskill (ou « tous les weaponskills »).
2. Choisis le set et le job (ton job ou Any).
3. Enregistre.

Une règle avec un nom précis l'emporte toujours sur « tous ». Avoir plusieurs règles pour différents weaponskills est normal : une pour Savage Blade, une pour Requiescat, une pour tous les autres.

### 8.4 Spells & Abilities

Choisis le type : **Spell** (sort), **Job Ability** ou **Pet Ability**.

#### Sorts : Precast et Midcast
- **Precast** est porté pendant le lancement du sort : Fast Cast, Quick Magic.
- **Midcast** est porté pendant l'incantation, quand l'effet du sort est calculé : puissance, attaque magique, précision, puissance de soin, durée d'amélioration…

1. **Rule scope** : un **sort précis** (par exemple `Cure IV`) ou un **groupe de sorts** (une compétence magique : Healing, Enhancing, Enfeebling, Elemental, Dark, Divine, Blue Magic, Summoning, Ninjutsu, Singing, Geomancy).
2. Choisis le **set de Precast** et le **set de Midcast**. Laisse une phase sur *None* pour l'effacer.
3. Clique sur **SAVE PRECAST + MIDCAST**.

Une règle pour un sort précis l'emporte sur une règle de groupe. Exemple : groupe *Healing Magic* → `Cure Potency`, mais `Cursna` → `Cursna Set`.

**Fast Cast automatique :** si tu as un set nommé `FastCast` (ou `Fast Cast`, `Fast_Cast`), GearMaster l'utilise comme Precast pour tout sort sans règle de Precast propre. `/gm fastcast rules` limite cela aux sorts qui ont une règle ; `/gm fastcast all` le réactive pour tous.

#### Midcast tardif avec set intermédiaire
Sous le set de Midcast se trouve **Swap Midcast just before the spell finishes**. Alors :
- Pendant l'incantation, tu portes le set de Precast – ou un **Interim set** (set intermédiaire) que tu choisis (par exemple dégâts subis réduits, interruption des sorts réduite).
- Juste avant la fin du sort, le set de Midcast s'équipe.

GearMaster **mesure** lui-même le temps d'incantation réel de chaque sort (début → fin, le plus court des cinq derniers). Fast Cast, les buffs et ta connexion sont donc déjà pris en compte. La **première** incantation d'un sort après le chargement utilise le timing normal pendant la mesure ; à partir de la deuxième, le changement est tardif. Le nombre de secondes avant la fin se règle dans **Advanced** (0,8 s par défaut). Dans le journal de débogage, `CAST TIME … (midcast on)` confirme que tout a fonctionné.

Fast Cast compte toujours pleinement : le set de Precast part vers le serveur **avant** le sort, le set intermédiaire juste après.

#### Job Abilities et Pet Abilities
**Rule scope** : une **action précise** ou **All actions of this type** (toutes de ce type). Choisis le set et le job, clique sur **SAVE RULE**.

Pour les Blood Pacts et les techniques Ready, il existe un moyen plus simple sur la page **Pet Actions**.

### 8.5 Pet Actions

Pour SMN, BST, PUP, GEO, DRG – tout ce qui concerne les familiers sur une seule page.

**Ligne d'état** en haut : quel familier est sorti, quelle technique il utilise en ce moment (et le set porté pour elle), et la dernière technique vue.

#### Tant qu'un familier est sorti
- **Idle (any pet)** – ton set d'idle tant qu'un familier, quel qu'il soit, est sorti (par exemple l'équipement de perpetuation).
- **Engaged (any pet)** – ton set de TP tant qu'un familier est sorti.
- **Idle with <familier>** – apparaît quand un familier est sorti : son propre set d'idle (par exemple un pour Carbuncle). Tous les sets par familier sont listés dessous, **x** en retire un.
- *(normal set)* désactive à nouveau ce point.

Quand le familier est renvoyé ou meurt, tes sets normaux reviennent en 0,3 seconde environ.

#### Encadré 1 – Quand tu utilises la commande
Équipement de délai pour ta propre commande :
- SMN : **All Blood Pacts: Rage** et **All Blood Pacts: Ward**.
- BST : **All Ready moves**.

Choisis un set – c'est tout. GearMaster reconnaît le groupe grâce aux données de la capacité dans le jeu (comme LuAshitacast), tu n'as donc pas besoin d'ajouter chaque Blood Pact. Release, Assault, Retreat et les commandes semblables ne reçoivent **pas** le set de délai. Une règle précise dans Spells & Abilities (par exemple Elemental Siphon) l'emporte toujours.

#### Encadré 2 – Pendant que le familier exécute la technique
L'équipement qui améliore la technique du familier : dégâts des Blood Pacts, Blood Pacts magiques, dégâts des Ready, équipement d'automate ou de luopan.
1. **All moves** (toutes) ou **One move** (une seule).
2. Pour une technique : tape le nom ou clique sur **Last** pour reprendre la dernière technique utilisée par ton familier.
3. Choisis le set et le job, clique sur **+ ADD RULE**.

GearMaster voit dans les données du jeu quand ton familier **commence** la technique et porte le set jusqu'à ce qu'il ait fini (au maximum 4 secondes pour les capacités, temps d'incantation + 1 seconde pour les sorts de familier).

#### Tableau des règles
À droite se trouvent toutes les règles de familier : *When* (ta commande / le familier exécute), *Move*, *Set*, *Job*. La règle utilisée en ce moment est en vert avec `>`. **Edit** charge une règle dans l'encadré 2 : **SAVE CHANGES**, **REMOVE** ou **CANCEL**.

Une configuration SMN typique :
| Quoi | Set |
|---|---|
| Idle (any pet) | Perpetuation |
| Idle with Carbuncle | Perpetuation + équipement Carbuncle |
| All Blood Pacts: Rage | BP Delay |
| All Blood Pacts: Ward | BP Delay |
| Le familier exécute : toutes les techniques | BP Physical |
| Le familier exécute : Flaming Crush | BP Hybrid |

### 8.6 Ranged & Items

**Attaque à distance**
- **Preshot** – porté quand tu commences à tirer : Snapshot, Rapid Shot.
- **Midshot** – porté pendant que le tir vole : précision à distance, attaque à distance, dégâts.

Choisis les deux et clique sur **SAVE RANGED SETS**.

**Objets**
L'équipement porté pendant que tu utilises un objet – par exemple un set Holy Water, ou de l'équipement qui améliore les potions. Tape le nom de l'objet, ou coche **All items** pour une règle qui vaut pour tous les objets. **ADD ITEM RULE**, **Remove**. **EDIT RULE** dans *All my rules* remplit ce formulaire avec la règle choisie.

### 8.7 Buff Sets

Un set porté tant qu'un buff (ou un debuff) est sur toi – par exemple **Doom** → ton set de Doom, **Sleep** → un set qui te réveille, **Sublimation** → une pièce de refresh.

1. Cherche le buff par son nom (le numéro se remplit automatiquement ; tu peux aussi taper le numéro).
2. Choisis le set et le job (ou partagé pour tous les jobs).
3. **Add buff rule**.

Les sets de buff s'appliquent entre les actions ; le precast et le midcast fonctionnent normalement.

### 8.8 Situations

Les situations sont la partie la plus puissante de GearMaster : « Quand **ceci** se produit et que **cela** est vrai, porte **ce** set. » Cela remplace tout ce que les utilisateurs de LuAshitacast écrivent en `if … then` dans Lua.

#### La liste (à gauche)
Chaque situation est affichée sous forme de phrase, par exemple :
> When I am Idle
> and HP% < 50
> wear PDT

- **ACTIVE NOW** (vert) – c'est cette situation qui est portée en ce moment.
- **conditions met** – ses conditions sont vraies, mais une autre situation gagne ou l'état (Idle/Engaged …) ne correspond pas.
- **waiting** – les conditions ne sont pas remplies en ce moment.
- **OFF** – désactivée avec la case à cocher.
- L'importance (Low/Normal/High) est affichée à côté.
- **Edit** charge la situation dans le constructeur à droite.
- **+ NEW** en commence une nouvelle.

#### Le constructeur (à droite) – trois étapes

**1 WHEN** – ce qui déclenche la vérification :
| Bouton | Signification |
|---|---|
| Idle / Engaged / Resting | ton état |
| Any state | toujours |
| Weaponskill | quand tu utilises un weaponskill |
| Ability | quand tu utilises une capacité de job |
| Spell start | precast du sort |
| Spell midcast | midcast du sort |
| More… → Pet Ability, Pet Action, Ranged Preshot, Ranged Midshot, Item | |

Pour les actions, tu peux taper un nom sous **Which one** (vide = toutes). Pour les sorts, un groupe fonctionne aussi, par exemple `Elemental Magic`. Pour *Pet Action*, c'est le nom de la technique utilisée par ton familier.

**2 AND ALSO** – n'ajoute que les conditions dont tu as besoin. Chaque groupe a son propre menu **+** :

| Groupe | Conditions |
|---|---|
| **+ Me** (moi) | My HP % below/above · My MP % below/above · My TP below/above · MP % after this spell below · My level below (level sync) · My subjob is · Buff active · Buff missing · Buff stacks (nom + au moins) · Main weapon contains |
| **+ Target** (cible) | Target HP % below/above · Distance below/above · Target name contains · Action is used on (Self / Ally / Enemy) |
| **+ Weather & Day** | Weather is (un bouton par élément, plusieurs à la fois, « double only ») · Day is · Spell element matches (météo ou jour – pour les Obis et autres) |
| **+ Time & Moon** | Time of day (jour / nuit) · Vana'diel hours de–à · Moon phase · Moon % below/above |
| **+ Pet** | Pet is (active / none) · Pet HP % below/above · Pet TP above |
| **+ Party & Zone** | Party members below/above · Zone name contains |
| **+ Mode** | Mode is (tes propres interrupteurs, voir [8.9](#89-modes)) |

Chaque ligne de condition affiche immédiatement **now … yes/no** – tu vois donc tout de suite si elle est vraie en ce moment. **X** la retire.

À partir de deux conditions, tu choisis **all of them** (toutes, ET) ou **any one** (une seule suffit, OU).

Remarques :
- *Hours* utilise l'horloge de Vana'diel ; « de 20 à 4 » passe par minuit.
- *Action is used on* et *MP % after this spell* ne fonctionnent qu'avec des déclencheurs d'action (sorts, capacités, objets).
- *Weather is* : par exemple Fire + Ice + Thunder pour ton set de nuke ; **None** = pas de météo ; **double only** = météo double uniquement.

**3 THEN WEAR** – choisis le set et l'importance **Low / Normal / High**. Si plusieurs situations s'appliquent, la plus importante l'emporte ; à importance égale, celle qui a le plus de conditions. Les anciennes situations avec un numéro de priorité personnalisé le conservent (affiché « custom »).

Pour *Spell midcast*, tu as en plus **Swap Midcast just before the spell finishes** avec un set intermédiaire (voir [8.4](#84-spells--abilities)).

En bas, la phrase complète est affichée à nouveau avec **Conditions right now: yes/no**. **SAVE SITUATION** / **SAVE CHANGES**, **Cancel**, **Delete** (demande « Really delete? »). Chaque condition ajoutée a besoin d'une valeur – une condition vide est refusée (retire-la avec **X**). Si tu changes de job pendant la modification, le brouillon est abandonné pour qu'il n'écrase jamais une situation de l'autre job.

#### Exemples
| Objectif | WHEN | AND ALSO | THEN WEAR |
|---|---|---|---|
| Set de réduction de dégâts quand les HP sont bas | Idle | My HP % below 50 | PDT · High |
| Obi pour les nukes avec la bonne météo ou le bon jour | Spell midcast, `Elemental Magic` | Spell element matches: Weather or day | Nuke + Obi |
| Vitesse de déplacement en ville | Idle | Zone name contains `Jeuno` | Town |
| TP Accuracy quand un mode est actif | Engaged | Mode is `Accuracy=High` | TP Acc |
| Refresh seulement la nuit | Idle | Time of day: Night · My MP % below 80 | Refresh |
| Cure sur toi-même | Spell midcast, `Cure IV` | Action is used on: Self | Cure Self |
| Équipement de level sync | Engaged | My level below 76 | TP Sync |

### 8.9 Modes

Un mode est ton propre interrupteur, par exemple *Accuracy* avec les valeurs *Normal, Mid, High*, ou *Weapon* avec *Sword, Club*. Tu l'utilises dans les situations comme condition **Mode is**.

- **NEW MODE** : un nom (lettres, chiffres, - et _, sans espace) et des valeurs séparées par des virgules, par exemple `Normal, Mid, High`. **ADD MODE**.
- Clique sur une valeur pour changer.
- Macros : `/gm mode Accuracy` (valeur suivante) ou `/gm mode Accuracy High` (une valeur fixe).
- Les modes reprennent leur première valeur après un rechargement ou un changement de job.
- Jusqu'à 20 modes par job, de 2 à 12 valeurs chacun.

### 8.10 Layers & Locks

**Verrouillage de slots** – un slot verrouillé garde son objet actuel ; les changements automatiques l'ignorent jusqu'à ce que tu le déverrouilles. Clique sur le bouton d'un slot pour le verrouiller ou le déverrouiller, **UNLOCK ALL** libère tout. Commandes : `/gm lock <slot>`, `/gm unlock <slot|all>`, `/gm locks`. Noms de slots : main, sub, range, ammo, head, neck, ear1, ear2, body, hands, ring1, ring2, back, waist, legs, feet et les groupes ears, rings, weapons, armor, all.

Usage typique : verrouiller le slot d'anneau pendant que tu utilises un anneau de téléportation ou d'expérience.

**Encumbrance (scellé)** – les slots que le jeu scelle en ce moment (par exemple par un effet d'encumbrance) sont affichés en rouge. GearMaster les ignore automatiquement jusqu'à ce que le sceau disparaisse.

**Layered sets (sets en couches)** – donne une **base** à un set. Le set n'a alors besoin que des slots qu'il change. Exemple : base `TP`, couche `TP Acc` ne change que le cou, les anneaux et les pieds. Si tu modifies quelque chose dans `TP`, `TP Acc` suit automatiquement. La base peut aussi *suivre ton set par défaut actif* (ce qui est porté en ce moment comme Idle/TP). **RESULT WHEN EQUIPPED** affiche les 16 slots finaux. GearMaster empêche les boucles (un set ne peut pas être sa propre base).

### 8.11 All my rules

Toutes les règles de ton job et les règles partagées dans une seule liste, sous forme de tuiles. Clique sur une tuile pour voir les détails, **EDIT RULE** l'ouvre sur sa page (avec **< BACK TO ALL MY RULES**), **DELETE** demande une confirmation.

### 8.12 Advanced

- **Precision mode** (recommandé ON) – voir [chapitre 10](#10-le-mode-précision-expliqué).
- **Late midcast: seconds before the end** – de 0,3 à 2,5 s, 0,8 s par défaut. Plus haut = plus sûr en cas de lag.
- **HP/MP-safe swap order** (recommandé ON) – les armes d'abord, puis l'équipement qui donne des HP/MP avant celui qui en retire.
- **Set packet (0x51)** – combien de slots sont envoyés dans un seul paquet. La valeur par défaut convient à presque tout le monde. Commande : `/gm batch on|off|all`.
- **SET CHECK** – liste chaque objet enregistré dans un slot où il ne peut pas être porté.
- **Variantes de TP**, **diagnostic** (dernière action, sort, analyse des buffs) – informations pour le dépannage.

## 9. Comment GearMaster décide ce que tu portes

Entre les actions (de la priorité la plus haute à la plus basse) :
1. Un **set maintenu** (`/gm set <set> <secondes>`) – les règles sont en pause.
2. La **technique de ton familier** (Pet Actions, encadré 2).
3. Les **situations** dont les conditions sont remplies (High > Normal > Low ; à égalité, celle avec le plus de conditions l'emporte).
4. Le set de **Resting** pendant le repos.
5. Les **sets de buff**.
6. Les sets **familier sorti** (Idle/Engaged avec familier).
7. Ton set normal d'**Idle** / de **TP** (ou la variante de TP active).

Pendant une action :
1. Les situations avec un déclencheur d'action (par exemple *Spell midcast* + conditions).
2. Une règle avec le nom exact (par exemple `Cure IV`).
3. Les groupes (Blood Pact: Rage/Ward, Ready ; groupes de sorts comme Healing Magic).
4. « Toutes les actions de ce type ».
5. Pour les sorts sans règle de Precast : le set `FastCast`.

Par-dessus tout : les **slots verrouillés** et les **slots scellés** ne sont jamais touchés, et les **couches** sont résolues en leurs 16 slots finaux.

Après l'action (quand le serveur la signale comme terminée ou interrompue), GearMaster revient au set de la première liste.

## 10. Le mode précision expliqué

Sans précaution particulière, un addon change l'équipement quand il *voit* que tu utilises une action. C'est souvent trop tard – le serveur a déjà calculé Fast Cast ou le weaponskill avec ton ancien équipement.

Avec le **mode précision ON**, GearMaster fait comme LuAshitacast :
1. Il retient un instant ton paquet d'action.
2. Il envoie l'équipement de precast.
3. Il envoie ton action.
4. Il envoie l'équipement de midcast (ou le set intermédiaire pour le midcast tardif).

Le serveur reçoit tout exactement dans cet ordre. Fast Cast compte pleinement, les sorts démarrent 0,3 à 0,4 s plus tôt qu'avec la méthode classique, et les sorts instantanés ont déjà leur équipement de midcast.

GearMaster ne bloque jamais un paquet « à moitié » : il décide d'abord, puis bloque, ainsi aucun sort n'est perdu. Si le même paquet arrive deux fois en 1,5 seconde (par exemple si tu appuies plusieurs fois sur une macro), le doublon est ignoré.

`/gm precision on|off` l'active ou le désactive. Avec OFF, tu retrouves le timing classique de la version 1.5.

## 11. Toutes les commandes et macros

Toutes les commandes commencent par `/gm`. Elles fonctionnent dans les macros.

| Commande | Ce qu'elle fait |
|---|---|
| `/gm` | ouvrir / fermer la fenêtre |
| `/gm help` | courte liste des commandes dans le chat |
| `/gm status` | version, job, état, set actif, Auto Equip, précision |
| `/gm auto on` · `off` · (vide = basculer) | Auto Equip |
| `/gm precision on` · `off` | mode précision |
| `/gm set <set>` | porter un set maintenant |
| `/gm set <set> <secondes>` | porter un set et le maintenir (règles en pause), par exemple `/gm set Movement 30`. Un set dont le nom finit par un nombre (p. ex. `Alpha 2`) est d'abord cherché par son nom complet. `/gm set <set>` pendant un maintien remplace le set maintenu pour le temps restant. |
| `/gm set off` | arrêter le maintien |
| `/gm equip <slot> <objet>` | porter un seul objet maintenant ; l'objet `remove` vide le slot |
| `/gm naked` | tout retirer (Auto Equip se désactive) |
| `/gm lockstyle <set>` · `off` | lockstyle à partir d'un set enregistré (de Main à Feet) |
| `/gm tp next` · `list` · `<set>` | variantes de TP |
| `/gm mode` | lister tes modes |
| `/gm mode <nom>` | valeur suivante |
| `/gm mode <nom> <valeur>` | définir une valeur |
| `/gm lock <slot>` · `/gm unlock <slot\|all>` · `/gm locks` | verrouillage de slots |
| `/gm cast <sort> <cible>` | incantation intelligente, voir ci-dessous |
| `/gm prepare <sort>` | équiper à l'avance le set de precast d'un sort |
| `/gm cancel` | annuler un maintien de precast en attente |
| `/gm fastcast rules` · `all` | set FastCast automatique seulement pour les sorts avec règle, ou pour tous |
| `/gm check` | trouver les objets enregistrés dans un mauvais slot |
| `/gm env` | tout ce que GearMaster voit en ce moment (météo, jour, HP, cible…) |
| `/gm overlay` | overlay d'état on/off |
| `/gm log on` · `off` · `clear` | journal de débogage (`data\<personnage>\debug.log`) |
| `/gm batch on` · `off` · `all` | comportement du paquet de set (utilisateurs avancés) |

### Incantation intelligente : `/gm cast`
Écris ceci dans ta macro à la place de `/ma "Cure IV" <t>` :

```
/gm cast Cure IV <t>
```

GearMaster descend à partir du niveau indiqué et lance le premier sort qui est :
1. appris,
2. autorisé à ton niveau **actuel** (job principal ou secondaire – aussi en **level sync**),
3. prêt (pas de recast),
4. payable avec tes MP.

Exemple : Cure IV → Cure III → Cure II → Cure. Le chat t'indique pourquoi un niveau a été sauté, par exemple `Cure III instead (Cure IV: needs 88 MP)` ou `Thunder III instead (Thunder IV: needs level 74 (you are 70))`. Si rien n'est possible, rien n'est envoyé et tu vois `Nothing to cast …`.

- Fonctionne avec tous les sorts à niveaux (Cure, Curaga, Fire, Stone, Protect, Dia, Raise…).
- Les guillemets n'ont pas d'importance : `/gm cast "Cure IV" <me>` fonctionne aussi.
- Cibles : `<t>`, `<me>`, `<st>`, `<stpc>`, `<stnpc>`, `<stal>`, `<stpt>`, `<bt>`, `<lastst>`, `<ht>`, `<ft>`, `<scan>`, `<p0>`–`<p5>`, `<a10>`–`<a25>`. Sans cible, `<t>` est utilisé. Les noms de joueurs comme cible ne sont volontairement pas autorisés.
- Sous Manafont ou Manawell, les MP ne sont pas vérifiés.
- Les sorts de job points (par exemple Thunder VI) seulement au niveau 99.
- GearMaster utilise le coût en MP des données du jeu. Si ton équipement ou tes buffs réduisent tes coûts (Light Arts, Conserve MP…), il peut descendre d'un niveau trop tôt.
- Ensuite, tes règles normales de precast/midcast s'appliquent comme d'habitude.

### Exemples de macros
```
/gm mode Accuracy
/gm set Movement 30
/gm tp next
/gm lock rings
/gm lockstyle Glamour
/gm cast Curaga III <stpc>
```

## 12. Réglages et overlay d'état

**Overlay** – un petit affichage de texte (job, état, set actif). En jeu, les clics passent au travers.
- *Show overlay* on/off (aussi `/gm overlay`).
- Couleurs prédéfinies ou ta propre couleur RVB, taille du texte **Larger / Smaller**.
- Position avec **Left / Right / Up / Down** ou en mode déplacement : fais glisser la boîte, puis *Finish moving overlay*.
- **Reset overlay defaults**.

**Equipment icons** – *Slot symbols* (symboles dessinés) ou *FFXI item icons* (les vraies icônes de ton jeu).

Les réglages de l'overlay sont enregistrés séparément de tes sets (`overlay.json`).

## 13. Sauvegardes

- Chaque enregistrement réussi conserve automatiquement jusqu'à **cinq** versions précédentes.
- **BACKUPS** les liste (la plus récente en premier) avec le nombre de sets de chacune. **Restore** → **Confirm restore** remplace tes sets, règles, règles de buff et sets par défaut par cette version.
- Avant une restauration, GearMaster garde une copie de secours : `data\<personnage>\sets.json.pre-restore`.
- **Create backup now** crée une sauvegarde à la main – fais-le avant de gros changements.
- **Import legacy sets into THIS character** – reprend les sets d'anciennes versions de GearMaster qui enregistraient sans dossier de personnage.
- Garde aussi ta propre copie du dossier `data`.

Les fichiers endommagés ne sont jamais chargés : GearMaster vérifie chaque fichier avant de l'utiliser et met de côté les fichiers abîmés.

## 14. Augments

GearMaster affiche les augments de tes objets (par exemple « STR+10 Attack+15 ») dans les détails de l'équipement. Il utilise des définitions d'augments adaptées de Packer et n'a besoin d'aucune installation supplémentaire. Les augments inconnus ou propres à un serveur peuvent apparaître comme non identifiés – leur effet n'est alors pas supposé.

## 15. Dépannage et questions fréquentes

**Rien ne change automatiquement.**
Regarde **ACTIONS → Overview** : Auto Equip doit être sur ON. *Because* montre ce que veut GearMaster. NEEDS ATTENTION affiche les problèmes. `/gm status` aide aussi.

**Un slot n'est pas changé.**
- Est-il verrouillé (`/gm locks`) ? Est-il scellé par le jeu (voir Layers & Locks) ?
- L'objet est-il dans le Mog Safe ou le Storage ? Seuls l'inventaire et les wardrobes fonctionnent. Clique sur RESCAN.
- L'objet est-il enregistré dans un mauvais slot ? `/gm check`.
- Ton niveau est-il suffisant pour l'objet (level sync) ?

**« PARTIAL » ou « waiting for server » dans le journal.**
« waiting for server » signifie que le changement a été envoyé et que la confirmation du serveur n'est pas encore arrivée (normal pendant une fraction de seconde). PARTIAL liste les slots qui ne sont pas arrivés – le plus souvent un mauvais slot, un objet manquant ou un slot verrouillé.

**Mon set de midcast arrive trop tard / trop tôt.**
Avec la précision sur ON, le midcast est envoyé juste après l'action. Pour le « midcast tardif », regarde le journal de débogage : `CAST TIME … (midcast on)` est bon ; `NOT on yet` → augmente les secondes dans Advanced.

**Un sort n'est pas parti.**
Cela ne devrait pas arriver avec la version 2.0. Si c'est le cas : `/gm log on`, recommence et envoie le `debug.log`.

**Je veux voir ce que fait GearMaster.**
`/gm log on` écrit chaque étape avec les millisecondes dans `data\<personnage>\debug.log`. `/gm log clear` le vide, `/gm log off` l'arrête. `/gm env` affiche la météo, le jour, la lune, les HP/MP/TP, la cible et les buffs.

**Ai-je aussi besoin de LuAshitacast ?**
Non. N'utilise pas les deux en même temps – ils se disputeraient ton équipement.

**GearMaster envoie-t-il quelque chose sur Internet ?**
Non. Il lit et écrit uniquement des fichiers dans son propre dossier et communique avec le jeu via Ashita.

**Puis-je partager mes sets ?**
Le fichier `data\<personnage>\sets.json` contient tout. Un autre joueur aura bien sûr besoin des mêmes objets.

## 16. Si tu viens de LuAshitacast

| LuAshitacast | GearMaster |
|---|---|
| `sets.Idle`, `sets.TP` | sets dans le Set Maker, attribués dans Idle & TP |
| `HandleDefault` | Idle & TP + situations avec Idle/Engaged/Resting |
| `HandlePrecast` / `HandleMidcast` | Spells & Abilities (Precast/Midcast) |
| `HandleWeaponskill`, `HandleAbility`, `HandleItem` | Weaponskills, Spells & Abilities, Ranged & Items |
| `HandlePreshot` / `HandleMidshot` | Ranged & Items |
| `if gData.GetPlayer().HPP < 50` | situation avec « My HP % below 50 » |
| `gData.GetEnvironment().Weather` | situation « Weather is » / « Spell element matches » |
| `gFunc.EquipSet` avec priorité | ordre de changement Early/Normal/Late + ordre sûr pour HP/MP |
| `gFunc.SetMidDelay` + `InterimEquipSet` | « Swap Midcast just before the spell finishes » + Interim set (mesuré automatiquement) |
| `gData.GetPetAction()` | Pet Actions |
| `action.Type == 'Blood Pact: Rage'` | Pet Actions → encadré 1 |
| variables basculées avec `/lac fwd` | Modes + `/gm mode` |
| `gFunc.LockSet`, `/lac disable` | `/gm set <set> <secondes>`, verrouillage de slots |
| `/lac addset` | IMPORT EQUIPPED |
| `gFunc.ChangeActionId` (niveau inférieur) | `/gm cast` |

## 17. Limites, mentions légales, crédits

- GearMaster a surtout été testé sur un serveur privé avec Ashita v4. Retail et d'autres serveurs peuvent différer (paquets, ressources).
- Les changements automatiques dépendent de tes règles, de tes objets et de l'état du jeu ; GearMaster ne peut pas équiper des objets que tu n'as pas sur toi.
- Les conditions d'utilisation de Final Fantasy XI n'autorisent pas officiellement les outils tiers. Tu utilises Ashita et ses addons à tes propres risques.
- GearMaster est un addon communautaire non officiel. Il n'est ni affilié ni approuvé par Square Enix ou l'équipe d'Ashita.

**Crédits**
- Auteur : **Holyfreaky** – idée, conception, tests en jeu.
- Développé avec l'aide de l'IA (ChatGPT jusqu'à la 1.5, Claude d'Anthropic à partir de la 1.6).
- Décodage des augments adapté de **Packer** de ThornyFFXI (GPL-3.0).
- Le comportement du timing et de petites tables de données suivent **LuAshitacast** de ThornyFFXI (MIT).

**Licence :** GNU General Public License v3.0 – voir `LICENSE` et `THIRD_PARTY_NOTICES.txt`. Tu peux utiliser, partager et modifier GearMaster librement ; les versions modifiées doivent rester sous GPL-3.0 et conserver les crédits.
