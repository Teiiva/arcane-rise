# Arcane Rise

Jeu de deckbuilding et de placement d'Agents pour 2 à 4 joueurs, dans l'univers d'Arcane.
Première version : jeu PC sous **Godot 4** (testé avec Godot 4.7.1).

Ce dépôt contient le **moteur de règles** et une **table de test en 2D** pour jouer une partie
en hot-seat et vérifier les règles. Le plateau 3D viendra se brancher sur le même moteur.

## Lancer

- Ouvrir le dossier dans Godot 4.7, puis F5 : la table de test s'ouvre (choix du nombre de joueurs et des Champions).
- Tests automatiques, en ligne de commande :

```
godot --headless --import                                   # une fois, pour enregistrer les classes
godot --headless --script res://tests/rules_test.gd         # règles ciblées (Conflit, Influence, Alliances...)
godot --headless --script res://tests/smoke_test.gd -- 200  # 200 parties complètes jouées au hasard
```

## Dossiers

| Dossier | Contenu |
| --- | --- |
| `data/` | `arcane_rise_cards.json` : toutes les cartes, emplacements, Champions, Conflits. Seule source des valeurs. |
| `src/core/` | Le moteur, sans aucun affichage. |
| `src/ui/` | La table de test 2D et le `UIDecider` réutilisable par la future 3D. |
| `scenes/` | `main.tscn` (table de test). |
| `tests/` | Tests sans écran. |
| `docs/` | `architecture.md` : comment le moteur est construit et comment l'étendre. |

Le déroulé détaillé d'une partie (spec moteur) est dans le document partagé du projet ;
`docs/architecture.md` dit où chaque étape se trouve dans le code.
