class_name ParticleEffect extends GPUParticles2D

# --- Exports ---

## Orient the emitter, not its material. World-space particles keep world gravity.
@export var directed: bool = false

# --- Lifecycle ---

func _ready() -> void:
	finished.connect(_on_finished)
	restart()
	emitting = true
	# Invisible emitters and renderless launches may never receive GPU completion.
	# Bound the whole emission cycle, including its tail; this does not simulate particles.
	var cycle: float = lifetime * (2.0 - explosiveness) + maxf(lifetime * 0.2, 2.0 / 30.0)
	create_tween().tween_interval(cycle / maxf(speed_scale, 0.001)).finished.connect(_on_finished)


func _exit_tree() -> void:
	emitting = false
	process_material = null

# --- Handlers ---

func _on_finished() -> void:
	queue_free()

# --- Public ---

func place(origin: Vector2, target: Vector2 = Vector2.ZERO) -> void:
	var motion: ShaderMaterial = process_material as ShaderMaterial
	if motion != null:
		# Scene-local trajectory materials expose only this launch geometry contract.
		motion.set_shader_parameter(&"origin", origin)
		motion.set_shader_parameter(&"target", target)
		return
	var direction: Vector2 = transform.basis_xform(target - origin)
	transform.origin = transform * origin
	if directed and not direction.is_zero_approx():
		rotation = direction.angle()
