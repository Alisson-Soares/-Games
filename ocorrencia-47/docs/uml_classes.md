# Diagrama UML de Classes e Ligações — Ocorrência 47 (Godot 4.7)

> **Escopo:** Levantamento fiel ao código atual (`.gd` e `.tscn`) de **Ocorrência 47**, respeitando `docs/alma.md`, `docs/move.md` e `docs/org.md`. Nenhuma classe ou ligação futura não implementada foi adicionada.

---

## 1. Legenda de Relações UML

| Símbolo Mermaid | Relação | Significado no Projeto |
| :--- | :--- | :--- |
| `<\|--` | **Herança / Extensão** | `extends` entre classes GDScript (ou classes base da engine/addon) |
| `*--` | **Composição** | Nó filho direto na `.tscn` ou instanciado/possuído exclusivamente pelo pai |
| `o--` | **Agregação** | Coleção ou referência estrutural a instâncias gerenciadas |
| `-->` | **Associação / Referência** | Referência tipada (`@export`, `@onready`, `bind_systems`, `set_*`) |
| `..>` | **Dependência / Sinais / Grupos** | Conexão de `signal`, `preload`, `get_nodes_in_group(...)` ou chamada de contexto |

---

## 2. Diagrama UML Principal (Jogo em `core/main.tscn`)

```mermaid
classDiagram
    direction TB

    %% =========================================================
    %% CORE
    %% =========================================================
    class MainController {
        <<Node3D>>
        +MapController map
        +Boat boat
        +Player player
        +WeatherSystem weather
        +PsicoseManager psicose
        +HUDController hud
        +ObjectivesManager objectives
        +GameSettings game_settings
        +MenuManager menu_manager
    }

    class GameSettings {
        <<Node>>
        +float camera_sensitivity
        +bool screen_shake_enabled
        +bool subtitles_enabled
        +bool unlimited_oxygen_enabled
        +bool debug_mode_enabled
        +signal settings_changed()
        +signal controls_changed()
        +rebind_action()
        +apply_all(weather)
        +save_to_disk()
        +load_from_disk()
    }

    class DebugPanel {
        <<VBoxContainer>>
        +bind_systems(weather, player, map, psicose, settings)
        +refresh_readout()
        +select_weather_preset(id)
        +trigger_psychosis_level(lvl)
    }

    MainController *-- MapController : $Map
    MainController *-- Boat : $Boat
    MainController *-- Player : $Player
    MainController *-- WeatherSystem : $Weather
    MainController *-- PsicoseManager : $Psicose
    MainController *-- HUDController : $HUD
    MainController *-- ObjectivesManager : $Objectives
    MainController *-- GameSettings : $GameSettings
    MainController *-- MenuManager : $MenuManager

    %% =========================================================
    %% PLAYER & FSM
    %% =========================================================
    class Player {
        <<CharacterBody3D>>
        +Boat boat
        +Ocean ocean
        +CameraRig camera_rig
        +TetherCable tether_cable
        +OxygenSystem oxygen_system
        +PlayerItemController item_controller
        +PlayerStateMachine state_machine
        +bool is_dead
        +bool input_blocked
        +bind_world_systems(weather, psicose)
        +get_move_speed_multiplier() float
        +is_on_boat() bool
        +is_head_underwater() bool
        +apply_boat_coupling()
        +on_drowned()
        +respawn_on_boat()
    }

    class CameraRig {
        <<Node3D>>
        +Camera3D camera
        +float walk_eye_height
        +float swim_eye_height
        +get_look_yaw() float
        +get_look_basis() Basis
        +get_current_profile() CameraProfile
    }

    class OxygenSystem {
        <<Node>>
        +float current_oxygen
        +float max_oxygen
        +bool unlimited_oxygen
        +bool is_dead
        +signal oxygen_changed(current, max, ratio)
        +signal agony_changed(intensity)
        +signal drowned()
        +signal respawn_completed()
        +set_external_drain_multiplier(mult)
        +refill_oxygen()
    }

    class TetherCable {
        <<Node3D>>
        +set_tether_reel(reel)
        +set_linked(linked)
        +step_rope(pos, delta)
        +apply_tether_constraint_full()
        +get_stretch_ratio() float
    }

    class PlayerStateMachine {
        <<Node>>
        +PlayerState current_state
        +bool is_sprinting
        +bool has_tether_attached
        +bool is_linked
        +PilotCameraMode last_pilot_camera_mode
        +signal state_changed(state_name)
        +signal substate_changed()
        +transition_to(state_name)
        +get_main_state() MainState
        +enter_water()
        +exit_water_to_walking()
        +cut_tether()
    }

    class PlayerState {
        <<Node>>
        +Player player
        +PlayerStateMachine state_machine
        +enter()
        +exit()
        +handle_input(event)
        +process(delta)
        +physics_process(delta)
    }

    class StateWalking {
        <<PlayerState>>
        +float walk_speed
        +float sprint_speed
    }
    class StatePiloting {
        <<PlayerState>>
    }
    class StateSwimFree {
        <<PlayerState>>
        +float swim_speed
    }
    class StateSwimLinked {
        <<PlayerState>>
        +float swim_speed
    }

    Player *-- CameraRig : $CameraRig
    Player *-- OxygenSystem : $OxygenSystem
    Player *-- TetherCable : $TetherCable
    Player *-- PlayerItemController : $ItemController
    Player *-- PlayerStateMachine : $StateMachine
    PlayerStateMachine *-- PlayerState : estados filhos
    PlayerState <|-- StateWalking
    PlayerState <|-- StatePiloting
    PlayerState <|-- StateSwimFree
    PlayerState <|-- StateSwimLinked
    Player --> Boat : boat
    Player --> Ocean : ocean
    TetherCable --> TetherReel : reel
    OxygenSystem --> Player : parent
    StatePiloting --> Boat : throttle/steer/panel
    StateWalking ..> Ocean : should_player_enter_water
    StateSwimFree ..> Ocean : compute_player_swim_velocity
    StateSwimLinked ..> Ocean : compute_player_swim_velocity
    StateSwimLinked ..> TetherCable : constraint

    %% =========================================================
    %% ITEMS & HOTBAR
    %% =========================================================
    class PlayerItemController {
        <<Node>>
        +HotbarData hotbar
        +signal hotbar_disabled_changed(disabled)
        +signal reorder_mode_changed(enabled)
        +signal swap_source_changed(slot_index)
        +signal hold_progress_changed(slot_index, progress)
        +signal feedback_emitted(message, is_error)
        +signal slot_error_flash(slot_index)
        +signal vision_penalty_changed(intensity)
        +bind_world_systems(weather, psicose)
        +get_move_speed_multiplier() float
        +set_flashlight_state(enabled, config)
        +apply_calmative_effect(pts, dur)
        +apply_caffeine_effect(...) bool
        +swap_hotbar_slots(from, to) bool
        +reset_all_cooldowns()
    }

    class HotbarData {
        <<Resource>>
        +signal slots_changed()
        +signal slot_changed(slot_index, item)
        +signal slots_swapped(from, to)
        +get_slot(index) ItemBase
        +set_slot(index, item) ItemBase
        +insert_item(item) int
        +remove_slot(index) ItemBase
        +swap_slots(from, to) bool
    }

    class ItemUseContext {
        <<RefCounted>>
        +Player player
        +Boat boat
        +Ocean ocean
        +WeatherSystem weather
        +PsicoseManager psicose
        +Node effects_target
        +is_piloting() bool
        +is_in_water() bool
        +is_underwater() bool
        +is_on_boat() bool
        +is_raining() bool
        +is_night() bool
    }

    class ItemBase {
        <<Resource>>
        +StringName item_id
        +String display_name
        +Texture2D icon
        +ActivationMode activation_mode
        +float cooldown_seconds
        +float cooldown_remaining
        +bool is_active
        +signal state_changed()
        +validate_requirements(context) Dictionary
        +try_activate(context) Dictionary
        +tick(delta, context)
    }

    class SingleUseItem {
        <<ItemBase>>
        +bool consumed
    }
    class MultiUseItem {
        <<ItemBase>>
        +int max_charges
        +int remaining_charges
    }
    class ContinuousItem {
        <<ItemBase>>
        +signal auto_deactivated(reason)
        +validate_stay_active(context) Dictionary
        +force_deactivate(context, reason)
    }

    class BasicFlashlightItem {
        <<ContinuousItem>>
        +float beam_range_meters
        +float beam_spot_angle_deg
    }
    class CalmativeMedicineItem {
        <<MultiUseItem>>
        +float psychosis_reduction_points
        +float psychosis_reduction_duration_seconds
    }
    class CaffeineItem {
        <<MultiUseItem>>
        +float speed_buff_multiplier
        +float speed_buff_duration_seconds
        +float repeat_penalty_window_seconds
    }

    ItemBase <|-- SingleUseItem
    ItemBase <|-- MultiUseItem
    ItemBase <|-- ContinuousItem
    ContinuousItem <|-- BasicFlashlightItem
    MultiUseItem <|-- CalmativeMedicineItem
    MultiUseItem <|-- CaffeineItem
    HotbarData o-- ItemBase : 4 slots
    PlayerItemController *-- HotbarData
    PlayerItemController *-- ItemUseContext
    PlayerItemController *-- WaterLightInfluence : FlashlightWaterInfluence
    PlayerItemController --> WeatherSystem : _weather
    PlayerItemController --> PsicoseManager : _psicose
    ItemBase ..> ItemUseContext : valida/aplica

    %% =========================================================
    %% BOAT
    %% =========================================================
    class Boat {
        <<Node3D>>
        +BoatCollisionRig collision_body
        +BoatWaterMask water_mask_volume
        +BoatBowWave bow_wave_area
        +TetherReel tether_reel
        +SireneLight sirene_light
        +BoatDeckWater deck_water
        +WaterLightInfluence farol_water_influence
        +bool autopilot_enabled
        +set_ocean(ocean)
        +set_pilot_input(throttle, steer)
        +toggle_autopilot() bool
        +toggle_headlight() bool
        +toggle_siren() bool
        +get_forward_speed_kmh() float
    }

    class BoatCollisionRig {
        <<AnimatableBody3D>>
        +rebuild_collision() int
        +fit_cabin_water_blocker(cabin_body)
    }
    class BoatWaterMask {
        <<Area3D>>
        +get_shader_mask_data() Dictionary
    }
    class BoatBowWave {
        <<Area3D>>
        +update_bow_wake(ocean, intensity)
    }
    class BoatDeckWater {
        <<Node3D>>
    }
    class SireneLight {
        <<Node3D>>
        +set_enabled(value)
    }
    class TetherReel {
        <<Node3D>>
        +signal player_entered_reel(body)
        +signal player_exited_reel(body)
        +set_max_length(new_max)
        +get_stretch_ratio() float
    }
    class BoatLightUpgradeData {
        <<Resource>>
        +StringName upgrade_id
        +LightSlot target_slot
        +float light_energy
        +float light_range
    }

    Boat *-- BoatCollisionRig : $CollisionBody
    Boat *-- BoatWaterMask : $WaterMaskVolume
    Boat *-- BoatBowWave : $BowWaveArea
    Boat *-- BoatDeckWater : $DeckWater
    Boat *-- TetherReel : $MountPoints/TetherReel
    Boat *-- SireneLight : $MountPoints/Lights/SireneLight
    Boat *-- WaterLightInfluence : Farol
    Boat --> Ocean : _ocean

    %% =========================================================
    %% MAP & OCEAN
    %% =========================================================
    class MapController {
        <<Node3D>>
        +Ocean ocean
        +Node3D islands_root
        +signal world_generated(seed, summary)
        +generate_world(seed) Dictionary
        +get_island_nodes() Array~Island~
        +is_inside_operational_area(pos) bool
    }

    class WorldSeedRandomizer {
        <<Node>>
        +next_seed() int
    }

    class Island {
        <<Node3D>>
        +bool is_inhabited
        +float coast_radius
        +configure_from_data(data)
    }

    class Ocean {
        <<Node3D>>
        +OceanWavesNode waves_node
        +OceanSeabedNode seabed_node
        +OceanPlayerInteract player_interact
        +MarineSnow marine_snow
        +get_wave_height(pos) float
        +get_seabed_info_at(x, z) Dictionary
        +compute_player_swim_velocity()
        +is_point_blocked_by_boat(pos) bool
    }

    class OceanStateMachine {
        <<Node>>
    }
    class OceanWavesNode {
        <<Node>>
        +sync_water_lights()
        +update_boat_water_mask()
    }
    class OceanSeabedNode {
        <<Node>>
        +signal seabed_generated(seed, summary)
        +signal seabed_ready()
        +generate(seed, radius, start_pos)
    }
    class OceanPlayerInteract {
        <<Node>>
        +compute_swim_velocity()
    }
    class OceanBuoyancyBody {
        <<Node>>
    }
    class SeabedChunkTerrain {
        <<ChunkTerrain>>
        +setup_procedural(seed, around)
    }
    class SeabedTerrainGen {
        <<LiteTerrainGen>>
        +height_at(wx, wz) float
        +query_point(wx, wz) Dictionary
    }
    class SeabedBiomes {
        <<TerrainBiomes>>
        +get_definition(biome) SeabedBiomeDefinition
    }
    class SeabedBiomeDefinition {
        <<Resource>>
    }
    class WaterLightInfluence {
        <<Node3D>>
        +bool enabled
        +float penetration_depth
        +collect_active_lights(water_y) Array
        +update_underwater_beams()
    }
    class MarineAmbient {
        <<Node3D>>
        +signal marine_life_visibility_changed(hidden)
        +set_psychosis_vanish(hidden, duration)
    }
    class MarineSnow {
        <<Node3D>>
        +sync_water_lights()
    }
    class CommonSchools {
        <<Node3D>>
    }
    class BioluminescentSchool {
        <<Node3D>>
    }

    MapController *-- Ocean : $Ocean
    MapController o-- Island : instancia em Islands
    MapController ..> WorldSeedRandomizer : preload
    Ocean *-- OceanStateMachine : $OceanStateMachine
    OceanStateMachine *-- OceanWavesNode : $WavesNode
    OceanStateMachine *-- OceanSeabedNode : $SeabedNode
    OceanStateMachine *-- OceanPlayerInteract : $PlayerInteract
    Ocean *-- SeabedChunkTerrain : $SeabedTerrain
    Ocean *-- MarineAmbient : $Ambient
    MarineAmbient *-- MarineSnow : $MarineSnow
    MarineAmbient *-- CommonSchools : $CommonSchools
    MarineAmbient *-- BioluminescentSchool : $BioluminescentSchool
    OceanSeabedNode --> SeabedChunkTerrain
    SeabedChunkTerrain --> SeabedTerrainGen
    SeabedChunkTerrain --> SeabedBiomes
    SeabedBiomes o-- SeabedBiomeDefinition
    Ocean ..> WaterLightInfluence : grupo water_light_influence
    OceanBuoyancyBody ..> Ocean : grupo ocean

    %% =========================================================
    %% WEATHER & PSICOSE & OBJECTIVES
    %% =========================================================
    class WeatherSystem {
        <<Node3D>>
        +WeatherState current_weather
        +bool night_rain_override
        +WaterAtmosphere water_atmosphere
        +signal weather_changed(state, name)
        +set_weather(state, immediate)
        +get_fear_climate_profile() StringName
    }

    class WaterAtmosphere {
        <<Node>>
        +set_ocean(ocean)
        +is_underwater() bool
        +set_psychosis_visibility_drop(v)
        +set_caffeine_vision_penalty(v)
    }

    class PsicoseManager {
        <<Node3D>>
        +FearSystem fear_system
        +PredatorTraces predator_traces
        +CableCutManager cable_cut_manager
        +EnvironmentalHorror environmental_horror
        +signal fear_changed(fear, rate)
        +signal psychosis_triggered(type, label, dur)
        +signal psychosis_ended(type)
        +bind_systems(player, boat, ocean, weather, map, objectives)
        +force_trigger_psychosis(type)
        +add_fear(amount)
    }

    class FearSystem {
        <<Node>>
        +float current_fear
        +signal fear_changed(fear, net_rate)
        +step_fear(delta, context) float
    }
    class PredatorTraces {
        <<Node3D>>
        +signal silhouette_spawned(pos)
        +signal silhouette_despawned()
        +spawn_water_silhouette()
    }
    class CableCutManager {
        <<Node>>
        +signal cable_cut_executed(pos)
        +can_trigger_cut() bool
        +execute_cable_cut(player) bool
    }
    class EnvironmentalHorror {
        <<Node3D>>
    }

    class ObjectivesManager {
        <<Node>>
        +is_mission_active() bool
        +get_mission_progress_ratio() float
    }
    class MissionData {
        <<Resource>>
        +StringName mission_id
        +StringName mission_type
        +StringName biome
        +StringName weather_preset
    }
    class RescueTarget {
        <<Node3D>>
    }

    WeatherSystem *-- WaterAtmosphere : $WaterAtmosphere
    WaterAtmosphere --> Ocean : _ocean
    PsicoseManager *-- FearSystem : $FearSystem
    PsicoseManager *-- PredatorTraces : $PredatorTraces
    PsicoseManager *-- CableCutManager : $CableCutManager
    PsicoseManager *-- EnvironmentalHorror : $EnvironmentalHorror
    PsicoseManager --> Player
    PsicoseManager --> Boat
    PsicoseManager --> Ocean
    PsicoseManager --> WeatherSystem
    PsicoseManager --> MapController
    PsicoseManager --> ObjectivesManager
    PsicoseManager --> MarineAmbient
    CableCutManager ..> Player : cut_tether()

    %% =========================================================
    %% HUD & MENUS
    %% =========================================================
    class HUDController {
        <<CanvasLayer>>
        +bind_systems(player, boat)
    }
    class HotbarUI {
        <<VBoxContainer>>
        +bind_item_controller(controller)
    }
    class HotbarSlotUI {
        <<Control>>
        +int slot_index
        +signal slot_swap_requested(from, to)
        +signal slot_reorder_clicked(idx)
        +signal slot_press_started(idx)
        +signal slot_press_ended(idx)
    }
    class MenuManager {
        <<CanvasLayer>>
        +Screen active_screen
        +signal screen_changed(screen)
        +signal debug_tab_revealed()
        +bind_systems(settings, player, weather, map, psicose, hud)
        +reveal_debug_tab(switch)
    }
    class ControlsMenu {
        <<VBoxContainer>>
        +bind_settings(settings)
    }
    class VideoMenu {
        <<VBoxContainer>>
        +bind_settings(settings)
    }
    class AudioMenu {
        <<VBoxContainer>>
        +bind_settings(settings)
    }

    HUDController *-- HotbarUI : HotbarUI
    HotbarUI *-- HotbarSlotUI : 4 slots
    HUDController --> Player
    HUDController --> Boat
    HUDController --> OxygenSystem
    HUDController --> PlayerItemController
    HotbarUI --> PlayerItemController
    HotbarUI --> HotbarData
    MenuManager *-- ControlsMenu
    MenuManager *-- VideoMenu
    MenuManager *-- AudioMenu
    MenuManager *-- DebugPanel
    MenuManager --> GameSettings
    MenuManager --> Player
    MenuManager --> WeatherSystem
    MenuManager --> MapController
    MenuManager --> PsicoseManager
    MenuManager --> HUDController
    ControlsMenu --> GameSettings
    VideoMenu --> GameSettings
    AudioMenu --> GameSettings
    DebugPanel --> WeatherSystem
    DebugPanel --> Player
    DebugPanel --> MapController
    DebugPanel --> PsicoseManager
    DebugPanel --> GameSettings
```

