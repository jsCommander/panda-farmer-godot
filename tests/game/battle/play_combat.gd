extends Node

# --- @onready ---

@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var story: ScenarioFixture = %Fixture
@onready var tests: TestSuite = story.tests

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await tests.describe("Battle controls", func() -> void:
		await tests.it("attacks once for a correct answer and accepts the next question", func() -> void:
			await story.start_battle(StoryBattle.training())
			tests.check(PD.campaign.owned_skill_ids.has(PD.player.skill_slot("attack").skill.id)
				and story.skill_card("attack").is_visible_in_tree() and story.skill_card("attack").disabled
				and story.skill_card("ultimate").is_visible_in_tree() and story.skill_card("ultimate").disabled
				and story.skill_card("support").is_visible_in_tree() and story.skill_card("support").disabled,
				"The fresh panda starts with its ordinary strike and visible, initially uncharged attack, healing and ultimate cards")
			await story.answer()
			tests.check(story.battle.enemy_health[0] == 45, "Correct answer deals the player's five damage to the 50-HP enemy")
			tests.check(story.battle.player_health == PD.effective_stats.max_health and story.battle.correct_answers == 1, "A correct answer does not cause an enemy counterattack")
			tests.check(not story.battle_ui.answers.buttons[0].disabled, "Answer controls unlock for the next question")
			await story.capture("after-correct-answer")
		)

		await tests.it("lets the enemy answer a mistake without hurting itself", func() -> void:
			await story.start_battle(StoryBattle.training())
			await story.answer(false)
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 1, "Enemy answers a mistake with one damage")
			tests.check(story.battle.enemy_health[0] == 50 and story.battle.correct_answers == 0, "An incorrect answer does not hurt the enemy or count as correct")
			tests.check(not story.battle_ui.answers.buttons[0].disabled, "Player can continue answering after the counterattack")
		)

		await tests.it("plays the assigned voice recording after a correct answer", func() -> void:
			AM.set_voice_volume(1.0)
			var recording: AudioStream = preload("res://assets/audio/sfx/correct.wav")
			var topic: LearningTopic = LearningTopic.new()
			topic.id = "voice_fixture"
			for answer: String in ["one", "two", "three"]:
				var question: LearningQuestion = LearningQuestion.new()
				question.id = answer
				question.text = "Choose an answer"
				question.correct_answer = answer
				question.pronunciation = recording
				topic.questions.append(question)
			var level: CampaignLevelData = StoryBattle.training()
			level.topic = topic
			PD.campaign.learning_course = PD.campaign.learning_course.duplicate() as LearningCourse
			PD.campaign.learning_course.topics[topic.id] = topic
			await story.start_battle(level)
			var speech: AudioStreamPlayer = AM.get_node("AnswerPronunciation") as AudioStreamPlayer
			story.press(story.battle_ui.answers.buttons[story.battle.correct_slot])
			tests.check(speech.playing and speech.stream == recording and speech.bus == &"Voice",
				"A correct answer starts its assigned recording on the Voice channel")
			await story.battle_idle()
		)

		await tests.it("boosts the matching attack stat on both the panda and the pet", func() -> void:
			var blessings: Dictionary[Constants.CombatStat, String] = {
				Constants.CombatStat.STRENGTH: "district_thermos_tea",
				Constants.CombatStat.MAGIC: "computer_backup",
			}
			for stat: Constants.CombatStat in blessings:
				PD.player.skill_slot("support").skill = DR.skill_by_id(blessings[stat])
				PD.player.skill_slot("tactic").skill = DR.skill_by_id("library_bookmark")
				await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(200)])]))
				for answer: int in 4:
					await story.answer()
				await story.use_skill("tactic")
				for mistake: int in 3:
					await story.answer(false)
				var before: BattleSimulationState = story.battle.simulation.snapshot()
				if not tests.check(before.player.pet != null, "The pet is on the field before the blessing"):
					return
				await story.use_skill("support")
				var after: BattleSimulationState = story.battle.simulation.snapshot()
				var other: Constants.CombatStat = Constants.CombatStat.MAGIC if stat == Constants.CombatStat.STRENGTH \
					else Constants.CombatStat.STRENGTH
				tests.check(after.player.stat_value(stat) > before.player.stat_value(stat)
					and after.player.pet.stat_value(stat) > before.player.pet.stat_value(stat)
					and after.player.stat_value(other) == before.player.stat_value(other)
					and after.player.pet.stat_value(other) == before.player.pet.stat_value(other),
					"The blessing boosts the selected attack stat on both allies without changing the other")
				await story.capture("party-strength-buff" if stat == Constants.CombatStat.STRENGTH else "party-intellect-buff")
				await story.reset()
			)

		await tests.it("lowers the matching defense of the whole enemy group", func() -> void:
			var counters: Dictionary[Constants.CombatStat, String] = {
				Constants.CombatStat.MAGIC_DEFENSE: "common_party_heal",
				Constants.CombatStat.PHYSICAL_DEFENSE: "common_frozen_time",
			}
			for stat: Constants.CombatStat in counters:
				PD.player.skill_slot("support").skill = DR.skill_by_id(counters[stat])
				var enemy: EnemyData = StoryBattle.enemy(200)
				enemy.physical_defense = 10
				enemy.magic_defense = 10
				await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy, enemy])]))
				for mistake: int in 3:
					await story.answer(false)
				var before: BattleSimulationState = story.battle.simulation.snapshot()
				await story.use_skill("support")
				var state: BattleSimulationState = story.battle.simulation.snapshot()
				var other: Constants.CombatStat = Constants.CombatStat.PHYSICAL_DEFENSE \
					if stat == Constants.CombatStat.MAGIC_DEFENSE else Constants.CombatStat.MAGIC_DEFENSE
				tests.check(state.enemies[0].stat_value(stat) < 10 and state.enemies[1].stat_value(stat) < 10
					and state.enemies[0].stat_value(other) == 10 and state.enemies[1].stat_value(other) == 10,
					"Both enemies lose the matching defense and keep their other defense")
				tests.check(state.player.stat_value(stat) == before.player.stat_value(stat),
					"The debuff leaves the panda's own defense alone")
				await story.capture("robot-magic-defense-debuff" if stat == Constants.CombatStat.MAGIC_DEFENSE else "space-physical-defense-debuff")
				await story.reset()
		)

		await tests.it("boosts both allies and weakens every enemy with one support cast", func() -> void:
			PD.player.skill_slot("support").skill = DR.skill_by_id("abyss_shell")
			PD.player.skill_slot("tactic").skill = DR.skill_by_id("library_owl")
			var enemy: EnemyData = StoryBattle.enemy(200)
			enemy.magic_defense = 10
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy, enemy])]))
			for answer: int in 4:
				await story.answer()
			await story.use_skill("tactic")
			for mistake: int in 3:
				await story.answer(false)
			var before: BattleSimulationState = story.battle.simulation.snapshot()
			if not tests.check(before.player.pet != null, "The pet joins the panda before support is cast"):
				return
			await story.use_skill("support")
			var after: BattleSimulationState = story.battle.simulation.snapshot()
			tests.check(after.player.stat_value(Constants.CombatStat.MAGIC) > before.player.stat_value(Constants.CombatStat.MAGIC)
				and after.player.pet.stat_value(Constants.CombatStat.MAGIC) > before.player.pet.stat_value(Constants.CombatStat.MAGIC),
				"The same cast increases both allies' intellect")
			for index: int in 2:
				tests.check(after.enemies[index].stat_value(Constants.CombatStat.MAGIC_DEFENSE)
					< before.enemies[index].stat_value(Constants.CombatStat.MAGIC_DEFENSE),
					"The same cast lowers each enemy's magic defense")
			await story.capture("abyss-pressure-battle")
		)

		await tests.it("refreshes one visible modifier on the panda and the enemy", func() -> void:
			var weakness: SkillEffectData = StorySkills.modifier(
				Constants.CombatStat.STRENGTH, 0.3, 2, SkillEffectData.Target.OPPONENT)
			weakness.modifier_sign = -1
			var buff: SkillEffectData = weakness.duplicate() as SkillEffectData
			buff.target = SkillEffectData.Target.SELF
			buff.modifier_sign = 1
			var skill: SkillData = DR.skill_by_id("warrior_strike").duplicate() as SkillData
			skill.ordinary_attack = false
			skill.ranged = true
			skill.effects = [weakness, buff]
			var enemy: EnemyData = StoryBattle.enemy(200, 10)
			enemy.skills = [skill]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			await story.answer(false)
			var fighters: Array[BattleFighter] = [story.battle.player, story.battle.enemies[0]]
			var original_badges: Array[StatusBadge] = []
			for fighter: BattleFighter in fighters:
				for child: Node in fighter.status_effects.statuses.get_children():
					var badge: StatusBadge = child as StatusBadge
					if badge.visible:
						original_badges.append(badge)
			await story.answer(false)
			var state: BattleSimulationState = story.battle.simulation.snapshot()
			if not tests.check(state.player.stat_value(Constants.CombatStat.STRENGTH) == 3.5
				and state.enemies[0].stat_value(Constants.CombatStat.STRENGTH) == 13.0
				and state.player.timed_statuses().size() == 1 and state.enemies[0].timed_statuses().size() == 1
				and original_badges.size() == 2,
				"Two actual enemy actions retain one thirty-percent panda weakness and one thirty-percent enemy buff"):
				return
			for index: int in fighters.size():
				var visible_badges: int = 0
				for child: Node in fighters[index].status_effects.statuses.get_children():
					if (child as StatusBadge).visible:
						visible_badges += 1
				tests.check(visible_badges == 1 and original_badges[index].is_visible_in_tree()
					and fighters[index].is_ancestor_of(original_badges[index]),
					"Status playback refreshes the existing badge instead of creating a second modifier icon")
			await story.capture("refreshed-panda-and-enemy-statuses")
			await story.answer()
			await story.answer()
			await story.until(func() -> bool: return not story.battle.player.status_effects.visible,
				"The consumed panda weakness finishes its status-badge retirement animation")
			tests.check(not story.battle.player.status_effects.visible and story.battle.enemies[0].status_effects.visible
				and story.battle.player_stat_value(Constants.CombatStat.STRENGTH) == 5.0,
				"Two physical panda attacks expire its sole weakness and badge without removing the enemy's unused buff")
		)

		await tests.it("shows a mushroom protecting healthy allies and healing the wounded party", func() -> void:
			var basic: SkillSlotData = PD.player.skill_slot("basic_attack").duplicate() as SkillSlotData
			basic.skill = basic.skill.duplicate() as SkillData
			var hit: SkillEffectData = basic.skill.effects[0].duplicate() as SkillEffectData
			hit.target = SkillEffectData.Target.ALL_OPPONENTS
			hit.damage_multiplier = 0.4
			basic.skill.effects = [hit]
			PD.player.skill_slots[0] = basic
			await story.start_battle(StoryBattle.level([StoryBattle.wave([
				DR.enemy_by_id("forest_mushroom_round"), DR.enemy_by_id("forest_goblin"), DR.enemy_by_id("forest_stump")])]))
			await story.answer(false)
			tests.check(story.battle.player_health == PD.effective_stats.max_health
				and story.last_result.events.filter(func(event: BattleSimulationResult.Event) -> bool:
					return event is BattleSimulationResult.HealthChanged).is_empty(),
				"At full party HP the mushroom protects allies without a pointless healing number or damage to the panda")
			for index: int in 3:
				tests.check(story.battle.enemies[index].status_effects.is_visible_in_tree(),
					"The mushroom's protective status is visible on each party member")
			await story.capture("mushroom-protects-healthy-party")
			await story.answer()
			await story.answer()
			tests.check(story.battle.enemy_health.slice(0, 3) == [4, 6, 10],
				"Two real area attacks wound all three enemies through the mushroom's temporary armor")
			await story.answer(false)
			await story.answer(false)
			await story.answer(false)
			var used: BattleSimulationResult.SkillUsed = story.last_result.events[0] as BattleSimulationResult.SkillUsed
			tests.check(used.skill.id == "forest_spores" and used.target_slots == [0, 1, 2]
				and story.battle.enemy_health.slice(0, 3) == [6, 8, 12],
				"On its next queued action the mushroom heals the entire wounded party for two HP each, not just itself")
			for index: int in 3:
				tests.check(story.battle.enemies[index].health_display.value_label.text == str(story.battle.enemy_health[index])
					and story.battle.enemies[index].status_effects.is_visible_in_tree(),
					"Playback updates every recipient's actual HP display and restores its armor badge")
			await story.capture("mushroom-heals-and-protects-party")
		)

		await tests.it("shows independent statuses for a full ordinary enemy party", func() -> void:
			var authored: Array[EnemyData] = [DR.enemy_by_id("forest_goblin"), DR.enemy_by_id("forest_goblin"),
				DR.enemy_by_id("district_gopnik"), DR.enemy_by_id("district_gopnik"),
				DR.enemy_by_id("ocean_crab"), DR.enemy_by_id("ocean_crab")]
			var pack: Array[EnemyData] = []
			for source: EnemyData in authored:
				var actor: EnemyData = source.duplicate() as EnemyData
				actor.skills = [_party_status_skill(pack.size() == 1)]
				pack.append(actor)
			await story.start_battle(StoryBattle.level([StoryBattle.wave(pack)]))
			await story.answer(false)
			_check_status_panels(4)
			await story.capture("six-monsters-four-statuses")
			await story.answer(false)
			_check_status_panels(6)
			await story.capture("six-monsters-six-statuses")
			await story.click(story.battle_ui.menu_button)
			var pause: BaseDialog = story.battle.dialog_manager.current_dialog
			await story.click(pause.get_node("%RestartButton") as Button)
			await story.battle_idle()
			for fighter: BattleFighter in story.battle.enemies:
				tests.check(not fighter.status_effects.visible, "Restart clears the previous battle's status panels")
		)

		await tests.it("keeps defeated poses until retry restores the actors", func() -> void:
			var glowing: EnemyData = StoryBattle.enemy(5)
			glowing.aura_path = DR.enemy_by_id("district_phase_3").aura_path
			await story.start_battle(StoryBattle.level([
				StoryBattle.wave([glowing, StoryBattle.enemy(10)])]))
			var first: BattleFighter = story.battle.get_node("%Enemy1") as BattleFighter
			var second: BattleFighter = story.battle.get_node("%Enemy2") as BattleFighter
			tests.check(first.aura.is_visible_in_tree() and first.aura.shape.texture == glowing.aura.texture
				and not second.aura.visible, "An ordinary mob displays its data-selected aura without giving it to its neighbour")
			await story.capture("ordinary-mob-aura")
			await story.answer()
			tests.check(story.battle.enemy_health[0] == 0 and story.battle.enemy_health[1] == 10
				and story.battle.state == Constants.BattleState.AWAITING_ANSWER,
				"One enemy is defeated while the other keeps the same wave running")
			var rig: IllustratedRig = first.visual.get_child(0) as IllustratedRig
			tests.check(first.is_visible_in_tree() and not first.health_display.is_visible_in_tree()
				and not first.clickable.input_pickable and is_equal_approx(first.visual.modulate.a, 1.0)
				and rig.artwork.texture == DR.enemy_by_id("forest_goblin").defeated_texture,
				"A defeated enemy remains opaque in its authored resting pose, with no HP or input")
			tests.check(not first.aura.visible, "Defeating a glowing mob removes its aura with its HP display")
			tests.check(second.is_visible_in_tree() and is_equal_approx(second.visual.modulate.a, 1.0),
				"The living enemy stays fully visible")
			await story.answer()
			tests.check(story.battle.enemy_health[1] == 5 and first.is_visible_in_tree()
				and rig.artwork.texture == DR.enemy_by_id("forest_goblin").defeated_texture,
				"The next attack targets the survivor without restoring the defeated enemy's live pose")
			await story.answer()
			tests.check(story.battle.state == Constants.BattleState.VICTORY
				and first.is_visible_in_tree() and second.is_visible_in_tree(),
				"Both defeated poses remain behind the victory dialog")
			await story.capture("defeated-monsters-remain")
			await story.click(story.result_dialog().retry_button)
			await story.battle_idle()
			tests.check(story.battle.enemy_health[0] == 5 and story.battle.enemy_health[1] == 10
				and first.is_visible_in_tree() and second.is_visible_in_tree()
				and is_equal_approx(first.visual.modulate.a, 1.0) and is_equal_approx(second.visual.modulate.a, 1.0),
				"Retry restores both enemy slots with full opacity")
			tests.check(first.aura.is_visible_in_tree() and not second.aura.visible,
				"Retry restores only the aura selected by each mob's data")
		)

		await tests.it("charges an attack then spends it without answering the question", func() -> void:
			PD.player.skill_slot("attack").skill = DR.skill_by_id("mage_fireball")
			await story.start_battle(StoryBattle.training())
			var card: BattleSkillCard = story.skill_card("attack")
			tests.check(card.disabled, "A fresh attack card cannot be used before charging")
			await story.click(card)
			tests.check(story.skill_activations == 0, "Clicking an uncharged skill does nothing")
			for answer: int in 3:
				await story.answer()
			tests.check(not card.disabled and story.skill_activations == 0, "Three correct answers ready the skill without automatically casting it")
			await story.capture("charged-fireball")
			var question: LearningQuestion = story.battle.question
			await story.use_skill("attack")
			tests.check(story.battle.enemy_health[0] == 29 and story.battle.enemy_burn_turns[0] == 2, "Fireball deals 1.2 times five magic damage and applies its burn")
			tests.check(card.disabled and story.battle.charges[card.slot] == 0, "Using the skill spends its charge")
			tests.check(story.battle.turns == 3 and story.battle.question == question, "Skill use does not answer or replace the current question")
		)

		await tests.it("keeps accumulated summon charge after a mistake", func() -> void:
			PD.player.skill_slot("attack").skill = DR.skill_by_id("mage_fireball")
			PD.player.skill_slot("support").skill = DR.skill_by_id("common_heal")
			PD.player.skill_slot("ultimate").skill = DR.skill_by_id("warrior_blade_whirlwind")
			PD.player.skill_slot("tactic").skill = DR.skill_by_id("summoner_first_helper")
			await story.start_battle(StoryBattle.training())
			tests.check(story.battle_ui.skill_hand.cards.size() == 4, "The hand contains all four skill cards")
			for card: BattleSkillCard in story.battle_ui.skill_hand.cards:
				var screen: Rect2 = get_viewport().get_visible_rect()
				for corner: Vector2 in [Vector2.ZERO, Vector2(card.size.x, 0), card.size, Vector2(0, card.size.y)]:
					tests.check(screen.has_point(card.get_global_transform_with_canvas() * corner),
						"All four rotated card corners remain inside the viewport: " + card.name)
			var tactic: BattleSkillCard = story.skill_card("tactic")
			var attack: BattleSkillCard = story.skill_card("attack")
			var ultimate: BattleSkillCard = story.skill_card("ultimate")
			var support: BattleSkillCard = story.skill_card("support")
			tests.check(attack.global_position.x < ultimate.global_position.x
				and ultimate.global_position.x < tactic.global_position.x
				and tactic.global_position.x < support.global_position.x,
				"The hand displays attack, ultimate, buff/debuff and defensive support from left to right")
			for answer: int in 3:
				await story.answer()
			tests.check(tactic.disabled and story.battle.charges[tactic.slot] == 3, "Three correct answers leave the tactic one answer short")
			await story.answer(false)
			tests.check(story.battle.charges[tactic.slot] == 3, "A mistake keeps the tactic's accumulated correct answers")
			await story.answer()
			tests.check(not tactic.disabled, "The fourth correct answer makes the actual tactic control usable")
			await story.capture("four-skill-cards")
			await story.use_skill("tactic")
			tests.check(tactic.disabled and story.battle.charges[tactic.slot] == 0
				and story.battle.pet != null and story.battle.pet.health > 0,
				"Using the pet card consumes its charge and summons the pet")
		)

		await tests.it("summons a healer that strikes after each correct answer and heals", func() -> void:
			PD.player.skill_slot("attack").skill = DR.skill_by_id("mage_fireball")
			PD.player.skill_slot("tactic").skill = DR.skill_by_id("summoner_first_helper")
			await story.start_battle(StoryBattle.training())
			for answer: int in 3:
				await story.answer()
			tests.check(story.skill_card("tactic").disabled and not story.skill_card("attack").disabled,
				"Three correct answers ready the attacking card but leave the pet summon one answer short")
			await story.answer()
			tests.check(not story.skill_card("tactic").disabled, "The fourth correct answer readies the pet summon")
			await story.answer(false)
			await story.use_skill("tactic")
			tests.check(story.battle.pet != null and story.battle.pet.health == story.battle.pet.data.max_health,
				"The charged summon creates a living, full-health companion")
			var visual: BattleFighter = story.battle.get_node("%Pet") as BattleFighter
			tests.check(visual.visible, "Summoned pet is actually displayed on the battlefield")
			await story.capture("summoned-pet")
			await story.answer()
			tests.check(story.battle.player_health == PD.effective_stats.max_health and story.battle.enemy_health[0] == 24,
				"The first answer after summoning deals five panda damage plus one pet damage and heals the injured panda")
			await story.capture("healer-pet-helped-panda")
			var before: int = story.battle.enemy_health[0]
			await story.answer()
			tests.check(story.battle.enemy_health[0] == before - 6
				and story.battle.player_health == PD.effective_stats.max_health,
				"The pet still strikes after the next answer when the panda is already at full HP")
			await story.capture("healer-pet-strikes-at-full-health")
		)

		await tests.it("routes an incoming hit to the living pet instead of the panda", func() -> void:
			PD.player.max_health = 10
			PD.player.skill_slot("tactic").skill = StoryBattle.attacking_summon(DR.skill_by_id("summoner_first_helper"))
			story.refresh_player()
			await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(50, 2)])]))
			for answer: int in 4:
				await story.answer()
			await story.use_skill("tactic")
			var visual: BattleFighter = story.battle.pet_visual
			tests.check(visual.health_display.value_label.text == "11"
				and visual.health_display.accessibility_name == "Здоровье: 11 из 11",
				"The summoned companion displays its own eleven HP visually and accessibly")
			await story.answer(false)
			tests.check(story.battle.pet.health == 10 and story.battle.player_health == 10,
				"The eleven-HP pet takes minimum one damage through its own two defense instead of the player")
			tests.check(visual.is_visible_in_tree() and visual.health_display.value_label.text == "10"
				and visual.health_display.accessibility_name == "Здоровье: 10 из 11"
				and visual.health_display.tooltip_text.is_empty(),
				"The visible and accessible health update after interception without a hover popup")
			await story.capture("pet-intercepted-hit")
			var hit: BattleSimulationResult.HealthChanged = story.last_result.events[1] as BattleSimulationResult.HealthChanged
			tests.check(hit != null and hit.slot == Constants.BATTLE_PET_SLOT and hit.previous_health - hit.health == 1,
				"The simulation's health event identifies the pet as the victim")
		)

		await tests.it("upgrades a wounded pet and permits resummoning after death", func() -> void:
			PD.player.max_health = 27
			PD.player.physical_defense = 3
			var summon: SkillSlotData = PD.player.skill_slot("tactic").duplicate() as SkillSlotData
			summon.skill = StoryBattle.attacking_summon(DR.skill_by_id("summoner_first_helper"))
			summon.threshold = 1
			PD.player.skill_slots[4] = summon
			var boost: SkillSlotData = PD.player.skill_slot("attack").duplicate() as SkillSlotData
			boost.skill = StorySkills.pet_boost_attack()
			boost.threshold = 1
			PD.player.skill_slots[1] = boost
			story.refresh_player()
			await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(200, 6)])]))
			await story.answer()
			await story.use_skill("tactic")
			var visual: BattleFighter = story.battle.get_node("%Pet") as BattleFighter
			var rig: IllustratedRig = visual.visual.get_child(0) as IllustratedRig
			tests.check(visual.health_display.value_label.text == "11" and rig.artwork.texture == summon.skill.pet.actor.texture,
				"The summoned companion displays its health and selected artwork")
			tests.check(not visual.status_effects.is_visible_in_tree(),
				"The pet's own base stats do not clutter the display with buff badges")
			await story.use_skill("attack")
			tests.check(is_equal_approx(story.battle.pet.stat_value(Constants.CombatStat.STRENGTH), 4.5)
				and visual.status_effects.is_visible_in_tree(),
				"The pet-strength attack raises the pet's own strength by fifty percent and shows its paid buff")
			await story.answer(false)
			tests.check(story.battle.pet.health == 7 and visual.health_display.value_label.text == "7",
				"The pet loses four HP from strength six minus its own two defense")
			await story.answer(false)
			tests.check(story.battle.pet.health == 3 and visual.health_display.value_label.text == "3"
				and story.battle.player_health == 27,
				"Pet damage updates the same health display while leaving the protected player untouched")
			await story.answer()
			tests.check(not story.skill_card("tactic").disabled and story.battle.pet.health == 3,
				"Recharging the summon offers an upgrade even while the first form is wounded")
			await story.use_skill("tactic")
			rig = visual.visual.get_child(0) as IllustratedRig
			tests.check(story.battle.pet.form == 1 and story.battle.pet.health == 4
				and visual.health_display.value_label.text == "4"
				and visual.health_display.accessibility_name == "Здоровье: 4 из 12"
				and visual.health_display.tooltip_text.is_empty()
				and rig.artwork.texture == summon.skill.pet.upgrades[0].texture
				and visual.status_effects.is_visible_in_tree()
				and is_equal_approx(story.battle.pet.stat_value(Constants.CombatStat.STRENGTH), 6.0),
				"The real upgrade changes artwork and form bases while preserving eight wounds and the visible buff")
			await story.capture("pet-second-form-with-buff")
			tests.check(story.skill_card("tactic").disabled and story.battle.charges[story.skill_card("tactic").slot] == 0,
				"Upgrading spends the summon charge instead of offering another immediate form")
			await story.answer()
			await story.answer(false)
			tests.check(story.battle.pet == null and not visual.is_visible_in_tree()
				and story.battle.player_health == 27,
				"The common actor-defeat path hides the pet without transferring excess damage")
			await story.use_skill("tactic")
			rig = visual.visual.get_child(0) as IllustratedRig
			tests.check(story.battle.pet.health == 11 and rig.artwork.texture == summon.skill.pet.actor.texture
				and visual.is_visible_in_tree(), "After defeat, the charged summon creates a new pet with the same authored artwork")
			for hit: int in 3:
				await story.answer(false)
			await story.answer(false)
			tests.check(story.battle.player_health == 24 and not visual.is_visible_in_tree(),
				"The next enemy action targets the remaining player without reviving the pet visual")
		)

		await tests.it("uses a damaging enhancement without a pet or phantom recipient", func() -> void:
			PD.player.skill_slot("attack").skill = StorySkills.pet_boost_attack(0.8, true)
			await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(200)])]))
			for answer: int in 3:
				await story.answer()
			tests.check(story.battle.pet == null and not story.skill_card("attack").disabled,
				"The real damaging pet-enhancement card is enabled without a summoned pet")
			await story.use_skill("attack")
			tests.check(story.battle.enemy_health[0] == 181 and story.battle.pet == null
				and not story.battle.pet_visual.is_visible_in_tree()
				and (story.last_result.events[0] as BattleSimulationResult.SkillUsed).target_slots == [0],
				"Clicking the mixed card deals its four damage and completes playback without a phantom pet")
			await story.capture("mixed-attack-without-pet")
		)

		await tests.it("protects a wounded final support form without replacing or healing it", func() -> void:
			PD.player.max_health = 30
			var summon: SkillSlotData = PD.player.skill_slot("tactic").duplicate() as SkillSlotData
			summon.skill = DR.skill_by_id("summoner_first_helper")
			summon.threshold = 1
			PD.player.skill_slots[4] = summon
			story.refresh_player()
			await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(500, 8)])]))
			for form: int in 3:
				await story.answer()
				await story.use_skill("tactic")
			await story.answer(false)
			await story.answer(false)
			await story.answer()
			var wounded: BattleCombatantState = story.battle.pet.snapshot()
			tests.check(wounded.form == 2 and wounded.health > 0 and wounded.health < wounded.data.max_health
				and not story.skill_card("tactic").disabled,
				"A wounded third-form pet keeps its recharged real summon control enabled")
			await story.use_skill("tactic")
			var visual: BattleFighter = story.battle.pet_visual
			var rig: IllustratedRig = visual.visual.get_child(0) as IllustratedRig
			var badge: StatusBadge = _status_badge(visual, SkillText.EFFECT_ICONS[SkillEffectData.Kind.SHIELD])
			tests.check(story.battle.pet.form == 2 and story.battle.pet.health == wounded.health
				and visual.health_display.value_label.text == str(wounded.health)
				and rig.artwork.texture == summon.skill.pet.upgrades[1].texture
				and story.battle.pet.shield_amount() == 8 and story.battle.pet.timed_statuses().is_empty(),
				"Final-form support playback keeps the same wounds and artwork and grants eight shield HP instead of unused attack buffs")
			await _check_shield_ring(badge, 1.0)
			await story.capture("pet-third-form-protected")
			await story.answer(false)
			tests.check(story.battle.pet.health == wounded.health and story.battle.pet.shield_amount() == 3,
				"The support pet's defense reduces eight damage to five, leaving three shield HP")
			await _check_shield_ring(badge, 3.0 / 8.0)
			await story.capture("pet-shield-partly-spent")
			await story.answer(false)
			tests.check(not visual.status_effects.is_visible_in_tree() and story.battle.pet.shield_amount() == 0
				and story.battle.pet.health == wounded.health - 2,
				"The next five damage spends the last three shield HP and wounds the pet for two without a free new shield")
		)

		await tests.it("shows applied poison ticking and disappearing from the HUD", func() -> void:
			var enemy: EnemyData = StoryBattle.enemy()
			enemy.skills = [StoryBattle.poison_attack()]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			await story.answer(false)
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 1 and story.battle.player_poison_turns == 2, "Enemy's skill wounds the player and applies two turns of poison")
			var badge: StatusBadge = _player_status_badge(SkillText.effect_icon(enemy.skills[0].effects[1]))
			tests.check(badge != null and badge.accessibility_name.ends_with("Осталось 2 из 2 ответов"),
				"The poison badge over the panda shows the actual two-tick status")
			await story.capture("enemy-poison")
			await story.answer()
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 2 and story.battle.player_poison_turns == 1, "Poison deals one damage on the following answer")
			await story.answer()
			await story.until(func() -> bool: return not story.battle.player.status_effects.visible,
				"The expired poison badge completes its retirement")
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 3 and story.battle.player_poison_turns == 0
				and not story.battle.player.status_effects.visible, "Second poison tick expires the effect and clears its badge")
		)

		await tests.it("spends shield HP and carries excess damage through to visible health", func() -> void:
			var shield: SkillData = DR.skill_by_id("forest_ward").duplicate() as SkillData
			shield.effects = [StorySkills.shield_effect(8, SkillEffectData.Target.SELF)]
			PD.player.skill_slot("support").skill = shield
			PD.player.max_health = 20
			story.refresh_player()
			await story.start_battle(StoryBattle.level([StoryBattle.wave([StoryBattle.enemy(100, 3)])]))
			var support: BattleSkillCard = story.skill_card("support")
			for answer: int in 3:
				await story.answer(false)
			await story.use_skill("support")
			var badge: StatusBadge = _player_status_badge(SkillText.effect_icon(shield.effects[0]))
			tests.check(story.battle.shield == 8 and story.battle.charges[support.slot] == 0 and support.disabled
				and badge != null and badge.accessibility_name.contains("8 из 8"),
				"The charged support grants eight shield HP with an accessible capacity and no visible number")
			await _check_shield_ring(badge, 1.0)
			await story.capture("forest-ward-eight-hp")
			for hit: int in 2:
				await story.answer(false)
				tests.check(story.battle.player_health == 11 and story.battle.shield == 8 - (hit + 1) * 3
					and story.battle.charges[support.slot] == hit + 1 and support.disabled,
					"Each three-damage attack spends three shield HP and charges support once")
				await _check_shield_ring(badge, float(8 - (hit + 1) * 3) / 8.0)
			await story.capture("forest-ward-two-hp-left")
			await story.answer(false)
			var absorbed: BattleSimulationResult.DamageAbsorbed = story.last_result.events[1] as BattleSimulationResult.DamageAbsorbed
			tests.check(absorbed != null and absorbed.slot == Constants.BATTLE_PLAYER_SLOT and absorbed.amount == 2,
				"The level receives two absorbed HP, not a count of blocked attacks")
			tests.check(story.battle.player_health == 10 and story.battle_ui.panda_data.health == 10 and story.battle.shield == 0
				and not badge.is_visible_in_tree()
				and not support.disabled and story.battle.charges[support.slot] == 3,
				"The third hit spends the final two shield HP, deals one visible health damage and readies support")
			await story.capture("forest-ward-pierced")
			await story.use_skill("support")
			tests.check(story.battle.shield == 8 and story.battle.player_health == 10
				and story.battle.charges[support.slot] == 0,
				"Reapplying restores eight shield HP without healing lost health or giving a free charge")
			await _check_shield_ring(badge, 1.0)
		)

		await tests.it("shows enemy squad shields filling draining and disappearing independently", func() -> void:
			var guard: EnemyData = StoryBattle.enemy(40)
			guard.skills = [StorySkills.skill("fixture_squad_guard", [
				StorySkills.shield_effect(10, SkillEffectData.Target.ALL_ALLIES)])]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([guard, StoryBattle.enemy(40)])]))
			await story.answer(false)
			var shield_icon: Texture2D = SkillText.EFFECT_ICONS[SkillEffectData.Kind.SHIELD]
			var first: StatusBadge = _status_badge(story.battle.enemies[0], shield_icon)
			var second: StatusBadge = _status_badge(story.battle.enemies[1], shield_icon)
			tests.check(story.battle.player_health == PD.effective_stats.max_health,
				"The enemy spends its action protecting its squad, not secretly damaging the panda")
			await _check_shield_ring(first, 1.0)
			await _check_shield_ring(second, 1.0)
			await story.capture("enemy-squad-shields-full")
			await story.answer()
			tests.check(story.battle.enemy_health[0] == 40 and story.battle.enemy_health[1] == 40,
				"A correct answer damages the first enemy's shield without changing either health value")
			await _check_shield_ring(first, 0.5)
			await _check_shield_ring(second, 1.0)
			await story.capture("enemy-shields-independent")
			await story.answer()
			tests.check(not first.is_visible_in_tree() and story.battle.enemies[1].status_effects.is_visible_in_tree(),
				"Exhausting one shield hides only its badge and leaves the other enemy protected")
			await _check_shield_ring(second, 1.0)
			await story.answer(false)
			await story.answer(false)
			await _check_shield_ring(first, 1.0)
			await _check_shield_ring(second, 1.0)
			await story.capture("enemy-shields-reapplied")
		)

		await tests.it("freezes one enemy without stopping the others", func() -> void:
			PD.player.skill_slot("ultimate").skill = DR.skill_by_id("mage_ice_storm")
			await story.start_battle(StoryBattle.level([
				StoryBattle.wave([StoryBattle.enemy(), StoryBattle.enemy()])]))
			for answer_index: int in PD.player.skill_slot("ultimate").threshold:
				await story.answer()
			await story.use_skill("ultimate")
			var badge: Texture2D = preload("res://assets/battle/icons/skills/ice.png")
			tests.check(_status_badge(story.battle.enemies[0], badge) != null
				and _status_badge(story.battle.enemies[1], badge) == null and _player_status_badge(badge) == null,
				"The whirlpool places the freeze badge only on its selected enemy")
			await story.capture("single-enemy-freeze")
			var health: int = story.battle.player_health
			var retaliation: Array[BattleSimulationResult.Event] = []
			await story.answer(false)
			retaliation.append_array(story.last_result.events)
			await story.answer(false)
			retaliation.append_array(story.last_result.events)
			tests.check(retaliation.any(func(event: BattleSimulationResult.Event) -> bool:
				return event is BattleSimulationResult.SkillUsed and (event as BattleSimulationResult.SkillUsed).source_slot == 1
			) and story.battle.player_health == health - 1, "The other enemy still attacks the panda")
			tests.check(retaliation.any(func(event: BattleSimulationResult.Event) -> bool:
				return event is BattleSimulationResult.ActionBlocked and (event as BattleSimulationResult.ActionBlocked).source_slot == 0
			)
				and _status_badge(story.battle.enemies[0], badge) == null,
				"The frozen enemy skips its own action and its one-charge freeze expires")
		)

		await tests.it("mass freeze marks each enemy and stops each next action", func() -> void:
			PD.player.skill_slot("ultimate").skill = DR.skill_by_id("demon_zoo_all_seeing_eye")
			await story.start_battle(StoryBattle.level([
				StoryBattle.wave([StoryBattle.enemy(), StoryBattle.enemy()])]))
			for answer_index: int in PD.player.skill_slot("ultimate").threshold:
				await story.answer()
			var enemy_health: Array[int] = story.battle.enemy_health
			await story.use_skill("ultimate")
			var ice: Texture2D = preload("res://assets/battle/icons/skills/ice.png")
			tests.check(_status_badge(story.battle.enemies[0], ice) != null
				and _status_badge(story.battle.enemies[1], ice) != null and _player_status_badge(ice) == null,
				"The ultimate shows freeze on both monsters and never on the panda")
			tests.check(story.battle.enemy_health[0] < enemy_health[0] and story.battle.enemy_health[1] < enemy_health[1],
				"The ultimate still damages both enemies")
			var state: BattleSimulationState = story.battle.simulation.snapshot()
			tests.check(state.enemies[0].status_turns(SkillEffectData.Kind.BURN) > 0
				and state.enemies[1].status_turns(SkillEffectData.Kind.BURN) > 0,
				"The same two enemies are also burned")
			await story.capture("mass-enemy-freeze")
			var health: int = story.battle.player_health
			for index: int in 2:
				await story.answer(false)
				var blocked: BattleSimulationResult.ActionBlocked = story.last_result.events[0] as BattleSimulationResult.ActionBlocked
				tests.check(blocked != null and blocked.source_slot == index and story.battle.player_health == health
					and _status_badge(story.battle.enemies[index], ice) == null,
					"Each enemy skips its own action and loses its badge independently")
			await story.answer(false)
			tests.check(story.battle.player_health == health - 1, "Enemies resume attacking after their own freeze expires")
		)

		await tests.it("opens the next wave with fresh enemies and the same player wounds", func() -> void:
			var data: CampaignLevelData = StoryBattle.level([
				StoryBattle.wave([StoryBattle.enemy(5)]), StoryBattle.wave([StoryBattle.enemy(10)])])
			await story.start_battle(data)
			await story.answer(false)
			await story.answer()
			tests.check(story.battle.wave_index == 1 and story.battle.waves_completed == 1, "Defeating the first wave advances to the second")
			tests.check(story.battle.enemy_health[0] == 10 and story.battle.player_health == PD.effective_stats.max_health - 1, "New wave brings fresh enemies but does not heal the player")
			tests.check(story.result_dialog() == null, "Intermediate wave does not show a victory result")
			var visual: BattleFighter = story.battle.get_node("%Enemy1") as BattleFighter
			tests.check(visual.is_visible_in_tree() and is_equal_approx(visual.visual.modulate.a, 1.0),
				"A new wave reuses the defeated enemy slot without retaining its hidden state")
			await story.capture("second-wave")
		)

		await tests.it("starts with subagents and refills a defeated position only on the boss's turn", func() -> void:
			PD.player.max_health = 30
			story.refresh_player()
			var boss: EnemyData = DR.enemy_by_id("computer_boss_1").duplicate() as EnemyData
			boss.max_health = 100
			var mini: EnemyData = DR.enemy_by_id("computer_mini_claude_2").duplicate() as EnemyData
			mini.max_health = 5
			mini.physical_defense = 0
			mini.strength = 1
			mini.skills = [DR.skill_by_id("warrior_strike")]
			var summon: SkillData = boss.skills[0].duplicate() as SkillData
			summon.enemy_summon = EnemySummonData.new()
			summon.enemy_summon.variants = [mini]
			summon.enemy_summon.count = 4
			boss.skills = [summon]
			var data: CampaignLevelData = DR.level_by_id("computer_boss").duplicate() as CampaignLevelData
			StoryBattle.set_waves(data, [StoryBattle.wave([boss, mini, mini, mini, mini])])
			await story.start_battle(data)
			tests.check(story.battle.alive_count() == 5 and story.battle.enemy_data(0) == mini
				and story.battle.enemy_data(3) == mini and story.battle.enemy_data(4) == boss,
				"The real battle starts with the boss and four subagents before any mistake")
			await story.capture("claude-opening-subagents")
			await story.answer()
			var first: BattleFighter = story.battle.enemies[0]
			tests.check(not first.health_display.is_visible_in_tree() and story.battle.alive_count() == 4,
				"The correct answer leaves one defeated subagent resting beside its living allies")
			for guard_action: int in 3:
				await story.answer(false)
				tests.check(story.battle.alive_count() == 4 and not first.health_display.is_visible_in_tree()
					and (story.last_result.events[0] as BattleSimulationResult.SkillUsed).source_slot == guard_action + 1,
					"Each living subagent takes its own attack without refilling the defeated position")
			await story.capture("claude-vacancy-before-boss-turn")
			var before_summon: int = story.battle.player_health
			await story.answer(false)
			tests.check(story.battle.alive_count() == 5 and story.battle.enemy_health[0] == 5
				and first.is_visible_in_tree() and first.health_display.is_visible_in_tree()
				and story.battle.player_health == before_summon
				and (story.last_result.events[0] as BattleSimulationResult.SkillUsed).skill == summon,
				"Only the boss's queued summon turn restores the defeated subagent, without also attacking")
			var rig: IllustratedRig = first.visual.get_child(0) as IllustratedRig
			tests.check(rig.artwork.texture == mini.texture and is_equal_approx(first.visual.modulate.a, 1.0)
				and not story.battle_ui.answers.buttons[0].disabled,
				"Spawn playback restores the live mini artwork and re-enables answer controls")
			await story.capture("claude-first-summon")
			await story.answer()
			tests.check(rig.artwork.texture == mini.defeated_texture
				and not first.health_display.is_visible_in_tree() and story.battle.enemy_money_earned == 0,
				"Defeating a summoned mini shows its intact resting pose without an extra coin reward")
			for guard_action: int in 3:
				await story.answer(false)
				tests.check(story.battle.alive_count() == 4, "The vacancy persists throughout the guards' next round")
			await story.answer(false)
			rig = first.visual.get_child(0) as IllustratedRig
			tests.check(story.battle.alive_count() == 5 and rig.artwork.texture == mini.texture
				and first.health_display.is_visible_in_tree() and story.result_dialog() == null,
				"The boss's next summon restores the same slot again without a stale defeated pose or premature result dialog")
			await story.capture("claude-refilled-slot")
		)

		await tests.it("presents the next boss form instead of a premature victory", func() -> void:
			var boss: EnemyData = DR.enemy_by_id("forest_boss").duplicate() as EnemyData
			var second: EnemyData = DR.enemy_by_id("forest_phase_2").duplicate() as EnemyData
			var third: EnemyData = DR.enemy_by_id("forest_phase_3").duplicate() as EnemyData
			second.aura_path = DR.enemy_by_id("district_phase_3").aura_path
			for form: EnemyData in [boss, second, third]:
				form.max_health = 5
				form.physical_defense = 0
				form.strength = 1
				form.skills = [DR.skill_by_id("warrior_strike")]
			await story.start_battle(StoryBattle.level([
				StoryBattle.wave([boss]), StoryBattle.wave([second]), StoryBattle.wave([third])]))
			tests.check(story.battle_ui.battle_progress.total == 3, "The boss HUD displays three real wave marks")
			var slot: int = story.enemy_slot("forest_boss")
			if not tests.check(slot >= 0, "Boss is present in the battle"):
				return
			var visual: BattleFighter = story.battle.enemies[slot]
			tests.check(not visual.aura.visible, "The first boss form has no aura when none is authored")
			await story.answer(false)
			await story.answer()
			var current: EnemyData = story.battle.enemy_data(slot)
			tests.check(current != null and current.id == "forest_phase_2"
				and story.battle.player_health == PD.effective_stats.max_health - 1 and story.battle.wave_index == 1,
				"First defeat starts the second wave without healing the player")
			tests.check(story.battle.enemy_money_earned == 0 and story.result_dialog() == null, "Intermediate form gives neither final bounty nor victory")
			tests.check(visual.is_visible_in_tree() and is_equal_approx(visual.visual.modulate.a, 1.0),
				"The boss's next form remains fully visible")
			tests.check(visual.aura.is_visible_in_tree() and visual.aura.shape.texture == second.aura.texture,
				"The incoming form activates its own data-selected aura")
			await story.capture("boss-second-form")
			await story.answer()
			current = story.battle.enemy_data(slot)
			tests.check(current != null and current.id == "forest_phase_3"
				and story.battle.player_health == PD.effective_stats.max_health - 1 and story.battle.wave_index == 2,
				"Second defeat starts the third wave without healing")
			tests.check(not visual.aura.visible, "Changing to a form without an aura clears the previous form's effect")
			await story.answer()
			tests.check(story.battle.state == Constants.BattleState.VICTORY and story.result_dialog() != null, "Only defeating the final form completes the battle")
			tests.check(story.battle.enemy_money_earned == third.money_reward, "Only the last form gives the boss bounty")
			var rig: IllustratedRig = visual.visual.get_child(0) as IllustratedRig
			tests.check(visual.is_visible_in_tree() and rig.artwork.texture == third.defeated_texture
				and not visual.health_display.is_visible_in_tree(), "The final defeated boss remains behind the result dialog")
			await story.capture("boss-final-defeated")
		)

		await tests.it("keeps boss and guard statuses independent", func() -> void:
			var authored: BattleContent = DR.level_by_id("forest_boss").load_battle()
			tests.check(authored.waves.size() == 3 and authored.waves[0].enemies.size() == 3,
				"The authored boss encounter has three phases and opens with two ordinary guards")
			var pack: Array[EnemyData] = []
			var guards: int = 0
			for source: EnemyData in authored.waves[2].enemies:
				var actor: EnemyData = source.duplicate() as EnemyData
				actor.skills = [_party_status_skill(actor.role != Constants.EnemyRole.BOSS and guards == 1)]
				if actor.role != Constants.EnemyRole.BOSS:
					guards += 1
				pack.append(actor)
			await story.start_battle(StoryBattle.level([StoryBattle.wave(pack)]))
			var goblin: int = story.enemy_slot("forest_goblin")
			var boss: int = story.enemy_slot("forest_phase_3")
			if not tests.check(story.battle.alive_count() == 5 and goblin >= 0
				and story.enemy_slot("forest_mushroom_round") >= 0 and boss == 4,
				"One focused wave displays the authored boss with four ordinary zone guards"):
				return
			var before: int = story.battle.enemy_health[goblin]
			await story.answer()
			var attack: BattleSimulationResult.SkillUsed = story.last_result.events[0] as BattleSimulationResult.SkillUsed
			tests.check(story.battle.enemy_health[goblin] < before and story.battle.enemy_health[boss] == 33
				and attack != null and attack.target_slots == [goblin],
				"The real answer targets and damages the ordinary guard independently of the boss")
			await story.answer(false)
			_check_status_panels(4)
			await story.answer(false)
			_check_status_panels(6)
			await story.capture("boss-party-six-statuses")
		)

		await tests.it("retries a defeat with fresh actors and charges", func() -> void:
			story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50, 2)])
			await story.open_map()
			await story.play_level("forest_nouns")
			for answer: int in 5:
				await story.answer(false)
			tests.check(story.battle.state == Constants.BattleState.DEFEAT and story.battle.player_health == 0, "Lethal counterattack ends the attempt in defeat")
			tests.check(story.battle.reward.rating == Constants.LevelState.UNLOCKED
				and PD.campaign.level_state("forest_nouns") == Constants.LevelState.UNLOCKED
				and not PD.campaign.is_level_unlocked("forest_adjectives"), "Defeat does not mark the lesson complete or open the next lesson")
			await story.capture("defeat")
			var attempt: BattleSimulation = story.battle.simulation
			var result: BattleResultDialog = story.result_dialog()
			tests.check(not result.accuracy_meter.is_visible_in_tree(), "Defeat does not play the victory meter")
			await story.click(result.retry_button)
			await story.battle_idle()
			tests.check(story.battle.simulation != attempt and story.battle.player_health == PD.effective_stats.max_health, "Retry starts a new simulation at full initial health")
			tests.check(story.battle.turns == 0 and story.battle.simulation.snapshot().turn_number == 0
				and story.battle.pet == null and story.battle.charges == [0, 0, 0, 0, 0], "Retry carries over no turns, charges, pet or applied skills")
			tests.check(not get_tree().paused and story.result_dialog() == null, "Retry dismisses the result modal and unlocks play")
		)

		await tests.it("does not tick statuses when using a charged skill", func() -> void:
			var support: SkillSlotData = PD.player.skill_slot("support").duplicate() as SkillSlotData
			support.skill = DR.skill_by_id("common_heal")
			support.threshold = 1
			PD.player.skill_slots[2] = support
			var enemy: EnemyData = StoryBattle.enemy()
			enemy.skills = [StoryBattle.poison_attack()]
			await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
			await story.answer(false)
			var question: LearningQuestion = story.battle.question
			var card: BattleSkillCard = story.skill_card("support")
			tests.check(not card.disabled and story.battle.player_health == PD.effective_stats.max_health - 1 and story.battle.player_poison_turns == 2,
				"The enemy poisons the player and readies the prepared support card")
			story.press(card)
			tests.check(story.battle.state == Constants.BattleState.RESOLVING
				and story.battle.simulation.snapshot().turn_number == 2,
				"The entire skill turn is computed while its animation is still running")
			tests.check(story.battle_ui.answers.buttons[0].disabled and card.disabled,
				"Answers and skills remain locked during event playback")
			var result: BattleSimulationResult = story.last_result
			var healing: BattleSimulationResult.HealthChanged = result.events[1] as BattleSimulationResult.HealthChanged
			tests.check(healing != null and healing.previous_health == PD.effective_stats.max_health - 1 and healing.health == PD.effective_stats.max_health
				and healing.cause == SkillEffectData.Kind.HEAL and result.events.size() == 2,
				"The level receives only the selected skill and its healing event, without an unrelated poison tick")
			story.press(story.battle_ui.answers.buttons[0])
			tests.check(story.battle.simulation.snapshot().turn_number == 2,
				"A second click during playback cannot execute another simulation turn")
			await story.capture("skill-healing-playback")
			await story.battle_idle()
			tests.check(story.battle.player_health == PD.effective_stats.max_health and story.battle.player_poison_turns == 2
				and story.battle.turns == 1 and story.battle.question == question,
				"A support skill neither ticks poison nor answers or replaces the question")
			var poison: StatusBadge = _player_status_badge(SkillText.effect_icon(enemy.skills[0].effects[1]))
			tests.check(story.battle_ui.panda_data.health == PD.effective_stats.max_health and poison != null
				and poison.accessibility_name.ends_with("Осталось 2 из 2 ответов"),
				"The HUD shows healed HP and the panda's badge retains the unchanged poison duration")
			await story.capture("skill-poison-and-heal")
			await story.answer()
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 1 and story.battle.player_poison_turns == 1,
				"The next ordinary player attack triggers the first poison tick")
			await story.answer()
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 2 and story.battle.player_poison_turns == 0,
				"The second ordinary player attack triggers the final poison tick and clears its duration")
			await story.answer()
			tests.check(story.battle.player_health == PD.effective_stats.max_health - 2,
				"Later ordinary player attacks have no poison damage")
		)

		await tests.it("restarts with clean enemies after applying debuffs", func() -> void:
			PD.player.skill_slot("attack").threshold = 1
			PD.player.skill_slot("attack").skill = StorySkills.skill("fixture_restart_debuffs", [
				StorySkills.damage(1.0, SkillEffectData.Kind.POISON, 4),
				StorySkills.effect(SkillEffectData.Kind.FREEZE, 2)])
			await story.start_battle(StoryBattle.level([
				StoryBattle.wave([StoryBattle.enemy(10)]), StoryBattle.wave([StoryBattle.enemy(20)])]))
			await story.answer()
			await story.use_skill("attack")
			var enemy: BattleFighter = story.battle.enemies[0]
			var ice: Texture2D = preload("res://assets/battle/icons/skills/ice.png")
			tests.check(enemy.status_effects.is_visible_in_tree()
				and story.battle.simulation.snapshot().enemies[0].status_turns(SkillEffectData.Kind.POISON) == 4,
				"The first enemy is visibly poisoned before restarting")
			tests.check(_player_status_badge(ice) == null and _status_badge(enemy, ice) != null,
				"The freeze badge is visible on the frozen enemy before restarting")
			await story.click(story.battle_ui.menu_button)
			var pause: BaseDialog = story.battle.dialog_manager.current_dialog
			if not tests.check(pause != null, "Pause menu opens in the middle of the poisoned round"):
				return
			await story.click(pause.get_node("%RestartButton") as Button)
			await story.battle_idle()
			tests.check(story.battle.wave_index == 0 and story.battle.enemy_health[0] == 10
				and not story.battle.enemies[0].status_effects.is_visible_in_tree() and _player_status_badge(ice) == null,
				"The restarted wave shows full HP and no badges carried from the previous attempt")
			await story.answer()
			tests.check(story.battle.wave_index == 0 and story.battle.enemy_health[0] == 5,
				"The first hit after restart does not also trigger the discarded poison")
			await story.answer()
			tests.check(story.battle.wave_index == 1 and story.battle.enemy_health[0] == 20
				and not story.battle.enemies[0].status_effects.is_visible_in_tree(),
				"The following wave also starts with a clean enemy")
			await story.capture("restart-clears-enemy-debuffs")
		)

		await tests.it("cancels playback when restarting through the pause menu", func() -> void:
			await story.start_battle(StoryBattle.training())
			var attempt: BattleSimulation = story.battle.simulation
			var correct: int = story.battle.correct_slot
			story.press(story.battle_ui.answers.buttons[correct])
			tests.check(story.battle.state == Constants.BattleState.RESOLVING
				and attempt.snapshot().enemies[0].health == 45,
				"The answer is already simulated while its attack is being displayed")
			story.press(story.battle_ui.menu_button)
			await story.frames()
			var pause: BaseDialog = story.battle.dialog_manager.current_dialog
			if not tests.check(pause != null and get_tree().paused, "The real pause menu interrupts attack playback"):
				return
			await story.click(pause.get_node("%RestartButton") as Button)
			await story.battle_idle()
			tests.check(story.battle.simulation != attempt and story.battle.simulation.snapshot().turn_number == 0
				and story.battle.enemy_health[0] == 50 and story.battle.turns == 0,
				"Restart cancels old animation and creates a fresh simulation")
			await story.answer()
			tests.check(story.battle.simulation.snapshot().turn_number == 1 and story.battle.enemy_health[0] == 45
				and attempt.snapshot().turn_number == 1 and attempt.snapshot().enemies[0].health == 45,
				"The new answer runs once; discarded playback cannot advance either simulation")
			await story.capture("restart-during-action")
		)

	)
	await tests.finish()


