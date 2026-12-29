# Diagrama UML — Ocorrência 47

Documentação gerada automaticamente a partir da inspeção estática dos **82 scripts GDScript** do projeto (`Godot 4.8`, cena principal `res://core/main.tscn`).

> **Convenções nos diagramas Mermaid**
> - `<|--` : herança (`extends`)
> - `*--` : composição / nó filho direto
> - `o--` : agregação / referência gerenciada
> - `-->` : dependência / uso

---

## 1. Visão Geral da Arquitetura (Subsistemas)

```mermaid
flowchart TB
    Core["Core & Settings (MainController, GameSettings, LocalizationManager)"]
    Player["Player & FSM (Player, PlayerStateMachine, CameraRig, Visual)"]
    Boat["Boat & Tether (Boat, BoatCollisionRig, BoatMotionAnimator, TetherReel)"]
    Map["Map & Ocean (MapController, Ocean, OceanWavesNode, SeabedTerrainGen)"]
    Items["Items & Hotbar (ItemBase, HotbarData, PlayerItemController)"]
    Obj["Objectives (ObjectivesManager, RescueTarget, MissionData)"]
    Weather["Weather (WeatherSystem, WeatherCycleData, WaterAtmosphere)"]
    Psicose["Psicose (PsicoseManager, FearSystem, CableCutManager, PredatorTraces)"]
    HUD["HUD & Menus (HUDController, MenuManager, HotbarUI)"]

    Core --> Player
    Core --> Boat
    Core --> Map
    Core --> Obj
    Core --> Weather
    Core --> Psicose
    Core --> HUD

    Player --> Boat
    Player --> Map
    Player --> Items
    Player --> Obj
    Player --> Weather
    Player --> Psicose

    Boat --> Map
    Obj --> Boat
    Obj --> Player
    Obj --> Map
    Weather --> Map
    Psicose --> Boat
    Psicose --> Player
    Psicose --> Obj
    Psicose --> Weather
    Psicose --> Map
    HUD --> Player
    HUD --> Boat
    HUD --> Items
    HUD --> Obj
    HUD --> Weather
    HUD --> Psicose
```

---

## 2. Core, Configurações e Localização

```mermaid
classDiagram
    class MainController {
        <<Node3D>>
    }
    class GameSettings {
        <<Node>>
        +signals: 4
        +public_methods: 21
    }
    class LocalizationManager {
        <<RefCounted>>
        +signals: 1
    }
    class NavigationMetrics {
        <<RefCounted>>
        +signals: 1
    }
    class DebugPanel {
        <<VBoxContainer>>
        +public_methods: 20
    }

    MainController --> GameSettings
    MainController --> Player
    MainController --> Boat
    MainController --> MapController
    MainController --> ObjectivesManager
    MainController --> WeatherSystem
    MainController --> PsicoseManager
    MainController --> HUDController
    MainController --> MenuManager
    GameSettings --> LocalizationManager
    GameSettings --> NavigationMetrics
    GameSettings --> WeatherSystem
    NavigationMetrics --> LocalizationManager
    DebugPanel --> GameSettings
    DebugPanel --> Player
    DebugPanel --> TetherReel
    DebugPanel --> WeatherSystem
    DebugPanel --> PsicoseManager
    DebugPanel --> MapController
```

---

## 3. Jogador (`Player`) e Máquina de Estados (FSM)

