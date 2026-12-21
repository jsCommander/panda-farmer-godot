extends Node

class TextSample extends RefCounted:
	# --- State ---

	var node: BasePooledEffect
	var amount: Label
	var icon: TextureRect
	var motion: Node2D
	var content: Node2D
	var animation: Tween

	# --- Lifecycle ---

	func _init(instance: BasePooledEffect) -> void:
		node = instance
		amount = instance.get_node("%Amount") as Label
		icon = instance.get_node("%Icon") as TextureRect
		motion = instance.get_node("%Motion") as Node2D
		content = instance.get_node("%Content") as Node2D
		animation = instance.get("_motion") as Tween

# --- @onready ---

@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- State ---

var _feedback: Array[TextSample] = []
var _origins: Array[Vector2] = []
var _shields: Array[SpriteEffect] = []

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Handlers ---

func _on_battle_child_entered(child: Node) -> void:
	if child is DamageText or child is StatusText:
		_watch_instance(child as BasePooledEffect)
	elif child is SpriteEffect:
		(child as SpriteEffect).visibility_changed.connect(_on_shield_visibility_changed.bind(child))


func _on_feedback_visibility_changed(feedback: BasePooledEffect) -> void:
	if not feedback.visible:
		return
	# Sample the real presentation tween deterministically, without changing combat
	# state, input, hit-stop or the level's event playback/completion.
	var sample: TextSample = TextSample.new(feedback)
	sample.animation.pause()
	_feedback.append(sample)
	_origins.append(feedback.position)


func _on_shield_visibility_changed(shield: SpriteEffect) -> void:
	if shield.visible:
		shield._motion.pause()
		_shields.append(shield)

# --- Private ---

