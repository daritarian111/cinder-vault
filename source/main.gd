extends Node2D
## Cinder Vault - drawing, menus and input. All art is drawn in code, so there are no assets.

const WorldScript := preload("res://world.gd")
const LevelData := preload("res://levels.gd")
const T = WorldScript.T

const SAVE_PATH := "user://cinder_vault.cfg"
const BG := Color(0.05, 0.05, 0.09)
const PANEL := Color(0.09, 0.09, 0.15)
const INK := Color(0.96, 0.96, 1.0)    # main text
const SOFT := Color(0.80, 0.82, 0.92)  # secondary text (always light, never dark grey)
const WARN := Color(1.0, 0.5, 0.45)    # unavailable / danger
const GOLD := Color(1.0, 0.82, 0.3)
const CH_COLORS := {
	"1": Color("ff5d5d"), "2": Color("5da9ff"), "3": Color("66e08a"),
	"4": Color("ffd34d"), "5": Color("d68bff"), "6": Color("ff9a4d"),
}

enum S { TITLE, SELECT, PLAY, END }

var state: int = S.TITLE
var level_idx := 0
var progress := 0            # highest unlocked level index
var world
var pv := Vector2.ZERO       # smoothed player position (tile units)
var t := 0.0
var end_timer := 0.0
var touches := {}            # pointer id -> position in canvas coordinates
var queued_dir := Vector2i.ZERO   # a key tap shorter than one frame still moves once
var queued_t := 0.0
var ts := 48
var org := Vector2.ZERO
var L := {}                  # current layout rectangles
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	_load_progress()
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.size_changed.connect(_on_resize)
	_on_resize()


func _on_resize() -> void:
	var s := DisplayServer.window_get_size()
	var want := Vector2i(540, 960) if s.y > s.x else Vector2i(960, 540)
	if get_window().content_scale_size != want:
		get_window().content_scale_size = want


# ------------------------------------------------------------------ save / flow

func _load_progress() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		progress = clampi(int(cf.get_value("game", "progress", 0)), 0, LevelData.LEVELS.size() - 1)


func _save_progress() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "progress", progress)
	cf.save(SAVE_PATH)


func _start_level(i: int) -> void:
	level_idx = i
	world = WorldScript.new()
	world.load_level(LevelData.LEVELS[i])
	pv = Vector2(world.player)
	end_timer = 0.0
	touches.clear()
	state = S.PLAY


func _next_level() -> void:
	if level_idx + 1 >= LevelData.LEVELS.size():
		progress = LevelData.LEVELS.size() - 1
		_save_progress()
		state = S.END
		return
	progress = maxi(progress, level_idx + 1)
	_save_progress()
	_start_level(level_idx + 1)


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo:
			_on_key(event.keycode)
		return
	var ev := make_input_local(event)
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_ptr_down(ev.index, ev.position)
		else:
			_ptr_up(ev.index)
	elif ev is InputEventScreenDrag:
		touches[ev.index] = ev.position
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			_ptr_down(-1, ev.position)
		else:
			_ptr_up(-1)
	elif ev is InputEventMouseMotion and touches.has(-1):
		touches[-1] = ev.position


func _on_key(k: int) -> void:
	match state:
		S.TITLE:
			if k == KEY_ENTER or k == KEY_SPACE or k == KEY_KP_ENTER:
				_start_level(progress)
			elif k == KEY_L:
				state = S.SELECT
		S.SELECT:
			if k == KEY_ESCAPE:
				state = S.TITLE
			elif k >= KEY_1 and k <= KEY_9:
				var i := k - KEY_1
				if i < LevelData.LEVELS.size():
					_start_level(i)
		S.END:
			state = S.TITLE
		S.PLAY:
			match k:
				KEY_LEFT, KEY_A: _queue_dir(Vector2i.LEFT)
				KEY_RIGHT, KEY_D: _queue_dir(Vector2i.RIGHT)
				KEY_UP, KEY_W: _queue_dir(Vector2i.UP)
				KEY_DOWN, KEY_S: _queue_dir(Vector2i.DOWN)
				KEY_G, KEY_SHIFT: world.toggle_grab()
				KEY_SPACE, KEY_Z, KEY_ENTER: world.use()
				KEY_X, KEY_C, KEY_E, KEY_Q, KEY_TAB: world.cycle_item()
				KEY_R: _start_level(level_idx)
				KEY_ESCAPE: state = S.TITLE


func _queue_dir(d: Vector2i) -> void:
	queued_dir = d
	queued_t = 0.2


func _ptr_down(id: int, p: Vector2) -> void:
	touches[id] = p
	match state:
		S.TITLE:
			var r := _title_rects()
			if r["play"].has_point(p):
				_start_level(progress)
			elif r["levels"].has_point(p):
				state = S.SELECT
		S.SELECT:
			if _select_back().has_point(p):
				state = S.TITLE
			for i in LevelData.LEVELS.size():
				if _select_rect(i).has_point(p):
					_start_level(i)
		S.END:
			state = S.TITLE
		S.PLAY:
			if L.is_empty():
				return
			if L["left"].has_point(p):
				_queue_dir(Vector2i.LEFT)
			elif L["right"].has_point(p):
				_queue_dir(Vector2i.RIGHT)
			elif L["up"].has_point(p):
				_queue_dir(Vector2i.UP)
			elif L["down"].has_point(p):
				_queue_dir(Vector2i.DOWN)
			elif L["use"].has_point(p):
				world.use()
			elif L["grab"].has_point(p):
				world.toggle_grab()
			elif L["item"].has_point(p):
				world.cycle_item()
			elif L["reset"].has_point(p):
				_start_level(level_idx)
			elif L["menu"].has_point(p):
				state = S.TITLE
			else:
				for i in 3:
					if L["inv"][i].has_point(p):
						world.select_item(WorldScript.ITEM_ORDER[i])


