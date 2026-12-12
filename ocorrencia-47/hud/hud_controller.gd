class_name HUDController
extends CanvasLayer
## Atualização de status de movimentação e prompts de interação [E].

@onready var status_label: Label = $OverlayRoot/StatusLabel as Label
@onready var prompt_label: Label = $OverlayRoot/PromptLabel as Label

var _player: Player = null
var _boat: Boat = null


func bind_systems(target_player: Player, target_boat: Boat) -> void:
	_player = target_player
	_boat = target_boat


func _process(_delta: float) -> void:
	if _player == null or _player.state_machine == null:
		return

	var sm: PlayerStateMachine = _player.state_machine
	var state_name: String = str(sm.current_state.name) if sm.current_state != null else "None"
	var autopilot_text: String = "ON" if (_boat != null and _boat.autopilot_enabled) else "OFF"
	var tether_text: String = "Sim" if (sm.has_tether_attached or sm.is_linked) else "Não"

	if status_label != null:
		status_label.text = "Estado: %s | Cabo: %s | Piloto Auto: %s" % [state_name, tether_text, autopilot_text]

	if prompt_label != null:
		prompt_label.text = _resolve_prompt(sm)


func _resolve_prompt(sm: PlayerStateMachine) -> String:
	var main_state: PlayerStateMachine.MainState = sm.get_main_state()
	if main_state == PlayerStateMachine.MainState.PILOTING:
		return "[E] Sair do Leme | [Tab] Câmera | [Clique] Piloto Automático"

	var nearby: StringName = _player.get_nearby_interaction_group()
	match nearby:
		&"boat_control_panel":
			return "[E] Pilotar Barco"
		&"boat_tether_winch":
			return "[E] Soltar Cabo" if sm.has_tether_attached else "[E] Amarrar Cabo"
		&"boat_ladder":
			if main_state == PlayerStateMachine.MainState.SWIMMING:
				return "[E] Subir Escada"
	return ""
