extends Node

# --- Constants ---

const POOL_SCENE: PackedScene = preload("res://game_kit/components/effect_pool/effect_pool.tscn")
const CUSTOM_SCENE: PackedScene = preload("res://tests/game/support/fixture_pooled_effect.tscn")
const DAMAGE_SCENE: PackedScene = preload("res://components/ui/effects/ui_damage_text.tscn")
const STATUS_SCENE: PackedScene = preload("res://components/ui/effects/ui_status_text.tscn")
const SHIELD_SCENE: PackedScene = preload("res://components/effects/sprite_effect.tscn")
const RADIAL_SCENE: PackedScene = preload("res://components/effects/particles/radial_particles.tscn")
const FLIGHT_SCENE: PackedScene = preload("res://components/effects/particles/projectile_particles.tscn")

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- State ---

var _level: Node2D
var _pool: EffectPool

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.reset_case("first_show_before_prewarm_reuses_the_same_scene_storage")
	await _check_first_show()
	await story.reset_case("prewarm_grow_and_reuse_custom_scenes")
	await _check_custom_scene()
	await story.reset_case("one_pool_keeps_damage_status_and_shield_instances_separate")
	await _check_mixed_scenes()
	await story.reset_case("damage_data_selects_icon_color_and_resets_between_uses")
	await _check_damage_data()
	await story.reset_case("particles_reuse_textures_trajectories_and_cancelled_instances")
	await _check_particle_reuse()
	await story.finish()


func _make_pool(counts: Dictionary[PackedScene, int]) -> void:
	_level = Node2D.new()
	_level.add_to_group("level")
	add_child(_level)
	_pool = POOL_SCENE.instantiate() as EffectPool
	_pool.prewarm_counts = counts
	_level.add_child(_pool)
	await story.frames()


func _check_first_show() -> void:
	_level = Node2D.new()
	_level.add_to_group("level")
	add_child(_level)
	_pool = POOL_SCENE.instantiate() as EffectPool
	_pool.prewarm_counts = {CUSTOM_SCENE: 2}
	_level.add_child(_pool)
	var data: FixturePooledEffect.Data = FixturePooledEffect.Data.new()
	data.score = 17
	_pool.show(Vector2(300, 400), CUSTOM_SCENE, data)
	var first: FixturePooledEffect = _active_custom()
	if not story.check(first != null and first.received == data
		and _pool.active_count == 1 and _custom_instances().size() == 1,
		"A request in the same frame as pool setup plays before deferred prewarming"):
		_level.queue_free()
		await story.frames()
		return
	first.lifetime.paused = true
	await story.frames()
	story.check(_pool.active_count == 1 and _pool.available_count == 1
		and _custom_instances().size() == 2 and first.received == data and first.visible,
		"Deferred prewarming counts the already playing instance instead of duplicating it")
	first.lifetime.paused = false
	var instances: Array[FixturePooledEffect] = _custom_instances()
	_pool.queue_free()
	await story.frames()
	for instance: FixturePooledEffect in instances:
		story.check(not is_instance_valid(instance),
			"Deleting a pool frees both its active and inactive level-owned instances")
	_level.queue_free()
	await story.frames()


