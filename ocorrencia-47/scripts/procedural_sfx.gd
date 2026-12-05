extends RefCounted
class_name ProceduralSFX

const SAMPLE_RATE: int = 22050


static func create_engine_loop() -> AudioStreamWAV:
	var duration: float = 1.0
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var lp: float = 0.0

	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# Integer-cycle frequencies over 1.0s for seamless looping
		var pulse: float = 0.55 + 0.45 * sin(TAU * 9.0 * t)
		var base: float = sin(TAU * 48.0 * t) * 0.48 + sin(TAU * 96.0 * t) * 0.22
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.08)
		var sample: float = (base * pulse + lp * 0.25) * 0.55
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav


static func create_rope_creak(high_intensity: bool = false) -> AudioStreamWAV:
	var duration: float = 0.45
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4722 if high_intensity else 4721
	var freq_a: float = 290.0 if high_intensity else 185.0
	var freq_b: float = 430.0 if high_intensity else 260.0

	for i in range(count):
		var u: float = float(i) / float(count)
		var t: float = float(i) / float(SAMPLE_RATE)
		var env: float = sin(PI * u) * (0.65 + 0.35 * sin(TAU * 16.0 * t))
		var tone: float = sin(TAU * lerpf(freq_a, freq_b, u) * t)
		var grit: float = rng.randf_range(-0.22, 0.22)
		var sample: float = (tone * 0.55 + grit) * env * 0.6
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


static func create_rope_snap() -> AudioStreamWAV:
	var duration: float = 0.36
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4733

	for i in range(count):
		var u: float = float(i) / float(count)
		var t: float = float(i) / float(SAMPLE_RATE)
		var crack_env: float = exp(-u * 14.0)
		var thump_env: float = exp(-u * 6.5)
		var crack: float = rng.randf_range(-1.0, 1.0) * crack_env
		var whip: float = sin(TAU * lerpf(560.0, 90.0, minf(u * 2.5, 1.0)) * t) * thump_env
		var sample: float = clampf((crack * 0.65 + whip * 0.55) * 0.85, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


static func create_agony_breath_loop() -> AudioStreamWAV:
	var duration: float = 0.9
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4744
	var lp: float = 0.0

	for i in range(count):
		var u: float = float(i) / float(count)
		var t: float = float(i) / float(SAMPLE_RATE)
		# Inhale pulse + heartbeat thump over 0.9s
		var breath_env: float = pow(sin(PI * u), 1.6)
		var heart_env: float = exp(-fmod(u, 0.5) * 14.0)
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.14)
		var breath: float = (noise - lp) * breath_env * 0.45
		var heart: float = sin(TAU * 52.0 * t) * heart_env * 0.35
		var sample: float = clampf(breath + heart, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav
