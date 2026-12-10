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


static func create_predator_distant_call() -> AudioStreamWAV:
	var duration: float = 2.4
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4755
	var lp: float = 0.0

	for i in range(count):
		var u: float = float(i) / float(count)
		var t: float = float(i) / float(SAMPLE_RATE)
		var swell: float = pow(sin(PI * u), 1.35)
		var tremolo: float = 0.78 + 0.22 * sin(TAU * 2.5 * t)
		var sub_freq: float = lerpf(64.0, 34.0, u)
		var over_freq: float = lerpf(142.0, 98.0, u)
		var sub_wave: float = sin(TAU * sub_freq * t) * 0.56
		var over_wave: float = sin(TAU * over_freq * t + sin(TAU * 4.2 * t) * 0.45) * 0.22
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.04)
		var sample: float = clampf((sub_wave + over_wave + lp * 0.28) * swell * tremolo * 0.85, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


static func create_predator_hull_thump() -> AudioStreamWAV:
	var duration: float = 0.65
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4766
	var lp: float = 0.0

	for i in range(count):
		var u: float = float(i) / float(count)
		var t: float = float(i) / float(SAMPLE_RATE)
		var boom_env: float = exp(-u * 7.5)
		var impact_env: float = exp(-u * 16.0)
		var boom_freq: float = lerpf(78.0, 36.0, minf(u * 1.6, 1.0))
		var boom: float = sin(TAU * boom_freq * t) * boom_env * 0.72
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.12)
		var impact: float = lp * impact_env * 0.45
		var sample: float = clampf((boom + impact) * 0.9, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


static func create_school_ambient_loop() -> AudioStreamWAV:
	var duration: float = 2.0
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4777
	var bp_prev: float = 0.0

	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# Integer-cycle frequencies over 2.0s for seamless looping
		var pulse_a: float = 0.4 + 0.6 * maxf(0.0, sin(TAU * 2.5 * t))
		var pulse_b: float = 0.35 + 0.65 * maxf(0.0, sin(TAU * 4.0 * t + 1.1))
		var tone_a: float = sin(TAU * 620.0 * t) * pulse_a * 0.14
		var tone_b: float = sin(TAU * 880.0 * t) * pulse_b * 0.11
		var tone_c: float = sin(TAU * 1240.0 * t) * (0.5 + 0.5 * sin(TAU * 3.0 * t)) * 0.08
		var click_gate: float = pow(maxf(0.0, sin(TAU * 6.5 * t + sin(TAU * 1.5 * t))), 8.0)
		var raw_noise: float = rng.randf_range(-1.0, 1.0)
		var crisp: float = (raw_noise - bp_prev) * 0.5
		bp_prev = raw_noise
		var shimmer: float = crisp * (0.08 + 0.24 * click_gate)
		var sample: float = clampf((tone_a + tone_b + tone_c + shimmer) * 0.45, -1.0, 1.0)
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


static func create_rain_loop() -> AudioStreamWAV:
	var duration: float = 2.0
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4788
	var lp_a: float = 0.0
	var lp_b: float = 0.0

	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var white: float = rng.randf_range(-1.0, 1.0)
		lp_a = lerpf(lp_a, white, 0.28)
		lp_b = lerpf(lp_b, white, 0.05)
		var wash: float = (lp_a - lp_b * 0.65) * 0.52
		var drop_gate: float = pow(maxf(0.0, sin(TAU * 9.0 * t + sin(TAU * 2.0 * t))), 6.0)
		var droplets: float = (white - lp_a) * (0.14 + 0.28 * drop_gate)
		var sample: float = clampf((wash + droplets) * 0.34, -1.0, 1.0)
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


static func create_wave_deck_splash() -> AudioStreamWAV:
	var duration: float = 0.68
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4791
	var lp_low: float = 0.0
	var lp_mid: float = 0.0

	for i in range(count):
		var u: float = float(i) / float(count)
		var t: float = float(i) / float(SAMPLE_RATE)
		var thud_env: float = exp(-u * 6.0)
		var wash_env: float = sin(PI * u) * exp(-u * 1.4)
		var spray_env: float = pow(sin(PI * clampf(u * 1.15, 0.0, 1.0)), 1.3) * exp(-u * 2.2)

		var white: float = rng.randf_range(-1.0, 1.0)
		lp_low = lerpf(lp_low, white, 0.05)
		lp_mid = lerpf(lp_mid, white, 0.24)

		var hull_thud: float = (sin(TAU * lerpf(82.0, 44.0, minf(u * 2.0, 1.0)) * t) * 0.45 + lp_low * 0.55) * thud_env
		var rush_band: float = (lp_mid - lp_low) * wash_env * 0.85
		var spray: float = (white - lp_mid) * spray_env * 0.48
		var sample: float = clampf((hull_thud * 0.65 + rush_band + spray) * 0.72, -1.0, 1.0)
		data.encode_s16(i * 2, clampi(int(sample * 32767.0), -32768, 32767))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


static func create_deck_water_slosh_loop() -> AudioStreamWAV:
	var duration: float = 1.6
	var count: int = int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4792
	var lp_a: float = 0.0
	var lp_b: float = 0.0

	for i in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		# Integer-cycle frequencies over 1.6s (k / 1.6) for seamless looping
		var swell_a: float = 0.52 + 0.48 * sin(TAU * 1.25 * t)
		var swell_b: float = 0.55 + 0.45 * sin(TAU * 2.5 * t + 0.8)
		var trickle: float = 0.5 + 0.5 * sin(TAU * 3.75 * t + 1.7)

		var white: float = rng.randf_range(-1.0, 1.0)
		lp_a = lerpf(lp_a, white, 0.22)
		lp_b = lerpf(lp_b, white, 0.05)

		var swish: float = (lp_a - lp_b) * (0.55 * swell_a + 0.45 * swell_b) * 0.78
		var drain_fizz: float = (white - lp_a) * trickle * 0.16
		var sample: float = clampf((swish + drain_fizz) * 0.52, -1.0, 1.0)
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