func _run() -> void:
	await tests.describe("Combat feedback", func() -> void:
		await tests.it("damage pops holds shivers and falls", func() -> void:
			await story.start_battle(StoryBattle.training())
			_watch_feedback()
			await story.answer()
			if not tests.check(_feedback.size() == 1, "A real correct answer creates one independent damage number"):
				return
			var feedback: TextSample = _feedback[0]
			tests.check(feedback.amount.text == "−5" and story.battle.enemy_health[0] == 45,
				"The number contains the actual five HP lost, including the minus sign")
			tests.check(feedback.icon.texture == SkillText.DAMAGE_ICONS[Constants.DamageSymbol.PHYSICAL]
				and feedback.amount.theme_type_variation == &"PhysicalDamage",
				"The real physical hit selects its own damage icon and themed color")
			tests.check(feedback.node is DamageText and feedback.node.position.x > story.battle.enemies[0].position.x + 100.0,
				"The damage number launches to the right of its recipient, not over its head")
			_check_readability(feedback)
			feedback.animation.custom_step(0.10)
			tests.check(feedback.motion.position.y < -50.0 and feedback.content.scale.x > 1.0
				and feedback.node.position.is_equal_approx(_origins[0]),
				"The number shoots upward and briefly overshoots full size")
			await story.capture("damage-pop")
			feedback.animation.custom_step(0.10)
			var peak: Vector2 = feedback.motion.position
			feedback.animation.custom_step(0.07)
			tests.check(feedback.motion.position.is_equal_approx(peak) and is_equal_approx(feedback.node.modulate.a, 1.0)
				and feedback.content.scale.is_equal_approx(Vector2.ONE),
				"At the apex the number holds still at full size and opacity")
			tests.check(absf(feedback.content.position.x) > 0.2 and absf(feedback.content.position.x) <= 3.0
				and absf(feedback.content.rotation) <= 0.045,
				"Only a small lateral shiver and tilt animate during the readable hold")
			await story.capture("damage-hold")
			feedback.animation.custom_step(0.31)
			feedback.animation.custom_step(0.10)
			var early_fall: float = feedback.motion.position.y
			tests.check(early_fall > peak.y and is_equal_approx(feedback.node.modulate.a, 1.0),
				"The number begins falling before it starts fading")
			feedback.animation.custom_step(0.14)
			tests.check(feedback.motion.position.y > early_fall + 40.0 and feedback.node.modulate.a > 0.0
				and feedback.node.modulate.a < 0.8, "The fall accelerates and fades near its end")
			await story.capture("damage-fall")
			_release_feedback()
			await story.until(_feedback_returned, "The completed number returns hidden and disabled to its pool")
			await story.until(_particles_returned, "The hit particles return independently of the damage number")
			tests.check(is_instance_valid(feedback.node) and story.battle.effect_pool.active_count == 0
				and story.battle.effect_pool.available_count == _stored_effect_count(),
				"Completion retains the prewarmed instances for later hits instead of freeing them")
		)

		await tests.it("magical damage uses its authored symbol", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy()
			var skill: SkillData = enemy.skills[0].duplicate() as SkillData
			var effect: SkillEffectData = skill.effects[0].duplicate() as SkillEffectData
			effect.damage_type = SkillEffectData.DamageType.MAGICAL
			effect.damage_symbol = Constants.DamageSymbol.WATER
			skill.effects = [effect]
			enemy.skills = [skill]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			_watch_feedback()
			await story.answer(false)
			if not tests.check(_feedback.size() == 1, "The actual magical attack creates one damage presentation"):
				return
			var feedback: TextSample = _feedback[0]
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 1 and feedback.amount.text == "−1"
				and feedback.icon.texture == SkillText.DAMAGE_ICONS[Constants.DamageSymbol.WATER]
				and feedback.amount.theme_type_variation == &"WaterDamage",
				"Magical damage passes the actual HP lost and its authored water symbol to the scene")
			_check_readability(feedback)
			feedback.animation.custom_step(0.27)
			_check_inline_layout(feedback)
			await story.capture("magical-water-damage")
			_release_feedback()
			await story.until(_feedback_returned, "The elemental damage returns after its complete animation")
		)

		await tests.it("damage and status do not replace each other", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy()
			enemy.skills = [StoryBattle.poison_attack()]
			enemy.skills[0].effects[1].damage_symbol = Constants.DamageSymbol.BLEEDING
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			_watch_feedback()
			await story.answer(false)
			if not tests.check(_feedback.size() == 2, "A poison attack keeps both its damage and status feedback"):
				return
			tests.check(_feedback[0].node is DamageText and _feedback[1].node is StatusText
				and _feedback[0].amount.text == "−1" and _feedback[1].amount.text == "+2"
				and _feedback[1].icon.visible and _feedback[1].icon.texture == enemy.skills[0].icon_texture,
				"Damage and the two-turn poison application retain separate text and the authored status icon")
			for feedback: TextSample in _feedback:
				_check_readability(feedback)
				feedback.animation.custom_step(0.27)
				_check_inline_layout(feedback)
			tests.check(not _origins[0].is_equal_approx(_origins[1])
				and _feedback[0].node.is_visible_in_tree() and _feedback[1].node.is_visible_in_tree(),
				"The second impact uses another launch lane instead of cancelling the preceding number")
			await story.capture("damage-and-poison-status")
			_release_feedback()
			await story.until(_feedback_returned, "Both overlapping effects return to the pool independently")
			_feedback.clear()
			_origins.clear()
			await story.answer()
			var bleeding: TextSample
			for feedback: TextSample in _feedback:
				if feedback.amount.theme_type_variation == &"BleedingDamage":
					bleeding = feedback
			tests.check(_feedback.size() == 2 and bleeding != null and bleeding.amount.text == "−1"
				and bleeding.icon.texture == SkillText.DAMAGE_ICONS[Constants.DamageSymbol.BLEEDING]
				and story.battle.player_health == PD.effective_stats.max_health - 2,
				"A later periodic tick preserves the status's authored bleeding symbol instead of guessing from its kind")
			_release_feedback()
			await story.until(_feedback_returned, "Reused direct and periodic damage finish independently")
		)

		await tests.it("healing is readable and restart clears feedback", func() -> void:
			var support: SkillSlotData = PD.player.skill_slot("support").duplicate() as SkillSlotData
			support.skill = DR.skill_by_id("common_heal")
			support.threshold = 1
			PD.player.skill_slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))] = support
			await story.start_battle(StoryBattle.training())
			_watch_feedback()
			await story.answer(false)
			await story.use_skill("support")
			if not tests.check(_feedback.size() == 2, "A real wound followed by the heal card creates two feedback effects"):
				return
			var healing: TextSample = _feedback[1]
			tests.check(healing.node is StatusText and story.battle.player_health == PD.effective_stats.max_health and healing.amount.text == "+1" and healing.icon.visible
				and healing.icon.texture == preload("res://assets/battle/icons/skills/heal.png"),
				"Healing displays the actual restored HP with a plus sign and healing icon")
			_check_readability(healing)
			healing.animation.custom_step(0.27)
			_check_inline_layout(healing)
			await story.capture("healing-feedback")
			await story.click(story.battle_ui.menu_button)
			var pause: BaseDialog = story.battle.dialog_manager.current_dialog
			if not tests.check(pause != null and get_tree().paused, "The real menu pauses the battle with feedback still visible"):
				return
			await story.click(pause.get_node("%RestartButton") as Button)
			await story.battle_idle()
			tests.check(_feedback_returned() and story.battle.effect_pool.active_count == 0
				and story.battle.effect_pool.available_count == _stored_effect_count(),
				"Restart removes every old number, including paused or unfinished effects")
		)

		await tests.it("shield uses the same pool and finishes independently of its fighter", func() -> void:
			var support: SkillSlotData = PD.player.skill_slot("support").duplicate() as SkillSlotData
			support.skill = StorySkills.shield()
			support.threshold = 1
			PD.player.skill_slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))] = support
			await story.start_battle(StoryBattle.training())
			_watch_feedback()
			await story.answer(false)
			await story.use_skill("support")
			tests.check(_feedback.size() == 1 and _feedback[0].node is DamageText,
				"Applying the shield adds no bonus number or status text to the preceding wound")
			_release_feedback()
			await story.until(_feedback_returned, "The wound returns before the next action")
			_feedback.clear()
			_origins.clear()
			await story.answer(false)
			if not tests.check(_shields.size() == 1 and _feedback.is_empty(),
				"A fully absorbed attack shows only the shield icon, with no damage or status text"):
				return
			var shield: SpriteEffect = _shields[0]
			await story.until(_particles_returned, "Block particles return without cancelling the paused shield icon")
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 1 and story.battle.shield == 0,
				"The absorbed attack consumes the shield and preserves health without displaying its amount")
			tests.check(shield.get_parent() == story.battle and shield.visible
				and shield.global_position.is_equal_approx(story.battle.player.to_global(Vector2(0, -120)))
				and shield.artwork.texture == preload("res://assets/battle/icons/skills/shield.png")
				and (shield.artwork.scale * shield.artwork.texture.get_size()).is_equal_approx(Vector2(148, 170) * story.battle.player.global_scale)
				and get_tree().get_nodes_in_group("effect_pool").size() == 1
				and story.battle.effect_pool.active_count == 1,
				"Only the shield icon remains active in the shared level-owned pool")
			await story.capture("shield-icon-without-text")
			await story.answer()
			tests.check(shield.visible and _feedback.size() == 1 and _feedback[0].node is DamageText,
				"A subsequent real punch does not hide or cancel the independently playing shield")
			shield._motion.play()
			await story.until(func() -> bool: return not shield.visible, "The shield returns when its own presentation finishes")
			tests.check(is_instance_valid(shield) and shield.process_mode == Node.PROCESS_MODE_DISABLED
				and shield._motion == null, "The completed shield stays hidden and reusable, without a fighter-owned cleanup Tween")
			_release_feedback()
			await story.until(_feedback_returned, "Damage finishes independently of the shield")
			await story.until(_particles_returned, "The subsequent punch's particles also return to the pool")
			tests.check(story.battle.effect_pool.active_count == 0
				and story.battle.effect_pool.available_count == _stored_effect_count(),
				"Every scene type returns to the same pool")
		)

		await tests.it("a pierced enemy shield shows only health damage beside its icon", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy(30)
			enemy.skills = [StorySkills.skill("fixture_enemy_guard", [
				StorySkills.shield_effect(8, SkillEffectData.Target.SELF)])]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			_watch_feedback()
			await story.answer(false)
			tests.check(_feedback.is_empty() and story.battle.enemies[0].status_effects.is_visible_in_tree(),
				"An enemy applying its shield shows its persistent badge without a status number")
			await story.answer()
			if not tests.check(_shields.size() == 1 and _feedback.is_empty() and story.battle.enemy_health[0] == 30,
				"A fully absorbed punch on an enemy shows only the shield icon"):
				return
			var shield: SpriteEffect = _shields[0]
			tests.check(shield.global_position.is_equal_approx(story.battle.enemies[0].to_global(Vector2(0, -80))),
				"The shield flash belongs to the protected enemy rather than the panda")
			await story.capture("enemy-shield-icon-without-text")
			shield._motion.play()
			await story.until(func() -> bool: return not shield.visible, "The first shield flash finishes before the next punch")
			await story.answer()
			if not tests.check(_shields.size() == 2 and _feedback.size() == 1,
				"Piercing the remaining shield creates one health number and one shield flash, never an absorbed-amount popup"):
				return
			tests.check(story.battle.enemy_health[0] == 28 and _feedback[0].node is DamageText
				and _feedback[0].amount.text == "−2" and not story.battle.enemies[0].status_effects.visible,
				"Five damage spends three shield HP and displays only the two HP actually lost")
			_feedback[0].animation.custom_step(0.27)
			await story.capture("enemy-shield-pierced-health-only")
			_shields[1]._motion.play()
			_release_feedback()
			await story.until(_feedback_returned, "The real health-damage popup finishes")
			await story.until(func() -> bool: return not _shields[1].visible, "The second shield icon finishes independently")
		)

		await tests.it("freeze cancels enemy actions without a bonus popup on the panda", func() -> void:
			var original: SkillSlotData = PD.player.skill_slot("support")
			var support: SkillSlotData = original.duplicate() as SkillSlotData
			support.skill = StorySkills.skill("fixture_freeze_feedback", [
				StorySkills.effect(SkillEffectData.Kind.FREEZE, 4)], "support")
			support.threshold = 1
			PD.player.skill_slots[PD.player.skill_slots.find(original)] = support
			await story.start_battle(StoryBattle.training())
			await story.answer(false)
			_watch_feedback()
			await story.use_skill("support")
			tests.check(story.battle.simulation.snapshot().enemies[0].status_turns(SkillEffectData.Kind.FREEZE) == 4
				and _feedback.is_empty(),
				"Applying four cancellations does not display a misleading bonus number on the panda")
			tests.check(not story.battle.player.status_effects.visible
				and story.battle.enemies[0].status_effects.visible,
				"The active cancellation remains visible on the enemy, not as a panda buff badge")
			await story.capture("freeze-without-caster-popup")
			await story.answer(false)
			if tests.check(story.battle.player_health == PD.effective_stats.max_health - 1
				and story.battle.simulation.snapshot().enemies[0].status_turns(SkillEffectData.Kind.FREEZE) == 3
				and _feedback.size() == 1, "A mistake still cancels the enemy action and spends one charge"):
				tests.check(_feedback[0].node is StatusText and _feedback[0].amount.text == "0"
					and _feedback[0].icon.texture == preload("res://assets/battle/icons/skills/ice.png"),
					"The cancelled enemy action retains its zero and freeze icon")
				_feedback[0].animation.custom_step(0.27)
				await story.capture("cancelled-enemy-action")
			_release_feedback()
			await story.until(_feedback_returned, "Cancellation feedback returns to the pool")
		)

		await tests.it("restart cancels damage status and shield together", func() -> void:
			var support: SkillSlotData = PD.player.skill_slot("support").duplicate() as SkillSlotData
			support.skill = StorySkills.skill("fixture_shield_and_buff", [
				StorySkills.shield_effect(1, SkillEffectData.Target.SELF),
				StorySkills.modifier(Constants.CombatStat.STRENGTH, 0.2, 2, SkillEffectData.Target.SELF)], "support")
			support.threshold = 1
			PD.player.skill_slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))] = support
			await story.start_battle(StoryBattle.training())
			_watch_feedback()
			await story.answer(false)
			await story.use_skill("support")
			await story.answer(false)
			await story.until(_particles_returned, "Only paused texts and the PNG remain active before the restart")
			if not tests.check(_feedback.size() == 2 and _shields.size() == 1
				and story.battle.effect_pool.active_count == 3,
				"The wound, strength buff and shield icon remain active without shield text"):
				return
			var damage: TextSample = _feedback[0]
			var status: TextSample = _feedback[1]
			var shield: SpriteEffect = _shields[0]
			var shield_animation: Tween = shield._motion
			var pool: EffectPool = story.battle.effect_pool
			tests.check(damage.node is DamageText and status.node is StatusText
				and damage.node.visible and status.node.visible and shield.visible,
				"All three scene types are visible before opening the actual pause menu")
			await story.click(story.battle_ui.menu_button)
			var pause: BaseDialog = story.battle.dialog_manager.current_dialog
			if not tests.check(pause != null and get_tree().paused,
				"The pause menu owns the modal pause while every effect type is active"):
				return
			await story.click(pause.get_node("%RestartButton") as Button)
			await story.battle_idle()
			tests.check(not get_tree().paused and story.battle.effect_pool == pool
				and pool.active_count == 0 and pool.available_count == _stored_effect_count() and _feedback_returned()
				and is_instance_valid(shield) and not shield.visible and shield._motion == null,
				"Restart keeps the shared pool and returns every old text and shield hidden")
			for sample: TextSample in _feedback:
				tests.check(not sample.animation.is_valid(), "Restart cancels each old text Tween instead of letting it finish later")
			tests.check(not shield_animation.is_valid() and shield.process_mode == Node.PROCESS_MODE_DISABLED,
				"Restart also cancels the shield's independent lifetime Tween")
			await story.capture("restart-clears-all-effect-types")
			_feedback.clear()
			_origins.clear()
			_shields.clear()
			await story.answer()
			await story.until(_particles_returned, "The restarted hit's particles return independently")
			tests.check(_feedback.size() == 1 and _feedback[0].node is DamageText
				and _feedback[0].amount.text == "−5" and pool.active_count == 1,
				"The first real answer after restart reuses the pool with fresh damage data")
			_release_feedback()
			await story.until(_feedback_returned, "The restarted battle's new damage returns normally")
			tests.check(pool.active_count == 0 and pool.available_count == _stored_effect_count(),
				"Cancelled presentations cannot later double-return a reused instance")
		)

		await tests.it("lethal damage outlives the defeated visual", func() -> void:
			await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(5), StoryBattle.enemy(10)])]))
			_watch_feedback()
			await story.answer()
			if not tests.check(_feedback.size() == 1, "A lethal answer still creates its damage number"):
				return
			var feedback: TextSample = _feedback[0]
			feedback.animation.custom_step(0.27)
			tests.check(story.battle.enemy_health[0] == 0 and not story.battle.enemies[0].health_display.visible
				and feedback.amount.text == "−5" and feedback.node.is_visible_in_tree(),
				"Defeating a fighter does not hide or cancel the lethal damage number")
			await story.capture("lethal-damage")
			_release_feedback()
			await story.until(_feedback_returned, "Lethal damage completes its own animation after defeat")
		)

		await tests.it("six enemies keep independent inline feedback at requested positions", func() -> void:
			var fixture_boss_argument: bool = false
			var original: SkillSlotData = PD.player.skill_slot("ultimate")
			var ultimate: SkillSlotData = original.duplicate() as SkillSlotData
			ultimate.skill = DR.skill_by_id("warrior_blade_whirlwind")
			ultimate.threshold = 1
			PD.player.skill_slots[PD.player.skill_slots.find(original)] = ultimate
			var sources: Array[EnemyData] = [DR.enemy_by_id("forest_goblin"), DR.enemy_by_id("forest_goblin"),
				DR.enemy_by_id("district_gopnik"), DR.enemy_by_id("district_gopnik"),
				DR.enemy_by_id("ocean_crab"), DR.enemy_by_id("ocean_crab")]
			if fixture_boss_argument:
				sources = [DR.enemy_by_id("forest_goblin"), DR.enemy_by_id("forest_stump"), DR.enemy_by_id("forest_boss")]
			var pack: Array[EnemyData] = []
			for source: EnemyData in sources:
				var actor: EnemyData = source.duplicate() as EnemyData
				actor.max_health = 100
				actor.physical_defense = 0
				actor.skills = [_party_status_skill()]
				pack.append(actor)
			await story.start_battle(StoryBattle.level([StoryBattle.wave(pack)]))
			await story.answer(false)
			for fighter: BattleFighter in story.battle.enemies:
				if fighter.is_visible_in_tree():
					tests.check(fighter.status_effects.visible and fighter.status_effects.statuses.size.y >= 136.0,
						"The real enemy action displays two rows containing six buffs and debuffs")
			await story.answer()
			_watch_feedback()
			await story.use_skill("ultimate")
			if not tests.check(_feedback.size() == pack.size(),
				"The actual area-attack card displays damage for every enemy, including the rightmost and bottom slots"):
				return
			var damages: Array[BattleSimulationResult.HealthChanged] = []
			for event: BattleSimulationResult.Event in story.last_result.events:
				if event is BattleSimulationResult.HealthChanged:
					var change: BattleSimulationResult.HealthChanged = event as BattleSimulationResult.HealthChanged
					if change.slot >= 0 and change.health < change.previous_health:
						damages.append(change)
			for index: int in _feedback.size():
				var fighter: BattleFighter = story.battle.enemies[damages[index].slot]
				var arena: Node2D = fighter.get_parent() as Node2D
				var expected: Vector2 = arena.to_global(fighter.effect_position()) + Vector2(140, -40)
				if damages[index].slot == 0:
					expected += Vector2(34, -30)
				tests.check(_feedback[index].node.global_position.is_equal_approx(expected),
					"The scene keeps its caller's exact recipient offset and lane, without automatic repositioning")
			# Independent samples cover the pop overshoot, readable hold and late fall.
			for step: float in [0.08, 0.12, 0.07, 0.31, 0.10, 0.14]:
				for feedback: TextSample in _feedback:
					feedback.animation.custom_step(step)
					_check_inline_layout(feedback)
				if is_equal_approx(step, 0.07):
					await story.capture("boss-statuses-and-damage" if fixture_boss_argument else "six-enemies-statuses-and-damage")
			_release_feedback()
			await story.until(_feedback_returned, "Every crowded-party number finishes its independent flight")
		)

		await tests.it("boss party keeps independent inline feedback at requested positions", func() -> void:
			var fixture_boss_argument: bool = true
			var original: SkillSlotData = PD.player.skill_slot("ultimate")
			var ultimate: SkillSlotData = original.duplicate() as SkillSlotData
			ultimate.skill = DR.skill_by_id("warrior_blade_whirlwind")
			ultimate.threshold = 1
			PD.player.skill_slots[PD.player.skill_slots.find(original)] = ultimate
			var sources: Array[EnemyData] = [DR.enemy_by_id("forest_goblin"), DR.enemy_by_id("forest_goblin"),
				DR.enemy_by_id("district_gopnik"), DR.enemy_by_id("district_gopnik"),
				DR.enemy_by_id("ocean_crab"), DR.enemy_by_id("ocean_crab")]
			if fixture_boss_argument:
				sources = [DR.enemy_by_id("forest_goblin"), DR.enemy_by_id("forest_stump"), DR.enemy_by_id("forest_boss")]
			var pack: Array[EnemyData] = []
			for source: EnemyData in sources:
				var actor: EnemyData = source.duplicate() as EnemyData
				actor.max_health = 100
				actor.physical_defense = 0
				actor.skills = [_party_status_skill()]
				pack.append(actor)
			await story.start_battle(StoryBattle.level([StoryBattle.wave(pack)]))
			await story.answer(false)
			for fighter: BattleFighter in story.battle.enemies:
				if fighter.is_visible_in_tree():
					tests.check(fighter.status_effects.visible and fighter.status_effects.statuses.size.y >= 136.0,
						"The real enemy action displays two rows containing six buffs and debuffs")
			await story.answer()
			_watch_feedback()
			await story.use_skill("ultimate")
			if not tests.check(_feedback.size() == pack.size(),
				"The actual area-attack card displays damage for every enemy, including the rightmost and bottom slots"):
				return
			var damages: Array[BattleSimulationResult.HealthChanged] = []
			for event: BattleSimulationResult.Event in story.last_result.events:
				if event is BattleSimulationResult.HealthChanged:
					var change: BattleSimulationResult.HealthChanged = event as BattleSimulationResult.HealthChanged
					if change.slot >= 0 and change.health < change.previous_health:
						damages.append(change)
			for index: int in _feedback.size():
				var fighter: BattleFighter = story.battle.enemies[damages[index].slot]
				var arena: Node2D = fighter.get_parent() as Node2D
				var expected: Vector2 = arena.to_global(fighter.effect_position()) + Vector2(140, -40)
				if damages[index].slot == 0:
					expected += Vector2(34, -30)
				tests.check(_feedback[index].node.global_position.is_equal_approx(expected),
					"The scene keeps its caller's exact recipient offset and lane, without automatic repositioning")
			# Independent samples cover the pop overshoot, readable hold and late fall.
			for step: float in [0.08, 0.12, 0.07, 0.31, 0.10, 0.14]:
				for feedback: TextSample in _feedback:
					feedback.animation.custom_step(step)
					_check_inline_layout(feedback)
				if is_equal_approx(step, 0.07):
					await story.capture("boss-statuses-and-damage" if fixture_boss_argument else "six-enemies-statuses-and-damage")
			_release_feedback()
			await story.until(_feedback_returned, "Every crowded-party number finishes its independent flight")
		)

	)
	_feedback.clear()
	_shields.clear()
	await tests.finish()