func _check_custom_scene() -> void:
	await _make_pool({CUSTOM_SCENE: 2})
	var instances: Array[FixturePooledEffect] = _custom_instances()
	story.check(instances.size() == 2 and _pool.active_count == 0 and _pool.available_count == 2,
		"The pool creates exactly the configured number of inactive scene instances")
	for instance: FixturePooledEffect in instances:
		story.check(not instance.visible and instance.process_mode == Node.PROCESS_MODE_DISABLED
			and instance.play_count == 0, "Prewarming neither starts nor processes a presentation")
	_level.position = Vector2(70, 40)
	var first_data: FixturePooledEffect.Data = FixturePooledEffect.Data.new()
	first_data.score = 42
	_pool.show(Vector2(500, 400), CUSTOM_SCENE, first_data)
	var first: FixturePooledEffect = _active_custom()
	story.check(first != null and first.received == first_data and first.received.score == 42
		and first.global_position.is_equal_approx(Vector2(500, 400)),
		"A custom scene receives its extra typed field unchanged and a world-space position")
	story.check(_pool.active_count == 1 and _pool.available_count == 1
		and first.get_parent() == _level,
		"Playback acquires a prewarmed level-owned instance without inspecting its scene tree")
	_pool.show(Vector2(600, 400), CUSTOM_SCENE, FixturePooledEffect.Data.new())
	_pool.show(Vector2(700, 400), CUSTOM_SCENE, FixturePooledEffect.Data.new())
	instances = _custom_instances()
	story.check(instances.size() == 3 and _pool.active_count == 3 and _pool.available_count == 0,
		"An exhausted pool grows without replacing either active presentation")
	await story.until(func() -> bool: return _pool.active_count == 0,
		"Timer-owned scenes finish and return without any Tween contract in the kit")
	for instance: FixturePooledEffect in instances:
		story.check(instance.finish_count == 1 and instance.cancel_count == 2 and instance.received == null
			and not instance.visible and instance.process_mode == Node.PROCESS_MODE_DISABLED,
			"Each completion resets exactly once and clears temporary data before reuse")
	story.check(first_data.score == 42, "Reset never mutates the caller's data")
	_pool.show(Vector2(800, 400), CUSTOM_SCENE, first_data)
	var reused: FixturePooledEffect = _active_custom()
	story.check(instances.has(reused) and reused.play_count == 2 and _custom_instances().size() == 3,
		"A new show replays an existing scene without needing another _ready()")
	var finishes_before_clear: int = reused.finish_count
	_pool.clear_all()
	story.check(_pool.active_count == 0 and _pool.available_count == 3
		and reused.finish_count == finishes_before_clear and reused.lifetime.is_stopped(),
		"clear_all cancels playback without fabricating a completion signal")
	_pool.show(Vector2(850, 400), CUSTOM_SCENE, FixturePooledEffect.Data.new())
	story.check(_active_custom() == reused, "An immediately cleared instance is ready for a new use")
	await story.until(func() -> bool: return _pool.active_count == 0, "The replay completes normally")
	story.check(reused.finish_count == finishes_before_clear + 1,
		"The cancelled use cannot later finish or return the reused instance twice")
	_pool.queue_free()
	await story.frames()
	for instance: FixturePooledEffect in instances:
		story.check(not is_instance_valid(instance), "Removing the pool also releases its level-owned instances")
	_level.queue_free()
	await story.frames()
	await _make_pool({CUSTOM_SCENE: 0})
	story.check(_pool.available_count == 0 and _custom_instances().is_empty(),
		"A scene configured with zero prewarm does not create unused instances")
	_pool.show(Vector2.ZERO, CUSTOM_SCENE, FixturePooledEffect.Data.new())
	story.check(_pool.active_count == 1 and _custom_instances().size() == 1,
		"A zero-prewarmed scene grows on its first request")
	_level.queue_free()
	await story.frames()
	await _make_pool({})
	story.check(_pool.available_count == 0 and _custom_instances().is_empty(),
		"An empty prewarm does not create unused nodes")
	_pool.show(Vector2.ZERO, CUSTOM_SCENE, FixturePooledEffect.Data.new())
	story.check(_pool.active_count == 1 and _custom_instances().size() == 1,
		"An unconfigured scene is created lazily on its first request")
	_level.queue_free()
	await story.frames()


