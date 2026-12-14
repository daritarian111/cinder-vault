extends SceneTree
## Runs the real scene headless so every draw path executes:
##   godot --headless --path . --script res://smoke_test.gd 2>&1 | grep -E "ERROR|SMOKE"

const LevelData := preload("res://levels.gd")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await _frames(3)
	main.state = 0  # title
	await _frames(5)
	main.state = 1  # level select
	await _frames(5)
	# Play each level by replaying its solution through the live scene (draws every frame).
	for i in LevelData.LEVELS.size():
		main._start_level(i)
		await _frames(2)
		for ch in LevelData.LEVELS[i]["solution"]:
			match ch:
				"U": main.world.try_move(Vector2i.UP)
				"D": main.world.try_move(Vector2i.DOWN)
				"L": main.world.try_move(Vector2i.LEFT)
				"R": main.world.try_move(Vector2i.RIGHT)
				"X": main.world.use()
				"G": main.world.toggle_grab()
				"C": main.world.cycle_item()
			var secs := 1.0 if ch == "W" else 0.14
			for k in int(round(secs / 0.02)):
				main.world.tick(0.02)
			await _frames(2)
		print("SMOKE level %d won=%s dead=%s state=%d" % [i + 1, main.world.won, main.world.dead, main.state])
	main.state = 3  # end screen
	await _frames(5)
	# portrait layout too
	root.content_scale_size = Vector2i(540, 960)
	main._start_level(5)
	await _frames(5)
	print("SMOKE done")
	quit(0)
