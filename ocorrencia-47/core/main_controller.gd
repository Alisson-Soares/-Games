class_name MainController
extends Node3D
## Gerenciador central do ciclo de partida e comunicação entre sistemas.

@onready var map: MapController = $Map as MapController
@onready var boat: Boat = $Boat as Boat
@onready var player: Player = $Player as Player
@onready var weather: WeatherSystem = $Weather as WeatherSystem
@onready var psicose: PsicoseManager = $Psicose as PsicoseManager
@onready var hud: HUDController = $HUD as HUDController
@onready var objectives: ObjectivesManager = $Objectives as ObjectivesManager
@onready var debug_panel: DebugPanel = $DebugPanel as DebugPanel


func _ready() -> void:
	var ocean_node: Ocean = null
	if map != null:
		ocean_node = map.get_node_or_null(NodePath("Ocean")) as Ocean

	if boat != null and ocean_node != null:
		boat.set_ocean(ocean_node)
		boat.snap_to_ocean_surface()

	if player != null:
		if boat != null:
			player.set_boat(boat)
			player.global_position = boat.to_global(Vector3(1.1, 0.24, 0.0))
		if ocean_node != null:
			player.set_ocean(ocean_node)

	if weather != null and ocean_node != null:
		weather.set_ocean(ocean_node)

	if hud != null:
		hud.bind_systems(player, boat)

	if debug_panel != null:
		debug_panel.bind_systems(weather, player, map)