```mermaid
classDiagram
    class Player {
        <<CharacterBody3D>>
        +boat: Boat
        +ocean: Ocean
        +collision_shape: CollisionShape3D
        +camera_rig: CameraRig
        +tether_cable: TetherCable
        +oxygen_system: OxygenSystem
        +state_machine: PlayerStateMachine
        +item_controller: PlayerItemController
        +visual_controller: PlayerVisualController
        +is_dead: bool
        +input_blocked: bool
        +get_move_input(): Vector2
        +get_vertical_input(): float
        +set_swim_collision_profile(swimming: bool)
        +get_tether_attach_global_position(): Vector3
    }

    class PlayerStateMachine {
        <<Node>>
        <<enum MainState>>
        <<enum PilotCameraMode>>
        +signals: 3
        +is_sprinting: bool
        +is_linked: bool
        +has_tether_attached: bool
        +transition_to(state_name: StringName)
        +start_ladder_climb()
        +exit_water_to_walking()
        +transfer_tether_to_heavy_target(target: RescueTarget)
    }

    class PlayerState {
        <<Node>>
        +player: Player
        +state_machine: PlayerStateMachine
        +enter()
        +exit()
        +handle_input(event: InputEvent)
        +process(delta: float)
        +physics_process(delta: float)
    }

    class StateWalking {
        <<PlayerState>>
    }
    class StatePiloting {
        <<PlayerState>>
    }
    class StateSwimFree {
        <<PlayerState>>
        +swim_speed: float
        +surface_exit_margin: float
    }
    class StateSwimLinked {
        <<PlayerState>>
        +swim_speed: float
        +surface_exit_margin: float
    }
    class StateClimbingLadder {
        <<PlayerState>>
        <<enum Phase>>
        +align_duration: float
        +climb_duration: float
        +get_progress(): float
        +get_phase(): Phase
    }

    class CameraRig {
        <<Node3D>>
        <<enum CameraProfile>>
        +use_neck_camera_anchor: bool
        +neck_eye_forward_offset: float
        +neck_follow_smoothness: float
        +get_look_yaw(): float
        +get_look_basis(): Basis
        +get_current_profile(): CameraProfile
    }

    class PlayerVisualController {
        <<Node3D>>
        +ANIM_IDLE: StringName
        +ANIM_WALK: StringName
        +ANIM_RUN: StringName
        +ANIM_SWIM_IDLE: StringName
        +ANIM_SWIM_PROPULSIVE: StringName
        +ANIM_TREADING_WATER: StringName
        +ANIM_CLIMB_LADDER: StringName
        +swim_tread_speed_threshold: float
        +set_climb_ladder_progress(p: float)
        +get_neck_camera_local_position(): Vector3
    }

    class OxygenSystem {
        <<Node>>
        +signals: 4
        +public_methods: 10
    }

    class TetherCable {
        <<Node3D>>
        +signals: 1
        +apply_tether_constraint_full(...)
        +step_rope(attach_pos: Vector3, delta: float)
        +set_linked(linked: bool)
    }

    PlayerState <|-- StateWalking
    PlayerState <|-- StatePiloting
    PlayerState <|-- StateSwimFree
    PlayerState <|-- StateSwimLinked
    PlayerState <|-- StateClimbingLadder

    Player *-- PlayerStateMachine
    Player *-- CameraRig
    Player *-- PlayerVisualController
    Player *-- OxygenSystem
    Player *-- TetherCable
    Player *-- PlayerItemController
    PlayerStateMachine o-- PlayerState
    CameraRig --> PlayerVisualController
    CameraRig --> PlayerStateMachine
    PlayerVisualController --> PlayerStateMachine
    StateSwimLinked --> RescueTarget
    TetherCable --> TetherReel
    TetherCable --> Boat
```

---

## 4. Embarcação (`Boat`) e Guincho (`TetherReel`)

