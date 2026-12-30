extends Node

# --- Constants ---

const POOL_SCENE: PackedScene = preload("res://game_kit/components/effect_pool/effect_pool.tscn")
const CUSTOM_SCENE: PackedScene = preload("res://tests/game/support/fixture_pooled_effect.tscn")
const DAMAGE_SCENE: PackedScene = preload("res://components/ui/effects/ui_damage_text.tscn")
const STATUS_SCENE: PackedScene = preload("res://components/ui/effects/ui_status_text.tscn")
const SHIELD_SCENE: PackedScene = preload("res://components/effects/sprite_effect.tscn")
const RADIAL_SCENE: PackedScene = preload("res://components/effects/particles/radial_particles.tscn")
const FLIGHT_SCENE: PackedScene = preload("res://components/effects/particles/projectile_particles.tscn")
const CAST_SCENE: PackedScene = preload("res://components/effects/spell_cast.tscn")

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- State ---

var _level: Node2D
var _pool: EffectPool

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Effect pool", func() -> void:
		await tests.it("reuses the same storage when shown before deferred prewarming", func() -> void:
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
			if not tests.check(first != null and first.received == data
				and _pool.active_count == 1 and _custom_instances().size() == 1,
				"A request in the same frame as pool setup plays before deferred prewarming"):
				_level.queue_free()
				await story.frames()
				return
			first.lifetime.paused = true
			await story.frames()
			tests.check(_pool.active_count == 1 and _pool.available_count == 1
				and _custom_instances().size() == 2 and first.received == data and first.visible,
				"Deferred prewarming counts the already playing instance instead of duplicating it")
			first.lifetime.paused = false
			var instances: Array[FixturePooledEffect] = _custom_instances()
			_pool.queue_free()
			await story.frames()
			for instance: FixturePooledEffect in instances:
				tests.check(not is_instance_valid(instance),
					"Deleting a pool frees both its active and inactive level-owned instances")
			_level.queue_free()
			await story.frames()
		)

		await tests.it("prewarms grows and reuses custom effect scenes", func() -> void:
			await _make_pool({CUSTOM_SCENE: 2})
			var instances: Array[FixturePooledEffect] = _custom_instances()
			tests.check(instances.size() == 2 and _pool.active_count == 0 and _pool.available_count == 2,
				"The pool creates exactly the configured number of inactive scene instances")
			for instance: FixturePooledEffect in instances:
				tests.check(not instance.visible and instance.process_mode == Node.PROCESS_MODE_DISABLED
					and instance.play_count == 0, "Prewarming neither starts nor processes a presentation")
			_level.position = Vector2(70, 40)
			var first_data: FixturePooledEffect.Data = FixturePooledEffect.Data.new()
			first_data.score = 42
			_pool.show(Vector2(500, 400), CUSTOM_SCENE, first_data)
			var first: FixturePooledEffect = _active_custom()
			tests.check(first != null and first.received == first_data and first.received.score == 42
				and first.global_position.is_equal_approx(Vector2(500, 400)),
				"A custom scene receives its extra typed field unchanged and a world-space position")
			tests.check(_pool.active_count == 1 and _pool.available_count == 1
				and first.get_parent() == _level,
				"Playback acquires a prewarmed level-owned instance without inspecting its scene tree")
			_pool.show(Vector2(600, 400), CUSTOM_SCENE, FixturePooledEffect.Data.new())
			_pool.show(Vector2(700, 400), CUSTOM_SCENE, FixturePooledEffect.Data.new())
			instances = _custom_instances()
			tests.check(instances.size() == 3 and _pool.active_count == 3 and _pool.available_count == 0,
				"An exhausted pool grows without replacing either active presentation")
			await story.until(func() -> bool: return _pool.active_count == 0,
				"Timer-owned scenes finish and return without any Tween contract in the kit")
			for instance: FixturePooledEffect in instances:
				tests.check(instance.finish_count == 1 and instance.cancel_count == 2 and instance.received == null
					and not instance.visible and instance.process_mode == Node.PROCESS_MODE_DISABLED,
					"Each completion resets exactly once and clears temporary data before reuse")
			tests.check(first_data.score == 42, "Reset never mutates the caller's data")
			_pool.show(Vector2(800, 400), CUSTOM_SCENE, first_data)
			var reused: FixturePooledEffect = _active_custom()
			tests.check(instances.has(reused) and reused.play_count == 2 and _custom_instances().size() == 3,
				"A new show replays an existing scene without needing another _ready()")
			var finishes_before_clear: int = reused.finish_count
			_pool.clear_all()
			tests.check(_pool.active_count == 0 and _pool.available_count == 3
				and reused.finish_count == finishes_before_clear and reused.lifetime.is_stopped(),
				"clear_all cancels playback without fabricating a completion signal")
			_pool.show(Vector2(850, 400), CUSTOM_SCENE, FixturePooledEffect.Data.new())
			tests.check(_active_custom() == reused, "An immediately cleared instance is ready for a new use")
			await story.until(func() -> bool: return _pool.active_count == 0, "The replay completes normally")
			tests.check(reused.finish_count == finishes_before_clear + 1,
				"The cancelled use cannot later finish or return the reused instance twice")
			_pool.queue_free()
			await story.frames()
			for instance: FixturePooledEffect in instances:
				tests.check(not is_instance_valid(instance), "Removing the pool also releases its level-owned instances")
			_level.queue_free()
			await story.frames()
			await _make_pool({CUSTOM_SCENE: 0})
			tests.check(_pool.available_count == 0 and _custom_instances().is_empty(),
				"A scene configured with zero prewarm does not create unused instances")
			_pool.show(Vector2.ZERO, CUSTOM_SCENE, FixturePooledEffect.Data.new())
			tests.check(_pool.active_count == 1 and _custom_instances().size() == 1,
				"A zero-prewarmed scene grows on its first request")
			_level.queue_free()
			await story.frames()
			await _make_pool({})
			tests.check(_pool.available_count == 0 and _custom_instances().is_empty(),
				"An empty prewarm does not create unused nodes")
			_pool.show(Vector2.ZERO, CUSTOM_SCENE, FixturePooledEffect.Data.new())
			tests.check(_pool.active_count == 1 and _custom_instances().size() == 1,
				"An unconfigured scene is created lazily on its first request")
			_level.queue_free()
			await story.frames()
		)

		await tests.it("keeps damage status and shield instances separate", func() -> void:
			await _make_pool({DAMAGE_SCENE: 1, STATUS_SCENE: 1, SHIELD_SCENE: 1})
			var damage: DamageText = _instance(DAMAGE_SCENE) as DamageText
			var status: StatusText = _instance(STATUS_SCENE) as StatusText
			var shield: SpriteEffect = _instance(SHIELD_SCENE) as SpriteEffect
			var damage_data: DamageTextData = DamageTextData.new()
			damage_data.number = 12
			var status_data: StatusTextData = StatusTextData.new()
			status_data.text = "+2"
			status_data.icon = preload("res://assets/images/icons/skills/heal.png")
			status_data.color = Color.GREEN
			var shield_data: SpriteEffectData = SpriteEffectData.new()
			shield_data.texture = preload("res://assets/images/icons/skills/shield.png")
			shield_data.color = Color(Color.BLUE, 0.72)
			shield_data.size = Vector2(100, 116)
			shield_data.duration = 2.0
			_pool.show(Vector2(400, 500), DAMAGE_SCENE, damage_data)
			_pool.show(Vector2(700, 500), STATUS_SCENE, status_data)
			_pool.show(Vector2(1000, 500), SHIELD_SCENE, shield_data)
			damage._motion.pause()
			status._motion.pause()
			shield._motion.pause()
			tests.check(_pool.active_count == 3 and _pool.available_count == 0
				and damage.visible and status.visible and shield.visible,
				"One pool plays three different presentation scenes simultaneously")
			tests.check(damage.amount.text == "−12" and status.amount.text == "+2"
				and status.icon.texture == status_data.icon and shield.artwork.modulate == Color(Color.BLUE, 0.72)
				and (shield.artwork.scale * shield.artwork.texture.get_size()).is_equal_approx(Vector2(100, 116)),
				"Damage, status and shield receive only their own typed data")
			tests.check(damage.get_parent() == _level and status.get_parent() == _level and shield.get_parent() == _level
				and damage.global_position == Vector2(400, 500) and status.global_position == Vector2(700, 500)
				and shield.global_position == Vector2(1000, 500),
				"Every presentation is a level-owned sibling at the requested world position")
			var first_animation: Tween = damage._motion
			first_animation.custom_step(0.95)
			tests.check(not damage.visible and status.visible and shield.visible
				and _pool.active_count == 2 and _pool.available_count == 1,
				"A completed scene returns independently while other scene types keep playing")
			_pool.show(Vector2(450, 500), DAMAGE_SCENE, damage_data)
			damage._motion.pause()
			tests.check(damage.visible and damage._motion != first_animation and _instance(DAMAGE_SCENE) == damage,
				"A free damage instance is reused without consuming an active status or shield")
			_pool.show(Vector2(750, 500), STATUS_SCENE, status_data)
			var status_count: int = 0
			for child: Node in _level.get_children():
				if child is StatusText:
					(child as StatusText)._motion.pause()
					status_count += 1
			tests.check(status_count == 2 and status.visible and damage.visible and shield.visible
				and _pool.active_count == 4, "Only the exhausted scene's storage grows")
			var shield_animation: Tween = shield._motion
			_pool.clear_all()
			tests.check(_pool.active_count == 0 and _pool.available_count == 4
				and not shield_animation.is_valid() and shield._motion == null
				and shield.artwork.transform.is_equal_approx(Transform2D.IDENTITY) and shield.artwork.texture == null,
				"One clear cancels every scene type and resets the shield's previous scale")
			var plain: StatusTextData = StatusTextData.new()
			plain.text = "+10"
			_pool.show(Vector2(700, 500), STATUS_SCENE, plain)
			for child: Node in _level.get_children():
				if child is StatusText and (child as StatusText).visible:
					var reused_status: StatusText = child as StatusText
					tests.check(reused_status.amount.text == "+10" and not reused_status.icon.visible
						and reused_status.icon.texture == null,
						"A status without an icon cannot inherit an earlier icon")
			var next_sprite: SpriteEffectData = SpriteEffectData.new()
			next_sprite.texture = preload("res://assets/images/icons/skills/heal.png")
			_pool.show(Vector2(1000, 500), SHIELD_SCENE, next_sprite)
			tests.check(shield.artwork.texture == next_sprite.texture and shield.artwork.modulate == Color.WHITE
				and (shield.artwork.scale * shield.artwork.texture.get_size()).is_equal_approx(next_sprite.size),
				"Sprite reuse replaces the PNG without retaining the previous size or color")
			_level.queue_free()
			await story.frames()
			tests.check(not is_instance_valid(damage) and not is_instance_valid(status) and not is_instance_valid(shield),
				"Leaving the level frees all presentation types and their animations")
		)

		await tests.it("resets damage icons and colors between uses", func() -> void:
			await _make_pool({DAMAGE_SCENE: 1})
			var damage: DamageText = _instance(DAMAGE_SCENE) as DamageText
			var shared_theme: Theme = damage.row.theme
			var types: Array[Constants.DamageSymbol] = [Constants.DamageSymbol.PHYSICAL,
				Constants.DamageSymbol.MAGICAL, Constants.DamageSymbol.POISON]
			var icons: Array[Texture2D] = [preload("res://assets/images/icons/rough/attack.png"),
				preload("res://assets/images/icons/stats/magical_damage.png"),
				preload("res://assets/images/icons/skills/poison.png")]
			var colors: Array[Color] = [Color(1, 0.95, 0.77), Color(0.76, 0.8, 1), Color(0.668, 0.798, 0.558)]
			var previous_animation: Tween
			for index: int in types.size():
				var data: DamageTextData = DamageTextData.new()
				data.number = 25 if index < 2 else 0
				data.damage_type = types[index]
				_pool.show(Vector2(1100, 600), DAMAGE_SCENE, data)
				damage._motion.pause()
				await story.frames()
				tests.check(damage.icon.position.x >= damage.amount.position.x + damage.amount.size.x + 5.0
					and absf(damage.icon.position.y + damage.icon.size.y * 0.5
						- damage.amount.position.y - damage.amount.size.y * 0.5) < 1.0,
					"The damage icon sits immediately to the right of the number on the same line")
				tests.check(damage.amount.text == ("−25" if index < 2 else "−0")
					and damage.icon.visible and damage.icon.texture == icons[index]
					and damage.amount.get_theme_color("font_color").is_equal_approx(colors[index]),
					"The scene derives its number, icon and color solely from number and damage_type: " + str(types[index]))
				tests.check(_pool.active_count == 1 and _pool.available_count == 0
					and damage._motion != previous_animation and damage.position.is_equal_approx(Vector2(1100, 600)),
					"Reuse creates a fresh Tween and keeps the requested root position")
				damage._motion.custom_step(0.1)
				tests.check(damage.position.is_equal_approx(Vector2(1100, 600)) and damage.motion.position.y < -50.0,
					"The flight animates Motion without overwriting the root's world-space anchor")
				previous_animation = damage._motion
				damage._motion.play()
				await story.until(func() -> bool: return _pool.active_count == 0, "The complete Tween returns its instance")
				tests.check(damage._motion == null and damage.amount.theme_type_variation == &""
					and not damage.amount.has_theme_color_override("font_color"),
					"Completion clears the previous damage style before the next use")
			tests.check(damage.row.theme == shared_theme
				and shared_theme.get_color("font_color", &"MagicalDamage").is_equal_approx(colors[1]),
				"Scene reuse never changes its shared theme resource")
			var edge: Vector2 = Vector2(1900, 50)
			_pool.show(edge, DAMAGE_SCENE, DamageTextData.new())
			damage._motion.pause()
			tests.check(damage.global_position.is_equal_approx(edge),
				"The component honors an explicit position even near screen edges; placement belongs to the caller")
			var cancelled: Tween = damage._motion
			cancelled.custom_step(0.7)
			_pool.clear_all()
			tests.check(not cancelled.is_valid() and damage._motion == null
				and damage.motion.transform.is_equal_approx(Transform2D.IDENTITY)
				and damage.content.transform.is_equal_approx(Transform2D.IDENTITY)
				and damage.modulate == Color.WHITE and damage.amount.text.is_empty()
				and damage.icon.texture == null and not damage.icon.visible,
				"Cancellation stops the scene-owned Tween and resets transforms, opacity, text and icon")
			_level.queue_free()
			await story.frames()
		)

		await tests.it("cancels a cast and ignores its old release after reuse", func() -> void:
			await _make_pool({CAST_SCENE: 1})
			var first: SpellCastData = SpellCastData.new()
			first.anchor = Marker2D.new()
			_level.add_child(first.anchor)
			first.texture = preload("res://assets/images/effects/particles/flame.png")
			_pool.show(first.anchor.global_position, CAST_SCENE, first)
			var effect: SpellCast = _instance(CAST_SCENE) as SpellCast
			first.anchor.position = Vector2(135, 80)
			await story.frames()
			tests.check(effect.artwork.global_position.is_equal_approx(first.anchor.global_position),
				"The level effect follows the animated release point")
			_pool.clear_all()
			tests.check(not effect.visible and effect.artwork.texture == null and not effect.player.is_playing(),
				"Resetting the battle removes the spell before release")
			var next: SpellCastData = SpellCastData.new()
			next.anchor = Marker2D.new()
			_level.add_child(next.anchor)
			next.texture = preload("res://assets/images/effects/particles/ice_shard.png")
			_pool.show(next.anchor.global_position, CAST_SCENE, next)
			first.released.emit()
			first.anchor.queue_free()
			await story.frames()
			tests.check(effect.visible and effect.artwork.texture == next.texture and _pool.active_count == 1,
				"The earlier caster can no longer end the new cast")
			next.anchor.queue_free()
			await story.frames()
			tests.check(_pool.active_count == 0 and _pool.available_count == 1, "Removing the caster releases its effect")
			_level.queue_free()
			await story.frames()
		)

		await tests.it("reuses particle textures trajectories and cancelled instances", func() -> void:
			await _make_pool({RADIAL_SCENE: 1, FLIGHT_SCENE: 1})
			var radial: ParticleEffect = _instance(RADIAL_SCENE) as ParticleEffect
			var flight: ProjectileEffect = _instance(FLIGHT_SCENE) as ProjectileEffect
			var radial_texture: Texture2D = radial.emitter.texture
			var flight_texture: Texture2D = flight.sprite.texture
			tests.check(_pool.active_count == 0 and _pool.available_count == 2
				and not radial.visible and not flight.visible
				and not radial.emitter.emitting and flight._lifetime == null,
				"Prewarming emitters and sprites does not start their GPU emission")
			_level.position = Vector2(70, 40)
			_level.scale = Vector2(0.8, 1.2)
			var origin: Vector2 = Vector2(300, 250)
			var target: Vector2 = Vector2(700, 300)
			var data: ParticleEffectData = ParticleEffectData.new()
			data.texture = preload("res://assets/images/effects/particles/poison_bubble.png")
			data.emission_space = Transform2D(-0.15, Vector2(160, 90))
			data.target = data.emission_space * target
			var point: Vector2 = data.emission_space * origin
			_pool.show(point, RADIAL_SCENE, data)
			_pool.show(point, FLIGHT_SCENE, data)
			tests.check(_pool.active_count == 2 and radial.visible and flight.visible
				and radial.emitter.emitting and flight._lifetime.is_running()
				and radial.emitter.texture == data.texture and flight.sprite.texture == data.texture,
				"One pool starts an emitter and a flying sprite with the requested PNG")
			tests.check(radial.global_position.is_equal_approx(point)
				and radial.emitter.global_position.is_equal_approx(point)
				and flight.space.global_transform.is_equal_approx(data.emission_space)
				and flight.origin.is_equal_approx(origin)
				and flight.target.is_equal_approx(target),
				"Both motion types preserve world-space placement under transformed level and emission spaces")
			var second: ParticleEffectData = ParticleEffectData.new()
			second.texture = preload("res://assets/images/effects/particles/flame.png")
			_pool.show(Vector2(900, 400), RADIAL_SCENE, second)
			tests.check(_pool.active_count == 3 and _pool.available_count == 0
				and radial.visible and radial.emitter.texture == data.texture and flight.visible,
				"Concurrent playback grows only the exhausted scene without replacing either active effect")
			await story.until(func() -> bool: return _pool.active_count == 0,
				"GPU completion or its bounded tail returns every particle instance exactly once")
			tests.check(_pool.available_count == 3 and not radial.visible and not flight.visible
				and radial.process_mode == Node.PROCESS_MODE_DISABLED and flight.process_mode == Node.PROCESS_MODE_DISABLED
				and radial.emitter.texture == radial_texture and flight.sprite.texture == flight_texture
				and radial.emitter.transform.is_equal_approx(Transform2D.IDENTITY)
				and flight.space.transform.is_equal_approx(Transform2D.IDENTITY)
				and flight.origin == Vector2.ZERO
				and flight.target == Vector2.ZERO,
				"Returned particles retain their nodes but restore authored textures, transforms and trajectory parameters")
			var replay: ParticleEffectData = ParticleEffectData.new()
			replay.target = Vector2(1200, 600)
			_pool.show(Vector2(1000, 500), FLIGHT_SCENE, replay)
			var cancelled: Tween = flight._lifetime
			tests.check(_instance(FLIGHT_SCENE) == flight and flight.visible
				and flight.sprite.texture == flight_texture
				and flight.origin == Vector2(1000, 500)
				and flight.target == replay.target,
				"A completed flight reuses its node with a fresh trajectory and its authored PNG when no override is supplied")
			_pool.clear_all()
			tests.check(_pool.active_count == 0 and _pool.available_count == 3
				and not cancelled.is_valid() and flight._lifetime == null and not flight.visible,
				"Clearing the shared pool cancels particle emission and its pending lifetime together")
			_pool.show(Vector2(1100, 500), FLIGHT_SCENE, replay)
			tests.check(_instance(FLIGHT_SCENE) == flight and flight.visible and flight._lifetime != cancelled,
				"A cancelled particle scene can replay immediately without waiting for GPU completion")
			await story.until(func() -> bool: return _pool.active_count == 0, "The replayed flight finishes normally")
			tests.check(_pool.available_count == 3 and data.texture != null and data.target == data.emission_space * target,
				"Old completion paths cannot return the replay twice or mutate the caller's effect data")
			_level.queue_free()
			await story.frames()
		)

	)
	await tests.finish()


func _make_pool(counts: Dictionary[PackedScene, int]) -> void:
	_level = Node2D.new()
	_level.add_to_group("level")
	add_child(_level)
	_pool = POOL_SCENE.instantiate() as EffectPool
	_pool.prewarm_counts = counts
	_level.add_child(_pool)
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
