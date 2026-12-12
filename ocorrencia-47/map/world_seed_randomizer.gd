class_name WorldSeedRandomizer
extends Node
## Gera uma seed aleatória distinta a cada inicialização do jogo para a geração procedural.

@export var min_seed: int = 1
@export var max_seed: int = 2147483646


static func generate_run_seed(p_min: int = 1, p_max: int = 2147483646) -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var time_mix: int = int(Time.get_unix_time_from_system() * 1000.0) ^ Time.get_ticks_usec()
	rng.seed = int(rng.randi()) ^ time_mix
	var lo: int = mini(p_min, p_max)
	var hi: int = maxi(p_min, p_max)
	return rng.randi_range(lo, hi)


func next_seed() -> int:
	return generate_run_seed(min_seed, max_seed)
