extends Node
## What the dream sounds like. Most of it is recorded sound generated with Layer (assets/audio/sfx_*.wav, made by
## tools/get_sfx.py and tools/make_sfx.py): where sfx_X exists it is played in place of the synthesised synth_X.
## The beds (the PA playing something you almost recognise, the ocean, a tone in each ear,
## a party a long way up) are rendered by tools/make_audio.py; the room tones (fluorescent hum, air handling, the lift's
## motor, an easy-listening radio, a split-flap board, doors) are samples from Fio (MIT, see README).

const DIR := "res://assets/audio/"
# fader -> [file, how loud the file sits on its fader, which bus]
const BEDS := {
	"indoor": ["synth_indoor", 1.0, "Dream"],
	"muzak": ["synth_muzak", 1.0, "Dream"],
	"ocean": ["synth_ocean", 1.0, "Dream"],
	"arcade": ["synth_arcade", 1.0, "Dream"],
	"tones": ["synth_tones", 1.0, "Dream"],
	"party": ["synth_party", 1.0, "Dream"],
	"hum": ["fluorescent_hum", 0.5, "Dream"],
	"air": ["aircon_whoosh", 0.35, "Dream"],
	"lift": ["lift_hum", 0.8, "Dream"],
	"clock": ["clock_tick", 0.6, "Dream"],
	"radio": ["radio_easy", 0.5, "PA"],
	"drips": ["sfx_drips", 1.0, "Dream"],
	"flies": ["sfx_flies", 1.0, "Dream"],
}
const TC := { "lift": 0.3 }

var table := {}
var streams := {}
var beds := {}                 # fader -> AudioStreamPlayer
var level := {}                # fader -> where it is now
var target := { "ocean": 0.0, "indoor": 1.0, "arcade": 0.0, "tones": 0.22, "hum": 0.0, "air": 0.0, "lift": 0.0, "radio": 0.0, "clock": 0.0, "party": 0.0, "muzak": 0.5, "drips": 0.0, "flies": 0.0 }
var volume := 1.0              # the player's own setting
var master := 0.0
var master_target := 0.0
var master_tc := 1.0
var started := false
var _pool: Array[AudioStreamPlayer] = []
var _bus := -1
var _room := -1
var _reverb: AudioEffectReverb
var _tone: AudioStreamPlayer
var _ping: Array[AudioStreamPlayer] = []      # one for each ear
var _pings := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists(DIR + "synth.json"):
		table = JSON.parse_string(FileAccess.get_file_as_string(DIR + "synth.json"))
	if FileAccess.file_exists(DIR + "sfx.json"):
		table.merge(JSON.parse_string(FileAccess.get_file_as_string(DIR + "sfx.json")))
	# everything goes through one fader; the radio through a small speaker and an echo; single sounds through the room
	_bus = _add_bus("Dream", "Master")
	var pa := _add_bus("PA", "Dream")
	var bp := AudioEffectBandPassFilter.new()
	bp.cutoff_hz = 1100.0
	bp.resonance = 0.45
	AudioServer.add_bus_effect(pa, bp)
	var echo := AudioEffectDelay.new()
	echo.tap1_active = true
	echo.tap1_delay_ms = 430.0
	echo.tap1_level_db = -5.0
	echo.tap2_active = false
	echo.feedback_active = true
	echo.feedback_delay_ms = 430.0
	echo.feedback_level_db = -5.2
	echo.feedback_lowpass = 1500.0
	AudioServer.add_bus_effect(pa, echo)
	_room = _add_bus("Room", "Dream")
	_reverb = AudioEffectReverb.new()
	_reverb.room_size = 0.72
	_reverb.damping = 0.55
	_reverb.spread = 0.9
	_reverb.dry = 1.0
	_reverb.wet = 0.16
	_reverb.hipass = 0.15
	AudioServer.add_bus_effect(_room, _reverb)
	AudioServer.set_bus_volume_db(_bus, -80.0)
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.bus = "Room"
		add_child(p)
		_pool.append(p)


func _add_bus(bus_name: String, send: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		i = AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, send)
	return i


## The recording that takes the place of a synthesised sound, if there is one.
func _real(sname: String) -> String:
	if sname.begins_with("synth_"):
		var r := "sfx_" + sname.substr(6)
		if table.has(r) and ResourceLoader.exists(DIR + r + ".wav"):
			return r
	return sname


func _stream(sname: String) -> AudioStream:
	sname = _real(sname)
	if streams.has(sname):
		return streams[sname]
	var s: AudioStream = null
	if ResourceLoader.exists(DIR + sname + ".wav"):
		s = load(DIR + sname + ".wav")
	streams[sname] = s
	return s


func _gain(sname: String) -> float:
	return table.get(_real(sname), {}).get("gain", 1.0)


func start() -> void:
	master_target = 0.9
	master_tc = 1.0
	if started:
		return
	started = true
	for k in BEDS:
		var def: Array = BEDS[k]
		var s := _stream(def[0]) as AudioStreamWAV
		if s == null:
			continue
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.bus = def[2]
		p.volume_db = -80.0
		add_child(p)
		p.play(randf() * s.get_length())
		beds[k] = p
		level[k] = 0.0


