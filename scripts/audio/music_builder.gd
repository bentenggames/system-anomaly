class_name MusicBuilder
extends RefCounted
## Original procedural background loop (A minor: Am-F-C-G, 112 BPM, 8 bars):
## triangle bass, soft pad, square arpeggio (busier in the second half), kick and hat.
## Rendered incrementally (step) so building it never stalls a frame.

const RATE := 11025
const BPM := 112.0
const BARS := 8
const CHORDS := [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
const ARP_PATTERN := [0, 1, 2, 1]

var _samples := PackedFloat32Array()
var _pos: int = 0
var _total: int = 0
var _beat_len: float = 60.0 / BPM


func _init() -> void:
	_total = int(BARS * 4 * _beat_len * RATE)
	_samples.resize(_total)


func is_done() -> bool:
	return _pos >= _total


## Renders up to `count` more samples. Returns true when finished.
func step(count: int) -> bool:
	var end := mini(_pos + count, _total)
	for i in range(_pos, end):
		_samples[i] = _sample(i)
	_pos = end
	return is_done()


func stream() -> AudioStreamWAV:
	var wav := SfxSynth.to_wav(_samples, RATE)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = _total
	return wav


func _sample(i: int) -> float:
	var t := float(i) / RATE
	var beat := t / _beat_len
	var bar := int(beat / 4.0) % BARS
	var chord: Array = CHORDS[bar % 4]
	var eighth_frac := fmod(beat * 2.0, 1.0)
	var bass := (1.0 - 4.0 * absf(fmod(t * _hz(chord[0] - 12), 1.0) - 0.5)) * exp(-3.0 * eighth_frac) * 0.22
	var pad := (sin(TAU * t * _hz(chord[1])) + sin(TAU * t * _hz(chord[2]))) * 0.025
	var sixteenth := beat * 4.0
	var arp_note: int = chord[ARP_PATTERN[int(sixteenth) % 4]] + 12
	var arp_gain := 0.05 if bar >= 4 else 0.03
	var arp := (1.0 if fmod(t * _hz(arp_note), 1.0) < 0.5 else -1.0) * exp(-6.0 * fmod(sixteenth, 1.0)) * arp_gain
	var since_beat := fmod(beat, 1.0) * _beat_len
	var kick := 0.0
	if int(beat) % 2 == 0:
		kick = sin(TAU * (48.0 + 90.0 * exp(-30.0 * since_beat)) * since_beat) * exp(-9.0 * since_beat) * 0.28
	var noise := fmod(absf(sin(i * 12.9898) * 43758.5453), 1.0) * 2.0 - 1.0
	var hat := noise * exp(-70.0 * eighth_frac * _beat_len * 0.5) * 0.035
	return clampf(bass + pad + arp + kick + hat, -1.0, 1.0) * 0.85


static func _hz(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)
