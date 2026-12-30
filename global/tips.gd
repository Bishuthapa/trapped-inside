class_name Tips
extends RefCounted

# Short gameplay tips for loading screens and the game-over screen.

const ALL: Array[String] = [
	"Dash into an attack, not away from it: a Perfect Dodge makes your next hit 1.5x stronger.",
	"Your third combo hit is heavy. It breaks a Shield Knight's guard.",
	"Shield Knights turn slowly. Circle around or dash past them.",
	"Goblin Shamans heal their friends. Kill them first.",
	"Goblin fireballs fly straight. One step to the side is enough.",
	"Bones are kept when you die. Spend them at the Camp.",
	"Two doors, two rooms. Read the sign before you walk through.",
	"Spikes hurt enemies too. Lead them over the grates.",
	"Low on health? Look for a Rest door: its well restores most of it.",
	"Elite rooms are harder, but their upgrade is always rare or better.",
	"Champions always drop a heart, and their reward is a rare upgrade.",
	"A new floor heals you fully. Between rooms you only recover a little.",
	"Hold your ground near pillars: they block goblin fireballs.",
	"Thunder Dash damages everything your dash passes through.",
	"You can dash out of a swing once it has hit.",
	"Rerolls are free. If no card fits your build, roll again.",
]


static func random() -> String:
	return ALL.pick_random()