func _watch_feedback() -> void:
	_feedback.clear()
	_origins.clear()
	_shields.clear()
	story.battle.child_entered_tree.connect(_on_battle_child_entered)
	for child: Node in story.battle.get_children():
		if child is DamageText or child is StatusText:
			_watch_instance(child as BasePooledEffect)
		elif child is SpriteEffect:
			(child as SpriteEffect).visibility_changed.connect(_on_shield_visibility_changed.bind(child))


func _watch_instance(feedback: BasePooledEffect) -> void:
	feedback.visibility_changed.connect(_on_feedback_visibility_changed.bind(feedback))


func _check_readability(feedback: TextSample) -> void:
	var label: Label = feedback.amount
	var ink: Color = label.get_theme_color("font_outline_color")
	var fill: Color = label.get_theme_color("font_color")
	var font: FontVariation = label.get_theme_font("font") as FontVariation
	var weight_axis: int = TextServerManager.get_primary_interface().name_to_tag("wght")
	tests.check(feedback.node.get_parent() == story.battle and feedback.node.global_scale.is_equal_approx(Vector2.ONE)
		and label.get_theme_font_size("font_size") == 60,
		"A level-owned 60px number is never shrunk by enemy, pet or player artwork scaling")
	tests.check(font != null and font.variation_opentype.get(weight_axis, 0.0) == 900.0,
		"Inter uses its real Black weight through the numeric OpenType axis tag")
	tests.check(label.get_theme_constant("outline_size") >= 8 and ink.a == 1.0
		and (fill.get_luminance() + 0.05) / (ink.get_luminance() + 0.05) >= 7.0,
		"Bright text has a thick opaque dark outline and strong fill-to-outline contrast")
	tests.check(label.mouse_filter == Control.MOUSE_FILTER_IGNORE and feedback.icon.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Floating text and icons cannot intercept battle controls")


func _party_status_skill() -> SkillData:
	var skill: SkillData = DR.skill_by_id("warrior_strike").duplicate() as SkillData
	skill.id = "fixture_feedback_party_statuses"
	skill.ordinary_attack = false
	skill.ranged = true
	skill.effects = []
	var stats: Array[Constants.CombatStat] = [Constants.CombatStat.STRENGTH,
		Constants.CombatStat.PHYSICAL_DEFENSE, Constants.CombatStat.MAGIC, Constants.CombatStat.MAGIC_DEFENSE]
	for index: int in 6:
		var effect: SkillEffectData = SkillEffectData.new()
		effect.id = "fixture_feedback_status_%d" % index
		effect.display_name = "Status %d" % index
		effect.kind = SkillEffectData.Kind.MODIFY_STAT
		effect.target = SkillEffectData.Target.ALL_ALLIES
		effect.modified_stat = stats[index % stats.size()]
		effect.modifier_sign = 1 if index < 3 else -1
		effect.stat_change_fraction = 0.1
		effect.duration = 8
		skill.effects.append(effect)
	return skill


func _check_inline_layout(feedback: TextSample) -> void:
	tests.check(feedback.node.position.is_equal_approx(_origins[_feedback.find(feedback)]),
		"The animation leaves the caller's root position unchanged")
	if not feedback.icon.visible:
		return
	tests.check(absf(feedback.icon.position.y + feedback.icon.size.y * 0.5
		- feedback.amount.position.y - feedback.amount.size.y * 0.5) < 1.0,
		"The icon and number share one vertically centered line throughout the animation")
	if feedback.node is DamageText:
		tests.check(feedback.icon.position.x >= feedback.amount.position.x + feedback.amount.size.x + 5.0,
			"Damage types appear as an icon immediately to the right of the signed number")
	else:
		tests.check(feedback.amount.position.x >= feedback.icon.position.x + feedback.icon.size.x + 9.0,
			"Healing and status feedback retain their authored leading icon")


func _release_feedback() -> void:
	for feedback: TextSample in _feedback:
		if is_instance_valid(feedback.node):
			feedback.animation.play()


func _feedback_returned() -> bool:
	for feedback: TextSample in _feedback:
		if is_instance_valid(feedback.node) and (feedback.node.visible or feedback.node.process_mode != Node.PROCESS_MODE_DISABLED):
			return false
	return true


func _particles_returned() -> bool:
	for child: Node in story.battle.get_children():
		if child is ParticleEffect and (child as ParticleEffect).visible:
			return false
	return true


func _stored_effect_count() -> int:
	var count: int = 0
	for child: Node in story.battle.get_children():
		if child is BasePooledEffect:
			count += 1
	return count
