extends Node2D

signal collision_with_player

const GRID_SIZE = 20
const GRID_WIDTH = 28
const GRID_HEIGHT = 28

var snake_segments = []
var direction = Vector2.RIGHT
var can_move = true
var has_shield = false
var speed_boosted = false
var score_boosted = false
var shield_timer = 0.0
var speed_timer = 0.0
var score_timer = 0.0
var segments_container: Node2D
var initial_position = Vector2(22, 22)  # Default spawn position


func _ready():
	# Create a container for all segments
	segments_container = Node2D.new()
	segments_container.name = "Segments"
	add_child(segments_container)
	init_snake()


func init_snake():
	# First, remove all existing segments and clear the array
	snake_segments.clear()

	# Remove ALL children from the segments container
	if segments_container:
		for child in segments_container.get_children():
			child.queue_free()

	# Remove any orphaned segments from the main node
	for child in get_children():
		if child != segments_container and child is ColorRect:
			child.queue_free()

	# Reset power-up states
	has_shield = false
	speed_boosted = false
	score_boosted = false
	shield_timer = 0.0
	speed_timer = 0.0
	score_timer = 0.0

	# Wait a frame to ensure all old segments are gone
	await get_tree().process_frame

	# Create initial AI snake (3 segments) at the specified position
	var spawn_positions = []
	for i in range(3):
		spawn_positions.append(initial_position + Vector2(-i, 0))

	# Create segments one by one to ensure proper placement
	for pos in spawn_positions:
		var segment = ColorRect.new()
		segment.size = Vector2(GRID_SIZE, GRID_SIZE)
		segment.position = pos * GRID_SIZE
		segment.color = get_ai_color()
		segment.name = "AISegment_" + str(Time.get_ticks_msec()) + "_" + str(snake_segments.size())
		segments_container.add_child(segment)
		snake_segments.append(segment)

	direction = Vector2.LEFT
	can_move = true


func activate_power_up(type: int):
	match type:
		0:  # SPEED
			speed_boosted = true
			speed_timer = 5.0
		1:  # SHIELD
			has_shield = true
			shield_timer = 10.0
		2:  # SHRINK
			for i in range(min(3, snake_segments.size() - 3)):
				var segment = snake_segments.pop_back()
				segment.queue_free()
		3:  # SCORE_BOOST
			score_boosted = true
			score_timer = 15.0


func add_segment(pos: Vector2):
	# Check if there's already a segment at this position
	for segment in snake_segments:
		if segment.position == pos * GRID_SIZE:
			return  # Skip if segment already exists at this position

	# Create new segment
	var segment = ColorRect.new()
	segment.size = Vector2(GRID_SIZE, GRID_SIZE)
	segment.position = pos * GRID_SIZE
	segment.color = get_ai_color()

	# Give unique name based on timestamp to ensure uniqueness
	segment.name = "AISegment_" + str(Time.get_ticks_msec()) + "_" + str(snake_segments.size())

	# Add to container and array
	segments_container.add_child(segment)
	snake_segments.append(segment)


func get_ai_color() -> Color:
	if has_shield:
		return Color(0, 0.7, 1)  # Blue for shield
	if speed_boosted:
		return Color(1, 1, 0)  # Yellow for speed
	if score_boosted:
		return Color(1, 0, 1)  # Magenta for score boost
	return Color(0.8, 0.2, 0.8)  # Default purple


func update_power_up_timers(delta: float):
	if shield_timer > 0:
		shield_timer -= delta
		if shield_timer <= 0:
			has_shield = false

	if speed_timer > 0:
		speed_timer -= delta
		if speed_timer <= 0:
			speed_boosted = false

	if score_timer > 0:
		score_timer -= delta
		if score_timer <= 0:
			score_boosted = false

	# Update color based on active power-ups
	if not snake_segments.is_empty():
		snake_segments[0].color = get_ai_color()


func choose_target(food_pos: Vector2, power_ups: Array) -> Vector2:
	if snake_segments.is_empty():
		return food_pos

	var head_pos = snake_segments[0].position / GRID_SIZE
	var nearest_power_up = null
	var nearest_power_up_dist = INF
	var should_get_power_up = false

	# Check available power-ups
	for power_up in power_ups:
		var power_up_pos = power_up.position / GRID_SIZE
		var dist = (power_up_pos - head_pos).length()

		if dist < nearest_power_up_dist:
			nearest_power_up_dist = dist
			nearest_power_up = power_up

	# Decision making logic
	if nearest_power_up != null:
		match nearest_power_up.type:
			0:  # SPEED
				should_get_power_up = not speed_boosted and nearest_power_up_dist < 10
			1:  # SHIELD
				should_get_power_up = not has_shield and nearest_power_up_dist < 8
			2:  # SHRINK
				should_get_power_up = snake_segments.size() > 8 and nearest_power_up_dist < 6
			3:  # SCORE_BOOST
				should_get_power_up = not score_boosted and nearest_power_up_dist < 12

	if should_get_power_up and nearest_power_up != null:
		return nearest_power_up.position / GRID_SIZE
	return food_pos


