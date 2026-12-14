GEARMASTER BY HOLYFREAKY
User Guide and Command Reference
Version: 1.0.0 | Platform: Ashita v4 / Final Fantasy XI
============================================================

ABOUT GEARMASTER
GearMaster is an in-game equipment and gear-set manager. It provides a Royal-themed interface for browsing owned equipment, building and editing gear sets, and assigning automatic equipment rules to jobs, combat states, actions, and buffs. The current job appears in the header.

INSTALLATION AND STARTUP
1. Extract the GearMaster folder into your Ashita v4 addons directory.
2. Load the addon using Ashita's normal addon-loading method (for example: /addon load GearMaster).
3. In the game chat, enter /gm to open the GearMaster window.
4. Use the top navigation bar to switch between the six main sections.

Note: /addon load is an Ashita command, not a command handled by GearMaster itself.

ALL GEARMASTER CHAT COMMANDS
------------------------------------------------------------
/gm
    Toggles the main GearMaster window open or closed.
    If you have unsaved set-editor changes, the addon may ask you to resolve them before closing.

/gm overlay
    Toggles the text-only status overlay on or off. The choice is saved.

/gm tp list
    Reports the registered TP-set variants for your current job in GearMaster's status message.

/gm tp next
    Switches to the next registered TP variant for the current job, cycling through the list.

/gm tp <set name>
    Selects the named TP variant / set for the current job. Replace <set name> with the actual saved set name, including spaces when applicable.
    Example: /gm tp Accuracy TP

/gm tp
    Equivalent to /gm tp list.

IMPORTANT: These are the /gm command branches implemented in version 1.0.0. The source does not define separate /gm help, /gm equip, /gm save, or /gm reload commands. Do not rely on those as GearMaster commands.

MAIN INTERFACE
------------------------------------------------------------
1. SETMAKER
    Create and edit equipment sets using the 16 FFXI equipment slots.
    Choose a slot, search the owned-item catalog, and select a replacement item.
    Equipment slots support original FFXI item icons (with fallback icons).
    Save sets for later use in the library and automatic rules.
    The editor includes protections for unsaved changes.

2. EQUIPMENT
    Browse equipment found in your inventory and wardrobes.
    Use Rescan to refresh the list of owned equipment.
    Search and select items in the Royal-style item catalog.
    Inspect item information, including decoded augments where supported.
    Inventory/wardrobe locations are shown with item entries.

3. ACTIONS (ACTION MANAGER)
    Configure automatic equipment rules for the current job.
    The Auto Equip ON/OFF control enables or disables automatic equipment behavior.

    IDLE & TP
        Choose default Idle and TP/Engaged sets for your job.

    WEAPONSKILLS
        Assign equipment sets to specific weapon skills.

    SPELLS & ABILITIES
        Create rules for spells, spell groups, job abilities and pet actions using the available action-type and scope controls.

    BUFF SETS
        Search for a buff by name or enter its numeric buff ID.
        Assign a saved set and a job (or a shared scope) to the buff.
        Buff rules apply between actions.

    MY SAVED RULES
        Review and manage saved job-specific and shared rules.

    ADVANCED
        Register, activate and remove TP variants.
        Review aftercast information, action diagnostics, spell diagnostics and buff-scan information.

    The Action Manager shows the current job, combat state, default Idle/TP sets and the number of job rules.

4. SAVED SETS
    Browse saved sets grouped by job, including Any/Shared sets.
    Open an existing set in the Royal Set Editor.
    Edit equipment slots and replace items through the searchable item list.
    Save changes or cancel editing; unsaved-change protection is available.

5. SETTINGS
    Customize the optional text status overlay:
      - Show/hide the overlay.
      - Choose preset text colors or adjust RGB channels.
      - Change overlay text size.
      - Adjust X/Y position with buttons or mouse-drag mode.
      - Reset overlay settings to their defaults.
    Choose equipment-slot icon style:
      - Slot symbols, or
      - Original FFXI item icons (fallbacks used when needed).
    Overlay settings are stored separately from equipment sets.

6. BACKUPS
    GearMaster retains up to five previous saved-data backups when saving successfully.
    Browse available backups and restore one after confirmation.
    Use Create backup now to make a manual backup of valid saved data.
    Before a restore, an emergency pre-restore copy is kept when possible.
    Restoring replaces saved sets, action rules and job defaults: use caution.
    Keep your own external backups for additional protection.

STATUS OVERLAY
------------------------------------------------------------
The optional overlay displays the current job, combat state and the set relevant to the current Idle/Engaged state. It is click-through during normal gameplay. Enable its move mode under Settings to reposition it with the mouse. You can also toggle it quickly using /gm overlay.

AUGMENT SUPPORT
------------------------------------------------------------
GearMaster reads per-item extra data and decodes recognized augments using its integrated augment definitions, including definitions derived from the Packer resources. It can show multiple stat effects for an augment. Unknown or server-specific formats may remain unidentified; their effects should not be assumed. No separate Packer installation or augments.xml file is required for the integrated definitions.

TYPICAL WORKFLOW
------------------------------------------------------------
1. Open GearMaster with /gm.
2. Check Equipment and click Rescan if your inventory has changed.
3. Build and save an equipment set in Setmaker.
4. Find and edit saved sets in Saved Sets as needed.
5. In Actions > Idle & TP, assign the appropriate default sets.
6. Add weapon skill, spell, ability or buff rules where useful.
7. Turn Auto Equip ON in the Action Manager when you want automatic switching.
8. Optionally register multiple TP variants in Actions > Advanced and switch them with /gm tp next.
9. Use Backups before major configuration changes.

NOTES AND LIMITATIONS
------------------------------------------------------------
- Automatic equipment switching depends on the configured rules, job, available items and in-game state.
- The current job is detected automatically; job-specific rules are separate from shared rules.
- Not every custom private-server augment can be decoded without a matching definition.
- Command feedback such as the TP variant list is written to GearMaster's status text, not necessarily directly to the chat log.
- The addon must be tested in Ashita v4 for your specific server and game setup.

AUTHOR
Holyfreaky

This guide describes the GearMaster 1.0.0 release, based on the verified v0.9.38 codebase.
