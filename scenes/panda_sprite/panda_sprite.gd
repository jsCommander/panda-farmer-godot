extends Node2D

class_name PandaSprite

const logger_name = "PandaSprite"

enum PandaAnimation {
	IDLE,
	RUN,
}

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var hand_item_sprite: Sprite2D = %HandItemSprite
@onready var head_item_sprite: Sprite2D = %HeadItemSprite
@onready var r_ear_sprite: Sprite2D = %R_ear
@onready var l_ear_sprite: Sprite2D = %L_ear

var hand_item: Item = null
var head_item: Item = null
var leg_item: Item = null

func set_animation(new_animation: PandaAnimation):
	Logger.debug(logger_name, "set animation: %s" % Utils.get_enum_key_name(PandaAnimation, new_animation))

	match new_animation:
		PandaAnimation.IDLE:
			animation_player.play("idle")
		PandaAnimation.RUN:
			animation_player.play("run")

func reset_items() -> void:
	hand_item = null
	_reset_sprite(hand_item_sprite)
	head_item = null
	r_ear_sprite.visible = true
	l_ear_sprite.visible = true
	_reset_sprite(head_item_sprite)
	leg_item = null

func set_item(item: Item, _hidden: bool = false) -> void:
	match item.type:
		Item.Type.HAND:
			hand_item = item
			_update_sprite(hand_item_sprite, item, _hidden)

		Item.Type.HEAD:
			head_item = item
			_update_ears(item)
			_update_sprite(head_item_sprite, item, _hidden)

		Item.Type.LEG:
			leg_item = item

	Logger.debug(logger_name, "set item: %s" % item.id)

func _update_sprite(sprite: Sprite2D, item: Item, _hidden: bool) -> void:
	sprite.texture = item.texture
	sprite.offset = item.offset
	sprite.modulate = Color.BLACK if _hidden else item.modulate

func _reset_sprite(sprite: Sprite2D) -> void:
	sprite.texture = null
	sprite.offset = Vector2.ZERO
	sprite.modulate = Color.WHITE

func _update_ears(item: Item) -> void:
	r_ear_sprite.visible = !item.hide_ears
	l_ear_sprite.visible = !item.hide_ears