func _ptr_up(id: int) -> void:
	touches.erase(id)


func _poll_dir() -> Vector2i:
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
		return Vector2i.LEFT
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
		return Vector2i.RIGHT
	if Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W):
		return Vector2i.UP
	if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S):
		return Vector2i.DOWN
	for p in touches.values():
		if L["left"].has_point(p):
			return Vector2i.LEFT
		if L["right"].has_point(p):
			return Vector2i.RIGHT
		if L["up"].has_point(p):
			return Vector2i.UP
		if L["down"].has_point(p):
			return Vector2i.DOWN
	return Vector2i.ZERO


func _process(delta: float) -> void:
	t += delta
	if state == S.PLAY:
		L = _layout()
		var dt := minf(delta, 0.05)
		world.tick(dt)
		if not world.dead and not world.won:
			var d := _poll_dir()
			queued_t -= dt
			if d == Vector2i.ZERO and queued_t > 0.0:
				d = queued_dir
			if d != Vector2i.ZERO:
				var ready: bool = world.move_cd <= 0.0
				world.try_move(d)
				if ready:
					queued_t = 0.0   # a real attempt was made (moved, pushed or turned)
		pv = pv.move_toward(Vector2(world.player), dt * 12.0)
		if world.won or world.dead:
			end_timer += dt
		if world.won and end_timer > 1.5:
			_next_level()
		elif world.dead and end_timer > 1.3:
			_start_level(level_idx)
	queue_redraw()


# ------------------------------------------------------------------ layout

func _layout() -> Dictionary:
	var vs := get_viewport_rect().size
	var r := {}
	if vs.x >= vs.y:
		var pw := 240.0
		var px := vs.x - pw
		r["land"] = true
		r["play"] = Rect2(0, 0, px, vs.y)
		r["panel"] = Rect2(px, 0, pw, vs.y)
		r["title"] = Vector2(px + 14, 30)
		r["hint"] = Rect2(px + 14, 44, pw - 28, 112)
		var inv := []
		for i in 3:
			inv.append(Rect2(px + 12, 164 + i * 34, pw - 24, 30))
		r["inv"] = inv
		r["use"] = Rect2(px + 12, 270, 104, 42)
		r["grab"] = Rect2(px + 124, 270, 104, 42)
		r["item"] = Rect2(px + 12, 318, 68, 30)
		r["reset"] = Rect2(px + 86, 318, 68, 30)
		r["menu"] = Rect2(px + 160, 318, 68, 30)
		_dpad(r, Vector2(px + 120, vs.y - 88), 52.0)
	else:
		var ph := 390.0
		var py := vs.y - ph
		r["land"] = false
		r["play"] = Rect2(0, 0, vs.x, py)
		r["panel"] = Rect2(0, py, vs.x, ph)
		r["title"] = Vector2(14, py + 26)
		r["hint"] = Rect2(14, py + 40, vs.x - 28, 64)
		var inv2 := []
		var iw := (vs.x - 24.0 - 16.0) / 3.0
		for i in 3:
			inv2.append(Rect2(12 + i * (iw + 8), py + 112, iw, 38))
		r["inv"] = inv2
		r["reset"] = Rect2(vs.x - 170, py + 6, 76, 28)
		r["menu"] = Rect2(vs.x - 88, py + 6, 76, 28)
		r["use"] = Rect2(vs.x - 150, py + 196, 134, 90)
		r["item"] = Rect2(vs.x - 150, py + 294, 134, 56)
		r["grab"] = Rect2(212, py + 196, vs.x - 374, 90)
		_dpad(r, Vector2(112, py + ph - 100), 60.0)
	return r


func _dpad(r: Dictionary, c: Vector2, s: float) -> void:
	r["up"] = Rect2(c.x - s * 0.5, c.y - s * 1.5, s, s)
	r["down"] = Rect2(c.x - s * 0.5, c.y + s * 0.5, s, s)
	r["left"] = Rect2(c.x - s * 1.5, c.y - s * 0.5, s, s)
	r["right"] = Rect2(c.x + s * 0.5, c.y - s * 0.5, s, s)


func _fit_grid() -> void:
	var play: Rect2 = L["play"]
	ts = clampi(int(minf(play.size.x / world.w, (play.size.y - 56.0) / world.h)), 16, 64)
	var gsz := Vector2(world.w, world.h) * float(ts)
	org = (play.position + (play.size - gsz) * 0.5).floor()
	org.y -= 12.0


func _title_rects() -> Dictionary:
	var vs := get_viewport_rect().size
	var cx := vs.x * 0.5
	return {
		"play": Rect2(cx - 130, vs.y * 0.50, 260, 56),
		"levels": Rect2(cx - 130, vs.y * 0.50 + 70, 260, 50),
	}