---

## 3. Diagrama Complementar: Addon `lite_terrain` e Scripts de Showcase (`scripts/`)

Estes scripts existem no repositório fora do fluxo principal de `core/main.tscn` (`addons/lite_terrain/` é herdado pelo terreno do oceano; `scripts/` compõem `scenes/main_showcase.tscn` e geradores de ruído):

```mermaid
classDiagram
    direction LR

    %% Addon Lite Terrain -> usado por map/ocean/ocean_state/
    class TerrainBiomes {
        <<Resource - addon>>
    }
    class ChunkTerrain {
        <<StaticBody3D - addon>>
    }
    class LiteTerrainGen {
        <<RefCounted - addon>>
    }
    class SeabedBiomes
    class SeabedChunkTerrain
    class SeabedTerrainGen

    TerrainBiomes <|-- SeabedBiomes
    ChunkTerrain <|-- SeabedChunkTerrain
    LiteTerrainGen <|-- SeabedTerrainGen

    %% Showcase & Bake Scripts (scenes/main_showcase.tscn)
    class AtmosphereCloudController {
        <<Node>>
    }
    class OceanController {
        <<Node3D>>
    }
    class FreeFlyCamera {
        <<Camera3D>>
    }
    class BenchmarkHarness {
        <<Node>>
    }
    class CloudNoiseGenerator {
        <<RefCounted>>
    }
    class OceanNoiseGenerator {
        <<RefCounted>>
    }

    AtmosphereCloudController ..> CloudNoiseGenerator : preload
    OceanController ..> AtmosphereCloudController : preload
    OceanController ..> OceanNoiseGenerator : preload
    FreeFlyCamera ..> AtmosphereCloudController : preload
    FreeFlyCamera ..> OceanController : preload
    BenchmarkHarness ..> AtmosphereCloudController : preload
```