func _check_mixed_scenes() -> void:
	await _make_pool({DAMAGE_SCENE: 1, STATUS_SCENE: 1, SHIELD_SCENE: 1})
	var damage: DamageText = _instance(DAMAGE_SCENE) as DamageText
	var status: StatusText = _instance(STATUS_SCENE) as StatusText
	var shield: SpriteEffect = _instance(SHIELD_SCENE) as SpriteEffect
	var damage_data: DamageTextData = DamageTextData.new()
	damage_data.number = 12
	var status_data: StatusTextData = StatusTextData.new()
	status_data.text = "+2"
	status_data.icon = preload("res://assets/battle/icons/skills/heal.png")
	status_data.color = Color.GREEN
	var shield_data: SpriteEffectData = SpriteEffectData.new()
	shield_data.texture = preload("res://assets/battle/icons/skills/shield.png")
	shield_data.color = Color(Color.BLUE, 0.72)
	shield_data.size = Vector2(100, 116)
	shield_data.duration = 2.0
	_pool.show(Vector2(400, 500), DAMAGE_SCENE, damage_data)
	_pool.show(Vector2(700, 500), STATUS_SCENE, status_data)
	_pool.show(Vector2(1000, 500), SHIELD_SCENE, shield_data)
	damage._motion.pause()
	status._motion.pause()
	shield._motion.pause()
	story.check(_pool.active_count == 3 and _pool.available_count == 0
		and damage.visible and status.visible and shield.visible,
		"One pool plays three different presentation scenes simultaneously")
	story.check(damage.amount.text == "−12" and status.amount.text == "+2"
		and status.icon.texture == status_data.icon and shield.artwork.modulate == Color(Color.BLUE, 0.72)
		and (shield.artwork.scale * shield.artwork.texture.get_size()).is_equal_approx(Vector2(100, 116)),
		"Damage, status and shield receive only their own typed data")
	story.check(damage.get_parent() == _level and status.get_parent() == _level and shield.get_parent() == _level
		and damage.global_position == Vector2(400, 500) and status.global_position == Vector2(700, 500)
		and shield.global_position == Vector2(1000, 500),
		"Every presentation is a level-owned sibling at the requested world position")
	var first_animation: Tween = damage._motion
	first_animation.custom_step(0.95)
	story.check(not damage.visible and status.visible and shield.visible
		and _pool.active_count == 2 and _pool.available_count == 1,
		"A completed scene returns independently while other scene types keep playing")
	_pool.show(Vector2(450, 500), DAMAGE_SCENE, damage_data)
	damage._motion.pause()
	story.check(damage.visible and damage._motion != first_animation and _instance(DAMAGE_SCENE) == damage,
		"A free damage instance is reused without consuming an active status or shield")
	_pool.show(Vector2(750, 500), STATUS_SCENE, status_data)
	var status_count: int = 0
	for child: Node in _level.get_children():
		if child is StatusText:
			(child as StatusText)._motion.pause()
			status_count += 1
	story.check(status_count == 2 and status.visible and damage.visible and shield.visible
		and _pool.active_count == 4, "Only the exhausted scene's storage grows")
	var shield_animation: Tween = shield._motion
	_pool.clear_all()
	story.check(_pool.active_count == 0 and _pool.available_count == 4
		and not shield_animation.is_valid() and shield._motion == null
		and shield.artwork.transform.is_equal_approx(Transform2D.IDENTITY) and shield.artwork.texture == null,
		"One clear cancels every scene type and resets the shield's previous scale")
	var plain: StatusTextData = StatusTextData.new()
	plain.text = "+10"
	_pool.show(Vector2(700, 500), STATUS_SCENE, plain)
	for child: Node in _level.get_children():
		if child is StatusText and (child as StatusText).visible:
			var reused_status: StatusText = child as StatusText
			story.check(reused_status.amount.text == "+10" and not reused_status.icon.visible
				and reused_status.icon.texture == null,
				"A status without an icon cannot inherit an earlier icon")
	var next_sprite: SpriteEffectData = SpriteEffectData.new()
	next_sprite.texture = preload("res://assets/battle/icons/skills/heal.png")
	_pool.show(Vector2(1000, 500), SHIELD_SCENE, next_sprite)
	story.check(shield.artwork.texture == next_sprite.texture and shield.artwork.modulate == Color.WHITE
		and (shield.artwork.scale * shield.artwork.texture.get_size()).is_equal_approx(next_sprite.size),
		"Sprite reuse replaces the PNG without retaining the previous size or color")
	_level.queue_free()
	await story.frames()
	story.check(not is_instance_valid(damage) and not is_instance_valid(status) and not is_instance_valid(shield),
		"Leaving the level frees all presentation types and their animations")


