extends RefCounted
## Level data. Map legend:
##  #  wall            (space) void       .  floor        @  player start      >  exit stairs
##  x  cracked wall (bombs)    B  push block   C  crate (burns)   b  bush (burns)
##  O  powder barrel (pushable, explodes, chains)
##  t  torch (needs fire)      Y  crystal switch (arrows / blasts toggle it)
##  P  pressure plate (player, block or barrel)       D  gate (open while channel on)   d  inverted gate
##  L  laser emitter           M  mirror "/"           N  mirror "\"        R  laser receiver
##  m  bomb sack (+2)          w  bow                  f  fire rod
## "links" = [x, y, value]: channel digit for plates/gates/torches/crystals/receivers,
## or r/l/u/d for the direction an emitter fires. A gate listening to several channels
## ("12") needs all of them on. Torches sharing a channel must ALL be lit.
## "solution" is replayed by test_runner.gd: U D L R move, X use, C cycle item, W wait 1s.

const LEVELS := [
	{
		"name": "1. Heavy Lifting",
		"hint": "Push the stone block onto the floor switch to open the gate.",
		"map": [
			"#########",
			"#@..#...#",
			"#.B.D..>#",
			"#...#...#",
			"#.P.#...#",
			"#########",
		],
		"links": [[4, 2, "1"], [2, 4, "1"]],
		"items": {},
		"solution": "RDDRURRRR",
	},
	{
		"name": "2. Short Fuse",
		"hint": "Grab the bomb sack, drop a bomb by the cracked wall, then RUN. Blasts hit a plus shape.",
		"map": [
			"###########",
			"#@.m......#",
			"#.........#",
			"######x####",
			"#........>#",
			"###########",
		],
		"links": [],
		"items": {},
		"solution": "RRDRRRXLLWWRRDDRRR",
	},
	{
		"name": "3. Kindling",
		"hint": "Fire spreads from crate to bush to torch. Light every torch to open the gate.",
		"map": [
			"#############",
			"#..t..#.....#",
			"#.....#.....#",
			"#@...bD....>#",
			"#....b#.....#",
			"#....t#.....#",
			"#############",
		],
		"links": [[3, 1, "1"], [5, 5, "1"], [6, 3, "1"]],
		"items": {"fire": 1},
		"solution": "XWWRRUXDRRRRRRRR",
	},
	{
		"name": "4. Hall of Mirrors",
		"hint": "Face a mirror and press USE to turn it. Bounce the beam into the receiver.",
		"map": [
			"#############",
			"#L....M.....#",
			"#...........#",
			"#...........#",
			"#@....M....R#",
			"###D#########",
			"###>#########",
			"#############",
		],
		"links": [[1, 1, "r"], [11, 4, "1"], [3, 5, "1"]],
		"items": {},
		"solution": "RRRRXUUURXDDDLLDD",
	},
	{
		"name": "5. Powder Keg",
		"hint": "Barrels explode and set off their neighbours. Bridge the gap, then light the fuse from afar.",
		"map": [
			"#############",
			"#.......#...#",
			"#@..OO.Ox..>#",
			"#.......#...#",
			"#.....O.#...#",
			"#.......#...#",
			"#############",
		],
		"links": [],
		"items": {"bow": 1},
		"solution": "DDDRRRRRUULLLLLURXWWWRRRRRRRRR",
	},
	{
		"name": "6. The Contraption",
		"hint": "One spark, three reactions: fire, blast, crystal. Then steer the laser.",
		"map": [
			"###############",
			"#......#......#",
			"#......#R....M#",
			"#....Y.#......#",
			"#@.CCO.D......#",
			"#......#......#",
			"#......#L....N#",
			"##########D####",
			"##########>####",
			"###############",
		],
		"links": [[8, 2, "2"], [5, 3, "1"], [7, 4, "1"], [8, 6, "r"], [10, 7, "2"]],
		"items": {"fire": 1},
		"solution": "XWWWRRRRRRRRRRRDDRXUUUURXLLDDDDDD",
	},
]
