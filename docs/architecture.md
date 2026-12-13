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
