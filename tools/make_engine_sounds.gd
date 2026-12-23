extends SceneTree
## Makes the engine sound loops in assets/audio from pure maths.
## You only need this to change the sound itself. Run it from the project folder:
##   godot --headless --path . --script tools/make_engine_sounds.gd
## Then open the editor once, so Godot imports the new files.

const RATE: int = 44100
## A V12 fires 12 times in every engine cycle, and one cycle is two turns.
const CYLINDERS: int = 12
const LOOPS: Dictionary[String, float] = {
	"engine_low": 1500.0, "engine_mid": 4000.0, "engine_high": 7500.0,
}


func _init() -> void:
	for loop_name in LOOPS:
		var path := "res://assets/audio/%s.wav" % loop_name
		var error := _make_loop(LOOPS[loop_name]).save_to_wav(path)
		print(path, "  ", error_string(error))
	quit()


func _make_loop(rpm: float) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 12
	var cycle_rate := rpm / 120.0
	var cycle_samples := roundi(RATE / cycle_rate)
	var cycles := maxi(8, roundi(cycle_rate * 1.2))

	# Add up the tones of one engine cycle. The tone at the firing rate is the
	# strongest, and the weaker ones between make it sound rough and mechanical.
	var cycle := PackedFloat32Array()
	cycle.resize(cycle_samples)
	var harmonic := 1
	while harmonic * cycle_rate < 9000.0:
		var frequency := harmonic * cycle_rate
		var strength := 0.05
		if harmonic % CYLINDERS == 0:
			strength = 1.0
		elif harmonic % (CYLINDERS / 2) == 0:
			strength = 0.55
		elif harmonic % (CYLINDERS / 4) == 0:
			strength = 0.22
		strength *= random.randf_range(0.6, 1.0) * _get_exhaust_tone(frequency)
		var phase := random.randf() * TAU
		for i in cycle_samples:
			cycle[i] += strength * sin(TAU * harmonic * i / cycle_samples + phase)
		harmonic += 1

	# Repeat the cycle, with a little air noise that pulses with the engine.
	# The noise starts with its own ending faded in, so the loop has no click.
	var total := cycle_samples * cycles
	var noise := PackedFloat32Array()
	noise.resize(total)
	var smooth := 0.0
	var fade := 2000
	var tail := PackedFloat32Array()
	for i in total + fade:
		smooth = lerpf(smooth, random.randf_range(-1.0, 1.0), 0.07)
		if i < total:
			noise[i] = smooth
		else:
			tail.append(smooth)
	for i in fade:
		var amount := float(i) / fade
		noise[i] = noise[i] * sqrt(amount) + tail[i] * sqrt(1.0 - amount)

	var loudest := 0.0
	for value in cycle:
		loudest = maxf(loudest, absf(value))
	var data := PackedByteArray()
	data.resize(total * 2)
	for i in total:
		var tone := cycle[i % cycle_samples] / loudest
		var value := tanh((tone + noise[i] * (0.12 + 0.2 * absf(tone))) * 1.5) * 0.8
		data.encode_s16(i * 2, roundi(value * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


## An exhaust boosts some pitches and softens the highest ones.
func _get_exhaust_tone(frequency: float) -> float:
	var tone := 1.0 / (1.0 + pow(frequency / 500.0, 2.0))
	tone += 0.55 * exp(-pow((frequency - 320.0) / 160.0, 2.0))
	tone += 0.10 * exp(-pow((frequency - 1400.0) / 500.0, 2.0))
	return tone
