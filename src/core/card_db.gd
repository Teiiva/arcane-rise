class_name CardDB
extends RefCounted
## Charge data/arcane_rise_cards.json et donne un accès par id.
##
## Le JSON est la seule source de vérité des cartes : le moteur ne contient
## aucune valeur de carte en dur. Toute clé inconnue est conservée telle quelle,
## ce qui permet d'ajouter des champs (view, script, ...) sans toucher au code.

const DEFAULT_PATH := "res://data/arcane_rise_cards.json"

var raw: Dictionary = {}
var cards: Dictionary = {}       # id -> carte (départ, Réserve, Atout)
var runes: Dictionary = {}       # id -> Rune
var spaces: Dictionary = {}      # id -> emplacement du plateau
var champions: Dictionary = {}   # id -> Champion
var conflicts: Dictionary = {}   # id -> Conflit
var factions: Dictionary = {}    # id -> Faction
var space_order: Array[String] = []


static func load_from(path: String = DEFAULT_PATH) -> CardDB:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("CardDB : fichier introuvable ou vide : %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("CardDB : JSON invalide : %s" % path)
		return null
	var db := CardDB.new()
	db.raw = _to_ints(parsed)
	db._index()
	return db


## JSON.parse_string renvoie tous les nombres en float : on remet en int
## ceux qui sont entiers, pour ne pas écrire int() partout dans le moteur.
static func _to_ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if is_equal_approx(v, roundf(v)) else v
		TYPE_ARRAY:
			var out: Array = []
			for x in v:
				out.append(_to_ints(x))
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			for k in v:
				d[k] = _to_ints(v[k])
			return d
	return v


func _index() -> void:
	for group in raw.get("cards", {}).values():
		for c in group:
			cards[c.id] = c
	for r in raw.get("runes", []):
		runes[r.id] = r
	for s in raw.get("board_spaces", []):
		spaces[s.id] = s
		space_order.append(s.id)
	for ch in raw.get("champions", []):
		champions[ch.id] = ch
	for cf in raw.get("conflicts", []):
		conflicts[cf.id] = cf
	for f in raw.get("factions", []):
		factions[f.id] = f


func card(id: String) -> Dictionary:
	if cards.has(id):
		return cards[id]
	if runes.has(id):
		return runes[id]
	return {}


func setup() -> Dictionary:
	return raw.get("deck_setup", {})


func faction_ids() -> Array:
	return factions.keys()


## Liste d'ids, une entrée par exemplaire.
func expand(group: Array) -> Array[String]:
	var out: Array[String] = []
	for c in group:
		for i in int(c.get("copies", 1)):
			out.append(c.id)
	return out


func starter_deck() -> Array[String]:
	return expand(raw.cards.get("starter", []))


func atout_deck() -> Array[String]:
	return expand(raw.cards.get("atout", []))


func rune_deck() -> Array[String]:
	return expand(raw.get("runes", []))


func reserve_piles() -> Dictionary:
	var piles := {}
	for c in raw.cards.get("reserve", []):
		piles[c.id] = int(c.get("copies", 0))
	return piles


func conflicts_of_level(level: int) -> Array[String]:
	var out: Array[String] = []
	for c in raw.get("conflicts", []):
		if int(c.level) == level:
			for i in int(c.get("copies", 1)):
				out.append(c.id)
	return out


func resource_name(res: String) -> String:
	return raw.vocab.resources.get(res, {}).get("fr", res)


func faction_name(f: String) -> String:
	if factions.has(f):
		return factions[f].name
	return raw.vocab.factions.get(f, {}).get("fr", f)


func zone_name(z: String) -> String:
	return raw.vocab.zones.get(z, {}).get("fr", z)