```mermaid
classDiagram
    class Boat {
        <<Node3D>>
        +ocean: Ocean
        +visual_root: Node3D
        +visual_pivot: Node3D
        +motion_animator: BoatMotionAnimator
        +collision_body: BoatCollisionRig
        +cabin_collision: StaticBody3D
        +water_mask_volume: BoatWaterMask
        +bow_wave_area: BoatBowWave
        +tether_reel: TetherReel
        +farol_light: SpotLight3D
        +sirene_light: SireneLight
        +autopilot_enabled: bool
        +current_forward_speed: float
        +headlight_enabled: bool
        +siren_enabled: bool
        +snap_to_ocean_surface()
        +set_pilot_input(throttle, steer)
        +get_ladder_climb_anchors_local(): Dictionary
        +swap_visual_scene(...)
        +rebuild_collisions(): int
    }

    class BoatCollisionRig {
        <<AnimatableBody3D>>
        <<enum CollisionMode>>
        +rebuild_collision(): int
        +fit_cabin_water_blocker(cabin_body: StaticBody3D)
        +clear_auto_collisions()
    }

    class BoatMotionAnimator {
        <<Node>>
        <<enum PropSpeedTier>>
        +rebind_visual_rig()
        +get_current_speed_tier(): PropSpeedTier
        +get_prop_animation_player(): AnimationPlayer
        +get_move_animation_player(): AnimationPlayer
    }

    class BoatPanelInstruments {
        <<Node>>
        +bind_boat(boat: Boat)
        +set_active(active: bool)
    }

    class PanelScreenCanvas {
        <<Control>>
        <<enum ScreenMode>>
    }

    class BoatWaterMask {
        <<Area3D>>
        <<enum MaskShapeType>>
        +fit_to_hull_aabb(...)
        +get_shader_mask_data(): Dictionary
    }

    class BoatBowWave {
        <<Area3D>>
        +fit_to_hull_aabb(...)
        +update_bow_wake(ocean: Ocean, intensity: float)
    }

    class BoatDeckWater {
        <<Node3D>>
    }

    class SireneLight {
        <<Node3D>>
        +set_enabled(enabled: bool)
        +set_dome_material(mat: BaseMaterial3D)
    }

    class TetherReel {
        <<Node3D>>
        <<enum AttachmentMode>>
        <<enum DredgeState>>
        <<enum LineVisualState>>
        +signals: 8
        +public_methods: 40
    }

    class BoatLightUpgradeData {
        <<Resource>>
        <<enum LightSlot>>
    }

    Boat *-- BoatCollisionRig
    Boat *-- BoatMotionAnimator
    Boat *-- BoatPanelInstruments
    Boat *-- BoatWaterMask
    Boat *-- BoatBowWave
    Boat *-- BoatDeckWater
    Boat *-- SireneLight
    Boat *-- TetherReel
    Boat --> WaterLightInfluence
    Boat --> Ocean
    BoatPanelInstruments *-- PanelScreenCanvas
    BoatPanelInstruments --> NavigationMetrics
    BoatBowWave --> Ocean
    TetherReel --> RescueTarget
```

---

## 5. Itens e Hotbar

```mermaid
classDiagram
    class ItemBase {
        <<Resource>>
        <<enum ActivationMode>>
        <<enum ItemCategory>>
        +signals: 1
        +public_methods: 17
    }
    class ContinuousItem {
        <<ItemBase>>
        +signals: 1
        +public_methods: 8
    }
    class MultiUseItem {
        <<ItemBase>>
        +public_methods: 6
    }
    class SingleUseItem {
        <<ItemBase>>
        +public_methods: 6
    }
    class BasicFlashlightItem {
        <<ContinuousItem>>
    }
    class CaffeineItem {
        <<MultiUseItem>>
    }
    class CalmativeMedicineItem {
        <<MultiUseItem>>
    }
    class ItemUseContext {
        <<RefCounted>>
        +player: Player
        +boat: Boat
        +ocean: Ocean
        +weather: WeatherSystem
        +psicose: PsicoseManager
    }
    class HotbarData {
        <<Resource>>
        +signals: 3
        +public_methods: 12
    }
    class PlayerItemController {
        <<Node>>
        +signals: 7
        +public_methods: 24
    }
    class HotbarUI {
        <<VBoxContainer>>
    }
    class HotbarSlotUI {
        <<Control>>
        +signals: 4
        +public_methods: 11
    }

    ItemBase <|-- ContinuousItem
    ItemBase <|-- MultiUseItem
    ItemBase <|-- SingleUseItem
    ContinuousItem <|-- BasicFlashlightItem
    MultiUseItem <|-- CaffeineItem
    MultiUseItem <|-- CalmativeMedicineItem

    PlayerItemController o-- HotbarData
    PlayerItemController --> ItemBase
    PlayerItemController --> ItemUseContext
    PlayerItemController --> WaterLightInfluence
    HotbarData o-- ItemBase
    HotbarUI *-- HotbarSlotUI
    HotbarUI --> PlayerItemController
    HotbarUI --> HotbarData
    HotbarSlotUI --> ItemBase
    HotbarSlotUI --> HotbarData
```