func _select_rect(i: int) -> Rect2:
	var vs := get_viewport_rect().size
	var cols := 4 if vs.x > 700 else 3
	var cw := minf(200.0, (vs.x - 32.0 - (cols - 1) * 12.0) / cols)
	var ch := 62.0
	var gx := (vs.x - cols * cw - (cols - 1) * 12.0) * 0.5
	return Rect2(gx + (i % cols) * (cw + 12), 120 + (i / cols) * (ch + 12), cw, ch)


func _select_back() -> Rect2:
	var vs := get_viewport_rect().size
	return Rect2(vs.x * 0.5 - 90, vs.y - 90, 180, 46)


# ------------------------------------------------------------------ drawing: shell

func _draw() -> void:
	var vs := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vs), BG)
	match state:
		S.TITLE: _draw_title(vs)
		S.SELECT: _draw_select(vs)
		S.END: _draw_end(vs)
		S.PLAY: _draw_play(vs)


func _txt(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font, pos, s, align, width, size, col)


func _btn(rect: Rect2, label: String, size: int, accent: Color, enabled := true) -> void:
	var down := false
	for p in touches.values():
		if rect.has_point(p):
			down = true
	var fill := accent.darkened(0.55) if not down else accent.darkened(0.2)
	if not enabled:
		fill = Color(0.2, 0.12, 0.14)
	draw_rect(rect, fill)
	draw_rect(rect, accent if enabled else WARN, false, 2.0)
	var col := INK if enabled else WARN
	_txt(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + size * 0.35), label, size, col,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)


