class_name UIDecider
extends Decider
## Decider branché sur une interface : le moteur attend (await) que l'interface
## réponde. N'importe quelle vue (2D de test, plateau 3D...) peut s'en servir :
## elle écoute `requested`, affiche les choix comme elle veut, puis appelle answer().

signal requested(player: PlayerState, prompt: String, options: Array[String], min_n: int, max_n: int, context: Dictionary)
signal _answered(indices: Array[int])

var pending := false


func pick(player: PlayerState, prompt: String, options: Array[String],
		min_n: int = 1, max_n: int = 1, context: Dictionary = {}) -> Array[int]:
	pending = true
	requested.emit(player, prompt, options, min_n, max_n, context)
	var result: Array[int] = await _answered
	pending = false
	return result


func answer(indices: Array[int]) -> void:
	if pending:
		_answered.emit(indices)
