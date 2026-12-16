class_name ItemUseContext
extends RefCounted
## Snapshot desacoplado de referências e estado ambiental para validar e aplicar uso de itens.

var player: Player = null
var boat: Boat = null
var ocean: Ocean = null
var weather: WeatherSystem = null
var psicose: PsicoseManager = null
var effects_target: Node = null


func is_piloting() -> bool:
	return (
		player != null
		and player.state_machine != null
		and player.state_machine.get_main_state() == PlayerStateMachine.MainState.PILOTING
	)


func is_in_water() -> bool:
	return (
		player != null
		and player.state_machine != null
		and player.state_machine.is_swimming()
	)


func is_underwater() -> bool:
	if player == null:
		return false
	if player.is_head_underwater():
		return true
	return (
		weather != null
		and weather.water_atmosphere != null
		and weather.water_atmosphere.is_underwater()
	)


func is_on_boat() -> bool:
	if player == null:
		return false
	if is_piloting() or is_in_water():
		return false
	return player.is_on_boat()


func is_raining() -> bool:
	if weather == null:
		return false
	return weather.current_weather == WeatherSystem.WeatherState.RAIN or weather.night_rain_override


func is_night() -> bool:
	if weather == null:
		return false
	return weather.current_weather == WeatherSystem.WeatherState.NIGHT or weather.night_rain_override
