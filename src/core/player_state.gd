class_name PlayerState
extends RefCounted
## Données d'un joueur. Aucune règle ici : seulement l'état et des lectures.
## Les cartes sont des ids (String) ; les exemplaires identiques partagent l'id.

const TOTAL_TROOPS := 12
const RESOURCES := ["coin", "hextech", "shimmer", "reputation", "sword", "vp"]

var index: int = 0
var display_name: String = ""
var champion: Dictionary = {}
var color: Color = Color.WHITE

var res: Dictionary = {}

var deck: Array[String] = []       # le dessus du deck est la fin du tableau
var hand: Array[String] = []
var discard: Array[String] = []
var in_play: Array[String] = []    # cartes jouées en tour Agent + révélées
var runes: Array[String] = []

var influence: Dictionary = {}     # faction -> 0..6

var troops_reserve: int = TOTAL_TROOPS
var troops_garrison: int = 0
var troops_conflict: int = 0

var agents_total: int = 2          # 3 avec le Support
var agents_placed: int = 0
var has_council_seat: bool = false
var once_used: Array[String] = []  # emplacements « une fois par partie » déjà pris
var revealed: bool = false         # a joué son tour Révélation cette manche

var bombs: Array[String] = []      # Silco : Factions des jetons Bombe cachés
var bombs_exploded: bool = false

## Mémoire de tour (remise à zéro au début de chaque tour du joueur).
var turn: Dictionary = {}
## Mémoire de manche (remise à zéro au Rappel).
var round_flags: Dictionary = {}


func _init(i: int = 0, pname: String = "", champ: Dictionary = {}) -> void:
	index = i
	display_name = pname
	champion = champ
	for r in RESOURCES:
		res[r] = 0


func champion_id() -> String:
	return champion.get("id", "")


func troop_name() -> String:
	return champion.get("troop_name", "troupes")


func strength() -> int:
	if troops_conflict <= 0:
		return 0
	return troops_conflict * 2 + int(res.sword)


func owned_cards() -> Array[String]:
	var all: Array[String] = []
	all.append_array(deck)
	all.append_array(hand)
	all.append_array(discard)
	all.append_array(in_play)
	return all


func count_owned(card_id: String) -> int:
	return owned_cards().count(card_id)


func reset_turn() -> void:
	turn = {"recruited": 0, "deployed": 0, "is_reveal": false, "may_pass": false,
		"extra_icons": [], "ignore_blocking": false, "discounts": {}}
