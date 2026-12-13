# Arcane Rise

Jeu de deckbuilding et de placement d'Agents pour 2 à 4 joueurs, dans l'univers d'Arcane.
Première version : jeu PC sous **Godot 4** (testé avec Godot 4.7.1).

Ce dépôt contient le **moteur de règles**, le **plateau 3D** au style peint d'Arcane (Piltover en haut,
Zaun en bas, l'arène du Conflit entre les deux) et une **table de test en 2D** pour vérifier les règles.

## Lancer

- Ouvrir le dossier dans Godot 4.7, puis F5 : le plateau 3D s'ouvre (choix du nombre de joueurs et des Champions).
  Le bouton « Table de test 2D » ouvre l'ancienne table.
- Démonstration sans cliquer : `godot res://scenes/plateau_3d.tscn -- --autoplay`.
- Tests automatiques, en ligne de commande :

```
godot --headless --import                                   # une fois, pour enregistrer les classes
godot --headless --script res://tests/rules_test.gd         # règles ciblées (Conflit, Influence, Alliances...)
godot --headless --script res://tests/smoke_test.gd -- 200  # 200 parties complètes jouées au hasard
godot --headless --script res://tests/board3d_test.gd       # plateau 3D : clics et pièces fidèles au moteur
```

## Dossiers

| Dossier | Contenu |
| --- | --- |
| `data/` | `arcane_rise_cards.json` : toutes les cartes, emplacements, Champions, Conflits. Seule source des valeurs. |
| `src/core/` | Le moteur, sans aucun affichage. |
| `src/ui/` | La table de test 2D et le `UIDecider` partagé avec la 3D. |
| `src/view3d/` | Le plateau 3D : construction, pièces, caméra, interface, shaders peints. |
| `scenes/` | `plateau_3d.tscn` (jeu), `main.tscn` (table de test). |
| `tests/` | Tests sans écran. |
| `docs/` | `architecture.md` : comment le moteur est construit et comment l'étendre. |

Le déroulé détaillé d'une partie (spec moteur) est dans le document partagé du projet ;
`docs/architecture.md` dit où chaque étape se trouve dans le code.
