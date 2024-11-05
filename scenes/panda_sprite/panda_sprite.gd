extends Node2D

class_name PandaSprite

enum PandaAnimation {
	IDLE,
	RUN,
}

@onready var animation_player := $AnimationPlayer
@onready var hand_item_sprite := %HandItemSprite

var game_manager: GameManager

var hand_item: Item = null

func _ready():
	game_manager = ServiceLocator.get_service(ServiceLocator.Type.GAME_MANAGER)
	game_manager.game_data.item_bought.connect(_update_items_modulate)

func set_animation(new_animation: PandaAnimation):
	Logger.log("PandaSprite", "set animation: %s" % Utils.get_enum_key_name(PandaAnimation, new_animation))

	match new_animation:
		PandaAnimation.IDLE:
			animation_player.play("idle")
		PandaAnimation.RUN:
			animation_player.play("run")

func set_item(item: Item) -> void:
	hand_item = item
	hand_item_sprite.texture = item.texture
	_update_items_modulate(item)
	Logger.log("PandaSprite", "set item: %s" % item.id)

func _update_items_modulate(_item: Item) -> void:
	if hand_item:
		hand_item_sprite.modulate = Color(1, 1, 1, 1) if game_manager.is_item_bought(hand_item) else Color.BLACK
