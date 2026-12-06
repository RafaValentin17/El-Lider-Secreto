extends RefCounted
## Interfaz online: se pinta cada vista real del servidor en la escena principal, sin pulsar nada.


static func run(tree: SceneTree, fails: Array) -> void:
	seed(99)
	var main: Node = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	var net: Net = main.net
	var latest: Dictionary = {}
	net.view_sent.connect(func(peer: int, v: Dictionary) -> void:
		latest[peer] = v
		if peer == 100:
			main._on_online_state(v))
	var n := 5
	net.handle_create(100, "Ana")
	var code: String = latest[100]["code"]
	for i in range(1, n):
		net.handle_join(100 + i, code, "J%d" % i)
	# Primera pantalla de la partida: sobre con el rol (no se pinta el tablero aún).
	main.online_role_seen = true
	net.handle_start(100)
	main.online_spun = true
	var g: GameLogic = net.rooms[code]["game"]
	var steps := 0
	while g.phase != "over" and steps < 3000:
		var acted := false
		for seat in n:
			var peer := 100 + seat
			var act := _bot_action(latest[peer], seat)
			if act.size() == 2:
				net.handle_act(peer, act[0], act[1])
				acted = true
				break
		if not acted:
			break
		steps += 1
		_check_render(fails, main, latest[100], steps)
	_check(fails, g.phase == "over", "la partida de la interfaz no termina")

	# Repintar la misma vista no debe reconstruir la pantalla (evita parpadeos).
	var before: Node = main.box.get_child(0) if main.box.get_child_count() > 0 else null
	main._on_online_state(latest[100])
	var after: Node = main.box.get_child(0) if main.box.get_child_count() > 0 else null
	_check(fails, before == after, "una vista repetida no debe reconstruir la pantalla")

	# Las cartas de la mano caben en el ancho de la pantalla sin solaparse.
	var hand_w := _hand_width_check(main)
	_check(fails, hand_w, "las cartas de la mano se solapan o son demasiado pequeñas")
	tree.root.remove_child(main)
	main.free()


static func _check(fails: Array, cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)


static func _check_render(fails: Array, main: Node, v: Dictionary, step: int) -> void:
	if (v["public"] as Dictionary)["phase"] == "over":
		return
	_check(fails, main.box.get_child_count() > 0, "paso %d: la pantalla quedó vacía" % step)


## Recorre la pantalla buscando las cartas de mano y comprueba su tamaño.
static func _hand_width_check(main: Node) -> bool:
	var cards: Array = []
	_collect_cards(main.box, cards)
	if cards.is_empty():
		return true
	var avail: float = (main.get_viewport_rect().size.x - 40.0) / maxf(main.box.scale.x, 0.01)
	var total := 0.0
	for c in cards:
		total += (c as Control).custom_minimum_size.x
		if (c as Control).custom_minimum_size.x < 60.0:
			return false
	return total <= avail + 0.01 or cards.size() == 1


static func _collect_cards(n: Node, out: Array) -> void:
	if n is SwipeCard:
		out.append(n)
	for ch in n.get_children():
		_collect_cards(ch, out)


static func _pick(arr: Array) -> Variant:
	return arr[randi() % arr.size()]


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
				return ["enact", randi() % 2]
		"veto_wait":
			if seat == p["president"]:
				return ["veto", 0]
		"exec":
			if seat == p["president"]:
				var targets: Array = v["targets"]
				match v["power"]:
					"peek":
						return ["power_done", 0]
					"investigate":
						if not targets.is_empty():
							return ["investigate", _pick(targets)]
					"special", "execute":
						return [v["power"], _pick(targets)]
	return []
