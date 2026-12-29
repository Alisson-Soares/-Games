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
@onready var economy: EconomyManager = get_node_or_null(NodePath("Economy")) as EconomyManager
@onready var game_settings: GameSettings = $GameSettings as GameSettings
@onready var menu_manager: CanvasLayer = $MenuManager as CanvasLayer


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
			player.global_position = boat.get_deck_spawn_global_position()
		if ocean_node != null:
			player.set_ocean(ocean_node)
		player.bind_world_systems(weather, psicose)

	if weather != null and ocean_node != null:
		weather.set_ocean(ocean_node)

	if economy == null:
		economy = EconomyManager.new()
		economy.name = "Economy"
		add_child(economy)

	if objectives != null:
		objectives.bind_systems(boat, ocean_node, player)
		objectives.bind_economy(economy)
		objectives.bind_world_references(map, psicose)

	if map != null:
		var spawner: WreckSpawner = map.get_wreck_spawner()
		if spawner != null:
			spawner.bind_tracking_targets(boat, player)

	if map != null and objectives != null:
		if not map.world_generated.is_connected(_on_world_generated):
			map.world_generated.connect(_on_world_generated)

	if hud != null:
		hud.bind_systems(player, boat, objectives, economy, map)

	if psicose != null:
		psicose.bind_systems(player, boat, ocean_node, weather, map, objectives)

	if boat != null and boat.has_method(&"get_radar_controller"):
		var radar: BoatRadarController = boat.get_radar_controller()
		if radar != null:
			radar.bind_world_systems(map, objectives, psicose, player)

	if game_settings != null:
		game_settings.apply_all(weather)

	if menu_manager != null:
		menu_manager.call(&"bind_systems", game_settings, player, weather, map, psicose, hud, economy, objectives)
		menu_manager.call(&"open_main_menu")


func _on_world_generated(_seed_value: int, _summary: Dictionary) -> void:
	if objectives != null:
		objectives.resnap_idle_targets()
		objectives.on_world_regenerated()
