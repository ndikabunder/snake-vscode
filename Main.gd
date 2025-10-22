extends Node2D

enum PowerUpType { SPEED, SHIELD, SHRINK, SCORE_BOOST }

const GRID_SIZE = 20
const GRID_WIDTH = 28
const GRID_HEIGHT = 28
const NORMAL_SPEED = 0.1
const FAST_SPEED = 0.05
const FOOD_TO_LEVEL_UP = 5

var snake_segments = []
var direction = Vector2.RIGHT
var food_pos = Vector2.ZERO
var score = 0
var can_move = true
var power_up_active = false
var shield_active = false
var score_multiplier = 1
var combo_count = 0
var high_score = 0
var current_level = 1
var food_eaten_count = 0
var ai_snakes = []

# Power-up timers
var speed_timer = 0.0
var shield_timer = 0.0
var score_boost_timer = 0.0


func _ready():
	randomize()
	init_game()
	spawn_food()
	# Collisions handled explicitly in code (no signal connection needed)


func init_game():
	current_level = 1
	food_eaten_count = 0
	init_snake()
	init_ai_snakes()
	update_level_display()


func init_ai_snakes():
	# Clear existing AI snakes and their nodes
	for ai_snake in ai_snakes:
		if is_instance_valid(ai_snake):
			ai_snake.queue_free()
	ai_snakes.clear()

	# Make sure any orphaned AI snakes are removed
	for child in $GameArea.get_children():
		if child.name.begins_with("AISnake"):
			child.queue_free()

	# Wait a frame to ensure cleanup is complete
	await get_tree().process_frame

	# Create new AI snakes based on current level
	for i in range(current_level):
		var ai_snake = preload("res://AISnake.tscn").instantiate()
		ai_snake.position = Vector2.ZERO
		# Give unique position to each AI snake
		ai_snake.initial_position = Vector2(22 - i * 2, 22 - i * 2)
		$GameArea.add_child(ai_snake)
		ai_snakes.append(ai_snake)


func init_snake():
	# Clear any existing segments
	for segment in snake_segments:
		if is_instance_valid(segment):
			segment.queue_free()
	snake_segments.clear()

	# Create initial snake (3 segments)
	for i in range(3):
		add_segment(Vector2(5 - i, 5))

	direction = Vector2.RIGHT
	can_move = true
	$UI/Score.text = "Score: " + str(score)
	update_level_display()


func update_level_display():
	$UI/Level.text = "Level: " + str(current_level)
	$UI/FoodCount.text = "Food: " + str(food_eaten_count) + "/" + str(FOOD_TO_LEVEL_UP)


func level_up():
	if current_level < 5:  # Max level is 5
		current_level += 1
		food_eaten_count = 0

		# Ensure all AI snakes are properly cleaned up
		for ai_snake in ai_snakes:
			if is_instance_valid(ai_snake):
				ai_snake.queue_free()
		ai_snakes.clear()

		# Wait a frame to ensure cleanup is complete
		await get_tree().process_frame

		# Initialize new AI snakes for the new level
		init_ai_snakes()
		update_level_display()


func add_segment(pos: Vector2):
	var segment = ColorRect.new()
	segment.size = Vector2(GRID_SIZE, GRID_SIZE)
	segment.position = pos * GRID_SIZE
	segment.color = Color.GREEN
	$GameArea/Snake.add_child(segment)
	snake_segments.append(segment)


func _input(event):
	if can_move:
		if event.is_action_pressed("ui_right") and direction != Vector2.LEFT:
			direction = Vector2.RIGHT
		elif event.is_action_pressed("ui_left") and direction != Vector2.RIGHT:
			direction = Vector2.LEFT
		elif event.is_action_pressed("ui_up") and direction != Vector2.DOWN:
			direction = Vector2.UP
		elif event.is_action_pressed("ui_down") and direction != Vector2.UP:
			direction = Vector2.DOWN