---

## 6. Mapa, Oceano e Terreno Submarino

```mermaid
classDiagram
    class MapController {
        <<Node3D>>
        +signals: 1
    }
    class Island {
        <<Node3D>>
    }
    class WorldSeedRandomizer {
        <<Node>>
    }
    class Ocean {
        <<Node3D>>
        +public_methods: 29
        +get_wave_height(pos: Vector3): float
        +get_seabed_height(pos: Vector3): float
        +compute_player_swim_velocity(...)
        +update_boat_water_mask(...)
    }
    class OceanWavesNode {
        <<Node>>
        +public_methods: 15
    }
    class OceanSeabedNode {
        <<Node>>
        +signals: 2
        +public_methods: 12
    }
    class OceanPlayerInteract {
        <<Node>>
    }
    class OceanBuoyancyBody {
        <<Node>>
    }
    class OceanStateMachine {
        <<Node>>
    }
    class WaterLightInfluence {
        <<Node3D>>
        <<enum LightType>>
        +enabled: bool
    }
    class SeabedBiomes {
        <<TerrainBiomes>>
        <<enum PrimaryBiome>>
        <<enum ShallowTransitionType>>
    }
    class SeabedBiomeDefinition {
        <<Resource>>
    }
    class SeabedChunkTerrain {
        <<ChunkTerrain>>
    }
    class SeabedTerrainGen {
        <<LiteTerrainGen>>
    }
    class MarineAmbient {
        <<Node3D>>
        +signals: 1
    }
    class MarineSnow {
        <<Node3D>>
    }
    class CommonSchools {
        <<Node3D>>
    }
    class BioluminescentSchool {
        <<Node3D>>
    }

    MapController o-- Island
    MapController o-- Ocean
    Ocean *-- OceanWavesNode
    Ocean *-- OceanSeabedNode
    Ocean *-- OceanPlayerInteract
    Ocean *-- OceanStateMachine
    Ocean o-- MarineSnow
    Ocean --> WaterLightInfluence
    OceanSeabedNode *-- SeabedChunkTerrain
    OceanSeabedNode --> SeabedBiomes
    OceanSeabedNode --> SeabedTerrainGen
    SeabedBiomes o-- SeabedBiomeDefinition
    SeabedChunkTerrain --> SeabedTerrainGen
    SeabedTerrainGen --> SeabedBiomes
    SeabedTerrainGen --> SeabedBiomeDefinition
    MarineAmbient *-- MarineSnow
    OceanBuoyancyBody --> Ocean
```

---

## 7. Objetivos, Clima e Psicose

