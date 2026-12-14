extends RefCounted
## Cinder Vault - pure puzzle logic. No drawing in here, so it can be tested headless.
## Everything lives on a tile grid; time-based chain reactions run through tick(dt).

enum T { VOID, WALL, FLOOR, CRACKED, EXIT }

const MOVE_TIME := 0.12
const BOMB_FUSE := 1.8
const BLAST_HOT := 0.45     # how long a blasted tile stays deadly
const BURN_TIME := 0.7      # how long a crate/bush burns before turning to ash
const SPREAD_AT := 0.4      # burn time left when fire jumps to neighbours
const CHAIN_DELAY := 0.22   # delay between one barrel going off and the next
const SEC_PER_TILE := 0.04  # projectile speed

const SOLID := ["block", "mirrorblock", "crate", "bush", "barrel", "torch", "crystal", "emitter", "mirror", "receiver"]
const PUSHABLE := ["block", "mirrorblock", "barrel"]
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIR_LOOKUP := {"r": Vector2i(1, 0), "l": Vector2i(-1, 0), "u": Vector2i(0, -1), "d": Vector2i(0, 1)}
const ITEM_ORDER := ["bomb", "bow", "fire"]
const ITEM_NAMES := {"bomb": "Bombs", "bow": "Bow", "fire": "Fire Rod"}

class Obj:
	var t := ""
	var x := 0
	var y := 0
	var ch := ""              # signal channel (one or more chars; all must be active)
	var dir := Vector2i.ZERO  # emitters
	var lit := false          # torches
	var on := false           # crystals
	var burn := -1.0          # >= 0 while burning
	var spread := false
	var armed := false        # barrel with a lit fuse
	var fuse := 0.0           # bombs
	var hit := false          # receivers
	var cool := 0.0           # crystal debounce
	var slash := true         # mirrors: true = "/", false = "\"
	var inv := false          # inverted door (open while channel is OFF)
	var kind := ""            # pickups
	var amt := 0
	func pos() -> Vector2i:
		return Vector2i(x, y)

var w := 0
var h := 0
var tiles: Array = []
var objs: Array = []
var ash: Array = []
var player := Vector2i.ZERO
var facing := Vector2i.RIGHT
var inv := {}
var selected := ""
var events: Array = []
var fx: Array = []
var hot := {}
var beams: Array = []
var beam_tiles := {}      # floor tiles currently lit by a laser (deadly)
var grabbing := false
var chan := {}
var time := 0.0
var move_cd := 0.0
var dead := false
var won := false
var msg := ""
var msg_t := 0.0
var level_name := ""
var hint := ""


func load_level(def: Dictionary) -> void:
	level_name = def["name"]
	hint = def["hint"]
	var rows: Array = def["map"]
	var links := {}
	for l in def.get("links", []):
		links[Vector2i(l[0], l[1])] = l[2]
	h = rows.size()
	w = 0
	for r in rows:
		w = maxi(w, String(r).length())
	tiles = []
	objs = []
	ash = []
	fx = []
	events = []
	hot = {}
	beams = []
	beam_tiles = {}
	grabbing = false
	chan = {}
	time = 0.0
	move_cd = 0.0
	dead = false
	won = false
	msg = ""
	msg_t = 0.0
	facing = Vector2i.RIGHT
	inv = {}
	var start_items: Dictionary = def.get("items", {})
	for k in start_items:
		inv[k] = start_items[k]
	selected = ""
	for y in h:
		var row := String(rows[y])
		var trow := []
		for x in w:
			var c: String = row[x] if x < row.length() else " "
			var link: String = links.get(Vector2i(x, y), "")
			var tile: int = T.FLOOR
			match c:
				"#": tile = T.WALL
				" ": tile = T.VOID
				"x": tile = T.CRACKED
				">": tile = T.EXIT
				"@": player = Vector2i(x, y)
				"B": _spawn("block", x, y)
				"C": _spawn("crate", x, y)
				"b": _spawn("bush", x, y)
				"O": _spawn("barrel", x, y)
				"t": _spawn("torch", x, y, link)
				"Y": _spawn("crystal", x, y, link)
				"P": _spawn("plate", x, y, link)
				"D": _spawn("door", x, y, link)
				"d":
					var dd := _spawn("door", x, y, link)
					dd.inv = true
				"L":
					var e := _spawn("emitter", x, y)
					e.dir = DIR_LOOKUP.get(link.left(1), Vector2i(1, 0))
					e.ch = link.substr(1)   # optional power channel, e.g. "r1"
				"M":
					var m1 := _spawn("mirror", x, y)
					m1.slash = true
				"N":
					var m2 := _spawn("mirror", x, y)
					m2.slash = false
				"R": _spawn("receiver", x, y, link)
				"S":
					var s1 := _spawn("mirrorblock", x, y)
					s1.slash = true
				"Z":
					var s2 := _spawn("mirrorblock", x, y)
					s2.slash = false
				"m":
					var p1 := _spawn("pickup", x, y)
					p1.kind = "bomb"
					p1.amt = 2
				"w":
					var p2 := _spawn("pickup", x, y)
					p2.kind = "bow"
					p2.amt = 1
				"f":
					var p3 := _spawn("pickup", x, y)
					p3.kind = "fire"
					p3.amt = 1
			trow.append(tile)
		tiles.append(trow)
	_auto_select()
	refresh()