---

## 4. Mapeamento das Cenas (`.tscn`) e Nós com Script

| Cena (`.tscn`) | Nó Raiz / Filhos Principais com Script |
| :--- | :--- |
| [main.tscn](file:///home/tarben/ocorrencia-47/core/main.tscn) | `Main` (`MainController`) → `Map`, `Boat`, `Player`, `Weather`, `Psicose`, `HUD`, `Objectives` (`ObjectivesManager`), `GameSettings` (`GameSettings`), `MenuManager` (`MenuManager`) |
| [player.tscn](file:///home/tarben/ocorrencia-47/player/player.tscn) | `Player` (`Player`) → `CameraRig` (`CameraRig`), `TetherCable` (`TetherCable`), `OxygenSystem` (`OxygenSystem`), `ItemController` (`PlayerItemController`), `StateMachine` (`PlayerStateMachine` → `Walking`, `Piloting`, `SwimFree`, `SwimLinked`) |
| [boat.tscn](file:///home/tarben/ocorrencia-47/boat/boat.tscn) | `Boat` (`Boat`) → `CollisionBody` (`BoatCollisionRig`), `MountPoints/TetherReel` (`tether_reel.tscn`), `MountPoints/Lights/WaterLightInfluence` (`WaterLightInfluence`), `MountPoints/Lights/SireneLight` (`SireneLight`), `DeckWater` (`BoatDeckWater`), `WaterMaskVolume` (`BoatWaterMask`), `BowWaveArea` (`BoatBowWave`) |
| [tether_reel.tscn](file:///home/tarben/ocorrencia-47/boat/tether/tether_reel.tscn) | `TetherReel` (`TetherReel`) |
| [map.tscn](file:///home/tarben/ocorrencia-47/map/map.tscn) | `Map` (`MapController`) → `Ocean` (`ocean.tscn`), `WorldSeedRandomizer` (`WorldSeedRandomizer`), `Islands` |
| [island.tscn](file:///home/tarben/ocorrencia-47/map/island/island.tscn) | `Island` (`Island`) |
| [ocean.tscn](file:///home/tarben/ocorrencia-47/map/ocean/ocean.tscn) | `Ocean` (`Ocean`) → `OceanStateMachine` (`OceanStateMachine` → `WavesNode`, `SeabedNode`, `PlayerInteract`), `SeabedTerrain` (`SeabedChunkTerrain`), `Ambient` (`MarineAmbient` → `MarineSnow`, `CommonSchools`, `BioluminescentSchool`) |
| [weather.tscn](file:///home/tarben/ocorrencia-47/weather/weather.tscn) | `Weather` (`WeatherSystem`) → `WaterAtmosphere` (`WaterAtmosphere`) |
| [psicose.tscn](file:///home/tarben/ocorrencia-47/psicose/psicose.tscn) | `Psicose` (`PsicoseManager`) → `FearSystem` (`FearSystem`), `PredatorTraces` (`PredatorTraces`), `CableCutManager` (`CableCutManager`), `EnvironmentalHorror` (`EnvironmentalHorror`) |
| [hud.tscn](file:///home/tarben/ocorrencia-47/hud/hud.tscn) | `HUD` (`HUDController`) *(instancia `HotbarUI` e 4× `HotbarSlotUI` via script)* |
| [main_showcase.tscn](file:///home/tarben/ocorrencia-47/scenes/main_showcase.tscn) | `MainShowcase` → `Camera3D` (`FreeFlyCamera`), `AtmosphereCloudController`, `BenchmarkHarness`, `OceanController` *(cena de showcase isolada)* |

---

## 5. Resumo das Ligações Críticas

1. **Orquestração Principal (`MainController`):** no `_ready()` de `core/main.tscn`, vincula `Ocean` ao `Boat`, `Boat`/`Ocean`/`Weather`/`Psicose` ao `Player`, `Ocean` ao `WeatherSystem`, `Player`/`Boat` ao `HUDController`, todos os sistemas ao `PsicoseManager`, aplica `GameSettings` e abre o `MenuManager`.
2. **Barco, Colisão, Máscara e Luzes (`Boat`):** centraliza `BoatCollisionRig` (colisão do casco), `BoatWaterMask` (volume que recorta a água no convés/cabine em conjunto com `OceanWavesNode`), `BoatBowWave` (esteira na proa), `BoatDeckWater`, `TetherReel` e `SireneLight`/`WaterLightInfluence` (farol penetrando o shader oceânico).
3. **Jogador, FSM, Câmera, Cabo e Oxigênio (`Player`):** `PlayerStateMachine` gerencia 4 estados exclusivos (`StateWalking`, `StatePiloting`, `StateSwimFree`, `StateSwimLinked`); `CameraRig` lê o estado/modo de câmera (`CABIN_FP` vs `EXTERNAL_TP`) e aplica o perfil; `TetherCable` sincroniza com `TetherReel` e restringe `StateSwimLinked`; `OxygenSystem` monitora submersão/agonia e notifica `HUDController` e `Player` (`on_drowned`/`respawn_on_boat`).
4. **Itens e Hotbar em 4 Bóias (`PlayerItemController` + `HotbarData` + `HotbarUI`):** `PlayerItemController` gerencia `HotbarData` (4 slots), valida requisitos via `ItemUseContext`, controla a luz `FlashlightWaterInfluence` (`BasicFlashlightItem`), drena medo gradual (`CalmativeMedicineItem` → `PsicoseManager`), aplica multiplicador de velocidade nos estados de movimento do `Player` e penalidade de visão (`CaffeineItem` → `WaterAtmosphere` e vinheta no `HUDController`).
5. **Oceano, Terreno e Atmosfera (`MapController`, `Ocean`, `WeatherSystem`):** `MapController` gera semente e instancia `Island`s; `Ocean` coordena `OceanWavesNode`, `OceanSeabedNode` (`SeabedChunkTerrain` + `SeabedTerrainGen` + `SeabedBiomes`), `OceanPlayerInteract`, `MarineAmbient` e coleta luzes do grupo `water_light_influence`; `WeatherSystem` + `WaterAtmosphere` gerenciam céu, chuva, transição superfície↔submerso e atenuação de visibilidade.
6. **Psicose, Menus e Debug (`PsicoseManager`, `MenuManager`, `DebugPanel`):** `PsicoseManager` alimenta `FearSystem` (clima, profundidade, alívio em barco/cabine/ilha/`fear_light_source`), dispara eventos de nível 1–6 (incluindo `CableCutManager` e `PredatorTraces`) e pausa quando `MenuManager` abre menus; `DebugPanel` (`wwssadadzx`) inspeciona e aciona estados de clima, oxigênio, corda, psicose e itens.