func _process(dt: float) -> void:
	if not started:
		return
	master += (master_target - master) * (1.0 - exp(-dt / master_tc))
	AudioServer.set_bus_volume_db(_bus, linear_to_db(maxf(master * volume, 0.00001)))
	for k in beds:
		var tc: float = TC.get(k, 0.8)
		level[k] += (target.get(k, 0.0) - level[k]) * (1.0 - exp(-dt / tc))
		var def: Array = BEDS[k]
		var v: float = level[k] * def[1] * _gain(def[0])
		(beds[k] as AudioStreamPlayer).volume_db = linear_to_db(maxf(v, 0.00001))
	# out of doors nothing comes back off the walls
	_reverb.wet = lerpf(_reverb.wet, 0.02 if target.get("ocean", 0.0) > 0.5 else 0.16, minf(1.0, dt * 2.0))


## Set the faders: { "muzak": 0.5, "ocean": 0, ... }. They ease over.
func mix(m: Dictionary) -> void:
	for k in m:
		target[k] = m[k]


func rumble(v: float) -> void:
	target["lift"] = v


func hush(on: bool) -> void:
	master_target = 0.15 if on else 0.9
	master_tc = 0.25


func fade_out() -> void:
	master_target = 0.25
	master_tc = 1.5


func play(sname: String, vol := 0.5, rate := 1.0, delay := 0.0) -> bool:
	var s := _stream(sname)
	if s == null:
		return false
	if delay > 0.0:
		get_tree().create_timer(delay, false).timeout.connect(play.bind(sname, vol, rate))
		return true
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = linear_to_db(maxf(vol * _gain(sname), 0.00001))
			p.pitch_scale = rate
			p.play()
			return true
	return false


func step(surface: String) -> void:
	if surface == "sand":
		play("synth_step_sand_%d" % (randi() % 4), 1.0, randf_range(0.9, 1.1))
	elif surface == "wet":
		play("sfx_step_wet_%d" % (randi() % 4), 1.0, randf_range(0.88, 1.08))
	elif surface == "carpet" and play("sfx_step_carpet_%d" % (randi() % 4), 1.0, randf_range(0.94, 1.06)):
		pass
	else:
		play("synth_step_tile_%d" % (randi() % 5), 1.0, randf_range(0.94, 1.06))


## Two short beeps in one ear, as an audiometer gives them (the hearing test). pan: -1 left, +1 right.
func tone(hz: float, pan: float, vol: float) -> void:
	if _tone == null:
		_tone = AudioStreamPlayer.new()
		_tone.bus = "Dream"                      # dry: it is inside the headphones
		add_child(_tone)
	_tone.stream = _beeps(hz, pan, vol)
	_tone.play()


## The same two beeps, out in the dream: from the left (-1) through the middle to the right (+1).
func ping(hz: float, pan: float, vol: float) -> void:
	if _ping.is_empty():
		for i in 2:
			var p := AudioStreamPlayer.new()
			p.bus = "Room"
			add_child(p)
			_ping.append(p)
	var key := int(hz)
	if not _pings.has(key):
		_pings[key] = [_beeps(hz, -1.0, 0.5), _beeps(hz, 1.0, 0.5)]
	for i in 2:
		var side := pan if i == 1 else -pan
		_ping[i].stream = _pings[key][i]
		_ping[i].volume_db = linear_to_db(maxf(vol * 2.0 * sqrt(clampf((1.0 + side) * 0.5, 0.0, 1.0)), 0.00001))
		_ping[i].play()


func _beeps(hz: float, pan: float, vol: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(0.85 * rate)
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	var at := 0 if pan < 0.0 else 2
	for i in n:
		var sec := float(i) / rate
		var beep := fmod(sec, 0.45)
		var env := clampf(minf(beep, 0.36 - beep) / 0.03, 0.0, 1.0)
		bytes.encode_s16(i * 4 + at, int(sin(TAU * hz * sec) * env * vol * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = rate
	w.data = bytes
	return w


func thud() -> void:
	play("synth_thud", 1.0)


## The chime before an announcement.
func bell() -> void:
	if not play("sfx_pa_chime", 1.0):
		play("synth_bell", 1.0)


## The trolley's bell.
func tram() -> void:
	if not play("sfx_tram_bell", 1.0):
		play("synth_bell", 1.0)


## The lift has come.
func ding() -> void:
	if not play("sfx_lift_ding", 1.0):
		play("synth_ding", 1.0)


func knock() -> void:
	play("synth_knock", 1.0)


func murmur(_n := 3) -> void:
	play("synth_murmur_%d" % (randi() % 4), 1.0, randf_range(0.9, 1.08))


func applause(amount := 1.0) -> void:
	play("synth_applause" if amount > 0.8 else "synth_applause_few", 1.0)


func flap(n := 6) -> void:
	for i in n:
		play("splitflap_many_1" if randf() < 0.5 else "splitflap_few_2", 0.35, randf_range(0.9, 1.15), i * 0.09 + randf() * 0.06 + 0.001)


func slide() -> void:
	play("door_slide", 0.5)


func swing() -> void:
	play("door_swing_open", 0.6)
