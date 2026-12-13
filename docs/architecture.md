# Architecture du moteur

Le moteur ne dessine rien et ne dépend d'aucune scène. Il lit le JSON, tient l'état de la partie,
demande les décisions aux joueurs et **émet un événement à chaque changement**. L'affichage (2D de test
aujourd'hui, plateau 3D demain) écoute ces événements et anime ce qu'il veut, comme il veut.

## Les pièces

| Fichier | Rôle |
| --- | --- |
| `src/core/card_db.gd` | Charge le JSON, convertit les nombres en entiers, indexe tout par id. |
| `src/core/game_state.gd` | État de la partie : decks, Marché, plateau, Contrôle, Alliances, Surcharge, Mercenaire. |
| `src/core/player_state.gd` | État d'un joueur : ressources, cartes, troupes, Influence, Agents. |
| `src/core/game.gd` | Les règles : mise en place, les 5 phases, tour Agent, tour Révélation, Combat, fin de partie. |
| `src/core/effect_runner.gd` | Exécute les effets du JSON (ops) et les conditions. |
| `src/core/custom_effects.gd` | Un gestionnaire par effet unique (`"op": "custom"`). |
| `src/core/decider.gd` | Interface des décisions. `RandomDecider` (tests), `UIDecider` (écran). |

## Déroulé d'une partie (`Game.run`)

```
setup()  →  capacités de mise en place des Champions
boucle :
  1. _round_start   Conflit révélé, bonus défensif, chacun pioche 5 cartes
  2. _player_turns  chacun à son tour : Rune Complot, tour Agent ou tour Révélation
  3. _combat        Runes Combat à tour de rôle, classement, récompenses, Runes « si vous remportez »
  4. _surcharge     +1 Hextech sur chaque emplacement à Surcharge sans Agent
  5. fin ? (10 PV ou deck Conflit vide) sinon _recall
_end_game         Runes Fin de partie, vainqueur et départage
```

Tour Agent (`_agent_turn`) : carte → emplacement légal (`legal_spaces`) → paiement du coût →
bonus de Contrôle → carte, emplacement et +1 Influence **dans l'ordre choisi par le joueur** →
déploiement si l'emplacement est de Combat.

## Les décisions

Toute décision passe par `Game.ask()` qui appelle `Decider.pick(joueur, question, options, min, max, context)`
et attend (`await`) la réponse. Le moteur ne choisit jamais pour un joueur.
`context` aide l'affichage, par exemple `{"kind": "space", "ids": [...]}` pour surligner des emplacements sur le plateau 3D.

Pour brancher une autre interface : créer un `UIDecider`, écouter son signal `requested`,
afficher les choix comme on veut (cartes 3D cliquables, emplacements surlignés...) puis appeler `answer([indices])`.

## Les événements

`Game.event(name, data)` est émis pour : `phase_changed`, `conflict_revealed`, `turn_started`, `turn_ended`,
`card_drawn`, `card_played`, `card_revealed`, `card_acquired`, `card_trashed`, `cards_discarded`, `card_to_hand`,
`deck_shuffled`, `agent_placed`, `agent_moved`, `agents_recalled`, `troops_changed`, `resource_changed`,
`influence_changed`, `alliance_changed`, `vp_changed`, `strength_changed`, `combat_started`, `combat_resolved`,
`control_changed`, `maker_bonus_changed`, `harvest`, `market_refilled`, `rune_played`, `runes_drawn`,
`rune_stolen`, `ultimate`, `bombs_exploded`, `council_seat`, `support_gained`, `mercenary_taken`,
`space_blocked`, `choice_requested`, `cleanup`, `game_over`, `log`.
`EffectRunner.effect_resolved(joueur, effet, ctx)` est émis après chaque op.

Rien dans le moteur n'attend une animation. Pour qu'une animation 3D se termine avant la suite,
il suffit que le `Decider` attende la fin de l'animation avant de répondre.

## Ajouter ou changer une carte

1. **Effet composé d'ops existantes** : modifier seulement le JSON (`gain`, `pay`, `draw`, `recruit`, `deploy`,
   `influence`, `if`, `pay_then`, `choose`, `each_opponent`...). Aucun code.
2. **Effet unique** : dans le JSON, `{"op": "custom", "id": "mon_effet", "params": {...}}`, puis dans
   `custom_effects.gd` une fonction `static func _mon_effet(p, params, ctx, g)` enregistrée dans `register_all()`.
3. **Carte entièrement à part** : `"script": "res://cards/ma_carte.gd"` dans le JSON. Le script a une méthode
   `resolve(game, player, card, trigger, ctx)` et remplace les effets génériques. Même chose pour un emplacement.
4. **Champion** : son `passive.hook` est lu par `Game.fire_hook(joueur, événement, data)`
   (`setup`, `pay_space_cost`, `space_cost_modifier`, `placement_rule`, `harvest`, `space_taken`...).
   Un Champion avec un `script` reçoit aussi `on_<événement>(game, player, data)`.

Le champ `view` du JSON est libre et ignoré par le moteur : modèles 3D, VFX, sons, ancres sur le plateau.

## Choix de règles tranchés dans le code

