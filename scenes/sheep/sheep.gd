extends CharacterBody2D

class_name Sheep

@export var speed = 200
@export var min_distance = 120
@export var sheep_type := SheepType.NORMAL

@onready var anim_player := $AnimationPlayer
@onready var text_label := $Text

var follow_target: Node2D = null

enum SheepState {
	IDLE,
	RUN,
}

enum SheepType {
	NORMAL,
	GOLDEN,
	DIAMOND
}

var current_state: SheepState

# Called when the node enters the scene tree for the first time.
func _ready():
	_set_state(SheepState.IDLE)

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	_update_debug_info()

	if current_state == SheepState.IDLE:
		return
		
	var direction = global_position.direction_to(follow_target.global_position)
	var distance = global_position.distance_to(follow_target.global_position)
		
	if distance > min_distance:
		var velocity = direction * Globals.panda_speed * delta
		global_position += velocity
			
		# Поворачиваем спрайт в нужную сторону
		if direction.x < 0:
			$Rig.scale.x = -1
		elif direction.x > 0:
			$Rig.scale.x = 1

func set_follow_target(target: Node2D):
	follow_target = target
	Logger.debug("Sheep follow target set to " + target.name)
	_set_state(SheepState.RUN)

func _on_panda_hit(body: Node2D):
	if !follow_target and body.is_in_group("panda"):
		GameManager.append_sheep(self)

func set_text(new_text: String):
	text_label.text = new_text

func remove():
	# $InsideBarnSound.play()
	# await $InsideBarnSound.finished
	queue_free()

func _update_debug_info():
	if !Globals.debug_mode:
		return

	var info_text = "Name: " + name + "\n"
	var target_name = "none"

	if follow_target != null:
		target_name = follow_target.name

	info_text += "Target: " + target_name
	
	$InfoPanel.set_text(info_text)

func _set_state(new_state: SheepState):
	var old_state = current_state

	if old_state == new_state:
		return

	if new_state == SheepState.IDLE:
		anim_player.play("idle")
		text_label.visible = true

	if new_state == SheepState.RUN:
		anim_player.play("run")
		text_label.visible = false


	current_state = new_state

func update_sheep_type(type: SheepType):
	sheep_type = type
	var body := $Rig/Body
	
	match sheep_type:
		SheepType.NORMAL:
			body.modulate = Color.WHITE
		SheepType.GOLDEN:
			body.modulate = Color.GOLD
		SheepType.DIAMOND:
			body.modulate = Color.AQUAMARINE
		_:
			pass

func is_normal_sheep() -> bool:
	return sheep_type == SheepType.NORMAL

func is_golden_sheep() -> bool:
	return sheep_type == SheepType.GOLDEN
