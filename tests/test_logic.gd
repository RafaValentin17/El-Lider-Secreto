extends RefCounted
## Reglas del juego (GameLogic) sin red ni interfaz.


static func run(fails: Array) -> void:
	_composition(fails)
	_setup(fails)
	_term_limits(fails)
	_hitler_elected(fails)
	_hitler_killed(fails)
	_tracker_enacts(fails)
	_veto_rule(fails)
	_win_by_laws(fails)


static func _check(fails: Array, cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)


static func _names(n: int) -> Array:
	var res: Array = []
	for i in n:
		res.append("J%d" % i)
	return res


static func _composition(fails: Array) -> void:
	for n in range(5, 11):
		var c: Dictionary = GameLogic.composition(n)
		_check(fails, c["liberal"] + c["fascist"] + 1 == n, "composición incorrecta con %d jugadores" % n)
	var none: Dictionary = GameLogic.composition(4)
	_check(fails, none["liberal"] == 0 and none["fascist"] == 0, "4 jugadores no deberían tener composición")


static func _setup(fails: Array) -> void:
	for n in range(5, 11):
		var g := GameLogic.new()
		g.setup(_names(n))
		var comp: Dictionary = GameLogic.composition(n)
		var hitlers := 0
		var fas := 0
		var libs := 0
		for p in g.players:
			match p["role"]:
				GameLogic.HITLER: hitlers += 1
				GameLogic.FASCIST: fas += 1
				GameLogic.LIBERTADOR: libs += 1
		_check(fails, hitlers == 1, "debe haber un Esclavista con %d jugadores" % n)
		_check(fails, fas == comp["fascist"], "fascistas incorrectos con %d jugadores" % n)
		_check(fails, libs == comp["liberal"], "libertadores incorrectos con %d jugadores" % n)
		var l := 0
		var f := 0
		for c in g.draw_pile:
			if c == "L": l += 1
			else: f += 1
		_check(fails, l == 6 and f == 11, "el mazo debe tener 6 Justas y 11 Corruptas")
		_check(fails, g.phase == "nominate", "la partida debe empezar nominando")
		_check(fails, g.president >= 0 and g.president < n, "primer Rey fuera de rango")


static func _term_limits(fails: Array) -> void:
	# 5 jugadores: el Rey anterior sí puede ser Consejero; el Consejero anterior no.
	var g := GameLogic.new()
	g.setup(_names(5))
	g.president = 0
	g.prev_president = 1
	g.prev_chancellor = 2
	var e: Array = g.eligible_chancellors()
	_check(fails, e.has(1), "con 5 jugadores el Rey anterior debe poder ser Consejero")
	_check(fails, not e.has(2), "el Consejero anterior nunca puede repetir")
	_check(fails, not e.has(0), "el Rey no puede ser su propio Consejero")
	# 7 jugadores: el Rey anterior queda bloqueado.
	g = GameLogic.new()
	g.setup(_names(7))
	g.president = 0
	g.prev_president = 1
	g.prev_chancellor = 2
	e = g.eligible_chancellors()
	_check(fails, not e.has(1), "con 7 jugadores el Rey anterior no puede ser Consejero")
	_check(fails, not e.has(2), "con 7 jugadores el Consejero anterior no puede repetir")
	# Con un jugador muerto quedan 6 vivos: vuelve a valer la excepción de 5-6.
	g.players[5]["alive"] = false
	e = g.eligible_chancellors()
	_check(fails, e.has(1), "con 6 vivos el Rey anterior debe poder ser Consejero")


static func _hitler_elected(fails: Array) -> void:
	var g := GameLogic.new()
	g.setup(_names(5))
	var h := _hitler_index(g)
	g.president = (h + 1) % 5
	g.nominee = h
	g.enacted_f = 3
	g.phase = "vote"
	var votes := {}
	for i in 5:
		votes[i] = true
	g.resolve_vote(votes)
	_check(fails, g.phase == "over" and g.winner == GameLogic.FASCIST, "Esclavista elegido tras 3 leyes corruptas debe ganar el Tirano")


static func _hitler_killed(fails: Array) -> void:
	var g := GameLogic.new()
	g.setup(_names(6))
	var h := _hitler_index(g)
	g.phase = "exec"
	g.pending_power = "execute"
	g.exec_kill(h)
	_check(fails, g.phase == "over" and g.winner == GameLogic.LIBERTADOR, "ejecutar al Esclavista debe dar la victoria a los Libertadores")


static func _tracker_enacts(fails: Array) -> void:
	var g := GameLogic.new()
	g.setup(_names(5))
	g.president = 0
	g.nominee = 1
	g.tracker = 2
	g.prev_president = 3
	g.prev_chancellor = 4
	g.phase = "vote"
	var votes := {0: false, 1: false, 2: false, 3: false, 4: false}
	g.resolve_vote(votes)
	_check(fails, g.enacted_l + g.enacted_f == 1, "tres gobiernos fallidos deben promulgar una ley")
	_check(fails, g.tracker == 0, "tras promulgar por fallos, el contador vuelve a 0")
	_check(fails, g.prev_president == -1 and g.prev_chancellor == -1, "tras el tercer fallo se borran los límites de mandato")


static func _veto_rule(fails: Array) -> void:
	var g := GameLogic.new()
	g.setup(_names(5))
	g.enacted_f = 5
	g.phase = "discard_chan"
	_check(fails, g.can_request_veto(), "con 5 corruptas y en discard_chan debe poder vetarse")
	g.enacted_f = 4
	_check(fails, not g.can_request_veto(), "con 4 corruptas no se puede vetar")
	g.enacted_f = 5
	g.phase = "nominate"
	_check(fails, not g.can_request_veto(), "veto solo durante la promulgación")


static func _win_by_laws(fails: Array) -> void:
	var g := GameLogic.new()
	g.setup(_names(5))
	g.enacted_l = 4
	g.phase = "discard_chan"
	g.hand = ["L", "F"]
	g.chancellor_enact(0)
	_check(fails, g.winner == GameLogic.LIBERTADOR and g.phase == "over", "5 leyes justas deben ganar a los Libertadores")
	g = GameLogic.new()
	g.setup(_names(5))
	g.enacted_f = 5
	g.phase = "discard_chan"
	g.hand = ["F", "L"]
	g.chancellor_enact(0)
	_check(fails, g.winner == GameLogic.FASCIST and g.phase == "over", "6 leyes corruptas deben ganar al Tirano")


static func _hitler_index(g: GameLogic) -> int:
	for i in g.players.size():
		if g.players[i]["role"] == GameLogic.HITLER:
			return i
	return -1