```mermaid
classDiagram
    class ObjectivesManager {
        <<Node>>
        +signals: 3
        +public_methods: 10
    }
    class RescueTarget {
        <<Node3D>>
        <<enum TargetState>>
        +signals: 4
        +public_methods: 13
    }
    class MissionData {
        <<Resource>>
    }

    class WeatherSystem {
        <<Node3D>>
        <<enum WeatherState>>
        <<enum RareEventType>>
        +signals: 5
        +public_methods: 69
    }
    class WeatherCycleData {
        <<Resource>>
    }
    class WaterAtmosphere {
        <<Node>>
        +public_methods: 8
    }

    class PsicoseManager {
        <<Node3D>>
        <<enum PsychosisType>>
        +signals: 5
        +public_methods: 10
    }
    class FearSystem {
        <<Node>>
        +signals: 1
        +public_methods: 10
    }
    class CableCutManager {
        <<Node>>
        +signals: 1
    }
    class PredatorTraces {
        <<Node3D>>
        +signals: 2
    }
    class EnvironmentalHorror {
        <<Node3D>>
    }

    ObjectivesManager o-- RescueTarget
    ObjectivesManager --> Boat
    ObjectivesManager --> Player
    ObjectivesManager --> Ocean
    ObjectivesManager --> TetherReel
    RescueTarget --> Boat
    RescueTarget --> Ocean

    WeatherSystem *-- WaterAtmosphere
    WeatherSystem o-- WeatherCycleData
    WeatherSystem --> Ocean
    WaterAtmosphere --> Ocean
    WaterAtmosphere --> WaterLightInfluence

    PsicoseManager *-- FearSystem
    PsicoseManager *-- CableCutManager
    PsicoseManager *-- PredatorTraces
    PsicoseManager *-- EnvironmentalHorror
    PsicoseManager --> Boat
    PsicoseManager --> Player
    PsicoseManager --> ObjectivesManager
    PsicoseManager --> WeatherSystem
    PsicoseManager --> MapController
    PsicoseManager --> MarineAmbient
    CableCutManager --> ObjectivesManager
    CableCutManager --> Player
```

---

## 8. HUD e Menus

```mermaid
classDiagram
    class HUDController {
        <<CanvasLayer>>
    }
    class MenuManager {
        <<CanvasLayer>>
        <<enum Screen>>
        <<enum ChoicesTab>>
        +signals: 2
        +public_methods: 16
    }
    class AudioMenu {
        <<VBoxContainer>>
    }
    class VideoMenu {
        <<VBoxContainer>>
    }
    class ControlsMenu {
        <<VBoxContainer>>
    }
    class MetricsMenu {
        <<VBoxContainer>>
    }

    HUDController *-- HotbarUI
    HUDController --> Player
    HUDController --> Boat
    HUDController --> BoatPanelInstruments
    HUDController --> ObjectivesManager
    HUDController --> OxygenSystem
    HUDController --> PlayerItemController
    HUDController --> PlayerStateMachine
    HUDController --> RescueTarget

    MenuManager --> HUDController
    MenuManager --> Player
    MenuManager --> WeatherSystem
    MenuManager --> PsicoseManager
    MenuManager --> MapController
    AudioMenu --> GameSettings
    VideoMenu --> GameSettings
    ControlsMenu --> GameSettings
    MetricsMenu --> GameSettings
    MetricsMenu --> NavigationMetrics
```

---

## 9. Utilitários e Scripts de Cena (`scripts/`)

```mermaid
classDiagram
    class AtmosphereCloudController {
        <<Node>>
        <<enum PerformanceMode>>
        <<enum WeatherPreset>>
    }
    class OceanController {
        <<Node3D>>
        <<enum OceanPreset>>
    }
    class CloudNoiseGenerator {
        <<RefCounted>>
    }
    class OceanNoiseGenerator {
        <<RefCounted>>
    }
    class FreeFlyCamera {
        <<Camera3D>>
    }
    class BenchmarkHarness {
        <<Node>>
    }
    OceanController --> AtmosphereCloudController
    OceanNoiseGenerator --> Ocean
    BenchmarkHarness --> Ocean
```

---

## 10. Catálogo Completo de Scripts (82 arquivos `.gd`)

