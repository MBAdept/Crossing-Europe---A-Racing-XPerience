extends "res://tests/race/run_race.gd"
## tests/race/run_race.gd with the sound written to a WAV file as it leaves the game (the Master bus after its
## volume), streamed frame by frame – for tools/audio/record_race.sh. Movie Maker only gives the clock (its own file
## can go to /dev/null: at 1280×720 it would grow by about 4 MB per second of game time).
##   … --write-movie <x.avi> --fixed-fps 60 -s res://tools/audio/record_race.gd -- <run_race.gd options> \
##       --record-wav=/abs/out.wav
## 16 bit stereo at the mix rate of Movie Maker (48 kHz).

var _cap: AudioEffectCapture
var _wav: FileAccess
var _frames_written := 0


func _initialize() -> void:
	super._initialize()
	var path := CliArgs.get_string("record-wav", "")
	if path == "":
		print("FEHLER: --record-wav=<datei.wav> fehlt")
		quit(2)
		return
	_wav = FileAccess.open(path, FileAccess.WRITE)
	_wav.store_buffer(_header(0))


func _process(delta: float) -> bool:
	if _cap == null and _wav != null:
		# added in the first frame, not in _initialize(): the autoloads' _ready() runs after _initialize(), and the
		# AudioManager puts its limiter on Master there – the capture must sit behind it (what reaches the speakers)
		_cap = AudioEffectCapture.new()
		_cap.buffer_length = 1.0
		AudioServer.add_bus_effect(0, _cap)
	_drain()
	return super._process(delta)


func _finalize() -> void:
	_drain()
	if _wav != null:
		_wav.seek(0)
		_wav.store_buffer(_header(_frames_written))
		_wav.close()
		print("RECORD-WAV %d Frames, %.1f s" % [_frames_written, _frames_written / AudioServer.get_mix_rate()])


## Moves what the capture holds into the file, with the Master volume applied (the capture sits before it).
func _drain() -> void:
	if _cap == null or _wav == null:
		return
	var n := _cap.get_frames_available()
	if n <= 0:
		return
	var buf := _cap.get_buffer(n)
	var g := db_to_linear(AudioServer.get_bus_volume_db(0))
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		data.encode_s16(4 * i, clampi(int(round(buf[i].x * g * 32767.0)), -32768, 32767))
		data.encode_s16(4 * i + 2, clampi(int(round(buf[i].y * g * 32767.0)), -32768, 32767))
	_wav.store_buffer(data)
	_frames_written += n


func _header(frames: int) -> PackedByteArray:
	var rate := int(AudioServer.get_mix_rate())
	var h := PackedByteArray()
	h.resize(44)
	h.encode_u32(0, 0x46464952)            # "RIFF"
	h.encode_u32(4, 36 + frames * 4)
	h.encode_u32(8, 0x45564157)            # "WAVE"
	h.encode_u32(12, 0x20746d66)           # "fmt "
	h.encode_u32(16, 16)
	h.encode_u16(20, 1)                    # PCM
	h.encode_u16(22, 2)
	h.encode_u32(24, rate)
	h.encode_u32(28, rate * 4)
	h.encode_u16(32, 4)
	h.encode_u16(34, 16)
	h.encode_u32(36, 0x61746164)           # "data"
	h.encode_u32(40, frames * 4)
	return h