func _check_damage_data() -> void:
	await _make_pool({DAMAGE_SCENE: 1})
	var damage: DamageText = _instance(DAMAGE_SCENE) as DamageText
	var shared_theme: Theme = damage.row.theme
	var types: Array[Constants.DamageSymbol] = [Constants.DamageSymbol.PHYSICAL,
		Constants.DamageSymbol.MAGICAL, Constants.DamageSymbol.BLEEDING]
	var icons: Array[Texture2D] = [preload("res://assets/battle/icons/rough/attack.png"),
		preload("res://assets/battle/icons/stats/magical_damage.png"),
		preload("res://assets/battle/icons/damage/bleeding.png")]
	var colors: Array[Color] = [Color(1, 0.95, 0.77), Color(0.76, 0.8, 1), Color(1, 0.63, 0.68)]
	var previous_animation: Tween
	for index: int in types.size():
		var data: DamageTextData = DamageTextData.new()
		data.number = 25 if index < 2 else 0
		data.damage_type = types[index]
		_pool.show(Vector2(1100, 600), DAMAGE_SCENE, data)
		damage._motion.pause()
		await story.frames()
		story.check(damage.icon.position.x >= damage.amount.position.x + damage.amount.size.x + 5.0
			and absf(damage.icon.position.y + damage.icon.size.y * 0.5
				- damage.amount.position.y - damage.amount.size.y * 0.5) < 1.0,
			"The damage icon sits immediately to the right of the number on the same line")
		story.check(damage.amount.text == ("−25" if index < 2 else "−0")
			and damage.icon.visible and damage.icon.texture == icons[index]
			and damage.amount.get_theme_color("font_color").is_equal_approx(colors[index]),
			"The scene derives its number, icon and color solely from number and damage_type: " + str(types[index]))
		story.check(_pool.active_count == 1 and _pool.available_count == 0
			and damage._motion != previous_animation and damage.position.is_equal_approx(Vector2(1100, 600)),
			"Reuse creates a fresh Tween and keeps the requested root position")
		damage._motion.custom_step(0.1)
		story.check(damage.position.is_equal_approx(Vector2(1100, 600)) and damage.motion.position.y < -50.0,
			"The flight animates Motion without overwriting the root's world-space anchor")
		previous_animation = damage._motion
		damage._motion.play()
		await story.until(func() -> bool: return _pool.active_count == 0, "The complete Tween returns its instance")
		story.check(damage._motion == null and damage.amount.theme_type_variation == &""
			and not damage.amount.has_theme_color_override("font_color"),
			"Completion clears the previous damage style before the next use")
	story.check(damage.row.theme == shared_theme
		and shared_theme.get_color("font_color", &"MagicalDamage").is_equal_approx(colors[1]),
		"Scene reuse never changes its shared theme resource")
	var edge: Vector2 = Vector2(1900, 50)
	_pool.show(edge, DAMAGE_SCENE, DamageTextData.new())
	damage._motion.pause()
	story.check(damage.global_position.is_equal_approx(edge),
		"The component honors an explicit position even near screen edges; placement belongs to the caller")
	var cancelled: Tween = damage._motion
	cancelled.custom_step(0.7)
	_pool.clear_all()
	story.check(not cancelled.is_valid() and damage._motion == null
		and damage.motion.transform.is_equal_approx(Transform2D.IDENTITY)
		and damage.content.transform.is_equal_approx(Transform2D.IDENTITY)
		and damage.modulate == Color.WHITE and damage.amount.text.is_empty()
		and damage.icon.texture == null and not damage.icon.visible,
		"Cancellation stops the scene-owned Tween and resets transforms, opacity, text and icon")
	_level.queue_free()
	await story.frames()