func _draw_title(vs: Vector2) -> void:
	var cx := vs.x * 0.5
	var big := 64 if vs.x > 700 else 48
	var base := Vector2(cx, vs.y * 0.18)
	for i in 7:
		var fx := cx + (i - 3) * (big * 0.9)
		_flame(Vector2(fx, vs.y * 0.34), big * 0.9, i * 1.3)
	_txt(Vector2(0, base.y + 8), "CINDER VAULT", big, Color(1.0, 0.45, 0.1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_txt(Vector2(0, base.y), "CINDER VAULT", big, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_txt(Vector2(0, vs.y * 0.40), "a chain-reaction puzzle adventure", 20, SOFT, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	var r := _title_rects()
	_btn(r["play"], "CONTINUE" if progress > 0 else "PLAY", 26, GOLD)
	_btn(r["levels"], "LEVELS", 20, Color(0.5, 0.7, 1.0))
	var help := ["Arrows / WASD  move (push blocks and barrels)", "G  grab: step back to pull, forward to push",
		"Space / Z  use item or turn a mirror", "Q / E / Tab  switch item     R  restart room"]
	for i in help.size():
		_txt(Vector2(0, vs.y * 0.76 + i * 22), help[i], 16, SOFT, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_txt(Vector2(0, vs.y - 18), "On a touch screen use the on-screen pad and buttons.", 14, SOFT,
		HORIZONTAL_ALIGNMENT_CENTER, vs.x)


func _draw_select(vs: Vector2) -> void:
	_txt(Vector2(0, 70), "SELECT ROOM", 34, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	for i in LevelData.LEVELS.size():
		var rc := _select_rect(i)
		var nm: String = "%d. %s" % [i + 1, LevelData.LEVELS[i]["name"]]
		var accent := GOLD if i <= progress else Color(0.5, 0.7, 1.0)
		_btn(rc, nm, 15, accent)
	_btn(_select_back(), "BACK", 20, GOLD)


func _draw_end(vs: Vector2) -> void:
	for i in 9:
		_flame(Vector2(vs.x * (0.1 + i * 0.1), vs.y * 0.45), 54.0, i * 0.9)
	_txt(Vector2(0, vs.y * 0.30), "VAULT CLEARED!", 52, GOLD, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_txt(Vector2(0, vs.y * 0.58), "Every chain reaction went off just right.", 20, INK, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_txt(Vector2(0, vs.y * 0.64), "Tap or press any key to return to the title.", 16, SOFT, HORIZONTAL_ALIGNMENT_CENTER, vs.x)


# ------------------------------------------------------------------ drawing: play field

func _tile_o(x: float, y: float) -> Vector2:
	return org + Vector2(x, y) * float(ts)


func _draw_play(vs: Vector2) -> void:
	if L.is_empty():
		return
	_fit_grid()
	var s := float(ts)
	for y in world.h:
		for x in world.w:
			var o := _tile_o(x, y)
			match world.tiles[y][x]:
				T.WALL: _draw_wall(o, s, x, y)
				T.FLOOR: _draw_floor(o, s, x, y)
				T.CRACKED: _draw_cracked(o, s)
				T.EXIT: _draw_exit(o, s)
	for p in world.ash:
		var ao := _tile_o(p.x, p.y)
		draw_circle(ao + Vector2(s, s) * 0.5, s * 0.34, Color(0.05, 0.04, 0.05, 0.55))
	# flat things first, tall things after
	for o in world.objs:
		if o.t in ["plate", "pickup", "bomb"]:
			_draw_obj(o, s)
	for o in world.objs:
		if not (o.t in ["plate", "pickup", "bomb"]):
			_draw_obj(o, s)
	_draw_player(s)
	if world.grabbing:
		var gt: Vector2i = world.player + world.facing
		draw_rect(Rect2(_tile_o(gt.x, gt.y), Vector2(s, s)).grow(-1.0), Color(0.5, 1.0, 0.6), false, 3.0)
	_draw_beams(s)
	_draw_fx(s)
	_draw_hud(vs)
	if world.won:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 0.9, 0.4, minf(0.35, end_timer * 0.4)))
		_txt(Vector2(0, vs.y * 0.45), "ROOM CLEARED!", 44, INK, HORIZONTAL_ALIGNMENT_CENTER, L["play"].size.x)
	elif world.dead:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.8, 0.1, 0.05, minf(0.4, end_timer * 0.5)))
		_txt(Vector2(0, vs.y * 0.45), "TRY AGAIN", 44, INK, HORIZONTAL_ALIGNMENT_CENTER, L["play"].size.x)


func _draw_floor(o: Vector2, s: float, x: int, y: int) -> void:
	var c := Color(0.17, 0.19, 0.26) if (x + y) % 2 == 0 else Color(0.19, 0.21, 0.29)
	draw_rect(Rect2(o, Vector2(s, s)), c)
	draw_rect(Rect2(o, Vector2(s, s)), Color(1, 1, 1, 0.04), false, 1.0)


func _draw_wall(o: Vector2, s: float, x: int, y: int) -> void:
	var dark := Color(0.22, 0.19, 0.31)
	draw_rect(Rect2(o, Vector2(s, s)), Color(0.36, 0.31, 0.46))
	draw_rect(Rect2(o, Vector2(s, s * 0.16)), Color(0.52, 0.47, 0.64))
	draw_rect(Rect2(o + Vector2(0, s * 0.84), Vector2(s, s * 0.16)), dark)
	draw_line(o + Vector2(0, s * 0.5), o + Vector2(s, s * 0.5), dark, 1.5)
	var off := 0.5 if (x + y) % 2 == 0 else 0.25
	draw_line(o + Vector2(s * off, 0), o + Vector2(s * off, s * 0.5), dark, 1.5)
	draw_line(o + Vector2(s * (off + 0.5 if off < 0.5 else off - 0.25), s * 0.5),
		o + Vector2(s * (off + 0.5 if off < 0.5 else off - 0.25), s), dark, 1.5)


func _draw_cracked(o: Vector2, s: float) -> void:
	_draw_wall(o, s, 1, 0)
	draw_rect(Rect2(o, Vector2(s, s)), Color(1.0, 0.6, 0.2, 0.12))
	var pts := PackedVector2Array([o + Vector2(0.2, 0.05) * s, o + Vector2(0.42, 0.38) * s,
		o + Vector2(0.3, 0.58) * s, o + Vector2(0.62, 0.8) * s, o + Vector2(0.55, 0.97) * s])
	draw_polyline(pts, Color(0.06, 0.04, 0.1), 3.0)
	draw_polyline(pts, Color(1.0, 0.7, 0.35, 0.7), 1.0)


func _draw_exit(o: Vector2, s: float) -> void:
	draw_rect(Rect2(o, Vector2(s, s)), Color(0.04, 0.04, 0.07))
	for i in 4:
		draw_rect(Rect2(o + Vector2(s * 0.12, s * (0.1 + i * 0.22)), Vector2(s * 0.76, s * 0.16)),
			Color(0.9, 0.75, 0.3, 0.3 + 0.15 * i))
	var a := 0.5 + 0.3 * sin(t * 3.0)
	draw_rect(Rect2(o + Vector2(2, 2), Vector2(s - 4, s - 4)), Color(1, 0.85, 0.3, a), false, 2.0)


func _ch_col(ch: String) -> Color:
	if ch == "":
		return Color(0.8, 0.8, 0.8)
	return CH_COLORS.get(ch.left(1), Color(0.9, 0.9, 0.9))


func _draw_obj(o, s: float) -> void:
	var p := _tile_o(o.x, o.y)
	var c := p + Vector2(s, s) * 0.5
	match o.t:
		"block":
			var r := Rect2(p + Vector2(s, s) * 0.1, Vector2(s, s) * 0.8)
			draw_rect(r, Color(0.62, 0.65, 0.72))
			draw_rect(r, Color(0.3, 0.32, 0.4), false, 2.0)
			draw_rect(Rect2(p + Vector2(s, s) * 0.28, Vector2(s, s) * 0.44), Color(0.5, 0.54, 0.63))
			for k in [Vector2(0.17, 0.17), Vector2(0.83, 0.17), Vector2(0.17, 0.83), Vector2(0.83, 0.83)]:
				draw_circle(p + k * s, s * 0.04, Color(0.3, 0.32, 0.4))
		"crate":
			var r2 := Rect2(p + Vector2(s, s) * 0.1, Vector2(s, s) * 0.8)
			draw_rect(r2, Color(0.64, 0.42, 0.2))
			draw_rect(r2, Color(0.35, 0.2, 0.08), false, 2.0)
			draw_line(r2.position, r2.end, Color(0.4, 0.24, 0.1), 2.0)
			draw_line(Vector2(r2.end.x, r2.position.y), Vector2(r2.position.x, r2.end.y), Color(0.4, 0.24, 0.1), 2.0)
		"bush":
			for k in [Vector2(0.35, 0.55), Vector2(0.65, 0.55), Vector2(0.5, 0.35), Vector2(0.5, 0.65)]:
				draw_circle(p + k * s, s * 0.24, Color(0.15, 0.5, 0.22))
			for k in [Vector2(0.42, 0.45), Vector2(0.6, 0.6)]:
				draw_circle(p + k * s, s * 0.12, Color(0.3, 0.72, 0.35))
		"barrel":
			var br := Rect2(p + Vector2(0.2, 0.12) * s, Vector2(0.6, 0.76) * s)
			draw_rect(br, Color(0.55, 0.32, 0.14))
			draw_rect(br, Color(0.28, 0.14, 0.05), false, 2.0)
			draw_rect(Rect2(p + Vector2(0.2, 0.28) * s, Vector2(0.6, 0.1) * s), Color(0.85, 0.2, 0.15))
			draw_rect(Rect2(p + Vector2(0.2, 0.62) * s, Vector2(0.6, 0.1) * s), Color(0.85, 0.2, 0.15))
			draw_line(p + Vector2(0.5, 0.12) * s, p + Vector2(0.62, 0.02) * s, Color(0.9, 0.85, 0.7), 2.0)
			var spark := 0.5 + 0.5 * sin(t * (30.0 if o.armed else 6.0))
			draw_circle(p + Vector2(0.62, 0.02) * s, s * 0.06 * (1.0 + spark), Color(1.0, 0.8, 0.2))
			if o.armed:
				draw_rect(br, Color(1, 1, 1, 0.25 * spark))
		"torch":
			draw_rect(Rect2(p + Vector2(0.3, 0.5) * s, Vector2(0.4, 0.4) * s), Color(0.42, 0.4, 0.5))
			draw_rect(Rect2(p + Vector2(0.22, 0.42) * s, Vector2(0.56, 0.14) * s), Color(0.55, 0.52, 0.64))
			if o.lit:
				draw_circle(c + Vector2(0, -s * 0.12), s * 0.5, Color(1.0, 0.6, 0.2, 0.14))
				_flame(p + Vector2(0.5, 0.45) * s, s * 0.55, o.x * 2.0)
			else:
				draw_circle(p + Vector2(0.5, 0.4) * s, s * 0.07, Color(0.7, 0.3, 0.2))
			_chan_dot(p, s, o.ch)
		"crystal":
			var pts := PackedVector2Array([p + Vector2(0.5, 0.08) * s, p + Vector2(0.78, 0.5) * s,
				p + Vector2(0.5, 0.92) * s, p + Vector2(0.22, 0.5) * s])
			if o.on:
				draw_circle(c, s * 0.5, Color(0.4, 0.95, 1.0, 0.2))
			draw_colored_polygon(pts, Color(0.4, 0.95, 1.0) if o.on else Color(0.4, 0.38, 0.8))
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1, 1, 1, 0.8), 2.0)
			draw_line(p + Vector2(0.5, 0.08) * s, p + Vector2(0.5, 0.92) * s, Color(1, 1, 1, 0.25), 1.5)
			_chan_dot(p, s, o.ch)
		"plate":
			var pressed: bool = world.plate_pressed(o)
			var col := _ch_col(o.ch)
			var pr := Rect2(p + Vector2(0.14, 0.14) * s, Vector2(0.72, 0.72) * s)
			draw_rect(pr, Color(0.1, 0.1, 0.14))
			draw_rect(pr.grow(-s * 0.06), col if pressed else col.darkened(0.55))
			draw_rect(pr, col, false, 2.0)
		"door":
			var col2 := _ch_col(o.ch)
			var open: bool = world.door_open(o)
			var dr := Rect2(p + Vector2(0.04, 0.04) * s, Vector2(0.92, 0.92) * s)
			if open:
				draw_rect(dr, Color(col2.r, col2.g, col2.b, 0.12))
				draw_rect(dr, Color(col2.r, col2.g, col2.b, 0.55), false, 2.0)
			else:
				draw_rect(dr, Color(0.2, 0.16, 0.24))
				draw_rect(dr, col2, false, 3.0)
				for k in 4:
					var xx := p.x + s * (0.2 + k * 0.2)
					draw_line(Vector2(xx, dr.position.y), Vector2(xx, dr.end.y), col2, 3.0)
		"emitter":
			draw_rect(Rect2(p + Vector2(0.14, 0.14) * s, Vector2(0.72, 0.72) * s), Color(0.16, 0.16, 0.22))
			draw_rect(Rect2(p + Vector2(0.14, 0.14) * s, Vector2(0.72, 0.72) * s), Color(0.5, 0.5, 0.62), false, 2.0)
			var lens := c + Vector2(o.dir) * s * 0.26
			if world.emitter_on(o):
				draw_circle(lens, s * 0.13, Color(1.0, 0.2, 0.2))
				draw_circle(lens, s * 0.07, Color(1.0, 0.85, 0.85))
			else:
				draw_circle(lens, s * 0.13, Color(0.45, 0.15, 0.15))
				draw_arc(lens, s * 0.13, 0, TAU, 12, Color(0.9, 0.5, 0.5), 1.5)
				_chan_dot(p, s, o.ch)
		"mirrorblock":
			var mr := Rect2(p + Vector2(s, s) * 0.08, Vector2(s, s) * 0.84)
			draw_rect(mr, Color(0.3, 0.38, 0.52))
			draw_rect(mr, Color(0.7, 0.85, 1.0), false, 2.0)
			var ma := c + Vector2(-0.3, 0.3) * s if o.slash else c + Vector2(-0.3, -0.3) * s
			var mb := c + Vector2(0.3, -0.3) * s if o.slash else c + Vector2(0.3, 0.3) * s
			draw_line(ma, mb, Color(0.6, 0.9, 1.0, 0.4), 9.0)
			draw_line(ma, mb, Color(0.9, 0.98, 1.0), 4.0)
		"mirror":
			draw_circle(c, s * 0.34, Color(0.2, 0.22, 0.3))
			var a := c + Vector2(-0.3, 0.3) * s if o.slash else c + Vector2(-0.3, -0.3) * s
			var b := c + Vector2(0.3, -0.3) * s if o.slash else c + Vector2(0.3, 0.3) * s
			draw_line(a, b, Color(0.6, 0.9, 1.0, 0.35), 9.0)
			draw_line(a, b, Color(0.85, 0.97, 1.0), 4.0)
		"receiver":
			var col3 := _ch_col(o.ch)
			draw_circle(c, s * 0.36, Color(0.12, 0.12, 0.18))
			draw_arc(c, s * 0.34, 0, TAU, 24, col3, 3.0)
			draw_circle(c, s * 0.2, col3 if o.hit else col3.darkened(0.6))
			if o.hit:
				draw_circle(c, s * 0.5, Color(col3.r, col3.g, col3.b, 0.2))
		"pickup":
			var bob := sin(t * 3.0 + o.x) * s * 0.04
			var cc := c + Vector2(0, bob)
			draw_circle(cc, s * 0.42, Color(1, 0.95, 0.5, 0.12))
			match o.kind:
				"bomb":
					draw_circle(cc + Vector2(0, s * 0.05), s * 0.22, Color(0.08, 0.08, 0.1))
					draw_circle(cc + Vector2(-s * 0.07, -s * 0.03), s * 0.05, Color(1, 1, 1, 0.5))
					draw_line(cc + Vector2(0.08, -0.14) * s, cc + Vector2(0.18, -0.26) * s, Color(0.9, 0.8, 0.5), 2.0)
					draw_circle(cc + Vector2(0.18, -0.26) * s, s * 0.05, Color(1, 0.6, 0.2))
				"bow":
					draw_arc(cc + Vector2(s * 0.1, 0), s * 0.26, PI * 0.5, PI * 1.5, 14, Color(0.7, 0.45, 0.2), 4.0)
					draw_line(cc + Vector2(s * 0.1, -s * 0.26), cc + Vector2(s * 0.1, s * 0.26), Color(0.95, 0.95, 0.85), 1.5)
					draw_line(cc + Vector2(-s * 0.2, 0), cc + Vector2(s * 0.28, 0), Color(0.9, 0.9, 0.9), 2.0)
				"fire":
					draw_line(cc + Vector2(-0.2, 0.25) * s, cc + Vector2(0.15, -0.15) * s, Color(0.65, 0.45, 0.2), 4.0)
					draw_circle(cc + Vector2(0.2, -0.2) * s, s * 0.12, Color(1.0, 0.5, 0.1))
					draw_circle(cc + Vector2(0.2, -0.2) * s, s * 0.06, Color(1.0, 0.9, 0.4))
		"bomb":
			var blink := int(o.fuse * 8.0) % 2 == 0
			draw_circle(c + Vector2(0, s * 0.04), s * 0.27, Color(0.9, 0.9, 0.95) if blink and o.fuse < 0.9 else Color(0.08, 0.08, 0.1))
			draw_circle(c + Vector2(-s * 0.09, -s * 0.05), s * 0.06, Color(1, 1, 1, 0.5))
			draw_line(c + Vector2(0.12, -0.2) * s, c + Vector2(0.22, -0.34) * s, Color(0.9, 0.8, 0.5), 2.0)
			draw_circle(c + Vector2(0.22, -0.34) * s, s * 0.06 * (1.0 + 0.6 * sin(t * 40.0)), Color(1, 0.7, 0.2))
	if o.burn >= 0.0:
		draw_circle(c, s * 0.55, Color(1.0, 0.5, 0.1, 0.18))
		_flame(p + Vector2(0.3, 0.85) * s, s * 0.7, o.x)
		_flame(p + Vector2(0.7, 0.85) * s, s * 0.6, o.y + 2.0)
		_flame(p + Vector2(0.5, 0.7) * s, s * 0.8, o.x + o.y)


func _chan_dot(p: Vector2, s: float, ch: String) -> void:
	if ch != "":
		draw_circle(p + Vector2(0.5, 0.94) * s, s * 0.06, _ch_col(ch))


func _flame(base: Vector2, sz: float, ph: float) -> void:
	var fl := 0.85 + 0.15 * sin(t * 18.0 + ph)
	var hh := sz * fl
	var sway := sin(t * 11.0 + ph) * sz * 0.1
	var outer := PackedVector2Array([base + Vector2(-sz * 0.34, 0), base + Vector2(-sz * 0.22, -hh * 0.55),
		base + Vector2(sway, -hh), base + Vector2(sz * 0.24, -hh * 0.5), base + Vector2(sz * 0.34, 0)])
	draw_colored_polygon(outer, Color(1.0, 0.42, 0.08, 0.95))
	var inner := PackedVector2Array([base + Vector2(-sz * 0.18, 0), base + Vector2(-sz * 0.1, -hh * 0.35),
		base + Vector2(sway * 0.6, -hh * 0.65), base + Vector2(sz * 0.12, -hh * 0.3), base + Vector2(sz * 0.18, 0)])
	draw_colored_polygon(inner, Color(1.0, 0.85, 0.3, 0.95))


func _draw_player(s: float) -> void:
	var c := _tile_o(pv.x, pv.y) + Vector2(s, s) * 0.5
	if world.dead:
		draw_circle(c, s * 0.3, Color(1, 0.3, 0.2, 0.5))
		return
	draw_circle(c + Vector2(0, s * 0.3), s * 0.24, Color(0, 0, 0, 0.3))
	draw_rect(Rect2(c + Vector2(-0.2, -0.04) * s, Vector2(0.4, 0.38) * s), Color(0.2, 0.55, 0.9))
	draw_rect(Rect2(c + Vector2(-0.2, 0.18) * s, Vector2(0.4, 0.06) * s), Color(0.5, 0.3, 0.12))
	draw_circle(c + Vector2(0, -0.14) * s, s * 0.2, Color(0.96, 0.78, 0.6))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-0.22, -0.16) * s, c + Vector2(0.22, -0.16) * s,
		c + Vector2(0.02, -0.46) * s]), Color(0.85, 0.25, 0.2))
	var f := Vector2(world.facing)
	var side := Vector2(-f.y, f.x)
	for e in [-1.0, 1.0]:
		var ep: Vector2 = c + Vector2(0, -0.12) * s + side * float(e) * s * 0.08 + f * s * 0.09
		draw_circle(ep, s * 0.035, Color(0.1, 0.1, 0.15))