func move_towards_target(target_pos: Vector2):
	if not can_move or snake_segments.is_empty():
		return

	var head_pos = snake_segments[0].position / GRID_SIZE
	var to_target = target_pos - head_pos

	# Possible directions prioritized by target position
	var possible_directions = []

	# Prefer horizontal movement if target is more distant horizontally
	if abs(to_target.x) > abs(to_target.y):
		if to_target.x > 0 and direction != Vector2.LEFT:
			possible_directions.append(Vector2.RIGHT)
		if to_target.x < 0 and direction != Vector2.RIGHT:
			possible_directions.append(Vector2.LEFT)
		if to_target.y > 0 and direction != Vector2.UP:
			possible_directions.append(Vector2.DOWN)
		if to_target.y < 0 and direction != Vector2.DOWN:
			possible_directions.append(Vector2.UP)
	else:
		if to_target.y > 0 and direction != Vector2.UP:
			possible_directions.append(Vector2.DOWN)
		if to_target.y < 0 and direction != Vector2.DOWN:
			possible_directions.append(Vector2.UP)
		if to_target.x > 0 and direction != Vector2.LEFT:
			possible_directions.append(Vector2.RIGHT)
		if to_target.x < 0 and direction != Vector2.RIGHT:
			possible_directions.append(Vector2.LEFT)

	# Filter out unsafe directions
	possible_directions = possible_directions.filter(
		func(dir):
			var next_pos = head_pos + dir
			if has_shield:
				next_pos.x = wrapf(next_pos.x, 0, GRID_WIDTH)
				next_pos.y = wrapf(next_pos.y, 0, GRID_HEIGHT)
				return not would_collide(next_pos)
			return not would_collide(next_pos)
	)

	if not possible_directions.is_empty():
		direction = possible_directions[0]


func would_collide(next_pos: Vector2) -> bool:
	# Check wall collision
	if next_pos.x < 0 or next_pos.x >= GRID_WIDTH or next_pos.y < 0 or next_pos.y >= GRID_HEIGHT:
		return true

	# Check self collision
	for i in range(len(snake_segments) - 1):
		var segment_pos = snake_segments[i].position / GRID_SIZE
		if next_pos == segment_pos:
			return true

	return false


func move():
	if not can_move or snake_segments.is_empty():
		return

	var head_pos = snake_segments[0].position / GRID_SIZE
	var new_head_pos = head_pos + direction

	# Check for collisions
	if would_collide(new_head_pos):
		game_over()
		return

	# Store positions for all segments
	var old_positions = []
	for segment in snake_segments:
		old_positions.append(segment.position)

	# Move the tail to the new head position
	var tail = snake_segments[-1]
	snake_segments.pop_back()
	tail.position = new_head_pos * GRID_SIZE
	snake_segments.push_front(tail)

	# Move each remaining segment to the position in front of it
	for i in range(snake_segments.size() - 1, 0, -1):
		snake_segments[i].position = old_positions[i - 1]

	# Update head color
	snake_segments[0].color = get_ai_color()


func grow():
	if snake_segments.is_empty():
		return

	var last_segment = snake_segments[-1]
	var growth_pos = last_segment.position / GRID_SIZE

	# Check for existing segments at the growth position
	for segment in snake_segments:
		if segment.position == growth_pos * GRID_SIZE:
			# If position is occupied, try to place it next to the last segment
			var possible_positions = [
				growth_pos + Vector2.RIGHT,
				growth_pos + Vector2.LEFT,
				growth_pos + Vector2.UP,
				growth_pos + Vector2.DOWN
			]

			for pos in possible_positions:
				var position_free = true
				for existing_segment in snake_segments:
					if existing_segment.position == pos * GRID_SIZE:
						position_free = false
						break

				if position_free:
					growth_pos = pos
					break

	add_segment(growth_pos)


func game_over():
	can_move = false
	await get_tree().create_timer(1.0).timeout
	init_snake()


func die_and_respawn():
	# Temporarily disable AI
	can_move = false

	# Clear all segments
	for segment in snake_segments:
		if is_instance_valid(segment):
			segment.queue_free()
	snake_segments.clear()

	# Clear any orphaned segments in the container
	for child in segments_container.get_children():
		child.queue_free()

	# wait 2 seconds then respawn
	await get_tree().create_timer(2.0).timeout
	init_snake()


func check_collision_with_player(player_segments: Array):
	if snake_segments.is_empty():
		return false

	var head_pos = snake_segments[0].position

	for player_segment in player_segments:
		if (
			abs(head_pos.x - player_segment.position.x) < GRID_SIZE
			and abs(head_pos.y - player_segment.position.y) < GRID_SIZE
		):
			collision_with_player.emit()
			return true

	return false