| Módulo | Arquivo | `class_name` | Herda de (`extends`) | Linhas | Enums | Sinais | Métodos púb. |
|---|---|---|---|---:|---|---:|---:|
| **Boat** | `boat/boat.gd` | `Boat` | `Node3D` | 1168 | — | 0 | 43 |
| **Boat** | `boat/boat_bow_wave.gd` | `BoatBowWave` | `Area3D` | 156 | — | 0 | 5 |
| **Boat** | `boat/boat_collision_rig.gd` | `BoatCollisionRig` | `AnimatableBody3D` | 313 | `CollisionMode` | 0 | 5 |
| **Boat** | `boat/boat_deck_water.gd` | `BoatDeckWater` | `Node3D` | 3 | — | 0 | 0 |
| **Boat** | `boat/boat_light_upgrade_data.gd` | `BoatLightUpgradeData` | `Resource` | 40 | `LightSlot` | 0 | 2 |
| **Boat** | `boat/boat_motion_animator.gd` | `BoatMotionAnimator` | `Node` | 462 | `PropSpeedTier` | 0 | 10 |
| **Boat** | `boat/boat_panel_instruments.gd` | `BoatPanelInstruments` | `Node` | 359 | — | 0 | 10 |
| **Boat** | `boat/boat_water_mask.gd` | `BoatWaterMask` | `Area3D` | 397 | `MaskShapeType` | 0 | 3 |
| **Boat** | `boat/panel_screen_canvas.gd` | `PanelScreenCanvas` | `Control` | 287 | `ScreenMode` | 0 | 0 |
| **Boat** | `boat/sirene_light.gd` | `SireneLight` | `Node3D` | 70 | — | 0 | 2 |
| **Boat** | `boat/tether/tether_reel.gd` | `TetherReel` | `Node3D` | 1508 | `AttachmentMode`, `DredgeState`, `LineVisualState` | 8 | 40 |
| **Core** | `core/debug_panel.gd` | `DebugPanel` | `VBoxContainer` | 1242 | — | 0 | 20 |
| **Core** | `core/game_settings.gd` | `GameSettings` | `Node` | 365 | — | 4 | 21 |
| **Core** | `core/localization/localization_manager.gd` | `LocalizationManager` | `RefCounted` | 196 | — | 1 | 0 |
| **Core** | `core/main_controller.gd` | `MainController` | `Node3D` | 59 | — | 0 | 0 |
| **Core** | `core/navigation_metrics.gd` | `NavigationMetrics` | `RefCounted` | 200 | — | 1 | 0 |
| **HUD** | `hud/hotbar/hotbar_slot_ui.gd` | `HotbarSlotUI` | `Control` | 432 | — | 4 | 11 |
| **HUD** | `hud/hotbar/hotbar_ui.gd` | `HotbarUI` | `VBoxContainer` | 311 | — | 0 | 2 |
| **HUD** | `hud/hud_controller.gd` | `HUDController` | `CanvasLayer` | 490 | — | 0 | 2 |
| **HUD** | `hud/menus/audio_menu.gd` | `AudioMenu` | `VBoxContainer` | 166 | — | 0 | 3 |
| **HUD** | `hud/menus/controls_menu.gd` | `ControlsMenu` | `VBoxContainer` | 206 | — | 0 | 7 |
| **HUD** | `hud/menus/menu_manager.gd` | `MenuManager` | `CanvasLayer` | 683 | `Screen`, `ChoicesTab` | 2 | 16 |
| **HUD** | `hud/menus/metrics_menu.gd` | `MetricsMenu` | `VBoxContainer` | 213 | — | 0 | 4 |
| **HUD** | `hud/menus/video_menu.gd` | `VideoMenu` | `VBoxContainer` | 182 | — | 0 | 4 |
| **Items** | `items/definitions/basic_flashlight_item.gd` | `BasicFlashlightItem` | `ContinuousItem` | 54 | — | 0 | 1 |
| **Items** | `items/definitions/caffeine_item.gd` | `CaffeineItem` | `MultiUseItem` | 62 | — | 0 | 0 |
| **Items** | `items/definitions/calmative_medicine_item.gd` | `CalmativeMedicineItem` | `MultiUseItem` | 51 | — | 0 | 0 |
| **Items** | `items/hotbar_data.gd` | `HotbarData` | `Resource` | 110 | — | 3 | 12 |
| **Items** | `items/item_base.gd` | `ItemBase` | `Resource` | 173 | `ActivationMode`, `ItemCategory` | 1 | 17 |
| **Items** | `items/item_continuous.gd` | `ContinuousItem` | `ItemBase` | 107 | — | 1 | 8 |
| **Items** | `items/item_multi_use.gd` | `MultiUseItem` | `ItemBase` | 68 | — | 0 | 6 |
| **Items** | `items/item_single_use.gd` | `SingleUseItem` | `ItemBase` | 62 | — | 0 | 6 |
| **Items** | `items/item_use_context.gd` | `ItemUseContext` | `RefCounted` | 58 | — | 0 | 6 |
| **Map / Ocean** | `map/island/island.gd` | `Island` | `Node3D` | 21 | — | 0 | 1 |
| **Map / Ocean** | `map/map.gd` | `MapController` | `Node3D` | 119 | — | 1 | 7 |
| **Map / Ocean** | `map/ocean/ambient/bioluminescent_school.gd` | `BioluminescentSchool` | `Node3D` | 3 | — | 0 | 0 |
| **Map / Ocean** | `map/ocean/ambient/common_schools.gd` | `CommonSchools` | `Node3D` | 3 | — | 0 | 0 |
| **Map / Ocean** | `map/ocean/ambient/marine_ambient.gd` | `MarineAmbient` | `Node3D` | 28 | — | 1 | 1 |
| **Map / Ocean** | `map/ocean/ambient/marine_snow.gd` | `MarineSnow` | `Node3D` | 105 | — | 0 | 0 |
| **Map / Ocean** | `map/ocean/ocean.gd` | `Ocean` | `Node3D` | 437 | — | 0 | 29 |
| **Map / Ocean** | `map/ocean/ocean_state/ocean_buoyancy_body.gd` | `OceanBuoyancyBody` | `Node` | 33 | — | 0 | 0 |
| **Map / Ocean** | `map/ocean/ocean_state/ocean_player_interact.gd` | `OceanPlayerInteract` | `Node` | 109 | — | 0 | 2 |
| **Map / Ocean** | `map/ocean/ocean_state/ocean_seabed_node.gd` | `OceanSeabedNode` | `Node` | 175 | — | 2 | 12 |
| **Map / Ocean** | `map/ocean/ocean_state/ocean_state_machine.gd` | `OceanStateMachine` | `Node` | 3 | — | 0 | 0 |
| **Map / Ocean** | `map/ocean/ocean_state/ocean_waves_node.gd` | `OceanWavesNode` | `Node` | 704 | — | 0 | 15 |
| **Map / Ocean** | `map/ocean/ocean_state/seabed_biome_definition.gd` | `SeabedBiomeDefinition` | `Resource` | 43 | — | 0 | 0 |
| **Map / Ocean** | `map/ocean/ocean_state/seabed_biomes.gd` | `SeabedBiomes` | `TerrainBiomes` | 140 | `PrimaryBiome`, `ShallowTransitionType` | 0 | 4 |
| **Map / Ocean** | `map/ocean/ocean_state/seabed_chunk_terrain.gd` | `SeabedChunkTerrain` | `ChunkTerrain` | 116 | — | 0 | 5 |
| **Map / Ocean** | `map/ocean/ocean_state/seabed_terrain_gen.gd` | `SeabedTerrainGen` | `LiteTerrainGen` | 668 | — | 0 | 6 |
| **Map / Ocean** | `map/ocean/water_light_influence.gd` | `WaterLightInfluence` | `Node3D` | 387 | `LightType` | 0 | 1 |
| **Map / Ocean** | `map/world_seed_randomizer.gd` | `WorldSeedRandomizer` | `Node` | 20 | — | 0 | 1 |
| **Objectives** | `objectives/mission_data.gd` | `MissionData` | `Resource` | 8 | — | 0 | 0 |
| **Objectives** | `objectives/objectives_manager.gd` | `ObjectivesManager` | `Node` | 115 | — | 3 | 10 |
| **Objectives** | `objectives/rescue_target.gd` | `RescueTarget` | `Node3D` | 367 | `TargetState` | 4 | 13 |
| **Player** | `player/camera_rig.gd` | `CameraRig` | `Node3D` | 196 | `CameraProfile` | 0 | 6 |
| **Player** | `player/oxygen_system.gd` | `OxygenSystem` | `Node` | 156 | — | 4 | 10 |
| **Player** | `player/player.gd` | `Player` | `CharacterBody3D` | 269 | — | 0 | 20 |
| **Player** | `player/player_item_controller.gd` | `PlayerItemController` | `Node` | 615 | — | 7 | 24 |
| **Player** | `player/player_state/player_state.gd` | `PlayerState` | `Node` | 26 | — | 0 | 5 |
| **Player** | `player/player_state/player_state_machine.gd` | `PlayerStateMachine` | `Node` | 174 | `MainState`, `PilotCameraMode` | 3 | 15 |
| **Player** | `player/player_state/state_climbing_ladder.gd` | `StateClimbingLadder` | `PlayerState` | 142 | `Phase` | 0 | 5 |
| **Player** | `player/player_state/state_piloting.gd` | `StatePiloting` | `PlayerState` | 66 | — | 0 | 4 |
| **Player** | `player/player_state/state_swim_free.gd` | `StateSwimFree` | `PlayerState` | 75 | — | 0 | 3 |
| **Player** | `player/player_state/state_swim_linked.gd` | `StateSwimLinked` | `PlayerState` | 106 | — | 0 | 4 |
| **Player** | `player/player_state/state_walking.gd` | `StateWalking` | `PlayerState` | 175 | — | 0 | 4 |
| **Player** | `player/player_visual_controller.gd` | `PlayerVisualController` | `Node3D` | 477 | — | 0 | 11 |
| **Player** | `player/tether_cable.gd` | `TetherCable` | `Node3D` | 280 | — | 1 | 23 |
| **Psicose** | `psicose/cable_cut_manager.gd` | `CableCutManager` | `Node` | 47 | — | 1 | 2 |
| **Psicose** | `psicose/environmental_horror.gd` | `EnvironmentalHorror` | `Node3D` | 3 | — | 0 | 0 |
| **Psicose** | `psicose/fear_system.gd` | `FearSystem` | `Node` | 176 | — | 1 | 10 |
| **Psicose** | `psicose/predator_traces.gd` | `PredatorTraces` | `Node3D` | 138 | — | 2 | 2 |
| **Psicose** | `psicose/psicose_manager.gd` | `PsicoseManager` | `Node3D` | 497 | `PsychosisType` | 5 | 10 |
| **Scripts** | `scripts/atmosphere_cloud_controller.gd` | `AtmosphereCloudController` | `Node` | 381 | `PerformanceMode`, `WeatherPreset` | 0 | 0 |
| **Scripts** | `scripts/bake_noises.gd` | *(sem `class_name`)* | `SceneTree` | 24 | — | 0 | 0 |
| **Scripts** | `scripts/benchmark_harness.gd` | `BenchmarkHarness` | `Node` | 375 | — | 0 | 0 |
| **Scripts** | `scripts/camera_controller.gd` | `FreeFlyCamera` | `Camera3D` | 104 | — | 0 | 0 |
| **Scripts** | `scripts/cloud_noise_generator.gd` | `CloudNoiseGenerator` | `RefCounted` | 320 | — | 0 | 0 |
| **Scripts** | `scripts/ocean_controller.gd` | `OceanController` | `Node3D` | 500 | `OceanPreset` | 0 | 0 |
| **Scripts** | `scripts/ocean_noise_generator.gd` | `OceanNoiseGenerator` | `RefCounted` | 108 | — | 0 | 0 |
| **Weather** | `weather/water_atmosphere.gd` | `WaterAtmosphere` | `Node` | 257 | — | 0 | 8 |
| **Weather** | `weather/weather_cycle_data.gd` | `WeatherCycleData` | `Resource` | 384 | — | 0 | 4 |
| **Weather** | `weather/weather_system.gd` | `WeatherSystem` | `Node3D` | 1697 | `WeatherState`, `RareEventType` | 5 | 69 |
