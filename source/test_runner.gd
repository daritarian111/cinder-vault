extends SceneTree
## Headless solver check:  godot --headless --path . --script res://test_runner.gd
## Replays each level's recorded solution through the real game logic.

const WorldScript := preload("res://world.gd")
const LevelData := preload("res://levels.gd")


func _initialize() -> void:
	var failures := 0
	for i in LevelData.LEVELS.size():
		var def: Dictionary = LevelData.LEVELS[i]
		var wd = WorldScript.new()
		wd.load_level(def)
		var ok := _run(wd, def["solution"])
		print("%s  level %2d  %s" % ["PASS" if ok else "FAIL", i + 1, def["name"]])
		if not ok:
			failures += 1
			print("      pos=%s dead=%s won=%s msg=%s" % [wd.player, wd.dead, wd.won, wd.msg])

	# Negative tests: the puzzles must not be skippable, and hazards must bite.
	failures += _expect("Heavy Lifting", "DDRRRRRRR", "won", false, "gate stays shut without the block")
	failures += _expect("Tug of War", "LDDDRRRRR", "won", false, "block cannot reach the plate without pulling")
	failures += _expect("Short Fuse", "RRDRRRXWW", "dead", true, "a bomb hurts if you stand on it")
	failures += _expect("Cover Fire", "DRRRR", "dead", true, "walking into the laser kills")
	failures += _expect("Cover Fire", "RRRDRRURRR", "dead", false, "a block in the beam makes it safe to cross")
	failures += _expect("Hall of Mirrors", "LDLXULUUX", "dead", true, "rotating a mirror from inside its beam kills")
	failures += _expect("Laser Demolition", "RDWWW", "tile_open", true, "laser burns barrels and breaks the wall")
	failures += _expect("The Serpent", "RRRDRDRRRXLLLULUURDDX", "won", false, "serpent is not solved by half the work")
	print("failures: %d" % failures)
	quit(failures)


func _find(name: String):
	for d in LevelData.LEVELS:
		if d["name"] == name:
			return d
	return null


func _expect(level: String, moves: String, what: String, want: bool, label: String) -> int:
	var wd = WorldScript.new()
	wd.load_level(_find(level))
	_run(wd, moves)
	var got := false
	match what:
		"won": got = wd.won
		"dead": got = wd.dead
		"tile_open": got = wd.tile_at(Vector2i(8, 5)) == WorldScript.T.FLOOR
	if got == want:
		print("PASS  %s: %s" % [level, label])
		return 0
	print("FAIL  %s: %s" % [level, label])
	return 1


func _sim(wd, secs: float) -> void:
	for i in int(round(secs / 0.02)):
		wd.tick(0.02)


func _run(wd, sol: String) -> bool:
	for ch in sol:
		match ch:
			"U": wd.try_move(Vector2i.UP)
			"D": wd.try_move(Vector2i.DOWN)
			"L": wd.try_move(Vector2i.LEFT)
			"R": wd.try_move(Vector2i.RIGHT)
			"X": wd.use()
			"G": wd.toggle_grab()
			"C": wd.cycle_item()
			"W":
				_sim(wd, 1.0)
				continue
		_sim(wd, 0.14)
		if wd.dead:
			return false
	_sim(wd, 0.2)
	return wd.won and not wd.dead
