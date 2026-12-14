GEARMASTER BY HOLYFREAKY
Benutzerhandbuch und Befehlsreferenz
Version: 1.0.0 | Plattform: Ashita v4 / Final Fantasy XI
============================================================

ÜBER GEARMASTER
GearMaster ist ein Ausrüstungs- und Set-Manager im Spiel. Die Royal-Oberfläche bietet eine Übersicht über vorhandene Ausrüstung, die Erstellung und Bearbeitung von Sets und automatische Ausrüstungsregeln für Jobs, Kampfzustände, Aktionen und Buffs. Der aktuelle Job steht in der Kopfzeile.

INSTALLATION UND START
1. Den Ordner GearMaster in das addons-Verzeichnis von Ashita v4 entpacken.
2. Das Addon auf übliche Weise laden, zum Beispiel mit /addon load GearMaster.
3. Im Spielchat /gm eingeben, um das Fenster zu öffnen.
4. Über die obere Navigationsleiste zwischen den sechs Bereichen wechseln.
Hinweis: /addon load ist ein Ashita-Befehl, kein eigener GearMaster-Befehl.

ALLE GEARMASTER-CHATBEFEHLE
------------------------------------------------------------
/gm
    Öffnet oder schließt das Hauptfenster. Bei ungespeicherten Änderungen kann vor dem Schließen eine Rückfrage erscheinen.
/gm overlay
    Schaltet das Text-Statusoverlay ein oder aus. Die Einstellung wird gespeichert.
/gm tp list
    Zeigt die registrierten TP-Set-Varianten für den aktuellen Job im GearMaster-Status an.
/gm tp next
    Wechselt zyklisch zur nächsten registrierten TP-Variante des aktuellen Jobs.
/gm tp <Setname>
    Aktiviert die benannte TP-Variante beziehungsweise das Set des aktuellen Jobs, auch bei Namen mit Leerzeichen.
    Beispiel: /gm tp Accuracy TP
/gm tp
    Entspricht /gm tp list.
WICHTIG: Dies sind die implementierten /gm-Befehlszweige. Es gibt keine eigenen Befehle /gm help, /gm equip, /gm save oder /gm reload.

HAUPTOBERFLÄCHE
------------------------------------------------------------
1. SETMAKER
    Ausrüstungssets mit den 16 FFXI-Slots erstellen und bearbeiten. Slot wählen, eigenen Item-Katalog durchsuchen und Ersatzitem auswählen. Originale FFXI-Icons mit Ersatzsymbolen. Sets für Bibliothek und automatische Regeln speichern. Schutz vor ungespeicherten Änderungen.

2. EQUIPMENT
    Ausrüstung aus Inventar und Wardrobes durchsuchen. Rescan aktualisiert die Erfassung. Royal-Item-Katalog mit Suche, Auswahl und Item-Details einschließlich unterstützter Augments. Lagerort wird angezeigt.

3. ACTIONS (ACTION MANAGER)
    Automatische Ausrüstungsregeln für den aktuellen Job konfigurieren. Auto Equip ON/OFF aktiviert oder deaktiviert den automatischen Wechsel.
    IDLE & TP: Standardsets für Idle und TP/Engaged festlegen.
    WEAPONSKILLS: Sets einzelnen Waffenfertigkeiten zuordnen.
    SPELLS & ABILITIES: Regeln für Zauber, Zaubergruppen, Jobfähigkeiten und Pet-Aktionen nach Typ und Geltungsbereich erstellen.
    BUFF SETS: Buff nach Name oder numerischer ID auswählen und Set sowie Job oder gemeinsamen Geltungsbereich zuweisen. Buff-Regeln gelten zwischen Aktionen.
    MY SAVED RULES: Jobbezogene und gemeinsame Regeln ansehen und verwalten.
    ADVANCED: TP-Varianten registrieren, aktivieren und entfernen; Aftercast-, Aktions-, Zauber- und Buff-Diagnosen ansehen.
    Der Action Manager zeigt Job, Kampfstatus, Standard-Idle/TP-Sets und Anzahl der Jobregeln.

4. SAVED SETS
    Gespeicherte Sets nach Job gruppiert durchsuchen, einschließlich Any/Shared. Im Royal Set Editor öffnen, Slots ändern, Items über die Suche ersetzen, speichern oder abbrechen. Schutz vor ungespeicherten Änderungen.

5. SETTINGS
    Optionales Text-Statusoverlay konfigurieren: ein-/ausblenden, Textfarben oder RGB-Werte, Schriftgröße, X/Y-Position per Schaltflächen oder Ziehmodus, Standardwerte wiederherstellen. Equipment-Slot-Icons: Slot-Symbole oder originale FFXI-Icons mit Fallback. Overlay-Einstellungen werden getrennt von Sets gespeichert.

6. BACKUPS
    Bei erfolgreichem Speichern werden bis zu fünf ältere Daten-Backups vorgehalten. Backups ansehen und nach Bestätigung wiederherstellen. Create backup now erstellt manuell eine Sicherung gültiger Daten. Vor dem Wiederherstellen wird nach Möglichkeit eine Notfallkopie erstellt. Wiederherstellung ersetzt gespeicherte Sets, Aktionsregeln und Job-Standards. Zusätzliche externe Sicherungen sind empfehlenswert.

STATUSOVERLAY
------------------------------------------------------------
Zeigt aktuellen Job, Kampfstatus und das zum Idle-/Engaged-Zustand gehörende Set. Im normalen Spiel ist es nicht anklickbar. Zum Verschieben in Settings den Move-Modus aktivieren. Schnellumschaltung: /gm overlay.

AUGMENT-UNTERSTÜTZUNG
------------------------------------------------------------
GearMaster liest Item-Extra-Daten und entschlüsselt bekannte Augments über integrierte Definitionen, auch solche aus Packer-Ressourcen. Mehrere Stat-Effekte pro Augment sind möglich. Unbekannte oder serverspezifische Formate können unerkannt bleiben. Eine separate Packer-Installation oder augments.xml ist nicht erforderlich.

TYPISCHER ABLAUF
------------------------------------------------------------
1. GearMaster mit /gm öffnen.
2. Equipment prüfen und bei Inventaränderungen Rescan ausführen.
3. In Setmaker ein Set erstellen und speichern.
4. Gespeicherte Sets unter Saved Sets bearbeiten.
5. Unter Actions > Idle & TP Standardsets zuweisen.
6. Bei Bedarf Waffenfertigkeits-, Zauber-, Fähigkeits- und Buff-Regeln hinzufügen.
7. Auto Equip ON aktivieren, wenn automatische Wechsel gewünscht sind.
8. Optional unter Actions > Advanced TP-Varianten anlegen und mit /gm tp next wechseln.
9. Vor größeren Änderungen Backups nutzen.

HINWEISE UND GRENZEN
------------------------------------------------------------
- Automatische Wechsel hängen von Regeln, Job, vorhandenen Items und Spielzustand ab.
- Der aktuelle Job wird automatisch erkannt; Jobregeln sind von gemeinsamen Regeln getrennt.
- Nicht jedes Custom-Augment eines Private Servers kann ohne Definition entschlüsselt werden.
- Rückmeldungen zu TP-Varianten erscheinen im GearMaster-Status und nicht unbedingt im Chatlog.
- Das Addon sollte auf dem jeweiligen Server unter Ashita v4 getestet werden.

AUTOR
Holyfreaky

Dieses Handbuch beschreibt GearMaster 1.0.0 auf Basis des geprüften v0.9.38-Codes.