func _check_particle_reuse() -> void:
	await _make_pool({RADIAL_SCENE: 1, FLIGHT_SCENE: 1})
	var radial: ParticleEffect = _instance(RADIAL_SCENE) as ParticleEffect
	var flight: ParticleEffect = _instance(FLIGHT_SCENE) as ParticleEffect
	var radial_texture: Texture2D = radial.emitter.texture
	var flight_texture: Texture2D = flight.emitter.texture
	var motion: ShaderMaterial = flight.emitter.process_material as ShaderMaterial
	var authored_origin: Vector2 = motion.get_shader_parameter(&"origin")
	var authored_target: Vector2 = motion.get_shader_parameter(&"target")
	story.check(_pool.active_count == 0 and _pool.available_count == 2
		and not radial.visible and not flight.visible
		and not radial.emitter.emitting and not flight.emitter.emitting,
		"Prewarming native and shader particles does not start their GPU emission")
	_level.position = Vector2(70, 40)
	_level.scale = Vector2(0.8, 1.2)
	var origin: Vector2 = Vector2(300, 250)
	var target: Vector2 = Vector2(700, 300)
	var data: ParticleEffectData = ParticleEffectData.new()
	data.texture = preload("res://assets/battle/effects/particles/poison_bubble.png")
	data.emission_space = Transform2D(-0.15, Vector2(160, 90))
	data.target = data.emission_space * target
	var point: Vector2 = data.emission_space * origin
	_pool.show(point, RADIAL_SCENE, data)
	_pool.show(point, FLIGHT_SCENE, data)
	story.check(_pool.active_count == 2 and radial.visible and flight.visible
		and radial.emitter.emitting and flight.emitter.emitting
		and radial.emitter.texture == data.texture and flight.emitter.texture == data.texture,
		"One pool starts native and shader GPU scenes with the requested PNG")
	story.check(radial.global_position.is_equal_approx(point)
		and radial.emitter.global_position.is_equal_approx(point)
		and flight.emitter.global_transform.is_equal_approx(data.emission_space)
		and (motion.get_shader_parameter(&"origin") as Vector2).is_equal_approx(origin)
		and (motion.get_shader_parameter(&"target") as Vector2).is_equal_approx(target),
		"Both motion types preserve world-space placement under transformed level and emission spaces")
	var second: ParticleEffectData = ParticleEffectData.new()
	second.texture = preload("res://assets/battle/effects/particles/flame.png")
	_pool.show(Vector2(900, 400), RADIAL_SCENE, second)
	story.check(_pool.active_count == 3 and _pool.available_count == 0
		and radial.visible and radial.emitter.texture == data.texture and flight.visible,
		"Concurrent playback grows only the exhausted scene without replacing either active effect")
	await story.until(func() -> bool: return _pool.active_count == 0,
		"GPU completion or its bounded tail returns every particle instance exactly once")
	story.check(_pool.available_count == 3 and not radial.visible and not flight.visible
		and radial.process_mode == Node.PROCESS_MODE_DISABLED and flight.process_mode == Node.PROCESS_MODE_DISABLED
		and radial.emitter.texture == radial_texture and flight.emitter.texture == flight_texture
		and radial.emitter.transform.is_equal_approx(Transform2D.IDENTITY)
		and flight.emitter.transform.is_equal_approx(Transform2D.IDENTITY)
		and motion.get_shader_parameter(&"origin") == authored_origin
		and motion.get_shader_parameter(&"target") == authored_target,
		"Returned particles retain their nodes but restore authored textures, transforms and trajectory parameters")
	var replay: ParticleEffectData = ParticleEffectData.new()
	replay.target = Vector2(1200, 600)
	_pool.show(Vector2(1000, 500), FLIGHT_SCENE, replay)
	var cancelled: Tween = flight._lifetime
	story.check(_instance(FLIGHT_SCENE) == flight and flight.visible
		and flight.emitter.texture == flight_texture
		and motion.get_shader_parameter(&"origin") == Vector2(1000, 500)
		and motion.get_shader_parameter(&"target") == replay.target,
		"A completed flight reuses its node with a fresh trajectory and its authored PNG when no override is supplied")
	_pool.clear_all()
	story.check(_pool.active_count == 0 and _pool.available_count == 3
		and not cancelled.is_valid() and flight._lifetime == null and not flight.emitter.emitting,
		"Clearing the shared pool cancels particle emission and its pending lifetime together")
	_pool.show(Vector2(1100, 500), FLIGHT_SCENE, replay)
	story.check(_instance(FLIGHT_SCENE) == flight and flight.visible and flight._lifetime != cancelled,
		"A cancelled particle scene can replay immediately without waiting for GPU completion")
	await story.until(func() -> bool: return _pool.active_count == 0, "The replayed flight finishes normally")
	story.check(_pool.available_count == 3 and data.texture != null and data.target == data.emission_space * target,
		"Old completion paths cannot return the replay twice or mutate the caller's effect data")
	_level.queue_free()
	await story.frames()


func _instance(scene: PackedScene) -> BasePooledEffect:
	for child: Node in _level.get_children():
		if child is BasePooledEffect and child.scene_file_path == scene.resource_path:
			return child as BasePooledEffect
	return null


func _custom_instances() -> Array[FixturePooledEffect]:
	var instances: Array[FixturePooledEffect] = []
	for child: Node in _level.get_children():
		if child is FixturePooledEffect:
			instances.append(child as FixturePooledEffect)
	return instances


func _active_custom() -> FixturePooledEffect:
	for instance: FixturePooledEffect in _custom_instances():
		if instance.visible:
			return instance
	return null
