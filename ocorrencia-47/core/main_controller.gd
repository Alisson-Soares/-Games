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


func _ready() -> void:
	if map != null and boat != null:
		var ocean_node: Ocean = map.get_node_or_null(NodePath("Ocean")) as Ocean
		if ocean_node != null:
			boat.set_ocean(ocean_node)

	if player != null and player.camera_rig != null and boat != null:
		player.camera_rig.look_at(boat.global_position + Vector3(0.0, 0.35, 0.0), Vector3.UP)
