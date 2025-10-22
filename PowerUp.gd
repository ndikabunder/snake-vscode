extends Node2D

signal collected

const POWERUP_COLORS = {
	0: Color(1, 1, 0), 1: Color(0, 0.7, 1), 2: Color(1, 0.5, 0), 3: Color(1, 0, 1)  # SPEED - Yellow  # SHIELD - Blue  # SHRINK - Orange  # SCORE_BOOST - Magenta
}

var type: int
var active = true


func _ready():
	add_to_group("power_up")
	$AnimationPlayer.play("float")


func initialize(power_up_type: int):
	type = power_up_type
	$ColorRect.color = POWERUP_COLORS[type]
	match type:
		0:  # SPEED
			$Label.text = "S"
		1:  # SHIELD
			$Label.text = "P"
		2:  # SHRINK
			$Label.text = "H"
		3:  # SCORE_BOOST
			$Label.text = "2x"


func collect():
	if not active:
		return
	active = false
	emit_signal("collected", type)
	$AnimationPlayer.play("collect")
	await $AnimationPlayer.animation_finished
	queue_free()
