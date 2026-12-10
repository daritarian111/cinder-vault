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
		print("%s  level %d  %s" % ["PASS" if ok else "FAIL", i + 1, def["name"]])
		if not ok:
			failures += 1
			print("      pos=%s dead=%s won=%s msg=%s" % [wd.player, wd.dead, wd.won, wd.msg])

	# Negative tests: the puzzles must not be skippable or free.
	var l1 = WorldScript.new()
	l1.load_level(LevelData.LEVELS[0])
	_run(l1, "DDRRRRRRR")  # walk at the closed gate without the block on the plate
	if l1.won:
		print("FAIL  level 1 can be skipped")
		failures += 1
	else:
		print("PASS  level 1 gate stays shut without the block")

	var l2 = WorldScript.new()
	l2.load_level(LevelData.LEVELS[1])
	_run(l2, "RRDRRRXWW")  # drop a bomb and stand on it
	if l2.dead:
		print("PASS  level 2 bomb hurts if you stay put")
	else:
		print("FAIL  level 2 bomb should kill a player standing on it")
		failures += 1

	var l5 = WorldScript.new()
	l5.load_level(LevelData.LEVELS[4])
	_run(l5, "RXWWW")  # shoot the chain without bridging the gap
	if l5.tile_at(Vector2i(8, 2)) == WorldScript.T.CRACKED:
		print("PASS  level 5 chain needs the bridge barrel")
	else:
		print("FAIL  level 5 wall broke without bridging the gap")
		failures += 1

	print("failures: %d" % failures)
	quit(failures)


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
			"C": wd.cycle_item()
			"W":
				_sim(wd, 1.0)
				continue
		_sim(wd, 0.14)
		if wd.dead:
			return false
	_sim(wd, 0.2)
	return wd.won and not wd.dead