func _spawn(t: String, x: int, y: int, ch := "") -> Obj:
	var o := Obj.new()
	o.t = t
	o.x = x
	o.y = y
	o.ch = ch
	objs.append(o)
	return o


# ---------------------------------------------------------------- queries

func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < w and p.y < h


func tile_at(p: Vector2i) -> int:
	if not in_bounds(p):
		return T.VOID
	return tiles[p.y][p.x]


func walkable_tile(p: Vector2i) -> bool:
	var t := tile_at(p)
	return t == T.FLOOR or t == T.EXIT


func objs_at(p: Vector2i) -> Array:
	var r := []
	for o in objs:
		if o.x == p.x and o.y == p.y:
			r.append(o)
	return r


func is_solid(o: Obj) -> bool:
	if o.t == "door":
		return not door_open(o)
	return SOLID.has(o.t)


func solid_at(p: Vector2i):
	for o in objs:
		if o.x == p.x and o.y == p.y and is_solid(o):
			return o
	return null


func door_open(o: Obj) -> bool:
	if player == o.pos():
		return true
	var open := true
	for c in o.ch:
		if not chan.get(c, false):
			open = false
	return (not open) if o.inv else open


func plate_pressed(o: Obj) -> bool:
	if player == o.pos():
		return true
	for q in objs_at(o.pos()):
		if PUSHABLE.has(q.t):
			return true
	return false


func owned_items() -> Array:
	var r := []
	for i in ITEM_ORDER:
		if int(inv.get(i, 0)) > 0:
			r.append(i)
	return r


# ---------------------------------------------------------------- signals + lasers

func refresh() -> void:
	for i in 4:
		var before := chan.hash()
		_recompute_channels()
		_trace_beams()
		_recompute_channels()
		if before == chan.hash():
			break
	if not dead and not won and beam_tiles.has(player):
		_die("Zapped by the laser!")


func _recompute_channels() -> void:
	var counts := {}
	for o in objs:
		if o.ch == "":
			continue
		var a := false
		match o.t:
			"plate": a = plate_pressed(o)
			"receiver": a = o.hit
			"crystal": a = o.on
			"torch": a = o.lit
			_: continue
		var c: String = o.ch
		if not counts.has(c):
			counts[c] = [0, 0]
		counts[c][0] += 1
		if a:
			counts[c][1] += 1
	chan = {}
	for c in counts:
		chan[c] = counts[c][0] > 0 and counts[c][0] == counts[c][1]


func emitter_on(o: Obj) -> bool:
	for c in o.ch:
		if not chan.get(c, false):
			return false
	return true


func _beam_hits(q: Obj) -> void:
	match q.t:
		"torch": q.lit = true
		"barrel": _arm(q, 0.7)
		"crate", "bush": _ignite(q)


func _trace_beams() -> void:
	beams = []
	beam_tiles = {}
	for o in objs:
		if o.t == "receiver":
			o.hit = false
	var half := Vector2(0.5, 0.5)
	for e in objs:
		if e.t != "emitter" or not emitter_on(e):
			continue
		var pts := PackedVector2Array()
		var p: Vector2i = e.pos()
		var d: Vector2i = e.dir
		pts.append(Vector2(p) + half)
		for i in 80:
			p += d
			if not walkable_tile(p):
				pts.append(Vector2(p - d) + half + Vector2(d) * 0.5)
				break
			var stop := false
			for q in objs_at(p):
				if q.t == "mirror" or q.t == "mirrorblock":
					pts.append(Vector2(p) + half)
					d = Vector2i(-d.y, -d.x) if q.slash else Vector2i(d.y, d.x)
				elif q.t == "receiver":
					q.hit = true
					pts.append(Vector2(p) + half)
					stop = true
				elif is_solid(q):
					_beam_hits(q)
					pts.append(Vector2(p) + half - Vector2(d) * 0.5)
					stop = true
			if not stop:
				beam_tiles[p] = true
			else:
				break
		beams.append(pts)


# ---------------------------------------------------------------- player actions

func say(text: String, secs := 3.0) -> void:
	msg = text
	msg_t = secs


