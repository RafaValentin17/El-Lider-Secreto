extends SceneTree
## Un móvil simulado en su propio proceso: se conecta por WebSocket y juega con los bots.
## Lo lanza test_socket.gd:  godot --headless --path . -s res://tests/client_bot.gd -- --client <asiento> <puerto> <carpeta>

const TIMEOUT_MS := 110000

var _seat := 0
var _port := 0
var _dir := ""
var _net: Net
var _frame := 0
var _connected := false
var _joined := false
var _created := false
var _code := ""
var _started := false
var _finished := false
var _actions := 0
var _states := 0
var _sent_key := ""
var _errors: Array = []
var _t0 := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_seat = int(args[1])
	_port = int(args[2])
	_dir = args[3]


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_t0 = Time.get_ticks_msec()
		# Misma ruta que en el servidor (Main/Net), para que las llamadas de red coincidan.
		var stub := Node.new()
		stub.name = "Main"
		root.add_child(stub)
		_net = Net.new()
		_net.name = "Net"
		stub.add_child(_net)
		_net.state_changed.connect(_on_state)
		_net.error_msg.connect(func(t: String) -> void: _errors.append(t))
		_net.connect_failed.connect(func() -> void: _finish("no se pudo conectar"))
		_net.connected_ok.connect(func() -> void: _connected = true)
		_net.connect_to("ws://127.0.0.1:%d" % _port)
		return false
	if _finished:
		return false
	if Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		_finish("tiempo agotado (acciones: %d, errores: %s, conectado %s, unido %s, creado %s, codigo %s, estados %d)" % [_actions, str(_errors.slice(0, 3)), str(_connected), str(_joined), str(_created), _code, _states])
		return false
	if _connected and _seat == 0 and not _created:
		_created = true
		_net.create_room("Ana")
	if _connected and _seat != 0 and not _joined and FileAccess.file_exists(_dir + "/code.txt"):
		_joined = true
		_net.join_room(FileAccess.get_file_as_string(_dir + "/code.txt"), "J%d" % _seat)
	return false


func _on_state(data: Dictionary) -> void:
	if _finished:
		return
	_states += 1
	if data.get("lobby", true):
		if _seat == 0:
			if _code == "":
				_code = data["code"]
				var f := FileAccess.open(_dir + "/code.txt", FileAccess.WRITE)
				f.store_string(_code)
				f.close()
			if (data.get("names", []) as Array).size() == 5 and not _started:
				_started = true
				_net.start_game()
		return
	if (data["public"] as Dictionary)["phase"] == "over":
		_finish_ok(data)
		return
	# El asiento lo decide el servidor (orden de llegada), así que se usa el que viene en la vista.
	var seat: int = data["seat"]
	var key := Net.round_key(data)
	if key == _sent_key:
		return  # ya enviamos nuestra acción en esta jugada; un estado intermedio no la repite
	var act: Array = load("res://tests/test_online.gd")._bot_action(data, seat)
	if act.size() == 2:
		_actions += 1
		_sent_key = key
		_net.act(act[0], act[1])


func _finish_ok(data: Dictionary) -> void:
	var msg := "ok"
	if String(data.get("win", "")) == "":
		msg = "fail: partida terminada sin motivo de victoria"
	if not _errors.is_empty():
		msg = "fail: errores del servidor: %s" % str(_errors.slice(0, 3))
	_write(msg)


func _finish(msg: String) -> void:
	_write("fail: " + msg)


func _write(msg: String) -> void:
	if _finished:
		return
	_finished = true
	var f := FileAccess.open(_dir + "/result_%d.txt" % _seat, FileAccess.WRITE)
	f.store_string(msg)
	f.close()
	quit(0)
