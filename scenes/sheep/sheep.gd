extends CharacterBody2D

class_name Sheep

@export var sheep_type := SheepType.NORMAL

@onready var anim_player := $AnimationPlayer
@onready var text_label := $PanelContainer/Text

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

func _ready():
	_set_state(SheepState.IDLE)

func set_follow_target(target: Node2D):
	follow_target = target
	Logger.debug("Sheep follow target set to " + target.name)
	_set_state(SheepState.RUN)

func _on_panda_hit(body: Node2D):
	if !follow_target and body.is_in_group("panda"):
		GameManager.handle_sheep_hit(self)

func set_text(new_text: String):
	text_label.text = new_text

func remove():
	queue_free()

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