func try_move(d: Vector2i) -> bool:
	if dead or won or move_cd > 0.0:
		return false
	if grabbing:
		var gb = _grab_target()
		if gb == null:
			grabbing = false
		elif d == -facing:
			return _pull(gb, d)
		elif d != facing:
			grabbing = false
	facing = d
	var n := player + d
	if not walkable_tile(n):
		move_cd = 0.08
		return false
	var s = solid_at(n)
	if s != null:
		if PUSHABLE.has(s.t) and not s.armed and _can_push(s, d):
			s.x += d.x
			s.y += d.y
			add_fx("dust", Vector2(n) + Vector2(0.5, 0.5), 0.3)
		else:
			move_cd = 0.08
			return false
	player = n
	move_cd = MOVE_TIME
	_after_move()
	return true


func _after_move() -> void:
	for o in objs_at(player):
		if o.t == "pickup":
			_collect(o)
	if tile_at(player) == T.EXIT:
		won = true
		add_fx("ring", Vector2(player) + Vector2(0.5, 0.5), 0.8, {"c": Color(1.0, 0.85, 0.3)})
	if hot.has(player) and not won:
		_die("Ouch! That tile was still hot.")
	refresh()


func _grab_target():
	var s = solid_at(player + facing)
	if s != null and PUSHABLE.has(s.t) and not s.armed:
		return s
	return null


func toggle_grab() -> void:
	if dead or won:
		return
	if grabbing:
		grabbing = false
		say("Let go.", 1.5)
	elif _grab_target() != null:
		grabbing = true
		say("Holding on: step back to PULL, forward to push.")
	else:
		say("Face a block or barrel first, then press GRAB.")


func _pull(gb: Obj, d: Vector2i) -> bool:
	var n := player + d
	if not walkable_tile(n) or solid_at(n) != null or hot.has(n):
		move_cd = 0.08
		return false
	for q in objs_at(player):
		if q.t == "bomb":
			move_cd = 0.08
			return false
	gb.x = player.x
	gb.y = player.y
	player = n
	move_cd = MOVE_TIME
	add_fx("dust", Vector2(gb.pos()) + Vector2(0.5, 0.5), 0.3)
	_after_move()
	return true


func _can_push(o: Obj, d: Vector2i) -> bool:
	var t := o.pos() + d
	if not in_bounds(t) or tile_at(t) != T.FLOOR or t == player or hot.has(t):
		return false
	for q in objs_at(t):
		if is_solid(q) or q.t == "pickup" or q.t == "bomb":
			return false
	return true


func _collect(o: Obj) -> void:
	objs.erase(o)
	inv[o.kind] = int(inv.get(o.kind, 0)) + o.amt
	match o.kind:
		"bomb": say("Got %d bombs! Press USE to drop one at your feet." % o.amt)
		"bow": say("Got the Bow! Arrows flip crystal switches and set off barrels.")
		"fire": say("Got the Fire Rod! It lights torches and burns crates and bushes.")
	if selected == "" or int(inv.get(selected, 0)) <= 0:
		selected = o.kind
	add_fx("ring", Vector2(o.pos()) + Vector2(0.5, 0.5), 0.5, {"c": Color(1.0, 0.95, 0.5)})


func use() -> void:
	if dead or won:
		return
	var f := player + facing
	for o in objs_at(f):
		if o.t == "mirror" or o.t == "mirrorblock":
			o.slash = not o.slash
			add_fx("ring", Vector2(f) + Vector2(0.5, 0.5), 0.35, {"c": Color(0.6, 0.9, 1.0)})
			refresh()
			return
	match selected:
		"bomb":
			if int(inv.get("bomb", 0)) <= 0:
				say("Out of bombs!")
				return
			for o in objs_at(player):
				if o.t == "bomb":
					return
			inv["bomb"] = int(inv["bomb"]) - 1
			var b := _spawn("bomb", player.x, player.y)
			b.fuse = BOMB_FUSE
			_auto_select()
		"bow", "fire":
			_launch(selected)
		_:
			say("You have nothing to use yet.")


func cycle_item() -> void:
	var own := owned_items()
	if own.is_empty():
		return
	var i := own.find(selected)
	selected = own[(i + 1) % own.size()]


func select_item(item: String) -> void:
	if int(inv.get(item, 0)) > 0:
		selected = item


func _auto_select() -> void:
	if selected != "" and int(inv.get(selected, 0)) > 0:
		return
	for i in ITEM_ORDER:
		if int(inv.get(i, 0)) > 0:
			selected = i
			return


func _launch(kind: String) -> void:
	var from := player
	var end := player
	var dist := 0
	while dist < 40:
		var n := end + facing
		if not walkable_tile(n):
			break
		dist += 1
		end = n
		if _proj_blocker(n) != null:
			break
	var half := Vector2(0.5, 0.5)
	add_fx("proj", Vector2(from) + half, maxf(0.05, dist * SEC_PER_TILE),
		{"kind": kind, "to": Vector2(end) + half, "dir": Vector2(facing)})
	events.append({"t": dist * SEC_PER_TILE, "k": "hit", "kind": kind, "p": end, "real": dist > 0})


