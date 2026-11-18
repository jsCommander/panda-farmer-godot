class_name HitFlash extends Node2D

# --- Exports ---

@export_range(0.05, 0.3) var duration: float = 0.14

# --- @onready ---

@onready var flash_material: ShaderMaterial = material as ShaderMaterial

# --- State ---

var _pulse: Tween

# --- Public ---

func prepare(rig: Node2D) -> void:
	_inherit_material(rig)


func play() -> void:
	reset()
	flash_material.set_shader_parameter("amount", 1.0)
	_pulse = create_tween().set_ignore_time_scale(true)
	_pulse.tween_property(flash_material, "shader_parameter/amount", 0.0, duration * 0.35)
	_pulse.tween_property(flash_material, "shader_parameter/amount", 1.0, duration * 0.15)
	_pulse.tween_property(flash_material, "shader_parameter/amount", 0.0, duration * 0.5)


func reset() -> void:
	if _pulse != null:
		_pulse.kill()
	flash_material.set_shader_parameter("amount", 0.0)

# --- Private ---

func _inherit_material(node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).use_parent_material = true
	for child: Node in node.get_children():
		_inherit_material(child)