func _draw_beams(s: float) -> void:
	for pts in world.beams:
		if pts.size() < 2:
			continue
		var pp := PackedVector2Array()
		for q in pts:
			pp.append(org + q * s)
		draw_polyline(pp, Color(1, 0.2, 0.2, 0.25), s * 0.2, true)
		draw_polyline(pp, Color(1, 0.45, 0.45, 0.9), s * 0.08, true)
		draw_polyline(pp, Color(1, 0.95, 0.95), 1.5, true)


func _draw_fx(s: float) -> void:
	for f in world.fx:
		var k: float = f["t"] / f["dur"]
		var cp: Vector2 = org + f["p"] * s
		match f["k"]:
			"boom":
				var cells := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
				for d in cells:
					var tp: Vector2i = Vector2i(int(floor(f["p"].x)), int(floor(f["p"].y))) + d
					var tl: int = world.tile_at(tp)
					if tl == T.WALL or tl == T.VOID:
						continue
					var rc := Rect2(_tile_o(tp.x, tp.y), Vector2(s, s))
					draw_rect(rc, Color(1.0, 0.55, 0.1, 0.65 * (1.0 - k)))
					draw_circle(rc.get_center(), s * (0.2 + 0.45 * k), Color(1.0, 0.9, 0.4, 0.8 * (1.0 - k)))
			"proj":
				var to: Vector2 = org + f["to"] * s
				var pos := cp.lerp(to, minf(1.0, k))
				if f["kind"] == "fire":
					draw_line(pos, pos - Vector2(f["dir"]) * s * 0.5, Color(1.0, 0.5, 0.1, 0.5), s * 0.2)
					draw_circle(pos, s * 0.16, Color(1.0, 0.5, 0.1))
					draw_circle(pos, s * 0.08, Color(1.0, 0.95, 0.5))
				else:
					var dv := Vector2(f["dir"])
					draw_line(pos - dv * s * 0.35, pos + dv * s * 0.15, Color(0.95, 0.95, 0.85), 3.0)
					draw_circle(pos + dv * s * 0.15, s * 0.06, Color(1, 1, 1))
			"spark":
				var col := Color(1.0, 0.6, 0.2) if f.get("kind", "") == "fire" else Color(1, 1, 0.8)
				draw_arc(cp, s * (0.15 + 0.35 * k), 0, TAU, 16, Color(col.r, col.g, col.b, 1.0 - k), 3.0)
			"ring":
				var rc2: Color = f.get("c", Color.WHITE)
				draw_arc(cp, s * (0.2 + 0.6 * k), 0, TAU, 24, Color(rc2.r, rc2.g, rc2.b, 1.0 - k), 3.0)
			"debris":
				for i in 7:
					var ang := i * 0.9 + 0.4
					var dist := s * (0.1 + 0.55 * k) * (0.6 + 0.4 * sin(i * 2.1))
					draw_rect(Rect2(cp + Vector2(cos(ang), sin(ang)) * dist - Vector2(3, 3), Vector2(6, 6)),
						Color(0.5, 0.45, 0.6, 1.0 - k))
			"dust":
				draw_circle(cp, s * (0.1 + 0.25 * k), Color(0.8, 0.8, 0.85, 0.35 * (1.0 - k)))


