class_name RandomDecider
extends Decider
## Choix au hasard. Sert uniquement aux tests automatiques du moteur
## (le jeu n'a pas d'adversaire automatique).

var rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	rng.seed = seed_value


func pick(_player: PlayerState, _prompt: String, options: Array[String],
		min_n: int = 1, max_n: int = 1, _context: Dictionary = {}) -> Array[int]:
	var idx: Array[int] = []
	for i in options.size():
		idx.append(i)
	for i in range(idx.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := idx[i]
		idx[i] = idx[j]
		idx[j] = t
	var hi := mini(max_n, options.size())
	var lo := mini(min_n, hi)
	var n := rng.randi_range(lo, hi)
	return idx.slice(0, n)
