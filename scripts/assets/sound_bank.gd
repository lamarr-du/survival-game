extends RefCounted

# Seconds, start/end frequency, resonance, filtered noise, damping and low-pass blend.
const RATE := 22050
const VOICES := {
	"swing": [0.17, 220, 86, 0.02, 1.35, 3.2, 0.17],
	"tree": [0.29, 282, 118, 0.46, 1.15, 8.4, 0.4],
	"rock": [0.29, 586, 422, 0.28, 1.1, 9.3, 0.5],
	"iron_ore": [0.46, 811, 788, 0.22, 0.82, 6.8, 0.57],
	"glance": [0.25, 636, 546, 0.16, 0.65, 5.4, 0.6],
	"animal": [0.18, 317, 104, 0.24, 0.65, 6.2, 0.28],
	"enemy": [0.25, 156, 67, 0.45, 1.18, 6.1, 0.28],
	"repel": [0.4, 166, 56, 0.26, 1.6, 4.2, 0.16],
	"shield": [0.76, 362, 284, 0.24, 0.53, 5.4, 0.11],
	"fade": [1.1, 386, 113, 0.15, 0.48, 3.8, 0.14],
	"block": [0.25, 111, 67, 0.31, 0.94, 6.6, 0.15],
	"crack": [0.48, 146, 44, 0.52, 1.4, 6.8, 0.32],
	"repair": [0.31, 372, 268, 0.29, 0.88, 7.8, 0.35],
	"bite": [0.34, 112, 53, 0.43, 1.18, 5.6, 0.21],
	"door": [0.31, 224, 108, 0.19, 0.93, 5.8, 0.23],
	"build": [0.69, 281, 183, 0.38, 1.05, 5.8, 0.38],
	"equip": [0.14, 466, 239, 0.14, 0.76, 6.0, 0.26],
	"step": [0.18, 107, 51, 0.14, 0.91, 5.2, 0.17],
	"call": [1.06, 154, 97, 0.32, 0.54, 2.2, 0.13],
	"bird": [0.45, 1480, 1990, 0.07, 0.014, 1.9, 0.09],
	"cascade": [3.2, 0, 0, 0.0, 0.85, 0.0, 0.35],
	"wind": [3.8, 51, 46, 0.015, 1.0, 0.0, 0.033],
	"fire": [2.9, 76, 62, 0.012, 0.52, 0.0, 0.13]
}
static var cache: Dictionary[String, AudioStreamWAV] = {}

static func clip(cue: String) -> AudioStreamWAV:
	if cache.has(cue):
		return cache[cue]
	var params: Array = VOICES[cue]
	var count := int(float(params[0]) * RATE)
	var start: float = params[1]
	var end: float = params[2]
	var tone: float = params[3]
	var noise: float = params[4]
	var decay: float = params[5]
	var blend: float = params[6]
	var wind := cue == "wind"
	var fire := cue == "fire"
	var swoosh := cue == "swing" or cue == "repel"
	var chime := cue == "shield" or cue == "fade"
	var double := cue == "repair" or cue == "build" or cue == "door"
	var growl := cue == "call" or cue == "bite"
	var bird := cue == "bird"
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = cue.hash()
	var low := 0.0
	var phase := 0.0
	var crackle := 0.0
	for i in count:
		var t := float(i) / count
		var u := t
		if double:
			u = fposmod(t, 0.5) * 2.0
		var attack := 0.31 if swoosh or growl or wind else (0.065 if chime or fire or bird else 0.014)
		var env := smoothstep(0, attack, u) * exp(-decay * u) * (1.0 - smoothstep(0.81, 1.0, u))
		var frequency := lerpf(start, end, smoothstep(0.0, 0.65, u))
		if growl:
			frequency += sin(t * 38.0) * 4.0 + sin(t * 14.0) * 11.0
		if bird:
			frequency += 190.0 * sin(t * 17.0)
			env *= pow(0.5 + 0.5 * sin(t * 23.0), 2)
		phase += TAU * frequency / RATE
		low += blend * (rng.randf_range(-1, 1) - low)
		var resonant := sin(phase) + 0.27 * sin(phase * 2.13)
		if chime:
			resonant += 0.35 * sin(phase * 1.503)
		if growl:
			resonant = (resonant + 0.56 * sin(phase * 3.0)) * (0.71 + 0.29 * sin(phase * 0.47))
		if fire:
			crackle *= 0.99
			if rng.randf() < 0.00065:
				crackle = rng.randf_range(0.2, 1.0)
			env *= 0.48 + crackle * 4.5
		var sample := env * (tone * resonant + noise * low)
		samples.encode_s16(i * 2, int(28500.0 * clampf(sample, -1, 1)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = samples
	if wind or fire or cue == "cascade":
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = count
	cache[cue] = wav
	return wav
