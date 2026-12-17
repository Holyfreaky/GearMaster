# GearMaster – Guía completa (Español)

**Versión 2.0.4 · Ashita v4 · Final Fantasy XI**
Por Holyfreaky · Gratis y de código abierto (GPL-3.0)

GearMaster crea tus sets de equipo y los cambia automáticamente: idle, TP, weaponskills, hechizos, habilidades, mascotas, buffs, clima, HP y mucho más. Todo se hace con clics en una ventana dentro del juego. No necesitas escribir ni una sola línea de Lua.

GearMaster cambia el equipo con la misma precisión que LuAshitacast: el equipo llega al servidor **antes** de la acción y el equipo de midcast **justo después**, en un orden garantizado.

La interfaz de GearMaster está en inglés. Por eso, en esta guía los botones y las páginas aparecen con su nombre en inglés, tal como los ves en el juego.

---

## Contenido

1. [Requisitos](#1-requisitos)
2. [Instalar, actualizar, eliminar](#2-instalar-actualizar-eliminar)
3. [Inicio rápido en 10 minutos](#3-inicio-rápido-en-10-minutos)
4. [La ventana principal](#4-la-ventana-principal)
5. [Set Maker – crear sets](#5-set-maker--crear-sets)
6. [Equipment – tus objetos](#6-equipment--tus-objetos)
7. [Saved Sets – gestionar sets](#7-saved-sets--gestionar-sets)
8. [Actions – cambios automáticos](#8-actions--cambios-automáticos)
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
9. [Cómo decide GearMaster qué llevas](#9-cómo-decide-gearmaster-qué-llevas)
10. [El modo de precisión explicado](#10-el-modo-de-precisión-explicado)
11. [Todos los comandos y macros](#11-todos-los-comandos-y-macros)
12. [Ajustes y overlay de estado](#12-ajustes-y-overlay-de-estado)
13. [Copias de seguridad](#13-copias-de-seguridad)
14. [Augments](#14-augments)
15. [Solución de problemas y preguntas frecuentes](#15-solución-de-problemas-y-preguntas-frecuentes)
16. [Si vienes de LuAshitacast](#16-si-vienes-de-luashitacast)
17. [Límites, avisos legales, créditos](#17-límites-avisos-legales-créditos)

---

## 1. Requisitos

- Final Fantasy XI con **Ashita v4**.
- Nada más. GearMaster no necesita bibliotecas adicionales.
- GearMaster se ha probado sobre todo en un servidor privado. Retail y otros servidores pueden comportarse de forma distinta en algunos puntos (ver [capítulo 17](#17-límites-avisos-legales-créditos)).

## 2. Instalar, actualizar, eliminar

### Instalar
1. Descarga el ZIP de la versión.
2. Descomprímelo. Obtienes una carpeta llamada `GearMaster`.
3. Copia esta carpeta en la carpeta de Ashita, dentro de `addons`, de modo que el archivo quede aquí:
   `Ashita\addons\GearMaster\GearMaster.lua`
4. En el juego escribe `/addon load gearmaster`.
5. Escribe `/gm` para abrir la ventana.

Para que GearMaster se cargue automáticamente, añade `/addon load gearmaster` a tu script de inicio de Ashita (por ejemplo `scripts\default.txt`).

### Actualizar
1. Escribe `/addon unload gearmaster` en el juego.
2. Sustituye la carpeta `GearMaster` antigua por la nueva, **pero conserva tu carpeta `data`**. Ahí están todos tus sets y reglas.
3. Escribe `/addon load gearmaster`. `/gm status` muestra la versión.

Los datos guardados de todas las versiones anteriores siguen funcionando. Los datos más nuevos que una versión antigua no conoce simplemente se ignoran.

### Dónde se guardan tus datos
`Ashita\addons\GearMaster\data\<nombre del personaje>\`

| Archivo | Contenido |
|---|---|
| `sets.json` | todos los sets, reglas, sets por defecto, situaciones, modos |
| `sets.json.bak1` … `bak5` | copias automáticas de los últimos cinco guardados |
| `overlay.json` | opciones del overlay y de tiempos |
| `debug.log` | solo si activas el registro de depuración |

Cada personaje tiene su propia carpeta. Copia de vez en cuando toda la carpeta `data` a un lugar seguro.

### Eliminar
`/addon unload gearmaster` y después borra la carpeta `GearMaster`. Conserva la carpeta `data` si quizá vuelvas a usarlo.

## 3. Inicio rápido en 10 minutos

1. **Abre la ventana:** `/gm`.
2. **Carga tus objetos:** pestaña **EQUIPMENT**, haz clic en **RESCAN**. GearMaster ya conoce todo lo que hay en tu inventario y en tus wardrobes.
3. **Crea un set de idle:**
   - Pestaña **SETMAKER**, haz clic en **+ CREATE SET** y dale un nombre, por ejemplo `Idle`.
   - Haz clic en un slot (por ejemplo Body), elige un objeto del catálogo de la derecha y haz clic en **Equip selected**.
   - Rellena todos los slots que quieras y guarda.
   - Consejo: ponte primero el equipo en el juego y haz clic en **IMPORT EQUIPPED**; así se copia todo lo que llevas en un set nuevo.
4. **Crea un set de TP** de la misma forma, por ejemplo `TP`.
5. **Asígnalos:** pestaña **ACTIONS** → **Idle & TP** en la barra lateral izquierda. Elige `Idle` para Idle y `TP` para Engaged (TP).
6. **Activa Auto Equip:** **ACTIONS → Overview** → **AUTO EQUIP: ON** (o escribe `/gm auto on`).
7. Saca el arma: se pone tu set de TP. Guárdala: vuelve tu set de idle.
8. **Primer weaponskill:** crea un set `Savage Blade`, luego **ACTIONS → Weaponskills**, elige el weaponskill y el set, guarda.
9. **Primer hechizo:** crea un set `FastCast` y un set `Cure`. **ACTIONS → Spells & Abilities**, elige el hechizo `Cure IV`, `FastCast` como Precast y `Cure` como Midcast, y haz clic en **SAVE PRECAST + MIDCAST**.

Con esto tienes todo lo necesario para el día a día. Todo lo demás hace a GearMaster aún más inteligente.

## 4. La ventana principal

`/gm` abre y cierra la ventana. Arriba hay seis pestañas:

| Pestaña | Qué haces allí |
|---|---|
| **SETMAKER** | crear y cambiar sets slot a slot |
| **EQUIPMENT** | ver todos tus objetos, buscar, leer augments |
| **ACTIONS** | todas las reglas automáticas (el corazón de GearMaster) |
| **SAVED SETS** | todos tus sets ordenados por job; editar, comprobar, corregir |
| **SETTINGS** | overlay, iconos, visualización |
| **BACKUPS** | restaurar o crear copias de seguridad |

La cabecera muestra tu job actual. Las reglas y los sets pertenecen a un job o a **Any** (todos los jobs).

El tamaño de la ventana lo eliges tú; GearMaster lo recuerda. La línea inferior muestra mensajes de estado breves (por ejemplo "Set saved").

## 5. Set Maker – crear sets

El Set Maker muestra los 16 slots de equipo: Main, Sub, Range, Ammo, Head, Neck, Ear1, Ear2, Body, Hands, Ring1, Ring2, Back, Waist, Legs, Feet.

### Barra de herramientas
- **+ CREATE SET** – un set nuevo y vacío.
- **DUPLICATE SET** – una copia del set actual, por ejemplo para hacer una versión de precisión (Accuracy) de tu set de TP.
- **IMPORT EQUIPPED** – un set nuevo con exactamente lo que llevas puesto. La forma más rápida de crear sets.

### Rellenar un slot
1. Haz clic en un slot.
2. A la derecha está el **catálogo de equipo** con todo lo que tienes. Con el filtro de slot activado solo verás objetos que encajan en ese slot. Usa el campo de búsqueda para encontrar objetos por nombre.
3. Selecciona un objeto y haz clic en **Equip selected**.

GearMaster comprueba los datos del juego: un objeto que no se puede llevar en el slot elegido se rechaza con un mensaje que te indica el slot correcto (por ejemplo, un objeto de cuello no puede ir en Hands).

### Take off (quitar)
**Take off** marca un slot como "debe quedar vacío". Al ponerse el set, GearMaster quita el objeto de ese slot. Útil, por ejemplo, para un slot de arma vacío o para quitar un anillo que bloquea algo.

Un slot simplemente vacío es otra cosa: significa "no tocar"; lo que lleves ahí se queda puesto.

### Orden de cambio (Early / Normal / Late)
Para cada slot puedes elegir cuándo se cambia el objeto:
- **EARLY** – antes que los demás (por ejemplo armas que deben cambiar primero).
- **NORMAL** – el valor por defecto.
- **LATE** – después de los demás.

Normalmente no lo necesitas: GearMaster pone automáticamente primero las armas y cambia el equipo que da HP/MP antes que el que lo quita, para que no pierdas HP ni MP al cambiar (ver [8.12](#812-advanced)).

### Guardar
En el Set Maker cada cambio (**Equip selected**, **Clear slot**, **Take off**, job, categoría) se guarda al momento: no queda nada sin guardar. Si has escrito un nombre para un set nuevo, el job y la categoría que elijas son solo para ese set nuevo; el set cargado no cambia. En el editor de Saved Sets (capítulo 7) editas un borrador: si intentas salir con cambios sin guardar, GearMaster te pregunta si quieres guardar, descartar o seguir editando.

El botón **[-] Hide / [+] Show equipment catalog** oculta el catálogo para ver tu set más grande.

## 6. Equipment – tus objetos

- **RESCAN** vuelve a leer tu inventario y todos los wardrobes. GearMaster lo lee todo por sí mismo al conectarte y sigue los cambios del inventario; haz clic en RESCAN si falta un objeto en la lista.
- Busca por nombre, filtra y haz clic en un objeto para ver sus detalles: ubicación (inventario o wardrobe), nivel, jobs y **augments** (ver [capítulo 14](#14-augments)).
- Los iconos de los objetos vienen directamente de tu juego.

GearMaster encuentra objetos en el inventario y en todos los wardrobes. Los objetos del Mog Safe, Storage o Locker no se pueden equipar; GearMaster los indica como que faltan.

## 7. Saved Sets – gestionar sets

Todos los sets están agrupados por job (y **Any** para los sets compartidos).

- Haz clic en un set para ver sus 16 slots.
- **EDIT SET** abre el editor de sets: haz clic en un slot, busca en la lista de objetos, sustituye o usa **TAKE OFF**, elige el orden de cambio y luego **SAVE CHANGES**.
- **ITEM SEARCH / REPLACE** te ayuda a encontrar un objeto en todos los sets.
- **Delete** pide confirmación. Un set que todavía se usa (como base de otro set, en una regla, un set por defecto o una situación) no se puede borrar: GearMaster muestra dónde se usa para que lo cambies primero.

### Aviso de slot incorrecto
Si un objeto está guardado en un slot donde no se puede llevar, ese slot tiene un **marco rojo**, bajo la rejilla de slots aparece **WRONG SLOT: … belongs to …** y el tooltip indica el slot correcto. GearMaster nunca envía ese objeto al servidor. Tampoco puedes guardar un set con un slot incorrecto: cambia o vacía antes el slot.

Puedes revisar todos los sets a la vez con `/gm check` o en **ACTIONS → Advanced → SET CHECK**. Después de cargar, GearMaster avisa una vez en el chat si algo está mal.

## 8. Actions – cambios automáticos

Aquí le dices a GearMaster **cuándo** llevar **qué** set. A la izquierda hay una barra lateral con todas las páginas:

| Grupo | Páginas |
|---|---|
| EVERY DAY | Overview, Idle & TP, Weaponskills, Spells & Abilities, Pet Actions, Ranged & Items |
| SPECIAL CASES | Buff Sets, Situations, Modes, Layers & Locks |
| TOOLS | All my rules, Advanced |

Un clic abre una página. La página actual está marcada con `>`.

### 8.1 Overview

- **AUTO EQUIP: ON/OFF** – interruptor general de todos los cambios automáticos.
- **PRECISION: ON/OFF** – el orden de paquetes como en LuAshitacast (recomendado: ON, ver [capítulo 10](#10-el-modo-de-precisión-explicado)).
- **RIGHT NOW**
  - *State*: Idle, Engaged o Resting.
  - *Wearing*: el set que GearMaster quiere que lleves ahora.
  - *Because*: por qué; por ejemplo "Normal Idle set", "Situation …", "Buff …", "Pet out (Carbuncle)", "Pet move Predator Claws".
  - *Gear*: si el servidor confirmó todos los slots.
  - *Last action*: lo último que hiciste y lo que GearMaster equipó.
- **Tarjetas** – una por área con un resumen corto. Un clic abre la página.
- **NEEDS ATTENTION** – todo lo que deberías corregir: objetos en un slot incorrecto (con **Open set**, que abre el set directamente en Saved Sets), problemas de equipo, Auto Equip desactivado.

### 8.2 Idle & TP

- **Idle** – se lleva cuando estás parado.
- **Engaged (TP)** – se lleva con el arma desenfundada.
- **Resting** – se lleva mientras descansas (`/heal`). Solo si eliges uno.

**Variantes de TP:** registra varios sets de TP (por ejemplo `TP Normal`, `TP Accuracy`, `TP Hybrid`) y cambia entre ellos con una sola macro: `/gm tp next`. **Use** activa uno, **Remove** lo quita de la lista. `/gm tp list` los muestra todos, `/gm tp <nombre del set>` elige uno directamente.

**ADVANCED / Commands & aftercast** (plegado): una lista de comandos, la última información de aftercast, **Equip current default now** y **Reset pending action** para emergencias.

### 8.3 Weaponskills

1. Elige el weaponskill (o "todos los weaponskills").
2. Elige el set y el job (tu job o Any).
3. Guarda.

Una regla con un nombre concreto siempre gana a "todos". Es normal tener varias reglas para distintos weaponskills: una para Savage Blade, otra para Requiescat y otra para todos los demás.

### 8.4 Spells & Abilities

Elige el tipo: **Spell** (hechizo), **Job Ability** o **Pet Ability**.

#### Hechizos: Precast y Midcast
- **Precast** se lleva mientras se inicia el hechizo: Fast Cast, Quick Magic.
- **Midcast** se lleva mientras se lanza el hechizo y se calcula su efecto: potencia, ataque mágico, precisión, poder de curación, duración de mejora…

1. **Rule scope**: un **hechizo concreto** (por ejemplo `Cure IV`) o un **grupo de hechizos** (una habilidad mágica: Healing, Enhancing, Enfeebling, Elemental, Dark, Divine, Blue Magic, Summoning, Ninjutsu, Singing, Geomancy).
2. Elige el **set de Precast** y el **set de Midcast**. Deja una fase en *None* para borrarla.
3. Haz clic en **SAVE PRECAST + MIDCAST**.

Una regla para un hechizo concreto gana a una regla de grupo. Ejemplo: grupo *Healing Magic* → `Cure Potency`, pero `Cursna` → `Cursna Set`.

**Fast Cast automático:** si tienes un set llamado `FastCast` (o `Fast Cast`, `Fast_Cast`), GearMaster lo usa como Precast para todo hechizo sin regla de Precast propia. `/gm fastcast rules` lo limita a los hechizos con regla; `/gm fastcast all` lo vuelve a activar para todos.

#### Midcast tardío con set intermedio
Bajo el set de Midcast encontrarás **Swap Midcast just before the spell finishes**. Entonces:
- Durante el lanzamiento llevas el set de Precast, o un **Interim set** (set intermedio) que elijas (por ejemplo menos daño recibido, menos interrupción de hechizos).
- Justo antes de que termine el hechizo se pone el set de Midcast.

GearMaster **mide** por sí mismo el tiempo real de lanzamiento de cada hechizo (inicio → fin, el más corto de los cinco últimos). Así ya están incluidos Fast Cast, los buffs y tu conexión. El **primer** lanzamiento de un hechizo tras cargar usa el tiempo normal mientras se mide; a partir del segundo, el cambio es tardío. Cuántos segundos antes del final se ajusta en **Advanced** (por defecto 0,8 s). En el registro de depuración, `CAST TIME … (midcast on)` confirma que ha funcionado.

Fast Cast sigue contando por completo: el set de Precast llega al servidor **antes** del hechizo y el set intermedio justo después.

#### Job Abilities y Pet Abilities
**Rule scope**: una **acción concreta** o **All actions of this type** (todas las de este tipo). Elige el set y el job y haz clic en **SAVE RULE**.

Para Blood Pacts y movimientos Ready hay una forma más sencilla en la página **Pet Actions**.

### 8.5 Pet Actions

Para SMN, BST, PUP, GEO, DRG: todo lo relacionado con mascotas en una página.

**Línea de estado** arriba: qué mascota está fuera, qué movimiento está haciendo ahora (y el set que se lleva para ello) y el último movimiento visto.

#### Mientras haya una mascota fuera
- **Idle (any pet)** – tu set de idle mientras haya cualquier mascota fuera (por ejemplo equipo de perpetuation).
- **Engaged (any pet)** – tu set de TP mientras haya una mascota fuera.
- **Idle with <mascota>** – aparece cuando hay una mascota fuera: su propio set de idle (por ejemplo uno para Carbuncle). Todos los sets por mascota aparecen debajo; **x** quita uno.
- *(normal set)* vuelve a desactivar el punto.

Cuando la mascota se retira o muere, tus sets normales vuelven en unos 0,3 segundos.

#### Recuadro 1 – Cuando usas el comando
Equipo de delay para tu propio comando:
- SMN: **All Blood Pacts: Rage** y **All Blood Pacts: Ward**.
- BST: **All Ready moves**.

Elige un set y listo. GearMaster reconoce el grupo por los datos de la habilidad en el juego (como LuAshitacast), así que no tienes que añadir cada Blood Pact. Release, Assault, Retreat y comandos parecidos **no** reciben el set de delay. Una regla concreta en Spells & Abilities (por ejemplo Elemental Siphon) sigue ganando.

#### Recuadro 2 – Mientras la mascota realiza el movimiento
Equipo que mejora el movimiento de la mascota: daño de Blood Pact, Blood Pacts mágicos, daño de Ready, equipo de autómata o de luopan.
1. **All moves** (todos) o **One move** (uno).
2. Para un movimiento: escribe el nombre o haz clic en **Last** para tomar el último movimiento que usó tu mascota.
3. Elige el set y el job y haz clic en **+ ADD RULE**.

GearMaster ve en los datos del juego cuándo tu mascota **empieza** el movimiento y lleva el set hasta que termina (como máximo 4 segundos en habilidades, tiempo de lanzamiento + 1 segundo en hechizos de mascota).

#### Tabla de reglas
A la derecha están todas las reglas de mascota: *When* (tu comando / la mascota ejecuta), *Move*, *Set*, *Job*. La regla que se usa ahora mismo está en verde con `>`. **Edit** carga una regla en el recuadro 2: **SAVE CHANGES**, **REMOVE** o **CANCEL**.

Una configuración típica de SMN:
| Qué | Set |
|---|---|
| Idle (any pet) | Perpetuation |
| Idle with Carbuncle | Perpetuation + equipo de Carbuncle |
| All Blood Pacts: Rage | BP Delay |
| All Blood Pacts: Ward | BP Delay |
| La mascota ejecuta: todos los movimientos | BP Physical |
| La mascota ejecuta: Flaming Crush | BP Hybrid |

### 8.6 Ranged & Items

**Ataque a distancia**
- **Preshot** – se lleva al empezar a disparar: Snapshot, Rapid Shot.
- **Midshot** – se lleva mientras vuela el disparo: precisión a distancia, ataque a distancia, daño.

Elige ambos y haz clic en **SAVE RANGED SETS**.

**Objetos**
Equipo que se lleva mientras usas un objeto, por ejemplo un set de Holy Water o equipo que mejora las pociones. Escribe el nombre del objeto o marca **All items** para una regla que valga para todos los objetos. **ADD ITEM RULE**, **Remove**. **EDIT RULE** en *All my rules* rellena este formulario con la regla elegida.

### 8.7 Buff Sets

Un set que se lleva mientras tengas un buff (o debuff), por ejemplo **Doom** → tu set de Doom, **Sleep** → un set que te despierta, **Sublimation** → una pieza de refresh.

1. Busca el buff por nombre (el número se rellena solo; también puedes escribir el número).
2. Elige el set y el job (o compartido para todos los jobs).
3. **Add buff rule**.

Los sets de buff se aplican entre acciones; el precast y el midcast funcionan con normalidad.

### 8.8 Situations

Las situaciones son la parte más potente de GearMaster: "Cuando ocurra **esto** y **aquello** sea cierto, lleva **este** set". Sustituye todo lo que los usuarios de LuAshitacast escriben como `if … then` en Lua.

#### La lista (izquierda)
Cada situación aparece como una frase, por ejemplo:
> When I am Idle
> and HP% < 50
> wear PDT

- **ACTIVE NOW** (verde): esta situación es la que llevas puesta ahora.
- **conditions met**: sus condiciones se cumplen, pero gana otra situación o el estado (Idle/Engaged …) no encaja.
- **waiting** – las condiciones no se cumplen ahora.
- **OFF** – desactivada con la casilla.
- Al lado se muestra la importancia (Low/Normal/High).
- **Edit** carga la situación en el constructor de la derecha.
- **+ NEW** empieza una nueva.

#### El constructor (derecha) – tres pasos

**1 WHEN** – qué inicia la comprobación:
| Botón | Significado |
|---|---|
| Idle / Engaged / Resting | tu estado |
| Any state | siempre |
| Weaponskill | cuando usas un weaponskill |
| Ability | cuando usas una habilidad de job |
| Spell start | precast del hechizo |
| Spell midcast | midcast del hechizo |
| More… → Pet Ability, Pet Action, Ranged Preshot, Ranged Midshot, Item | |

En las acciones puedes escribir un nombre en **Which one** (vacío = todos). En los hechizos también vale un grupo, por ejemplo `Elemental Magic`. En *Pet Action* es el nombre del movimiento que usa tu mascota.

**2 AND ALSO** – añade solo las condiciones que necesites. Cada grupo tiene su propio menú **+**:

| Grupo | Condiciones |
|---|---|
| **+ Me** (yo) | My HP % below/above · My MP % below/above · My TP below/above · MP % after this spell below · My level below (level sync) · My subjob is · Buff active · Buff missing · Buff stacks (nombre + al menos) · Main weapon contains |
| **+ Target** (objetivo) | Target HP % below/above · Distance below/above · Target name contains · Action is used on (Self / Ally / Enemy) |
| **+ Weather & Day** | Weather is (un botón por elemento, varios a la vez, "double only") · Day is · Spell element matches (clima o día, para Obis y similares) |
| **+ Time & Moon** | Time of day (día / noche) · Vana'diel hours de–a · Moon phase · Moon % below/above |
| **+ Pet** | Pet is (active / none) · Pet HP % below/above · Pet TP above |
| **+ Party & Zone** | Party members below/above · Zone name contains |
| **+ Mode** | Mode is (tus propios interruptores, ver [8.9](#89-modes)) |

Cada línea de condición muestra al instante **now … yes/no**, así ves enseguida si se cumple ahora. **X** la quita.

Con dos o más condiciones eliges **all of them** (todas, Y) o **any one** (basta una, O).

Notas:
- *Hours* usa el reloj de Vana'diel; "de 20 a 4" pasa por la medianoche.
- *Action is used on* y *MP % after this spell* solo funcionan con disparadores de acción (hechizos, habilidades, objetos).
- *Weather is*: por ejemplo Fire + Ice + Thunder para tu set de nuke; **None** = sin clima; **double only** = solo clima doble.

**3 THEN WEAR** – elige el set y la importancia **Low / Normal / High**. Si se cumplen varias situaciones, gana la más importante; con la misma importancia, la que tiene más condiciones. Las situaciones antiguas con un número de prioridad propio lo conservan (se muestra como "custom").

En *Spell midcast* además tienes **Swap Midcast just before the spell finishes** con set intermedio (ver [8.4](#84-spells--abilities)).

Abajo aparece de nuevo la frase completa con **Conditions right now: yes/no**. **SAVE SITUATION** / **SAVE CHANGES**, **Cancel**, **Delete** (pregunta "Really delete?"). Cada condición añadida necesita un valor; una vacía se rechaza (quítala con **X**). Si cambias de job mientras editas, el borrador se descarta para que nunca sobrescriba una situación del otro job.

#### Ejemplos
| Objetivo | WHEN | AND ALSO | THEN WEAR |
|---|---|---|---|
| Set de reducción de daño con poco HP | Idle | My HP % below 50 | PDT · High |
| Obi para nukes con clima o día a favor | Spell midcast, `Elemental Magic` | Spell element matches: Weather or day | Nuke + Obi |
| Velocidad de movimiento en la ciudad | Idle | Zone name contains `Jeuno` | Town |
| TP de precisión con un modo activo | Engaged | Mode is `Accuracy=High` | TP Acc |
| Refresh solo de noche | Idle | Time of day: Night · My MP % below 80 | Refresh |
| Cure sobre ti mismo | Spell midcast, `Cure IV` | Action is used on: Self | Cure Self |
| Equipo para level sync | Engaged | My level below 76 | TP Sync |

### 8.9 Modes

Un modo es tu propio interruptor, por ejemplo *Accuracy* con los valores *Normal, Mid, High*, o *Weapon* con *Sword, Club*. Lo usas en las situaciones como condición **Mode is**.

- **NEW MODE**: nombre (letras, números, - y _, sin espacios) y valores separados por comas, por ejemplo `Normal, Mid, High`. **ADD MODE**.
- Haz clic en un valor para cambiarlo.
- Macros: `/gm mode Accuracy` (valor siguiente) o `/gm mode Accuracy High` (un valor fijo).
- Los modos empiezan en su primer valor tras recargar o cambiar de job.
- Hasta 20 modos por job, con 2–12 valores cada uno.

### 8.10 Layers & Locks

**Bloqueo de slots** – un slot bloqueado conserva su objeto actual; los cambios automáticos lo saltan hasta que lo desbloquees. Haz clic en el botón de un slot para bloquearlo o desbloquearlo; **UNLOCK ALL** lo libera todo. Comandos: `/gm lock <slot>`, `/gm unlock <slot|all>`, `/gm locks`. Nombres de slot: main, sub, range, ammo, head, neck, ear1, ear2, body, hands, ring1, ring2, back, waist, legs, feet y los grupos ears, rings, weapons, armor, all.

Uso típico: bloquear el slot de anillo mientras usas un anillo de teletransporte o de experiencia.

**Encumbrance (sellado)** – los slots que el juego sella en ese momento (por ejemplo por un efecto de encumbrance) se muestran en rojo. GearMaster los salta automáticamente hasta que desaparece el sello.

**Layered sets (sets por capas)** – asigna a un set una **base**. El set solo necesita entonces los slots que cambia. Ejemplo: base `TP`, capa `TP Acc` solo cambia cuello, anillos y pies. Si cambias algo en `TP`, `TP Acc` lo sigue automáticamente. La base también puede *seguir tu set por defecto activo* (lo que se lleva ahora como Idle/TP). **RESULT WHEN EQUIPPED** muestra los 16 slots finales. GearMaster evita bucles (un set no puede ser su propia base).

### 8.11 All my rules

Todas las reglas de tu job y las reglas compartidas en una lista de tarjetas. Haz clic en una tarjeta para ver detalles; **EDIT RULE** la abre en su página (con **< BACK TO ALL MY RULES**); **DELETE** pide confirmación.

### 8.12 Advanced

- **Precision mode** (recomendado ON) – ver [capítulo 10](#10-el-modo-de-precisión-explicado).
- **Late midcast: seconds before the end** – de 0,3 a 2,5 s, por defecto 0,8 s. Más alto = más seguro con lag.
- **HP/MP-safe swap order** (recomendado ON) – primero las armas y luego el equipo que da HP/MP antes que el que lo quita.
- **Set packet (0x51)** – cuántos slots se envían en un solo paquete. El valor por defecto sirve para casi todos. Comando: `/gm batch on|off|all`.
- **SET CHECK** – lista cada objeto guardado en un slot donde no se puede llevar.
- **Variantes de TP**, **diagnóstico** (última acción, hechizo, escaneo de buffs) – información para resolver problemas.

## 9. Cómo decide GearMaster qué llevas

Entre acciones (de mayor a menor prioridad):
1. Un **set retenido** (`/gm set <set> <segundos>`): las reglas se pausan.
2. El **movimiento de tu mascota** (Pet Actions, recuadro 2).
3. **Situaciones** cuyas condiciones se cumplen (High > Normal > Low; en caso de empate gana la que tiene más condiciones).
4. Set de **Resting** al descansar.
5. **Sets de buff**.
6. Sets de **mascota fuera** (Idle/Engaged con mascota).
7. Tu set normal de **Idle** / **TP** (o la variante de TP activa).

Durante una acción:
1. Situaciones con disparador de acción (por ejemplo *Spell midcast* + condiciones).
2. Una regla con el nombre exacto (por ejemplo `Cure IV`).
3. Grupos (Blood Pact: Rage/Ward, Ready; grupos de hechizos como Healing Magic).
4. "Todas las acciones de este tipo".
5. En hechizos sin regla de Precast: el set `FastCast`.

Por encima de todo: los **slots bloqueados** y los **slots sellados** nunca se tocan, y las **capas** se resuelven en sus 16 slots finales.

Tras la acción (cuando el servidor la indica como terminada o interrumpida), GearMaster vuelve al set de la primera lista.

## 10. El modo de precisión explicado

Sin precauciones especiales, un addon cambia el equipo cuando *ve* que usas una acción. A menudo es demasiado tarde: el servidor ya calculó Fast Cast o el weaponskill con tu equipo anterior.

Con el **modo de precisión ON**, GearMaster lo hace como LuAshitacast:
1. Retiene un momento tu paquete de acción.
2. Envía el equipo de precast.
3. Envía tu acción.
4. Envía el equipo de midcast (o el set intermedio en el midcast tardío).

El servidor lo recibe todo exactamente en este orden. Fast Cast cuenta por completo, los hechizos empiezan 0,3–0,4 s antes que con el método clásico y los hechizos instantáneos ya tienen puesto su equipo de midcast.

GearMaster nunca bloquea un paquete "a medias": primero decide y luego bloquea, así no se pierde ningún hechizo. Si el mismo paquete llega dos veces en 1,5 segundos (por ejemplo si pulsas una macro repetidamente), el duplicado se ignora.

`/gm precision on|off` lo activa o desactiva. Con OFF obtienes el tiempo clásico de la versión 1.5.

## 11. Todos los comandos y macros

Todos los comandos empiezan por `/gm`. Funcionan en macros.

| Comando | Qué hace |
|---|---|
| `/gm` | abrir / cerrar la ventana |
| `/gm help` | lista corta de comandos en el chat |
| `/gm status` | versión, job, estado, set activo, Auto Equip, precisión |
| `/gm auto on` · `off` · (vacío = alternar) | Auto Equip |
| `/gm precision on` · `off` | modo de precisión |
| `/gm set <set>` | ponerse un set ahora |
| `/gm set <set> <segundos>` | ponerse un set y retenerlo (las reglas se pausan), por ejemplo `/gm set Movement 30`. Un set cuyo nombre termina en un número (p. ej. `Alpha 2`) se busca primero por su nombre completo. `/gm set <set>` durante una retención cambia el set retenido por el tiempo restante. |
| `/gm set off` | terminar la retención |
| `/gm equip <slot> <objeto>` | ponerse un objeto ahora; el objeto `remove` vacía el slot |
| `/gm naked` | quitárselo todo (Auto Equip se desactiva) |
| `/gm lockstyle <set>` · `off` | lockstyle a partir de un set guardado (Main a Feet) |
| `/gm tp next` · `list` · `<set>` | variantes de TP |
| `/gm mode` | listar tus modos |
| `/gm mode <nombre>` | valor siguiente |
| `/gm mode <nombre> <valor>` | fijar un valor |
| `/gm lock <slot>` · `/gm unlock <slot\|all>` · `/gm locks` | bloqueo de slots |
| `/gm cast <hechizo> <objetivo>` | lanzamiento inteligente, ver abajo |
| `/gm prepare <hechizo>` | ponerse de antemano el set de precast de un hechizo |
| `/gm cancel` | cancelar una retención de precast en espera |
| `/gm fastcast rules` · `all` | set FastCast automático solo para hechizos con regla, o para todos |
| `/gm check` | encontrar objetos guardados en un slot incorrecto |
| `/gm env` | todo lo que GearMaster ve ahora (clima, día, HP, objetivo…) |
| `/gm overlay` | overlay de estado on/off |
| `/gm log on` · `off` · `clear` | registro de depuración (`data\<personaje>\debug.log`) |
| `/gm batch on` · `off` · `all` | comportamiento del paquete de set (usuarios avanzados) |

### Lanzamiento inteligente: `/gm cast`
Escribe esto en tu macro en lugar de `/ma "Cure IV" <t>`:

```
/gm cast Cure IV <t>
```

GearMaster baja desde el nivel que indicas y lanza el primero que:
1. hayas aprendido,
2. esté permitido en tu nivel **actual** (job principal o de apoyo, también con **level sync**),
3. esté listo (sin recast),
4. puedas pagar con tu MP.

Ejemplo: Cure IV → Cure III → Cure II → Cure. El chat te dice por qué se saltó un nivel, por ejemplo `Cure III instead (Cure IV: needs 88 MP)` o `Thunder III instead (Thunder IV: needs level 74 (you are 70))`. Si no es posible ninguno, no se envía nada y ves `Nothing to cast …`.

- Funciona con todos los hechizos con niveles (Cure, Curaga, Fire, Stone, Protect, Dia, Raise…).
- Las comillas no importan: `/gm cast "Cure IV" <me>` también funciona.
- Objetivos: `<t>`, `<me>`, `<st>`, `<stpc>`, `<stnpc>`, `<stal>`, `<stpt>`, `<bt>`, `<lastst>`, `<ht>`, `<ft>`, `<scan>`, `<p0>`–`<p5>`, `<a10>`–`<a25>`. Sin objetivo se usa `<t>`. Los nombres de jugadores como objetivo no se permiten a propósito.
- Con Manafont o Manawell no se comprueba el MP.
- Los hechizos de job points (por ejemplo Thunder VI) solo a nivel 99.
- GearMaster usa el coste de MP de los datos del juego. Si el equipo o los buffs reducen tus costes (Light Arts, Conserve MP…), puede bajar un nivel demasiado pronto.
- Después se aplican tus reglas normales de precast/midcast como siempre.

### Ejemplos de macros
```
/gm mode Accuracy
/gm set Movement 30
/gm tp next
/gm lock rings
/gm lockstyle Glamour
/gm cast Curaga III <stpc>
```

## 12. Ajustes y overlay de estado

**Overlay** – un pequeño texto en pantalla (job, estado, set activo). Durante el juego, los clics lo atraviesan.
- *Show overlay* on/off (también `/gm overlay`).
- Colores predefinidos o tu propio color RGB, tamaño de texto **Larger / Smaller**.
- Posición con **Left / Right / Up / Down** o modo de mover: arrastra el recuadro y luego *Finish moving overlay*.
- **Reset overlay defaults**.

**Equipment icons** – *Slot symbols* (símbolos dibujados) o *FFXI item icons* (los iconos reales de tu juego).

Los ajustes del overlay se guardan por separado de tus sets (`overlay.json`).

## 13. Copias de seguridad

- Cada guardado correcto conserva automáticamente hasta **cinco** versiones anteriores.
- **BACKUPS** las lista (la más reciente primero) con el número de sets de cada una. **Restore** → **Confirm restore** sustituye tus sets, reglas, reglas de buff y sets por defecto por esa versión.
- Antes de restaurar, GearMaster guarda una copia de emergencia: `data\<personaje>\sets.json.pre-restore`.
- **Create backup now** crea una copia a mano; hazlo antes de cambios grandes.
- **Import legacy sets into THIS character** – recupera sets de versiones antiguas de GearMaster que guardaban sin carpeta de personaje.
- Guarda también tu propia copia de la carpeta `data`.

Los archivos dañados nunca se cargan: GearMaster comprueba cada archivo antes de usarlo y aparta los que están rotos.

## 14. Augments

GearMaster muestra los augments de tus objetos (por ejemplo "STR+10 Attack+15") en los detalles del equipo. Usa definiciones de augments adaptadas de Packer y no necesita ninguna instalación adicional. Los augments desconocidos o específicos de un servidor pueden aparecer como no identificados; en ese caso no se supone su efecto.

## 15. Solución de problemas y preguntas frecuentes

**No cambia nada automáticamente.**
Mira **ACTIONS → Overview**: Auto Equip debe estar en ON. *Because* muestra lo que quiere GearMaster. En NEEDS ATTENTION ves los problemas. `/gm status` también ayuda.

**Un slot no se cambia.**
- ¿Está bloqueado (`/gm locks`)? ¿Lo ha sellado el juego (ver Layers & Locks)?
- ¿Está el objeto en el Mog Safe o en Storage? Solo funcionan el inventario y los wardrobes. Haz clic en RESCAN.
- ¿Está guardado el objeto en un slot incorrecto? `/gm check`.
- ¿Tu nivel es suficiente para el objeto (level sync)?

**"PARTIAL" o "waiting for server" en el registro.**
"waiting for server" significa que el cambio se envió y la confirmación del servidor aún no ha llegado (normal durante fracciones de segundo). PARTIAL indica los slots que no llegaron: casi siempre un slot incorrecto, un objeto que falta o un slot bloqueado.

**Mi set de midcast llega tarde / demasiado pronto.**
Con precisión ON, el midcast se envía justo después de la acción. Para el "midcast tardío" mira el registro de depuración: `CAST TIME … (midcast on)` está bien; `NOT on yet` → sube los segundos en Advanced.

**Un hechizo no salió.**
Con la versión 2.0 no debería pasar. Si ocurre: `/gm log on`, repítelo y envía el `debug.log`.

**Quiero ver qué hace GearMaster.**
`/gm log on` escribe cada paso con milisegundos en `data\<personaje>\debug.log`. `/gm log clear` lo vacía, `/gm log off` lo detiene. `/gm env` muestra clima, día, luna, HP/MP/TP, objetivo y buffs.

**¿Necesito también LuAshitacast?**
No. No uses ambos a la vez: se pelearían por tu equipo.

**¿GearMaster envía algo a Internet?**
No. Solo lee y escribe archivos en su propia carpeta y se comunica con el juego a través de Ashita.

**¿Puedo compartir mis sets?**
El archivo `data\<personaje>\sets.json` lo contiene todo. Otro jugador necesitará, claro, los mismos objetos.

## 16. Si vienes de LuAshitacast

| LuAshitacast | GearMaster |
|---|---|
| `sets.Idle`, `sets.TP` | sets en el Set Maker, asignados en Idle & TP |
| `HandleDefault` | Idle & TP + situaciones con Idle/Engaged/Resting |
| `HandlePrecast` / `HandleMidcast` | Spells & Abilities (Precast/Midcast) |
| `HandleWeaponskill`, `HandleAbility`, `HandleItem` | Weaponskills, Spells & Abilities, Ranged & Items |
| `HandlePreshot` / `HandleMidshot` | Ranged & Items |
| `if gData.GetPlayer().HPP < 50` | situación con "My HP % below 50" |
| `gData.GetEnvironment().Weather` | situación "Weather is" / "Spell element matches" |
| `gFunc.EquipSet` con prioridad | orden de cambio Early/Normal/Late + orden seguro para HP/MP |
| `gFunc.SetMidDelay` + `InterimEquipSet` | "Swap Midcast just before the spell finishes" + Interim set (medido automáticamente) |
| `gData.GetPetAction()` | Pet Actions |
| `action.Type == 'Blood Pact: Rage'` | Pet Actions → recuadro 1 |
| variables cambiadas con `/lac fwd` | Modes + `/gm mode` |
| `gFunc.LockSet`, `/lac disable` | `/gm set <set> <segundos>`, bloqueo de slots |
| `/lac addset` | IMPORT EQUIPPED |
| `gFunc.ChangeActionId` (nivel inferior) | `/gm cast` |

## 17. Límites, avisos legales, créditos

- GearMaster se ha probado sobre todo en un servidor privado con Ashita v4. Retail y otros servidores pueden diferir (paquetes, recursos).
- Los cambios automáticos dependen de tus reglas, tus objetos y el estado del juego; GearMaster no puede equipar objetos que no llevas encima.
- Los términos de servicio de Final Fantasy XI no permiten oficialmente herramientas de terceros. Usas Ashita y sus addons bajo tu propia responsabilidad.
- GearMaster es un addon no oficial de la comunidad. No está afiliado ni respaldado por Square Enix ni por el equipo de Ashita.

**Créditos**
- Autor: **Holyfreaky** – idea, diseño, pruebas en el juego.
- Desarrollado con ayuda de IA (ChatGPT hasta la 1.5, Claude de Anthropic desde la 1.6).
- Decodificación de augments adaptada de **Packer** de ThornyFFXI (GPL-3.0).
- El comportamiento de tiempos y pequeñas tablas de datos siguen a **LuAshitacast** de ThornyFFXI (MIT).

**Licencia:** GNU General Public License v3.0 – ver `LICENSE` y `THIRD_PARTY_NOTICES.txt`. Puedes usar, compartir y modificar GearMaster libremente; las versiones modificadas deben seguir bajo GPL-3.0 y mantener los créditos.
