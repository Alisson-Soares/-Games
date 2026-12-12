class_name Player
extends CharacterBody3D
## Controlador raiz do jogador; recebe inputs e delega ao estado ativo.

@onready var camera_rig: CameraRig = $CameraRig as CameraRig
@onready var tether_cable: TetherCable = $TetherCable as TetherCable
@onready var oxygen_system: OxygenSystem = $OxygenSystem as OxygenSystem
@onready var state_machine: PlayerStateMachine = $StateMachine as PlayerStateMachine