# ------------------------------------------------------------------ drawing: HUD / panel

func _draw_hud(vs: Vector2) -> void:
	var panel: Rect2 = L["panel"]
	draw_rect(panel, PANEL)
	if L["land"]:
		draw_line(panel.position, Vector2(panel.position.x, vs.y), Color(0.3, 0.3, 0.45), 2.0)
	else:
		draw_line(panel.position, Vector2(vs.x, panel.position.y), Color(0.3, 0.3, 0.45), 2.0)
	_txt(L["title"], "%d. %s" % [level_idx + 1, world.level_name], 20, GOLD)
	var hr: Rect2 = L["hint"]
	draw_multiline_string(font, hr.position + Vector2(0, 14), world.hint, HORIZONTAL_ALIGNMENT_LEFT, hr.size.x, 15, 7, SOFT)
	# inventory rows
	for i in 3:
		var item: String = WorldScript.ITEM_ORDER[i]
		var rc: Rect2 = L["inv"][i]
		var n := int(world.inv.get(item, 0))
		var owned := n > 0
		var sel: bool = world.selected == item and owned
		draw_rect(rc, Color(0.22, 0.2, 0.1) if sel else Color(0.13, 0.13, 0.2))
		draw_rect(rc, GOLD if sel else (Color(0.4, 0.4, 0.6) if owned else Color(0.5, 0.25, 0.25)), false, 2.0)
		var label: String = WorldScript.ITEM_NAMES[item]
		var txt_col := INK
		var count := ""
		if item == "bomb" and world.inv.has("bomb"):
			count = "x%d" % n
		if not owned:
			txt_col = WARN if item == "bomb" and world.inv.has("bomb") else SOFT
			label = label if world.inv.has(item) else "???"
		var icon_c := rc.position + Vector2(18, rc.size.y * 0.5)
		_item_icon(item, icon_c, owned)
		var fs := 15 if L["land"] else 14
		_txt(Vector2(rc.position.x + 38, rc.position.y + rc.size.y * 0.5 + fs * 0.35), label, fs, txt_col)
		if count != "":
			_txt(Vector2(rc.position.x, rc.position.y + rc.size.y * 0.5 + fs * 0.35), count, fs, txt_col if owned else WARN,
				HORIZONTAL_ALIGNMENT_RIGHT, rc.size.x - 8)
	_btn(L["use"], "USE", 24, GOLD)
	_btn(L["grab"], "HOLDING" if world.grabbing else "GRAB", 18 if not world.grabbing else 16,
		Color(0.5, 1.0, 0.6) if world.grabbing else Color(0.75, 0.8, 0.5))
	_btn(L["item"], "ITEM", 18, Color(0.5, 0.7, 1.0))
	_btn(L["reset"], "RESTART", 13, Color(0.9, 0.5, 0.4))
	_btn(L["menu"], "MENU", 13, Color(0.7, 0.7, 0.9))
	for k in ["up", "down", "left", "right"]:
		var rc2: Rect2 = L[k]
		_btn(rc2.grow(-2), "", 12, Color(0.6, 0.65, 0.9))
		var cc := rc2.get_center()
		var a := rc2.size.x * 0.2
		var dv: Vector2 = {"up": Vector2(0, -1), "down": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}[k]
		var perp := Vector2(-dv.y, dv.x)
		draw_colored_polygon(PackedVector2Array([cc + dv * a, cc - dv * a * 0.7 + perp * a, cc - dv * a * 0.7 - perp * a]), INK)
	# message line under the grid
	if world.msg_t > 0.0 and world.msg != "":
		var play: Rect2 = L["play"]
		var my := minf(org.y + world.h * ts + 34.0, play.end.y - 8.0)
		var mw := play.size.x - 24.0
		draw_rect(Rect2(play.position.x + 8, my - 22, play.size.x - 16, 30), Color(0, 0, 0, 0.55))
		_txt(Vector2(play.position.x + 12, my), world.msg, 15, INK, HORIZONTAL_ALIGNMENT_CENTER, mw)


