extends Node2D

@onready var anim_player := $AnimationPlayer
@onready var door_collision_shape := $DoorCollisionShape2D
@onready var sheep_target := $SheepTarget

var is_door_opened := false

# Called when the node enters the scene tree for the first time.
func _ready():
	pass # Replace with function body.

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta):
	var has_sheeps := GameManager.sheep_tail.size() > 0

	if has_sheeps and not is_door_opened:
		open_doors()
	elif not has_sheeps and is_door_opened:
		close_doors()

func open_doors():
	anim_player.play("open_doors")
	is_door_opened = true
	door_collision_shape.disabled = true

func close_doors():
	anim_player.play("close_doors")
	is_door_opened = false
	door_collision_shape.disabled = false

func handle_entity_entered(entity: Node2D):
	if entity.is_in_group("sheep"):
		GameManager.handle_sheep_inside_barn(entity as Sheep)

	if entity.is_in_group("panda"):
		GameManager.handle_panda_inside_barn(sheep_target)
