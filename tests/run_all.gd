extends SceneTree
## Ejecuta todas las pruebas sin necesidad de más jugadores:
##   godot --headless --path . -s res://tests/run_all.gd
## Reglas, partidas online en memoria, interfaz y una partida real por WebSocket.

var _frames := 0
var _fails: Array = []
var _socket: Node = null


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	if _socket == null:
		load("res://tests/test_logic.gd").run(_fails)
		load("res://tests/test_online.gd").run(self, _fails, 300)
		load("res://tests/test_ui.gd").run(self, _fails)
		_socket = load("res://tests/test_socket.gd").new()
		_socket.setup(_fails)
		root.add_child(_socket)
		return false
	if not _socket.done:
		return false
	for f in _fails:
		print("FALLO: ", f)
	print("Pruebas terminadas: %d fallos" % _fails.size())
	quit(1 if _fails.size() > 0 else 0)
	return true