func _item_icon(item: String, c: Vector2, owned: bool) -> void:
	var a := 1.0 if owned else 0.45
	match item:
		"bomb":
			draw_circle(c + Vector2(0, 2), 8, Color(0.75, 0.75, 0.85, a))
			draw_circle(c + Vector2(0, 2), 6, Color(0.08, 0.08, 0.1, a))
			draw_circle(c + Vector2(7, -8), 2.5, Color(1, 0.6, 0.2, a))
		"bow":
			draw_arc(c + Vector2(3, 0), 9, PI * 0.5, PI * 1.5, 10, Color(0.8, 0.55, 0.25, a), 3.0)
			draw_line(c + Vector2(3, -9), c + Vector2(3, 9), Color(0.95, 0.95, 0.85, a), 1.0)
			draw_line(c + Vector2(-8, 0), c + Vector2(10, 0), Color(0.9, 0.9, 0.9, a), 1.5)
		"fire":
			draw_line(c + Vector2(-8, 8), c + Vector2(4, -4), Color(0.7, 0.5, 0.25, a), 3.0)
			draw_circle(c + Vector2(7, -7), 5, Color(1.0, 0.5, 0.1, a))
			draw_circle(c + Vector2(7, -7), 2.5, Color(1.0, 0.9, 0.4, a))
