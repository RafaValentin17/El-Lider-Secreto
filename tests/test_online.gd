extends RefCounted
## Partidas online completas: el servidor real (Net) con bots que juegan según su vista.
## No hay red: las acciones entran por handle_* y las vistas salen por view_sent.


static func run(tree: SceneTree, fails: Array, games: int) -> void:
	seed(1234)
	for k in games:
		var n := 5 + k % 6
		_play(tree, n, fails, k)


static func _play(tree: SceneTree, n: int, fails: Array, k: int) -> void:
	var net := Net.new()
	tree.root.add_child(net)
	var latest: Dictionary = {}
	var errors: Array = []
	net.view_sent.connect(func(peer: int, v: Dictionary) -> void: latest[peer] = v)
	net.error_sent.connect(func(_peer: int, text: String) -> void: errors.append(text))

	net.handle_create(100, "J0")
	var code: String = latest[100]["code"]
	for i in range(1, n):
		net.handle_join(100 + i, code, "J%d" % i)
	net.handle_start(100)
	var g: GameLogic = net.rooms[code]["game"]
	var tag := "partida %d (%d jugadores)" % [k, n]

	var steps := 0
	while g.phase != "over" and steps < 5000:
		var acted := false
		for seat in n:
			var peer := 100 + seat
			if not latest.has(peer):
				continue
			var act := _bot_action(latest[peer], seat)
			if act.size() == 2:
				# Prueba negativa: tras investigar, el servidor debe rechazar otra investigación.
				if act[0] == "power_done" and latest[peer]["private"].has("investigated"):
					var before := errors.size()
					net.handle_act(peer, "investigate", (seat + 1) % n)
					_check(fails, errors.size() > before, "%s: el servidor aceptó una segunda investigación" % tag)
					errors.resize(before)
				net.handle_act(peer, act[0], act[1])
				acted = true
				break
		if not acted:
			fails.append("%s atascada en fase %s (poder %s)" % [tag, g.phase, g.pending_power])
			break
		steps += 1
		if not errors.is_empty():
			fails.append("%s: error del servidor con una acción válida: %s" % [tag, errors[0]])
			break
		_check_state(fails, g, tag)
		for seat in n:
			if latest.has(100 + seat):
				_check_view(fails, latest[100 + seat], seat, g, tag)

	if g.phase != "over":
		if steps >= 5000:
			fails.append("%s no termina" % tag)
	else:
		var v: Dictionary = latest[100]
		_check(fails, v.get("win", "") != "", "%s: al terminar falta el motivo de victoria" % tag)
		_check(fails, v.has("roles") and (v["roles"] as Array).size() == n, "%s: al terminar deben verse todos los roles" % tag)
	tree.root.remove_child(net)
	net.free()


static func _check(fails: Array, cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)


## Invariantes de la partida en el servidor: nada de cartas perdidas ni contadores fuera de rango.
static func _check_state(fails: Array, g: GameLogic, tag: String) -> void:
	var total: int = g.draw_pile.size() + g.discard_pile.size() + g.hand.size() + g.enacted_l + g.enacted_f
	_check(fails, total == 17, "%s: se han perdido o duplicado cartas (%d)" % [tag, total])
	_check(fails, g.enacted_l <= 5 and g.enacted_f <= 6, "%s: leyes promulgadas fuera de rango" % tag)
	_check(fails, g.tracker >= 0 and g.tracker <= 3, "%s: contador de fallos fuera de rango" % tag)


## Lo que ve cada móvil: su rol, su equipo y su mano; nada más.
static func _check_view(fails: Array, v: Dictionary, seat: int, g: GameLogic, tag: String) -> void:
	var p: Dictionary = v["public"]
	var role: String = g.players[seat]["role"]
	_check(fails, v["role"] == role, "%s: el móvil %d no ve su rol" % [tag, seat])
	var n := g.players.size()
	var team: Array = v["team"]
	if role == GameLogic.LIBERTADOR or (role == GameLogic.HITLER and n >= 7):
		_check(fails, team.is_empty(), "%s: %s no debería conocer a nadie" % [tag, seat])
	for name in team:
		var idx := (p["names"] as Array).find(name)
		var other: String = g.players[idx]["role"]
		if role == GameLogic.FASCIST:
			_check(fails, other != GameLogic.LIBERTADOR, "%s: un Tirano ve a un Libertador" % tag)
		else:
			_check(fails, other == GameLogic.FASCIST, "%s: el Esclavista ve a alguien que no es Tirano" % tag)
	var hand: Array = v["hand"]
	if not hand.is_empty():
		var allowed: bool = (p["phase"] == "discard_pres" and seat == p["president"]) or (p["phase"] == "discard_chan" and seat == p["chancellor"])
		_check(fails, allowed, "%s: la mano solo la ve quien la tiene" % tag)
	if v["private"].has("peek") or v["private"].has("investigated"):
		_check(fails, seat == p["president"], "%s: solo el Rey ve la información privada" % tag)
	if seat == p["president"] and p["phase"] == "nominate":
		for e in v["eligible"]:
			_check(fails, e != g.prev_chancellor, "%s: el Consejero anterior se propone de nuevo" % tag)
			if g.alive_indices().size() >= 7:
				_check(fails, e != g.prev_president, "%s: con 7+ jugadores el Rey anterior se propone" % tag)


static func _pick(arr: Array) -> Variant:
	return arr[randi() % arr.size()]


## Decide la siguiente acción legal de un jugador según su vista. [] si no le toca nada.
static func _bot_action(v: Dictionary, seat: int) -> Array:
	var p: Dictionary = v["public"]
	match p["phase"]:
		"nominate":
			if seat == p["president"] and not (v["eligible"] as Array).is_empty():
				return ["nominate", _pick(v["eligible"])]
		"vote":
			if p["alive"][seat] and not v["my_voted"]:
				return ["vote", randi() % 2]
		"discard_pres":
			if seat == p["president"]:
				return ["discard", randi() % (v["hand"] as Array).size()]
		"discard_chan":
			if seat == p["chancellor"]:
				if v["can_veto"] and randf() < 0.25:
					return ["veto_request", 0]
				return ["enact", randi() % 2]
		"veto_wait":
			if seat == p["president"]:
				return ["veto", randi() % 2]
		"exec":
			if seat == p["president"]:
				var targets: Array = v["targets"]
				if v["private"].has("investigated"):
					return ["power_done", 0]
				match v["power"]:
					"peek":
						return ["power_done", 0]
					"investigate":
						if not targets.is_empty():
							return ["investigate", _pick(targets)]
					"special":
						return ["special", _pick(targets)]
					"execute":
						return ["execute", _pick(targets)]
	return []
