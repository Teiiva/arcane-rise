class_name GameState
extends RefCounted
## État complet d'une partie, sans logique de règles.
## Tout ce qui est ici peut être sauvegardé ou affiché (2D ou 3D).

var rng := RandomNumberGenerator.new()
var players: Array[PlayerState] = []

var round_number: int = 0
var first_player: int = 0
var current_player: int = -1
var phase: String = "setup"        # setup, round_start, turns, combat, surcharge, recall, game_over

var conflict_deck: Array[String] = []   # le dessus est la fin du tableau
var conflict: String = ""                # Conflit de la manche
var conflicts_done: Array[String] = []

var atout_deck: Array[String] = []
var market: Array[String] = []           # Marché du Pont
var reserve_piles: Dictionary = {}       # id -> nombre restant
var rune_deck: Array[String] = []
var rune_discard: Array[String] = []

var occupied: Dictionary = {}            # emplacement -> index du joueur
var blocked: Dictionary = {}             # emplacement -> index du joueur qui bloque les autres
var maker_bonus: Dictionary = {}         # emplacement à Surcharge -> Hextech accumulée
var control: Dictionary = {}             # emplacement -> index du joueur
var alliance: Dictionary = {}            # faction -> index du joueur (-1 = sur le plateau)

var mercenary_holder: int = -1           # -1 = sur son emplacement
var mercenary_next_round: int = -1       # gagné en récompense de Conflit
var reserved_market: Dictionary = {}     # Ambessa : {"card": id, "owner": index}

var winner: int = -1


func player_count() -> int:
	return players.size()


## Joueurs dans l'ordre du tour à partir de `from` (inclus).
func order_from(from: int) -> Array[PlayerState]:
	var out: Array[PlayerState] = []
	for i in players.size():
		out.append(players[(from + i) % players.size()])
	return out


func opponents_of(p: PlayerState) -> Array[PlayerState]:
	var out := order_from((p.index + 1) % players.size())
	out.erase(p)
	return out


func shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = t
