class_name PlayerStateMachine
extends Node
## Gerenciador de transições e estado ativo do jogador.

@export var initial_state: PlayerState
var current_state: PlayerState = null


func _ready() -> void:
	if initial_state != null:
		current_state = initial_state
		current_state.enter()


func transition_to(state_name: StringName) -> void:
	var next_state: PlayerState = get_node_or_null(NodePath(state_name)) as PlayerState
	if next_state == null or next_state == current_state:
		return
	if current_state != null:
		current_state.exit()
	current_state = next_state
	current_state.enter()
