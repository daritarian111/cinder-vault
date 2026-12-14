extends RefCounted
## Level data. Map legend:
##  #  wall            (space) void       .  floor        @  player start      >  exit stairs
##  x  cracked wall (bombs)    B  push block   C  crate (burns)   b  bush (burns)
##  O  powder barrel (pushable, explodes, chains)
##  t  torch (needs fire)      Y  crystal switch (arrows / blasts toggle it)
##  P  pressure plate (player, block or barrel)       D  gate (open while channel on)   d  inverted gate
##  L  laser emitter (link "r1" = faces right, powered by channel 1)
##  M  fixed mirror "/"  N  fixed mirror "\"   R  laser receiver
##  S  mirror block "/"  Z  mirror block "\"   (push, pull and turn with USE)
##  m  bomb sack (+2)          w  bow                  f  fire rod
## "links" = [x, y, value]: channel digit for plates/gates/torches/crystals/receivers,
## or r/l/u/d for the direction an emitter fires. A gate listening to several channels
## ("12") needs all of them on. Torches sharing a channel must ALL be lit.
## "solution" is replayed by test_runner.gd: U D L R move, X use, G grab, C cycle item, W wait 1s.
## Lasers are deadly. Blocks, crates, barrels and torches stop a beam.

const LEVELS := [
	{
		"name": "Heavy Lifting",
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
		"name": "Tug of War",
		"hint": "The block is stuck against the wall. Face it, press GRAB (G), then step backwards to pull it free.",
		"map": [
			"#########",
			"#...#...#",
			"#B.@D..>#",
			"#...#...#",
			"#.P.#...#",
			"#########",
		],
		"links": [[4, 2, "1"], [2, 4, "1"]],
		"items": {},
		"solution": "LGRULDDRURRRR",
	},
	{
		"name": "Short Fuse",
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
		"name": "Kindling",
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
		"name": "Powder Keg",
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
		"name": "Cover Fire",
		"hint": "Lasers are deadly! Blocks stop a beam. Push a block into it, then cross where it goes dark.",
		"map": [
			"###########",
			"#....L....#",
			"#.........#",
			"#@.B.....>#",
			"#.........#",
			"#....#....#",
			"###########",
		],
		"links": [[5, 1, "d"]],
		"items": {},
		"solution": "RRRDRRURRR",
	},
	{
		"name": "Hall of Mirrors",
		"hint": "Turn mirrors from a safe side (the beam kills). Bounce it into the receiver.",
		"map": [
			"###############",
			"#L....M.....###",
			"#...........D>#",
			"#.......@...###",
			"#.....M....R###",
			"###############",
		],
		"links": [[1, 1, "r"], [11, 4, "1"], [12, 2, "1"]],
		"items": {},
		"solution": "LDLXUUULXDRRRRRR",
	},
	{
		"name": "Prism",
		"hint": "Mirror blocks can be pushed, pulled and turned. Steer the beam into the torch. Push from the side the beam leaves from!",
		"map": [
			"##############",
			"#.@........###",
			"#....Z.....###",
			"#L.........###",
			"#..........###",
			"#.t....S...D>#",
			"#..........###",
			"##############",
		],
		"links": [[1, 3, "r"], [2, 5, "1"], [11, 5, "1"]],
		"items": {},
		"solution": "RRRDRDDRRDLLRRRRRR",
	},
	{
		"name": "Laser Demolition",
		"hint": "A beam sets barrels alight. Aim the laser at the powder keg, then stand clear.",
		"map": [
			"###########",
			"#...@...###",
			"#....Z..###",
			"#L......###",
			"#.......###",
			"#....OOOx>#",
			"#.......###",
			"###########",
		],
		"links": [[1, 3, "r"]],
		"items": {},
		"solution": "RDWWWRDDDRRR",
	},
	{
		"name": "The Contraption",
		"hint": "One spark, three reactions: fire, blast, crystal. Then steer the laser.",
		"map": [
			"###############",
			"#......#......#",
			"#......#R..M..#",
			"#....Y.#......#",
			"#@.CCO.D......#",
			"#......#......#",
			"#......#L..N..#",
			"#############D#",
			"#############>#",
			"###############",
		],
		"links": [[8, 2, "2"], [5, 3, "1"], [7, 4, "1"], [8, 6, "r"], [13, 7, "2"]],
		"items": {"fire": 1},
		"solution": "XWWWRRRRRRRRRRRUULXDDDDLXRDD",
	},
	{
		"name": "The Serpent",
		"hint": "Build the beam's path: put a mirror block on each bend. Then wake the emitter with an arrow.",
		"map": [
			"############",
			"#L.S...#####",
			"##@...S#####",
			"###DY..#####",
			"###>##...S.#",
			"##########.#",
			"##########.#",
			"##########R#",
			"############",
		],
		"links": [[1, 1, "r1"], [4, 3, "1"], [3, 3, "2"], [10, 7, "2"]],
		"items": {"bow": 1},
		"solution": "RRRDRDRRRXLLLULUURDDXLULLLURRRXLDXWLDD",
	},
]
