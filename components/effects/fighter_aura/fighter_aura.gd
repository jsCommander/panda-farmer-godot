class_name FighterAura extends Node2D

# --- @onready ---

@onready var shape: Sprite2D = %Shape
@onready var left_lightning: Sprite2D = %LeftLightning
@onready var right_lightning: Sprite2D = %RightLightning

# --- State ---

var _pulse: Tween

# --- Public ---

func display(data: AuraData, frame: Vector2) -> void:
	clear()
	if data == null:
		return
	shape.texture = data.texture
	shape.self_modulate = data.color
	shape.scale = frame / data.texture.get_size()
	shape.position = Vector2(0, -frame.y * 0.5)
	for lightning: Sprite2D in [left_lightning, right_lightning]:
		lightning.texture = data.lightning_texture
		lightning.visible = data.lightning_texture != null
		if data.lightning_texture != null:
			lightning.scale = Vector2.ONE * frame.y * 0.17 / data.lightning_texture.get_height()
	left_lightning.position = Vector2(-frame.x * 0.4, -frame.y * 0.7)
	right_lightning.position = Vector2(frame.x * 0.4, -frame.y * 0.55)
	show()
	_pulse = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(self, "modulate:a", 0.72, 0.35)
	_pulse.tween_property(self, "modulate:a", 1.0, 0.35)


func clear() -> void:
	if _pulse != null:
		_pulse.kill()
		_pulse = null
	modulate = Color.WHITE
	hide()
