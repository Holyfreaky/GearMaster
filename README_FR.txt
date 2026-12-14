GEARMASTER BY HOLYFREAKY
Guide utilisateur et référence des commandes
Version : 1.0.0 | Plateforme : Ashita v4 / Final Fantasy XI
============================================================

PRÉSENTATION DE GEARMASTER
GearMaster est un gestionnaire d'équipement et d'ensembles en jeu. Son interface Royal permet de parcourir l'équipement possédé, de créer et modifier des ensembles et de définir des règles d'équipement automatiques selon le job, l'état de combat, les actions et les buffs. Le job actuel figure dans l'en-tête.

INSTALLATION ET DÉMARRAGE
1. Extraire le dossier GearMaster dans le répertoire addons d'Ashita v4.
2. Charger l'addon normalement, par exemple avec /addon load GearMaster.
3. Saisir /gm dans le chat pour ouvrir la fenêtre.
4. Utiliser la barre de navigation supérieure pour accéder aux six sections.
Remarque : /addon load est une commande Ashita, pas une commande propre à GearMaster.

TOUTES LES COMMANDES DE CHAT GEARMASTER
------------------------------------------------------------
/gm
    Ouvre ou ferme la fenêtre principale. Une confirmation peut être demandée si des modifications ne sont pas enregistrées.
/gm overlay
    Active ou désactive l'overlay textuel d'état. Le choix est enregistré.
/gm tp list
    Affiche les variantes d'ensembles TP enregistrées pour le job actuel dans l'état GearMaster.
/gm tp next
    Passe à la variante TP suivante du job actuel, en boucle.
/gm tp <nom de l'ensemble>
    Sélectionne la variante TP ou l'ensemble nommé pour le job actuel, y compris si le nom contient des espaces.
    Exemple : /gm tp Accuracy TP
/gm tp
    Équivaut à /gm tp list.
IMPORTANT : Ce sont les branches /gm implémentées. Il n'existe pas de commandes GearMaster distinctes /gm help, /gm equip, /gm save ou /gm reload.

INTERFACE PRINCIPALE
------------------------------------------------------------
1. SETMAKER
    Créer et modifier des ensembles avec les 16 emplacements d'équipement FFXI. Choisir un emplacement, rechercher dans le catalogue des objets possédés et sélectionner un remplacement. Icônes FFXI d'origine avec icônes de secours. Enregistrer des ensembles pour la bibliothèque et les règles automatiques. Protection des modifications non enregistrées.

2. EQUIPMENT
    Parcourir l'équipement de l'inventaire et des wardrobes. Rescan actualise l'analyse. Catalogue Royal avec recherche, sélection et détails des objets, y compris les augments reconnus. L'emplacement de stockage est affiché.

3. ACTIONS (ACTION MANAGER)
    Configurer les règles automatiques du job actuel. Auto Equip ON/OFF active ou désactive le changement automatique d'équipement.
    IDLE & TP : Définir les ensembles Idle et TP/Engaged par défaut.
    WEAPONSKILLS : Associer des ensembles à des compétences d'arme précises.
    SPELLS & ABILITIES : Créer des règles pour sorts, groupes de sorts, compétences de job et actions de familiers selon le type et la portée.
    BUFF SETS : Rechercher un buff par nom ou identifiant numérique, puis associer un ensemble et un job ou une portée partagée. Les règles de buff s'appliquent entre les actions.
    MY SAVED RULES : Consulter et gérer les règles propres aux jobs et les règles partagées.
    ADVANCED : Enregistrer, activer et supprimer des variantes TP ; consulter les diagnostics aftercast, actions, sorts et buffs.
    Le gestionnaire affiche le job, l'état de combat, les ensembles Idle/TP par défaut et le nombre de règles du job.

4. SAVED SETS
    Parcourir les ensembles regroupés par job, y compris Any/Shared. Ouvrir le Royal Set Editor, modifier les emplacements, remplacer les objets via la recherche, enregistrer ou annuler. Protection contre les modifications non enregistrées.

5. SETTINGS
    Personnaliser l'overlay d'état facultatif : affichage, couleurs prédéfinies ou RGB, taille du texte, position X/Y par boutons ou glisser-déposer, réinitialisation. Style des icônes d'emplacement : symboles ou icônes FFXI originales avec secours. Les paramètres de l'overlay sont enregistrés séparément des ensembles.

6. BACKUPS
    Jusqu'à cinq sauvegardes antérieures des données sont conservées après un enregistrement réussi. Parcourir et restaurer après confirmation. Create backup now crée une sauvegarde manuelle des données valides. Une copie d'urgence est tentée avant restauration. La restauration remplace les ensembles, règles d'action et valeurs par défaut des jobs. Conserver aussi des sauvegardes externes.

OVERLAY D'ÉTAT
------------------------------------------------------------
Affiche le job actuel, l'état de combat et l'ensemble associé à Idle/Engaged. Il laisse normalement passer les clics. Activer le mode déplacement dans Settings pour le repositionner. Raccourci : /gm overlay.

PRISE EN CHARGE DES AUGMENTS
------------------------------------------------------------
GearMaster lit les données supplémentaires des objets et décode les augments connus grâce aux définitions intégrées, notamment celles issues des ressources Packer. Un augment peut comporter plusieurs effets. Certains formats inconnus ou propres aux serveurs privés restent non identifiés. Aucune installation séparée de Packer ou de augments.xml n'est nécessaire.

PROCÉDURE HABITUELLE
------------------------------------------------------------
1. Ouvrir GearMaster avec /gm.
2. Vérifier Equipment et lancer Rescan si l'inventaire a changé.
3. Créer et enregistrer un ensemble dans Setmaker.
4. Modifier les ensembles dans Saved Sets si nécessaire.
5. Dans Actions > Idle & TP, attribuer les ensembles par défaut.
6. Ajouter des règles pour weaponskills, sorts, compétences et buffs au besoin.
7. Activer Auto Equip ON pour les changements automatiques.
8. Facultatif : enregistrer des variantes TP dans Actions > Advanced et utiliser /gm tp next.
9. Utiliser Backups avant les modifications importantes.

REMARQUES ET LIMITES
------------------------------------------------------------
- Le changement automatique dépend des règles, du job, des objets disponibles et de l'état du jeu.
- Le job actuel est détecté automatiquement ; les règles par job sont distinctes des règles partagées.
- Tous les augments personnalisés des serveurs privés ne peuvent pas être décodés sans définition.
- Les messages concernant les variantes TP apparaissent dans l'état GearMaster, pas nécessairement dans le chat.
- Tester l'addon sous Ashita v4 avec votre serveur et votre configuration.

AUTEUR
Holyfreaky

Ce guide décrit GearMaster 1.0.0 à partir du code vérifié de la v0.9.38.
