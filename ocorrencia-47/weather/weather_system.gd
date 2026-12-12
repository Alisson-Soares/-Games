class_name WeatherSystem
extends Node3D
## Controle de estados climáticos (Dia, Noite, Chuva, Névoa dinâmica).

enum WeatherState {
	DAY,
	NIGHT,
	RAIN,
	FOG,
}

@export var current_weather: WeatherState = WeatherState.FOG