func _proj_blocker(p: Vector2i):
	for o in objs_at(p):
		if is_solid(o) or o.t == "bomb":
			return o
	return null


# ---------------------------------------------------------------- time / chain reactions

func tick(dt: float) -> void:
	time += dt
	if move_cd > 0.0:
		move_cd -= dt
	if msg_t > 0.0:
		msg_t -= dt
	var due := []
	for e in events:
		e["t"] -= dt
		if e["t"] <= 0.0:
			due.append(e)
	for e in due:
		events.erase(e)
		_run_event(e)
	for o in objs.duplicate():
		if o.cool > 0.0:
			o.cool -= dt
		if o.t == "bomb":
			o.fuse -= dt
			if o.fuse <= 0.0:
				_explode(o.pos(), o)
		elif o.burn >= 0.0:
			_tick_burn(o, dt)
	for k in hot.keys():
		hot[k] -= dt
		if hot[k] <= 0.0:
			hot.erase(k)
	if not dead and not won and hot.has(player):
		_die("You got caught in the fire!")
	for f in fx.duplicate():
		f["t"] += dt
		if f["t"] >= f["dur"]:
			fx.erase(f)


func _run_event(e: Dictionary) -> void:
	match e["k"]:
		"hit":
			_apply_hit(e["kind"], e["p"], e["real"])
		"explode":
			var o = e["o"]
			if objs.has(o):
				_explode(o.pos(), o)


func _apply_hit(kind: String, p: Vector2i, real: bool) -> void:
	if real:
		add_fx("spark", Vector2(p) + Vector2(0.5, 0.5), 0.35, {"kind": kind})
	for o in objs_at(p):
		match o.t:
			"barrel": _arm(o, 0.08)
			"bomb": o.fuse = minf(o.fuse, 0.1)
			"crystal":
				if kind == "bow":
					_toggle(o)
			"torch":
				if kind == "fire":
					o.lit = true
			"crate", "bush":
				if kind == "fire":
					_ignite(o)
	refresh()


func _arm(o: Obj, delay: float) -> void:
	if o.armed:
		return
	o.armed = true
	events.append({"t": delay, "k": "explode", "o": o})


func _ignite(o: Obj) -> void:
	if o.burn < 0.0:
		o.burn = BURN_TIME
		o.spread = false


func _toggle(o: Obj) -> void:
	if o.cool > 0.0:
		return
	o.on = not o.on
	o.cool = 0.4
	add_fx("ring", Vector2(o.pos()) + Vector2(0.5, 0.5), 0.5, {"c": Color(0.5, 0.95, 1.0)})


func _explode(c: Vector2i, src) -> void:
	if src != null:
		objs.erase(src)
	var half := Vector2(0.5, 0.5)
	add_fx("boom", Vector2(c) + half, 0.55)
	var cells := [c]
	for d in DIRS:
		cells.append(c + d)
	for p in cells:
		if not in_bounds(p):
			continue
		var tl := tile_at(p)
		if tl == T.WALL or tl == T.VOID:
			continue
		hot[p] = BLAST_HOT
		if tl == T.CRACKED:
			tiles[p.y][p.x] = T.FLOOR
			add_fx("debris", Vector2(p) + half, 0.8)
		for o in objs_at(p):
			match o.t:
				"barrel": _arm(o, CHAIN_DELAY)
				"bomb": o.fuse = minf(o.fuse, 0.12)
				"crate", "bush": _ignite(o)
				"crystal": _toggle(o)
				"torch": o.lit = true
		if p == player and not dead and not won:
			_die("Boom! You were too close to the blast.")
	refresh()


func _tick_burn(o: Obj, dt: float) -> void:
	o.burn -= dt
	if o.burn <= SPREAD_AT and not o.spread:
		o.spread = true
		for d in DIRS:
			for q in objs_at(o.pos() + d):
				match q.t:
					"crate", "bush": _ignite(q)
					"barrel": _arm(q, CHAIN_DELAY)
					"torch": q.lit = true
					"bomb": q.fuse = minf(q.fuse, 0.12)
		refresh()
	if o.burn <= 0.0:
		objs.erase(o)
		ash.append(o.pos())
		refresh()


func _die(reason: String) -> void:
	dead = true
	say(reason, 5.0)
	add_fx("ring", Vector2(player) + Vector2(0.5, 0.5), 0.6, {"c": Color(1.0, 0.3, 0.2)})


func add_fx(k: String, p: Vector2, dur: float, extra := {}) -> void:
	var f := {"k": k, "p": p, "t": 0.0, "dur": dur}
	f.merge(extra)
	fx.append(f)
