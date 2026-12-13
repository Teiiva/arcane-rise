class_name Decider
extends RefCounted
## Toutes les décisions d'un joueur passent par ici : le moteur ne sait pas
## si c'est une interface 2D, une scène 3D, un test automatique ou le réseau.
##
## pick() reçoit des libellés et renvoie les indices choisis (entre min_n et max_n).
## Une implémentation peut attendre (await) un clic : le moteur attend avec elle.
## `context` donne des informations en plus pour l'affichage
## (ex. {"kind": "space", "ids": [...]} pour surligner des emplacements en 3D).

func pick(_player: PlayerState, _prompt: String, _options: Array[String],
		_min_n: int = 1, _max_n: int = 1, _context: Dictionary = {}) -> Array[int]:
	return [0]