func _on_move_timer_timeout():
	if not can_move or snake_segments.is_empty():
		return

	var head_pos = snake_segments[0].position / GRID_SIZE
	var new_head_pos = head_pos + direction

	# Check for collisions with walls
	if (
		new_head_pos.x < 0
		or new_head_pos.x >= GRID_WIDTH
		or new_head_pos.y < 0
		or new_head_pos.y >= GRID_HEIGHT
	):
		if shield_active:
			# Wrap around with shield
			if new_head_pos.x < 0:
				new_head_pos.x = GRID_WIDTH - 1
			elif new_head_pos.x >= GRID_WIDTH:
				new_head_pos.x = 0
			if new_head_pos.y < 0:
				new_head_pos.y = GRID_HEIGHT - 1
			elif new_head_pos.y >= GRID_HEIGHT:
				new_head_pos.y = 0
		else:
			game_over()
			return

	# Check for collisions with self
	for i in range(len(snake_segments) - 1):
		var segment_pos = snake_segments[i].position / GRID_SIZE
		if new_head_pos == segment_pos:
			game_over()
			return

	# Check collision: player head vs AI bodies -> player dies
	for current_ai in ai_snakes:
		if current_ai and not current_ai.snake_segments.is_empty():
			for ai_segment in current_ai.snake_segments:
				if (ai_segment.position / GRID_SIZE) == new_head_pos:
					# player head hit AI body
					game_over()
					return

	# Move snake
	var tail_segment = snake_segments[-1]
	snake_segments.remove_at(len(snake_segments) - 1)
	snake_segments.insert(0, tail_segment)
	tail_segment.position = new_head_pos * GRID_SIZE

	# Get all power-ups for AI decision making
	var power_ups = []
	for node in $GameArea.get_children():
		if node.is_in_group("power_up"):
			power_ups.append(node)

	# Update each AI snake
	for current_ai in ai_snakes:
		if not is_instance_valid(current_ai):
			continue

		# Update AI movement and state
		var target = current_ai.choose_target(food_pos, power_ups)
		current_ai.move_towards_target(target)
		current_ai.move()

		# If AI has speed boost, move it an extra step
		if current_ai.speed_boosted:
			current_ai.move()

		current_ai.update_power_up_timers(get_process_delta_time())

		# Check if AI hit player's body
		if not current_ai.snake_segments.is_empty():
			var ai_head_pos_now = (current_ai.snake_segments[0].position / GRID_SIZE).round()
			for player_seg in snake_segments:
				if (player_seg.position / GRID_SIZE).round() == ai_head_pos_now:
					current_ai.die_and_respawn()
					break

		# Check if player hit AI
		if current_ai.check_collision_with_player(snake_segments):
			return

	# Check for food collision (player)
	if new_head_pos == food_pos:
		add_segment(snake_segments[-1].position / GRID_SIZE)
		score += score_multiplier
		$UI/Score.text = "Score: " + str(score)
		food_eaten_count += 1

		# Check for level up
		if food_eaten_count >= FOOD_TO_LEVEL_UP:
			level_up()

		update_level_display()
		spawn_food()

	# Check for power-up collision for player and AIs
	var power_ups_to_remove = []

	# Process power-ups
	for node in $GameArea.get_children():
		if not node.is_in_group("power_up"):
			continue

		var pu_pos = (node.position / GRID_SIZE).round()
		var consumed = false

		# Player collects
		if pu_pos == new_head_pos.round():
			activate_power_up(node.type)
			node.collect()
			consumed = true
			continue

		# AI collects
		for current_ai in ai_snakes:
			if not current_ai.snake_segments.is_empty():
				var ai_head_pos = (current_ai.snake_segments[0].position / GRID_SIZE).round()
				if not consumed and pu_pos == ai_head_pos:
					current_ai.activate_power_up(node.type)
					power_ups_to_remove.append(node)
					consumed = true
					break

	# Remove collected power-ups
	for power_up in power_ups_to_remove:
		power_up.queue_free()

	# Check for food collision (AI)
	for current_ai in ai_snakes:
		if not current_ai.snake_segments.is_empty():
			var ai_head_pos = current_ai.snake_segments[0].position / GRID_SIZE
			if ai_head_pos == food_pos:
				current_ai.grow()
				spawn_food()
				break


