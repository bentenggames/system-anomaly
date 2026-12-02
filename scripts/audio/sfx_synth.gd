class_name SfxSynth
extends RefCounted
## Procedurally generated sound effects (original, no external assets).
## Each sound is built once at startup into a 16-bit mono AudioStreamWAV.

const RATE := 22050

enum Wave { SINE, SQUARE, SAW, TRIANGLE }

## Every sound the game uses (the AudioManager mixes them; tests check all exist).
const KEYS: Array[StringName] = [&"bolt", &"burst", &"hit", &"enemy_death", &"player_hurt", &"dash", &"xp",
	&"upgrade", &"telegraph", &"boss_charge", &"boss_volley", &"boss_slam", &"boss_summon", &"boss_roar",
	&"treasure", &"victory", &"defeat", &"click", &"coin", &"heal"]


static func build(key: StringName) -> AudioStreamWAV:
	return to_wav(samples(key))


static func samples(key: StringName) -> PackedFloat32Array:
	match key:
		&"bolt":
			return tone(Wave.SQUARE, 1150.0, 720.0, 0.06, 0.002, 0.22, 0.0, 5.0)
		&"burst":
			return mix(tone(Wave.SINE, 170.0, 55.0, 0.42, 0.004, 0.7, 0.0, 3.0), tone(Wave.SINE, 500.0, 200.0, 0.3, 0.002, 0.35, 0.85, 5.0))
		&"hit":
			return tone(Wave.SQUARE, 320.0, 180.0, 0.035, 0.001, 0.25, 0.6, 6.0)
		&"enemy_death":
			return mix(tone(Wave.SQUARE, 540.0, 140.0, 0.15, 0.002, 0.25, 0.0, 3.5), tone(Wave.SINE, 300.0, 100.0, 0.12, 0.002, 0.2, 0.9, 6.0))
		&"player_hurt":
			return tone(Wave.SAW, 280.0, 90.0, 0.24, 0.002, 0.5, 0.2, 2.5)
		&"dash":
			return tone(Wave.SINE, 280.0, 950.0, 0.16, 0.02, 0.4, 0.75, 2.0)
		&"xp":
			return tone(Wave.SINE, 1300.0, 1750.0, 0.05, 0.002, 0.3, 0.0, 3.0)
		&"upgrade":
			return arpeggio(Wave.SQUARE, [72, 76, 79, 84], 0.075, 0.22)
		&"telegraph":
			return seq([tone(Wave.SQUARE, 660.0, 660.0, 0.05, 0.002, 0.18, 0.0, 1.0), silence(0.04), tone(Wave.SQUARE, 660.0, 660.0, 0.05, 0.002, 0.18, 0.0, 1.0)])
		&"boss_charge":
			return mix(tone(Wave.SAW, 80.0, 170.0, 0.55, 0.03, 0.45, 0.0, 1.5), tone(Wave.SINE, 200.0, 400.0, 0.55, 0.05, 0.25, 0.8, 1.5))
		&"boss_volley":
			return mix(tone(Wave.SQUARE, 420.0, 820.0, 0.28, 0.005, 0.25, 0.0, 3.0), tone(Wave.SINE, 300.0, 600.0, 0.3, 0.005, 0.25, 0.9, 3.0))
		&"boss_slam":
			return mix(tone(Wave.SINE, 130.0, 38.0, 0.5, 0.002, 0.8, 0.0, 3.0), tone(Wave.SINE, 220.0, 90.0, 0.35, 0.002, 0.45, 0.95, 4.0))
		&"boss_summon":
			return arpeggio(Wave.TRIANGLE, [74, 70, 67, 63], 0.11, 0.35)
		&"boss_roar":
			return mix(tone(Wave.SAW, 115.0, 68.0, 0.95, 0.06, 0.55, 0.15, 1.6), tone(Wave.SINE, 240.0, 120.0, 0.9, 0.08, 0.3, 0.9, 1.8))
		&"treasure":
			return arpeggio(Wave.SINE, [79, 83, 86, 91, 95], 0.065, 0.35)
		&"victory":
			return seq([arpeggio(Wave.SQUARE, [60, 64, 67], 0.12, 0.25), tone(Wave.SQUARE, _hz(72), _hz(72), 0.5, 0.005, 0.25, 0.0, 2.0)])
		&"defeat":
			return seq([arpeggio(Wave.SAW, [69, 67, 64], 0.18, 0.22), tone(Wave.SAW, _hz(57), _hz(55), 0.6, 0.005, 0.25, 0.0, 2.2)])
		&"click":
			return tone(Wave.SQUARE, 950.0, 900.0, 0.025, 0.001, 0.15, 0.0, 4.0)
		&"coin":
			return seq([tone(Wave.SINE, 1500.0, 1500.0, 0.05, 0.002, 0.3, 0.0, 2.0), tone(Wave.SINE, 2000.0, 2000.0, 0.09, 0.002, 0.3, 0.0, 3.0)])
		&"heal":
			return tone(Wave.SINE, 480.0, 880.0, 0.28, 0.03, 0.3, 0.0, 1.5)
	return silence(0.01)


## One voice: frequency sweeps f0 -> f1, short attack, exponential decay; `noise`
## (0..1) blends in white noise.
static func tone(wave: Wave, f0: float, f1: float, duration: float, attack: float, gain: float, noise: float = 0.0, decay: float = 4.0) -> PackedFloat32Array:
	var count := int(duration * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 31.0 + f1)
	for i in count:
		var t := float(i) / RATE
		var k := t / duration
		phase = fmod(phase + lerpf(f0, f1, k) / RATE, 1.0)
		var v := osc(wave, phase)
		if noise > 0.0:
			v = lerpf(v, rng.randf_range(-1.0, 1.0), noise)
		out[i] = v * minf(t / maxf(attack, 0.0001), 1.0) * exp(-decay * k) * gain
	return out


static func osc(wave: Wave, phase: float) -> float:
	match wave:
		Wave.SQUARE:
			return 1.0 if phase < 0.5 else -1.0
		Wave.SAW:
			return phase * 2.0 - 1.0
		Wave.TRIANGLE:
			return 1.0 - 4.0 * absf(phase - 0.5)
	return sin(phase * TAU)


static func arpeggio(wave: Wave, notes: Array, note_length: float, gain: float) -> PackedFloat32Array:
	var parts: Array[PackedFloat32Array] = []
	for n: int in notes:
		parts.append(tone(wave, _hz(n), _hz(n), note_length, 0.003, gain, 0.0, 2.5))
	return seq(parts)


static func silence(duration: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(duration * RATE))
	return out


static func seq(parts: Array[PackedFloat32Array]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for part in parts:
		out.append_array(part)
	return out


static func mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate() if a.size() >= b.size() else b.duplicate()
	var other := b if a.size() >= b.size() else a
	for i in other.size():
		out[i] += other[i]
	return out


## MIDI note number -> Hz.
static func _hz(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


static func to_wav(samples_in: PackedFloat32Array, rate: int = RATE) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples_in.size() * 2)
	for i in samples_in.size():
		data.encode_s16(i * 2, int(clampf(samples_in[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
