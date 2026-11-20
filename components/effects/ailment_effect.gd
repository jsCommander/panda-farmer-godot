class_name AilmentEffect extends Node2D

# --- Constants ---

const APPLICATION_DURATION: float = 0.45

# --- State ---

# Application feedback only. Status lifetimes/damage remain in BattleSession.
var _burning: bool = false
var _poisoned: bool = false
var _frozen: bool = false
var _boosted: bool = false
var _weakened: bool = false
var _time: float = 0.0
var _poison_particle: Texture2D = BattleParticleArt.POISON_BUBBLE
var _poison_ambient: Texture2D = BattleParticleArt.TOXIC_PUFF
var _burn_particle: Texture2D = BattleParticleArt.FLAME
var _modifier_particle: Texture2D
var _last_amounts: Array[int] = [0, 0, 0]
var _known_applications: Dictionary[int, int] = {}


# --- Lifecycle ---

func _ready() -> void:
	clear()


func _process(delta: float) -> void:
	_time += delta
	if _time >= APPLICATION_DURATION:
		_stop()
	else:
		modulate.a = 1.0 - _time / APPLICATION_DURATION
		queue_redraw()


func _draw() -> void:
	if _frozen:
		for index: int in 6:
			var direction: Vector2 = Vector2.from_angle(index * TAU / 6 + 0.3)
			BattleParticleArt.draw(self, BattleParticleArt.ICE_SHARD, direction * Vector2(72, 80),
				Vector2(62, 86), 0.85, direction.angle() + PI * 0.25)
		for index: int in 3:
			var phase: float = fmod(_time * 0.35 + index / 3.0, 1.0)
			var point: Vector2 = Vector2(sin(index * 3.5) * 85, 60 - phase * 155)
			BattleParticleArt.draw(self, BattleParticleArt.SNOWFLAKE, point, Vector2.ONE * 36,
				0.35 + sin(phase * PI) * 0.5, _time * 0.15)
		BattleParticleArt.draw(self, BattleParticleArt.FROST_PUFF, Vector2(0, 65), Vector2(160, 60), 0.4)
	if _poisoned:
		for index: int in 7:
			var phase: float = fmod(_time * 0.65 + index / 7.0, 1.0)
			var point: Vector2 = Vector2(sin(index * 4.2 + _time) * 67, 75 - phase * 155)
			BattleParticleArt.draw(self, _poison_particle, point,
				Vector2.ONE * (24 + sin(index + _time * 2) * 6), sin(phase * PI) * 0.85)
		for index: int in 2:
			var phase: float = fmod(_time * 0.3 + index * 0.5, 1.0)
			BattleParticleArt.draw(self, _poison_ambient, Vector2((index * 2 - 1) * 45, 50 - phase * 120),
				Vector2.ONE * 78, sin(phase * PI) * 0.35)
	if _burning:
		for index: int in 5:
			var base: Vector2 = Vector2((index - 2) * 33 + sin(_time * 7 + index) * 5, 72)
			var height: float = 48 + sin(_time * 9 + index * 2) * 18
			BattleParticleArt.draw(self, _burn_particle, base - Vector2(0, height * 0.5),
				Vector2(46, height * 1.5), 0.9, sin(_time * 3 + index) * 0.1)
		for index: int in 4:
			var phase: float = fmod(_time * 0.8 + index * 0.25, 1.0)
			BattleParticleArt.draw(self, BattleParticleArt.EMBER, Vector2(sin(index * 3 + _time) * 60, 65 - phase * 155),
				Vector2(16, 26), sin(phase * PI), sin(index + _time) * 0.5)
	if _boosted or _weakened:
		var texture: Texture2D = BattleParticleArt.HEAL_SPARKLE if _boosted else BattleParticleArt.DRAIN_MOTE
		if _modifier_particle != null:
			texture = _modifier_particle
		for index: int in 8:
			var direction: Vector2 = Vector2.from_angle(index * TAU / 8 + _time)
			var point: Vector2 = direction * Vector2(70, 85) * (0.6 + _time / APPLICATION_DURATION)
			BattleParticleArt.draw(self, texture, point, Vector2.ONE * 40, 0.85, direction.angle())

# --- Public ---

func display(burn_turns: int, poison_turns: int, freeze_charges: int, poison_particle: Texture2D = null) -> void:
	_poison_particle = poison_particle if poison_particle != null else BattleParticleArt.POISON_BUBBLE
	_poison_ambient = poison_particle if poison_particle != null else BattleParticleArt.TOXIC_PUFF
	var burning: bool = burn_turns > _last_amounts[0]
	var poisoned: bool = poison_turns > _last_amounts[1]
	var frozen: bool = freeze_charges > _last_amounts[2]
	_last_amounts.assign([burn_turns, poison_turns, freeze_charges])
	if burning or poisoned or frozen:
		_play(burning, poisoned, frozen)
	elif burn_turns + poison_turns + freeze_charges == 0 and _known_applications.is_empty():
		_stop()


func display_timed(effects: Array[BattleStatusEffect]) -> void:
	var current: Dictionary[int, int] = {}
	var burning: bool = false
	var poisoned: bool = false
	var boosted: bool = false
	var weakened: bool = false
	for effect: BattleStatusEffect in effects:
		if effect.remaining <= 0:
			continue
		current[effect.instance_id] = effect.application_revision
		if _known_applications.get(effect.instance_id, -1) == effect.application_revision:
			continue
		match effect.data.kind:
			SkillEffectData.Kind.BURN:
				burning = true
				_burn_particle = effect.data.particle_texture if effect.data.particle_texture != null else BattleParticleArt.FLAME
			SkillEffectData.Kind.POISON:
				poisoned = true
				_poison_particle = effect.data.particle_texture if effect.data.particle_texture != null else BattleParticleArt.POISON_BUBBLE
				_poison_ambient = effect.data.particle_texture if effect.data.particle_texture != null else BattleParticleArt.TOXIC_PUFF
			SkillEffectData.Kind.WEAKEN:
				weakened = true
				_modifier_particle = effect.data.particle_texture
			SkillEffectData.Kind.MODIFY_STAT:
				_modifier_particle = effect.data.particle_texture
				boosted = boosted or effect.data.modifier_sign > 0
				weakened = weakened or effect.data.modifier_sign < 0
	_known_applications = current
	if burning or poisoned or boosted or weakened:
		_play(burning, poisoned, false, boosted, weakened)
	elif current.is_empty() and _last_amounts == [0, 0, 0]:
		_stop()


func clear() -> void:
	_time = 0.0
	_last_amounts.fill(0)
	_known_applications.clear()
	_poison_particle = BattleParticleArt.POISON_BUBBLE
	_poison_ambient = BattleParticleArt.TOXIC_PUFF
	_burn_particle = BattleParticleArt.FLAME
	_modifier_particle = null
	_stop()

# --- Private ---

func _play(burning: bool, poisoned: bool, frozen: bool, boosted: bool = false, weakened: bool = false) -> void:
	# One presentation step can supply both charge totals and instance snapshots.
	var same_frame: bool = is_processing() and is_zero_approx(_time)
	_burning = burning or (same_frame and _burning)
	_poisoned = poisoned or (same_frame and _poisoned)
	_frozen = frozen or (same_frame and _frozen)
	_boosted = boosted or (same_frame and _boosted)
	_weakened = weakened or (same_frame and _weakened)
	_time = 0.0
	modulate.a = 1.0
	show()
	set_process(true)
	queue_redraw()


func _stop() -> void:
	_burning = false
	_poisoned = false
	_frozen = false
	_boosted = false
	_weakened = false
	hide()
	set_process(false)
	queue_redraw()