- Les cartes qui modifient un tour Agent (doubler l'Hextech de base, doubler l'Influence de l'emplacement)
  s'appliquent quel que soit l'ordre de résolution choisi.
- Alliance : si le détenteur redescend sous 4, le jeton va à l'adversaire le plus haut s'il a au moins 4
  (égalité : l'ancien détenteur choisit), sinon il retourne sur sa case.
- Runes Combat : une Rune à la fois, à tour de rôle ; fin quand tous les joueurs concernés ont passé à la suite.
- Un emplacement bloqué par une carte l'est pour les adversaires jusqu'à la fin de la manche.
- Les piles de Réserve à coût 0 (Hexgates) ne s'achètent pas ; elles s'obtiennent par leur emplacement.
- L'ordre des zones Révélation n'est demandé que s'il peut changer quelque chose (une carte fait autre chose que des gains simples).

## Le plateau 3D (`scenes/plateau_3d.tscn`, scène principale)

| Fichier | Rôle |
| --- | --- |
| `src/view3d/board_view.gd` | Racine : lance la partie, écoute `Game.event`, synchronise les pièces 3D, gère les clics. |
| `src/view3d/board_builder.gd` | Construit le diorama posé sur une table : cadre noir et or, terrasses de Piltover et de Zaun, place du Conflit, gouffre et pont doré, 22 emplacements, pistes d'Influence (bannières du cadre), piste de PV, rangée du Marché et des pioches, lumière de fin de journée, passe peinture. |
| `src/view3d/space_tile.gd` | Un emplacement : coupelle à bord doré, blason de zone, textes, surbrillance cliquable, fanion de Contrôle, cristaux de Surcharge, sceau de blocage. |
| `src/view3d/emblems.gd` | Emblèmes en relief de chaque zone (éventail, engrenage, trident, rose, fiole, clés, caisses). |
| `src/view3d/pieces.gd` | Figurines d'Agent en bronze, cubes de troupes, disques, marqueurs de PV, jetons d'Alliance, cristaux, Mercenaire, Montre d'Ekko. |
| `src/view3d/board_hud.gd` | Interface 2D : mise en place, bandeau Conflit, joueurs, Marché du Pont, journal, main, choix. |
| `src/view3d/camera_rig.gd` | Caméra orbitale et vues prédéfinies. |
| `src/view3d/arcane_style.gd` | Palette (or et bleu de Piltover, vert et violet de Zaun) et fabrique de matériaux. |
| `src/view3d/shaders/arcane_toon.gdshader` | Matériau peint : ombres en aplats teintées, coups de pinceau procéduraux, liseré, reflet net. |
| `src/view3d/shaders/painterly_post.gdshader` | Passe plein écran : filtre de Kuwahara (peinture), traits d'encre, étalonnage, grain, vignette. |
| `src/view3d/shaders/painted_backdrop.gdshader` | Toile de fond peinte (ciel) dressée au fond du plateau. |

Principe : chaque événement du moteur relance une synchronisation « état → pièces » qui n'anime que ce
qui a changé (Agent qui saute sur son emplacement, troupes qui passent du poste de garde à l'arène,
disques qui montent sur les pistes...). Aucune animation ne bloque le moteur.

Les choix passent par le même `UIDecider` que la table 2D. Si la question porte sur un emplacement
(`context.kind == "space"`), les emplacements possibles s'allument et se cliquent ; si elle porte sur
une carte (`"card"`), les cartes jouables de la main s'allument.

Aucun modèle ni texture externe : tout est généré. Pour remplacer une forme par un modèle, ajouter le
modèle sous le nœud concerné (`Board/Spaces/<id>`...) ou modifier la fonction de `pieces.gd`.

Commandes : clic droit glissé pour tourner, molette pour zoomer, ZQSD/WASD ou clic milieu pour se déplacer,
1 à 5 pour les vues (ensemble, Piltover, Zaun, Conflit, hauteur de table), F2 pour couper la passe peinture (comparaison), F3 pour le journal.
La table 2D reste accessible depuis l'écran de mise en place.

Tests et captures :
- `godot --headless --script res://tests/board3d_test.gd` : clic sur chaque emplacement, partie complète en autoplay,
  pièces 3D cohérentes avec le moteur.
- `godot res://scenes/plateau_3d.tscn -- --autoplay --view=piltover --capture=capture.png --wait=6 [--nohud]` : image du rendu.

## Modèles 3D sculptés (`assets/models`)

Les modèles sont générés par script dans Blender : `tools/blender/build_models.py`
(tour de Piltover à dôme ou à flèche, coupelle d'emplacement avec écu, figurine d'Agent,
Hexgate, cuve de chimie, baraque de Zaun). Chaque modèle reçoit une carte de peinture cuite
avec Cycles (R pinceau, G creux, B arêtes) que le shader peint lit pour teinter les creux en
violet et éclaircir les arêtes. `python tools/blender/build_models.py assets/models hexgate`
ne refait qu'un modèle (environ une minute par modèle).
Pour les régénérer : `pip install bpy` (module Blender pour Python 3.13) puis
`python tools/blender/build_models.py assets/models`, et `godot --headless --import`.

Les `.glb` ne portent que des **noms** de matériaux (`marble`, `gold`, `window`, `blue_roof`,
`bronze`, `copper`, `iron`, `rust_wall`, `roof_tin`, `chem_glass`, `hex_glow`, `neon`, `cup_body`,
`cup_inner`, `shield_field`, `robe`). `src/view3d/model_library.gd`
remplace chaque surface par le matériau ArcaneStyle du même nom, pour garder le rendu peint ;
la couleur de zone et la couleur du joueur sont passées par l'appelant. Si un modèle manque,
`BoardBuilder`, `SpaceTile` et `Pieces` retombent sur les formes procédurales.

Vitrine : `scenes/vitrine_modeles.tscn` montre tous les modèles de près
(`-- --capture=x.png` pour en faire une image).
