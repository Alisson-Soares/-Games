class_name PlayerState
extends Node
## Classe base abstrata para os estados do jogador.

var player: Player = null
var state_machine: PlayerStateMachine = null


func enter() -> void:
	pass


func exit() -> void:
	pass


func handle_input(_event: InputEvent) -> void:
	pass


func process(_delta: float) -> void:
	pass


func physics_process(_delta: float) -> void:
	pass