func spawn_food():
	var valid_pos = false
	while not valid_pos:
		food_pos = Vector2(randi() % GRID_WIDTH, randi() % GRID_HEIGHT)
		valid_pos = true
		for segment in snake_segments:
			if segment.position / GRID_SIZE == food_pos:
				valid_pos = false
				break

	$GameArea/Food.position = food_pos * GRID_SIZE
	$GameArea/Food.size = Vector2(GRID_SIZE, GRID_SIZE)

	# Chance to spawn power-up
	if randf() < 0.2:  # 20% chance
		spawn_power_up()


func spawn_power_up():
	var power_up_scene = load("res://PowerUp.tscn")
	var power_up = power_up_scene.instantiate()

	# Find valid position
	var valid_pos = false
	var pos = Vector2.ZERO
	while not valid_pos:
		pos = Vector2(randi() % GRID_WIDTH, randi() % GRID_HEIGHT)
		valid_pos = true
		if pos == food_pos:
			valid_pos = false
			continue
		for segment in snake_segments:
			if segment.position / GRID_SIZE == pos:
				valid_pos = false
				break

	power_up.position = pos * GRID_SIZE
	power_up.initialize(randi() % 4)  # 4 types of power-ups
	$GameArea.add_child(power_up)


func activate_power_up(type: int):
	match type:
		PowerUpType.SPEED:
			$MoveTimer.wait_time = FAST_SPEED
			speed_timer = 5.0
		PowerUpType.SHIELD:
			shield_active = true
			shield_timer = 10.0
		PowerUpType.SHRINK:
			# Remove last 3 segments if possible
			for i in range(min(3, snake_segments.size() - 3)):
				var segment = snake_segments.pop_back()
				segment.queue_free()
		PowerUpType.SCORE_BOOST:
			score_multiplier = 2
			score_boost_timer = 15.0


func _process(delta):
	# Update power-up timers
	if speed_timer > 0:
		speed_timer -= delta
		if speed_timer <= 0:
			$MoveTimer.wait_time = NORMAL_SPEED

	if shield_timer > 0:
		shield_timer -= delta
		if shield_timer <= 0:
			shield_active = false

	if score_boost_timer > 0:
		score_boost_timer -= delta
		if score_boost_timer <= 0:
			score_multiplier = 1

	# Update snake head color based on power-ups
	if not snake_segments.is_empty():
		var head = snake_segments[0]
		if shield_active:
			head.color = Color(0, 0.7, 1)  # Blue shield
		elif $MoveTimer.wait_time == FAST_SPEED:
			head.color = Color(1, 1, 0)  # Yellow speed
		elif score_multiplier > 1:
			head.color = Color(1, 0, 1)  # Magenta score boost
		else:
			head.color = Color.GREEN

	# Update power-up status UI
	var status_text = ""
	if shield_timer > 0:
		status_text += "Shield: %.1fs\\n" % shield_timer
	if speed_timer > 0:
		status_text += "Speed: %.1fs\\n" % speed_timer
	if score_boost_timer > 0:
		status_text += "2x Score: %.1fs\\n" % score_boost_timer
	$UI/PowerUpStatus.text = status_text


func game_over():
	can_move = false
	get_tree().paused = true
	await get_tree().create_timer(0.5, true).timeout
	var game_over_scene = load("res://GameOver.tscn").instantiate()
	game_over_scene.set_score(score)
	# Add to canvas layer to ensure it's visible
	var canvas_layer = CanvasLayer.new()
	add_child(canvas_layer)
	canvas_layer.add_child(game_over_scene)
	score = 0
	current_level = 1
	food_eaten_count = 0
	update_level_display()
	get_tree().paused = false


func _on_ai_snake_collision():
	game_over()
