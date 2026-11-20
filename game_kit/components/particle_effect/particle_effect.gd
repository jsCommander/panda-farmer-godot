class_name ParticleEffect extends GPUParticles2D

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

func configure(particle_texture: Texture2D, duration: float = 0.0, count: int = 0,
		parameters: Dictionary[StringName, Variant] = {}) -> void:
	if particle_texture != null:
		texture = particle_texture
	if duration > 0.0:
		lifetime = duration
	if count > 0:
		amount = count
	if not process_material is ShaderMaterial:
		return
	var motion: ShaderMaterial = process_material.duplicate() as ShaderMaterial
	process_material = motion
	motion.set_shader_parameter("texture_size", texture.get_size() if texture != null else Vector2.ONE)
	motion.set_shader_parameter("particle_count", amount)
	for parameter: StringName in parameters:
		motion.set_shader_parameter(parameter, parameters[parameter])