func _player_status_badge(texture: Texture2D) -> StatusBadge:
	return _status_badge(story.battle.player, texture)


func _status_badge(fighter: BattleFighter, texture: Texture2D) -> StatusBadge:
	for child: Node in fighter.status_effects.statuses.get_children():
		var badge: StatusBadge = child as StatusBadge
		if badge.is_visible_in_tree() and badge.icon.texture == texture:
			return badge
	return null


func _check_shield_ring(badge: StatusBadge, expected: float) -> void:
	if not tests.check(badge != null and badge.is_visible_in_tree(), "A protected fighter shows its shield icon"):
		return
	await story.until(func() -> bool:
		return is_equal_approx(float(badge.duration_material.get_shader_parameter("progress")), expected),
		"The shield ring settles at its remaining HP fraction")
	tests.check(float(badge.duration_material.get_shader_parameter("inner_radius")) > 0.0,
		"Remaining shield HP fill a ring around the unchanged PNG, not a sector over the icon")
	tests.check(badge.find_children("*", "Label").is_empty() and badge.tooltip_text.is_empty(),
		"The shield badge contains no visible number or hover popup")


func _party_status_skill(periodic: bool) -> SkillData:
	var skill: SkillData = DR.skill_by_id("warrior_strike").duplicate() as SkillData
	skill.id = "fixture_party_periodic" if periodic else "fixture_party_modifiers"
	skill.ordinary_attack = false
	skill.ranged = true
	skill.effects = []
	if periodic:
		for kind: SkillEffectData.Kind in [SkillEffectData.Kind.POISON, SkillEffectData.Kind.BURN]:
			var effect: SkillEffectData = SkillEffectData.new()
			effect.id = "fixture_periodic_%d" % kind
			effect.display_name = "Periodic status"
			effect.kind = kind
			effect.target = SkillEffectData.Target.ALL_ALLIES
			effect.damage_multiplier = 0.1
			effect.duration = 4
			skill.effects.append(effect)
	else:
		var stats: Array[Constants.CombatStat] = [Constants.CombatStat.STRENGTH,
			Constants.CombatStat.PHYSICAL_DEFENSE, Constants.CombatStat.MAGIC,
			Constants.CombatStat.MAGIC_DEFENSE]
		for index: int in stats.size():
			var effect: SkillEffectData = SkillEffectData.new()
			effect.id = "fixture_modifier_%d" % index
			effect.display_name = "Stat modifier"
			effect.kind = SkillEffectData.Kind.MODIFY_STAT
			effect.target = SkillEffectData.Target.ALL_ALLIES
			effect.stat_change_fraction = 0.3
			effect.duration = 4
			effect.modified_stat = stats[index]
			effect.modifier_sign = 1 if index < 2 else -1
			skill.effects.append(effect)
	return skill


func _check_status_panels(count: int) -> void:
	var snapshot: BattleSimulationState = story.battle.simulation.snapshot()
	for index: int in story.battle.enemies.size():
		var fighter: BattleFighter = story.battle.enemies[index]
		if not fighter.is_visible_in_tree():
			continue
		var grid: GridContainer = fighter.status_effects.statuses
		var badges: int = 0
		for child: Node in grid.get_children():
			var badge: StatusBadge = child as StatusBadge
			if not badge.visible:
				continue
			badges += 1
		tests.check(badges == count and snapshot.enemies[index].timed_statuses().size() == count,
			"Every living enemy shows the actual timed effects from real counterattack playback")
		var panel: Rect2 = grid.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, grid.size)
		for other: BattleFighter in story.battle.enemies:
			var hp: HealthDisplay = other.health_display
			if not hp.is_visible_in_tree():
				continue
			var health: Rect2 = hp.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hp.size)
			tests.check(not panel.intersects(health), "A status panel overlaps no fighter's HP card")
		for button: Button in story.battle_ui.answers.buttons:
			var answer_bounds: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
			tests.check(not panel.intersects(answer_bounds), "The six-enemy formation keeps status rows below the answer controls")
