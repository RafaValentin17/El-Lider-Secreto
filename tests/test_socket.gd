extends Node
## Prueba de red real: un servidor y cinco móviles simulados, cada uno en su propio proceso,
## juegan una partida entera por WebSocket (ver client_bot.gd).

const PORT := 9247
const TIMEOUT_MS := 150000

var fails: Array = []
var done := false
var _dir := ""
var _pids: Array = []
var _t0 := 0


func setup(f: Array) -> void:
	fails = f


func _ready() -> void:
	_dir = "/tmp/corona_test_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_dir)
	var exe := OS.get_executable_path()
	var proj := ProjectSettings.globalize_path("res://")
	OS.set_environment("PORT", str(PORT))
	_pids.append(OS.create_process(exe, ["--headless", "--path", proj, "--", "--server"]))
	_t0 = Time.get_ticks_msec()
	await get_tree().create_timer(2.5).timeout
	for seat in 5:
		_pids.append(OS.create_process(exe, ["--headless", "--path", proj, "-s", "res://tests/client_bot.gd", "--", "--client", str(seat), str(PORT), _dir]))


func _process(_delta: float) -> void:
	if done:
		return
	var found := 0
	for seat in 5:
		if FileAccess.file_exists("%s/result_%d.txt" % [_dir, seat]):
			found += 1
	if found == 5:
		for seat in 5:
			var msg := FileAccess.get_file_as_string("%s/result_%d.txt" % [_dir, seat])
			if msg != "ok":
				fails.append("red, móvil %d: %s" % [seat, msg])
		_finish()
	elif Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		fails.append("red: la partida no terminó a tiempo (%d/5 móviles acabaron)" % found)
		_finish()


func _finish() -> void:
	for pid in _pids:
		if pid > 0:
			OS.kill(pid)
	_pids.clear()
	done = true
