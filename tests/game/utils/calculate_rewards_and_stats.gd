extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- State ---

var _budget: SkillBudget = SkillBudget.new()

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	_check_equipment_bonus()
	_check_magic_equipment_bonus()
	_check_defense_reduces_damage()
	_check_whole_hp_rounding()
	_check_shield_after_defense()
	_check_keep_best_rating()
	_check_new_island_is_queued_once()
	_check_reward_for_accuracy()
	_check_effect_budgets()
	_check_rarity_budgets()
	_check_summon_slot()
	_check_final_form_summon_text_and_budget()
	_check_skill_damage_multipliers()
	_check_damage_symbols()
	_check_player_facing_skill_text()
	_check_enemy_skill_text()
	_check_modifier_icons_and_targets()
	_check_modifiers_only_change_stats()
	_check_whole_stat_text()
	await story.finish()


func _check_final_form_summon_text_and_budget() -> void:
	var summon: SkillData = preload("res://game_data/skill/district/yard_pigeon.tres")
	var buffs: SkillData = SkillData.new()
	buffs.effects = summon.pet.final_form_effects
	story.check(_budget.cost(summon) == 200.0 and _budget.cost(buffs) == 200.0,
		"Summoning and its conditional two-stat final-form empowerment each cost 200 points, not a combined 400")
	var description: String = SkillText.behavior(summon)
	story.check(description.contains("третьей форме") and description.contains("сила +50% на 2 хода")
		and description.contains("интеллект +50% на 2 хода"),
		"The summon description explains both final-form buff amounts and their duration from authored effect data")


func _check_equipment_bonus() -> void:
	var player: PlayerData = PlayerData.new()
	player.strength = 5
	var hand: EquipmentSlotData = EquipmentSlotData.new()
	hand.kind = Constants.EquipmentSlotKind.HAND
	hand.item_id = "club"
	player.equipment_slots = [hand]
	var club: ItemData = ItemData.new()
	club.slot = Constants.EquipmentSlotKind.HAND
	club.strength_bonus = 2
	story.check(CampaignBalance.effective_stats(player, {"club": club}).strength == 7, "Five base strength plus two from equipment equals seven")
	hand.item_id = ""
	story.check(CampaignBalance.effective_stats(player, {"club": club}).strength == 5, "Removing equipment removes its bonus")
	story.check(player.strength == 5 and club.strength_bonus == 2, "Calculation never rewrites base stats or shared item data")


func _check_magic_equipment_bonus() -> void:
	var player: PlayerData = PlayerData.new()
	player.magic = 5
	var hand: EquipmentSlotData = EquipmentSlotData.new()
	hand.kind = Constants.EquipmentSlotKind.HAND
	hand.item_id = "focus"
	player.equipment_slots = [hand]
	var focus: ItemData = ItemData.new()
	focus.slot = Constants.EquipmentSlotKind.HAND
	focus.magic_bonus = 2
	story.check(CampaignBalance.effective_stats(player, {"focus": focus}).magic == 7,
		"Five base magic plus two equipment magic supplies seven magic to spells and pet scaling")
	hand.item_id = ""
	story.check(CampaignBalance.effective_stats(player, {"focus": focus}).magic == 5
		and player.magic == 5 and focus.magic_bonus == 2,
		"Removing magic equipment restores base magic without rewriting the player or item content")


func _check_defense_reduces_damage() -> void:
	var hit: SkillEffectData = SkillEffectData.new()
	hit.kind = SkillEffectData.Kind.DAMAGE
	hit.magnitude = 8.0
	var skill: SkillData = SkillData.new()
	skill.effects = [hit]
	var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
	var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
	story.check(result.damage == [5] and result.opponents[0].health == 15, "Three physical defense subtracts three HP from an eight-HP physical hit")
	story.check(target.health == 20 and target.data.physical_defense == 3, "Pure calculation does not mutate live health or permanent defense")
	var magical_target: CharacterData = target.data.duplicate() as CharacterData
	magical_target.magic_defense = 1
	target.configure(magical_target, [20], 0)
	hit.damage_type = SkillEffectData.DamageType.MAGICAL
	result = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
	story.check(result.damage == [7], "A magical hit subtracts only the matching magic defense")
	hit.damage_type = SkillEffectData.DamageType.PHYSICAL
	hit.magnitude = 1.0
	result = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
	story.check(result.damage == [1], "Defense above a positive hit leaves the one-HP damage floor")


func _check_shield_after_defense() -> void:
	var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
	var shield: SkillEffectData = SkillEffectData.new()
	shield.kind = SkillEffectData.Kind.SHIELD
	target.gain_shield(shield, 1, 0)
	var hit: SkillEffectData = SkillEffectData.new()
	hit.kind = SkillEffectData.Kind.DAMAGE
	hit.magnitude = 80.0
	var skill: SkillData = SkillData.new()
	skill.effects = [hit]
	var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
	story.check(result.damage == [0] and result.opponents[0].health == 20, "One shield blocks an arbitrarily powerful physical attack completely")
	story.check(result.opponents[0].shield_amount() == 0 and result.opponents[0].data.physical_defense == 3, "Shield is spent, permanent defense is not")
	story.check(target.health == 20 and target.shield_amount() == 1, "Live inputs remain unchanged until their owner applies the result")


func _check_whole_hp_rounding() -> void:
	var caster: BattleCombatantState = StoryBattle.actor(20, 1)
	var target: BattleCombatantState = StoryBattle.actor(20, 1)
	var hit: SkillEffectData = SkillEffectData.new()
	var skill: SkillData = SkillData.new()
	skill.effects = [hit]
	var magnitudes: Array[float] = [0.1, 1.4, 1.5, 1.6]
	var damages: Array[int] = [1, 1, 2, 2]
	for index: int in magnitudes.size():
		hit.magnitude = magnitudes[index]
		var result: SkillEffectResult = BattleBalance.apply(skill, caster, [target], 0, 1)
		story.check(result.damage == [damages[index]] and result.opponents[0].health == 20 - damages[index],
			"Positive damage rounds to the nearest whole HP with a minimum of one: " + str(magnitudes[index]))
	var stats: CharacterData = CharacterData.new()
	stats.max_health = 20
	stats.magic = 0
	caster.configure(stats, [20], 0)
	hit.damage_type = SkillEffectData.DamageType.MAGICAL
	var zero: SkillEffectResult = BattleBalance.apply(skill, caster, [target], 0, 1)
	story.check(zero.damage == [0] and zero.opponents[0].health == 20,
		"Zero source power stays zero damage rather than becoming a minimum one-HP hit")
	var heal: SkillEffectData = SkillEffectData.new()
	heal.kind = SkillEffectData.Kind.HEAL
	heal.target = SkillEffectData.Target.SELF
	skill.effects = [heal]
	var patient: BattleCombatantState = StoryBattle.actor(7, 1)
	patient.health = 1
	var fractions: Array[float] = [0.1, 0.2, 0.3]
	var healing: Array[int] = [1, 1, 2]
	for index: int in fractions.size():
		heal.magnitude = fractions[index]
		var result: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
		story.check(result.healing == healing[index] and result.caster.health == 1 + healing[index],
			"Percentage healing rounds its own result to whole HP without a stored remainder: " + str(fractions[index]))
	patient = StoryBattle.actor(3, 1)
	patient.health = 1
	heal.magnitude = 0.1
	var small: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
	story.check(small.healing == 1 and small.caster.health == 2,
		"A positive heal below half an HP still restores one HP immediately")
	patient.health = 2
	heal.magnitude = 1.0
	var capped: SkillEffectResult = BattleBalance.apply(skill, patient, [], -1, 1)
	story.check(capped.healing == 1 and capped.caster.health == 3,
		"Whole-HP healing never raises the recipient above maximum health")
	var full: SkillEffectResult = BattleBalance.apply(skill, capped.caster, [], -1, 1)
	story.check(full.healing == 0 and full.caster.health == 3,
		"Healing a full-health actor restores zero instead of an artificial minimum HP")


func _check_keep_best_rating() -> void:
	story.check(CampaignBalance.best_rating(3, 1) == 3, "A one-star replay cannot replace an existing three-star result")
	story.check(CampaignBalance.best_rating(1, 2) == 2, "A better replay improves the stored result")


func _check_new_island_is_queued_once() -> void:
	var lesson: CampaignLevelData = CampaignLevelData.new()
	lesson.id = "lesson"
	var boss: CampaignLevelData = CampaignLevelData.new()
	boss.id = "boss"
	boss.is_boss = true
	var next_lesson: CampaignLevelData = CampaignLevelData.new()
	next_lesson.id = "next_lesson"
	var first: ZoneData = ZoneData.new()
	first.id = "first"
	first.levels = [lesson, boss]
	var next: ZoneData = ZoneData.new()
	next.id = "next"
	next.levels = [next_lesson]
	var campaign: CampaignData = CampaignData.new()
	campaign.zones = [first, next]
	campaign.record_level_result("lesson", 1)
	story.check(campaign.pending_zone_reveal_ids.is_empty(), "An ordinary lesson cannot queue a still-locked island")
	campaign.record_level_result("boss", 3)
	story.check(campaign.pending_zone_reveal_ids == ["next"] and campaign.last_level_id == "boss",
		"Finishing the last prerequisite queues exactly the newly unlocked island")
	campaign.record_level_result("boss", 1)
	story.check(campaign.pending_zone_reveal_ids == ["next"] and campaign.level_ratings["boss"] == 3,
		"A replay neither duplicates a pending island appearance nor lowers its prerequisite rating")
	campaign.pending_zone_reveal_ids.clear()
	campaign.record_level_result("boss", 3)
	story.check(campaign.pending_zone_reveal_ids.is_empty(), "A replay cannot requeue an already revealed island")


func _check_effect_budgets() -> void:
	var budget: SkillBudget = SkillBudget.new()
	var hit: SkillEffectData = SkillEffectData.new()
	hit.id = "fixture_hit"
	hit.display_name = "Hit"
	hit.magnitude = 1.0
	var skill: SkillData = SkillData.new()
	skill.effects = [hit]
	story.check(budget.cost(skill) == 100.0, "A single direct 1.0 hit pays its 50-point base plus five ten-point steps")
	var half: SkillEffectData = hit.duplicate() as SkillEffectData
	half.magnitude = 0.5
	skill.effects = [half, half]
	story.check(budget.cost(skill) == 100.0 and budget.breakdown(skill).size() == 1,
		"Splitting an identical single-target hit does not change its combined price")
	var area: SkillEffectData = half.duplicate() as SkillEffectData
	area.target = SkillEffectData.Target.ALL_OPPONENTS
	area.magnitude = 0.2
	skill.effects = [area, area]
	story.check(budget.cost(skill) == 110.0, "Two identical mass records pay one base plus the combined extra steps, not two discounted bases")
	var noisy: SkillEffectData = area.duplicate() as SkillEffectData
	noisy.modified_stat = Constants.CombatStat.MAGIC
	noisy.modifier_sign = 1
	skill.effects = [area, noisy]
	story.check(budget.cost(skill) == 110.0 and budget.breakdown(skill).size() == 1,
		"Unused modifier fields cannot disguise identical damage records to buy the discounted mass base twice")
	var dot: SkillEffectData = half.duplicate() as SkillEffectData
	dot.kind = SkillEffectData.Kind.POISON
	dot.magnitude = 0.3
	dot.duration = 2
	skill.effects = [half, dot]
	story.check(budget.cost(skill) == 98.0, "A 0.5 hit plus 0.3 poison over two ticks costs 50 + 48")
	var burning: SkillEffectData = dot.duplicate() as SkillEffectData
	burning.kind = SkillEffectData.Kind.BURN
	skill.effects = [dot, burning]
	story.check(budget.cost(skill) == 96.0 and budget.breakdown(skill).size() == 1,
		"Periodic effects with the same damage type and recipient combine before pricing regardless of their visual name")
	var changed: SkillBudget = SkillBudget.new()
	changed.effect_price("single_periodic_physical_damage").step_price = 9
	story.check(changed.cost(skill) == 107.0 and budget.cost(skill) == 96.0
		and changed.effect_price("single_periodic_magical_damage").step_price == 8,
		"Each test calculator owns independent tariffs without modifying another calculator")
	var slot: SkillSlotData = SkillSlotData.new()
	skill.slot = slot
	skill.effects = [half]
	story.check(budget.validate_skill(skill).is_empty() and slot.accepts(skill),
		"An attack below its authoring budget passes the content check and fits its category")
	hit.magnitude = 2.1
	skill.effects = [hit]
	story.check(not budget.validate_skill(skill).is_empty() and budget.cost(skill) == 210.0
		and slot.accepts(skill) and hit.magnitude == 2.1,
		"The test rejects an over-budget card without capping its effect or changing runtime slot compatibility")
	hit.magnitude = 0.1
	story.check(budget.cost(skill) < 0.0, "Damage weaker than the configured base has no valid complete price")
	half.hidden = true
	skill.effects = [half]
	story.check(budget.cost(skill) == 50.0 and SkillText.parameters(skill).is_empty() and SkillText.behavior(skill).is_empty(),
		"Hiding an effect removes its presented parameters and behavior but never its price")
	var permanent: SkillEffectData = SkillEffectData.new()
	permanent.id = "fixture_permanent"
	permanent.display_name = "Permanent bonus"
	permanent.kind = SkillEffectData.Kind.MODIFY_STAT
	permanent.modified_stat = Constants.CombatStat.MAGIC
	permanent.modifier_sign = 1
	permanent.magnitude = 0.2
	permanent.duration = -1
	skill.effects = [permanent]
	story.check(permanent.validate().is_empty() and budget.cost(skill) < 0.0,
		"Permanent runtime bonuses are valid statuses but cannot become unpriced unlimited card effects")
	permanent.kind = SkillEffectData.Kind.ADD_STAT
	permanent.magnitude = 4.0
	story.check(permanent.validate().is_empty() and budget.cost(skill) < 0.0,
		"Flat summoning-style bonuses are valid runtime effects rather than free budgeted card bonuses")


func _check_rarity_budgets() -> void:
	story.check(Constants.ORDINARY_ATTACK_BUDGETS == [100, 200, 300, 400, 500, 600]
		and Constants.ACTIVE_SKILL_BUDGETS == [200, 400, 600, 800, 1000, 1200]
		and Constants.ULTIMATE_BUDGETS == [1000, 2000, 3000, 4000, 5000, 6000],
		"Six rarities have explicit independent budgets, including the two reserved tiers")
	var hit: SkillEffectData = SkillEffectData.new()
	hit.id = "rarity_budget_hit"
	hit.display_name = "Rarity budget hit"
	hit.magnitude = 4.0
	var slot: SkillSlotData = SkillSlotData.new()
	var skill: SkillData = SkillData.new()
	skill.slot = slot
	skill.effects = [hit]
	story.check(not _budget.validate_skill(skill).is_empty() and slot.accepts(skill),
		"A common charged card fails the 200-point authoring budget without changing its compatible slot")
	skill.rarity = Constants.Rarity.UNCOMMON
	story.check(_budget.limit(skill) == 400 and _budget.validate_skill(skill).is_empty() and slot.accepts(skill)
		and _budget.cost(skill) == 400.0 and hit.magnitude == 4.0,
		"An uncommon card fits its 400-point budget without changing its authored effect")
	hit.magnitude = 4.1
	story.check(not _budget.validate_skill(skill).is_empty() and _budget.cost(skill) == 410.0
		and slot.accepts(skill),
		"The content check rejects an uncommon card above 400 points while runtime assignment remains category-only")


func _check_summon_slot() -> void:
	var skill: SkillData = preload("res://game_data/skill/common/basic_summon.tres").duplicate() as SkillData
	var tactic: SkillSlotData = preload("res://game_data/skill/slots/tactic.tres")
	var attack: SkillSlotData = preload("res://game_data/skill/slots/attack.tres")
	var defense: SkillSlotData = preload("res://game_data/skill/slots/support.tres")
	story.check(skill.validate().is_empty() and tactic.accepts(skill)
		and not attack.accepts(skill) and not defense.accepts(skill),
		"Summoning belongs to the four-correct-answer support slot, not attack or mistake-based defense")
	skill.slot = attack
	story.check(skill.validate().has("Player summoning requires the tactic/support slot: summoner_first_helper")
		and skill.validate().has("Attack requires damage: summoner_first_helper"),
		"An authored attacking card cannot substitute summoning for damage")
	skill.slot = preload("res://game_data/skill/slots/ultimate.tres")
	story.check(skill.validate().has("Player summoning requires the tactic/support slot: summoner_first_helper"),
		"Even a larger ultimate budget cannot move summoning out of support")


func _check_skill_damage_multipliers() -> void:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.magnitude = 1.2
	var skill: SkillData = SkillData.new()
	skill.effects = [effect]
	var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: 5, Constants.CombatStat.MAGIC: 9}
	var parameters: Array[Dictionary] = SkillText.parameters(skill, 5, stats)
	story.check(parameters[0].value == "×1.2" and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
		and parameters[0].icon == preload("res://assets/battle/icons/stats/strength.png")
		and parameters[0].icon != parameters[0].effect_icon
		and parameters[0].effect_icon == preload("res://assets/battle/icons/rough/attack.png")
		and parameters[0].title == "Физический урон" and parameters[0].formula == "×1.2 = 6"
		and parameters[0].meaning.contains("Сила ×1.2 = 6"),
		"A physical formula starts from the biceps strength stat rather than the sword damage icon")
	story.check(SkillText.parameters(skill)[0].value == "×1.2"
		and SkillText.parameters(skill, 0)[0].value == "×1.2"
		and SkillText.parameters(skill, 10)[0].value == "×1.2",
		"Unknown, zero and changed strength retain the skill's authored multiplier")
	story.check(SkillText.parameters(skill, 0)[0].formula == "×1.2 = 0"
		and SkillText.parameters(skill, 10)[0].formula == "×1.2 = 12",
		"The displayed result follows current strength and preserves zero source damage")
	effect.magnitude = 2.0
	parameters = SkillText.parameters(skill, 5, stats)
	story.check(parameters[0].value == "×2" and parameters[0].meaning.contains("Сила ×2 = 10"),
		"Whole multipliers and displayed results do not contain a redundant decimal zero")
	effect.damage_type = SkillEffectData.DamageType.MAGICAL
	effect.magnitude = 0.8
	parameters = SkillText.parameters(skill, 5, stats)
	story.check(parameters[0].value == "×0.8" and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and parameters[0].icon != parameters[0].effect_icon
		and parameters[0].effect_icon == preload("res://assets/battle/icons/stats/magical_damage.png")
		and parameters[0].title == "Магический урон" and parameters[0].formula == "×0.8 = 7"
		and parameters[0].icon == preload("res://assets/battle/icons/stats/intelligence.png")
		and parameters[0].meaning.contains("Интеллект ×0.8 = 7"),
		"Magical skill parameters identify intellect with a brain rather than using the caster's strength")
	effect.kind = SkillEffectData.Kind.POISON
	effect.display_name = "Яд"
	effect.damage_type = SkillEffectData.DamageType.PHYSICAL
	effect.magnitude = 0.3
	effect.duration = 3
	parameters = SkillText.parameters(skill, 5, stats)
	story.check(parameters.size() == 1 and parameters[0].value == "×0.3" and parameters[0].meaning.contains("за ход")
		and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
		and parameters[0].duration_value == "3" and parameters[0].duration_metric == "ticks"
		and parameters[0].title == "Яд" and parameters[0].formula == "×0.3 = 2"
		and parameters[0].effect_icon == preload("res://assets/battle/icons/skills/poison.png")
		and SkillText.modifier_icon(effect) == null
		and parameters[0].details == "Наносит урон ядом одному врагу каждый ход. Действует 3 хода.",
		"Poison uses strength in its formula while its description explains damage per turn and duration")
	effect.kind = SkillEffectData.Kind.BURN
	effect.damage_type = SkillEffectData.DamageType.MAGICAL
	effect.display_name = "Ожог"
	parameters = SkillText.parameters(skill, 5, stats)
	story.check(parameters[0].effect_icon == preload("res://assets/battle/icons/skills/fireball.png")
		and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and parameters[0].title == "Ожог" and parameters[0].formula == "×0.3 = 3",
		"Magical periodic damage has its own consistent icon while the formula still identifies magic as its source")
	effect.kind = SkillEffectData.Kind.REFLECT
	effect.damage_type = SkillEffectData.DamageType.MAGICAL
	effect.magnitude = 0.4
	effect.duration = 2
	parameters = SkillText.parameters(skill, 5, stats)
	story.check(parameters.size() == 1 and parameters[0].value == "×0.4" and parameters[0].meaning.contains("Отражение")
		and parameters[0].icon == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and parameters[0].duration_value == "2" and parameters[0].duration_metric == "charges",
		"Reflection shows its damage multiplier separately from its response charges")
	effect.kind = SkillEffectData.Kind.HEAL
	effect.target = SkillEffectData.Target.SELF
	effect.magnitude = 0.2
	parameters = SkillText.parameters(skill, 5, stats)
	story.check(parameters[0].value == "20%" and parameters[0].details == "Восстанавливает себе часть максимального здоровья.",
		"Healing remains a fraction of recipient maximum health, not a strength or magic multiplier")
	effect.magnitude = 1.0
	story.check(SkillText.parameters(skill)[0].details == "Восстанавливает себе всё здоровье.",
		"Full healing is described as restoring all health rather than a partial heal")


func _check_damage_symbols() -> void:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.id = "fixture_damage_symbol"
	effect.display_name = "Урон"
	effect.magnitude = 0.6
	effect.damage_type = SkillEffectData.DamageType.MAGICAL
	var skill: SkillData = SkillData.new()
	skill.effects = [effect]
	var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: 17, Constants.CombatStat.MAGIC: 9}
	var caster_stats: CharacterData = CharacterData.new()
	caster_stats.max_health = 20
	caster_stats.strength = 17
	caster_stats.magic = 9
	var caster: BattleCombatantState = BattleCombatantState.new()
	caster.configure(caster_stats, [20], 0)
	var target_stats: CharacterData = CharacterData.new()
	target_stats.max_health = 20
	target_stats.physical_defense = 10
	target_stats.magic_defense = 30
	var target: BattleCombatantState = BattleCombatantState.new()
	target.configure(target_stats, [20], 0)
	var symbols: Dictionary[int, Texture2D] = {
		Constants.DamageSymbol.PHYSICAL: preload("res://assets/battle/icons/rough/attack.png"),
		Constants.DamageSymbol.MAGICAL: preload("res://assets/battle/icons/stats/magical_damage.png"),
		Constants.DamageSymbol.POISON: preload("res://assets/battle/icons/skills/poison.png"),
		Constants.DamageSymbol.FIRE: preload("res://assets/battle/icons/skills/fireball.png"),
		Constants.DamageSymbol.BLEEDING: preload("res://assets/battle/icons/damage/bleeding.png"),
		Constants.DamageSymbol.WATER: preload("res://assets/battle/icons/damage/water.png"),
		Constants.DamageSymbol.LIGHTNING: preload("res://assets/battle/icons/skills/lightning.png"),
		Constants.DamageSymbol.WIND: preload("res://assets/battle/icons/damage/wind.png"),
	}
	for symbol: int in symbols:
		effect.damage_symbol = symbol as Constants.DamageSymbol
		var parameter: Dictionary = SkillText.parameters(skill, 17, stats)[0]
		var result: SkillEffectResult = BattleBalance.apply(skill, caster, [target], 0, 1)
		story.check(effect.validate().is_empty() and parameter.effect_icon == symbols[symbol]
			and parameter.icon == preload("res://assets/battle/icons/stats/intelligence.png")
			and parameter.formula == "×0.6 = 5" and result.damage == [1] and _budget.cost(skill) == 60.0,
			"A damage symbol changes only presentation, not the intellect source, magic defense or price: " + str(symbol))
	effect.damage_symbol = Constants.DamageSymbol.WATER
	effect.damage_type = SkillEffectData.DamageType.PHYSICAL
	var physical: Dictionary = SkillText.parameters(skill, 17, stats)[0]
	story.check(physical.effect_icon == symbols[Constants.DamageSymbol.WATER]
		and physical.icon == preload("res://assets/battle/icons/stats/strength.png")
		and physical.formula == "×0.6 = 10"
		and BattleBalance.apply(skill, caster, [target], 0, 1).damage == [1],
		"The same water symbol can show a strength calculation without changing which defense applies")
	effect.kind = SkillEffectData.Kind.HEAL
	story.check(not effect.validate().is_empty(), "Healing cannot claim an authored damage symbol")
	effect.damage_symbol = Constants.DamageSymbol.DEFAULT
	story.check(effect.validate().is_empty(), "A non-damage effect uses its own action icon")
	effect.set("damage_symbol", 999)
	story.check(not effect.validate().is_empty(), "The content boundary rejects an unknown damage symbol")
	story.check(SkillText.stat_name(Constants.CombatStat.MAGIC) == "Интеллект"
		and Constants.STAT_NAMES[Constants.STAT_IDS.find("magic")] == "Интеллект",
		"The stable magic field is presented as intellect in stat names and equipment")


func _check_player_facing_skill_text() -> void:
	var shield: SkillEffectData = SkillEffectData.new()
	shield.kind = SkillEffectData.Kind.SHIELD
	shield.target = SkillEffectData.Target.SELF
	var summon: SkillEffectData = SkillEffectData.new()
	summon.kind = SkillEffectData.Kind.SUMMON
	summon.target = SkillEffectData.Target.SELF
	var poison: SkillEffectData = SkillEffectData.new()
	poison.kind = SkillEffectData.Kind.POISON
	poison.display_name = "Яд"
	poison.magnitude = 0.3
	poison.duration = 2
	var pet: PetData = PetData.new()
	pet.display_name = "Росток"
	var skill: SkillData = SkillData.new()
	skill.pet = pet
	skill.effects = [shield, summon, poison]
	var parameters: Array[Dictionary] = SkillText.parameters(skill, 5)
	story.check(parameters[0].effect_icon == SkillText.EFFECT_ICONS[SkillEffectData.Kind.SHIELD]
		and parameters[0].icon == null and parameters[0].formula == "1"
		and parameters[0].details == "Блокирует следующую атаку.",
		"The shield entry presents its icon and count with only its actual action")
	story.check(parameters[1].effect_icon == SkillText.EFFECT_ICONS[SkillEffectData.Kind.SUMMON]
		and parameters[1].icon == null
		and parameters[1].details == "Призывает питомца «Росток»: он атакует после верного ответа и защищает панду. Повторное применение улучшает его до второй, затем третьей формы. На третьей форме повторное применение даёт временное усиление питомцу: сила +50% на 2 хода, интеллект +50% на 2 хода.",
		"Summoning explains the pet's combat role, three forms and the final-form alternative with exact buff amounts")
	var text: String = SkillText.behavior(skill) + "\n" + SkillText.facts(skill, 5)
	for technical_note: String in ["до защиты", "округлен", "гибели", "теряются", "пропадают", "повторный призыв", "бюджет", "тиков"]:
		story.check(not text.contains(technical_note), "Player-facing descriptions and tooltips omit technical notes: " + technical_note)
	poison.duration = 1
	story.check(SkillText.parameters(skill)[2].details.ends_with("Действует 1 ход."), "A one-turn duration reads naturally")
	poison.duration = 5
	story.check(SkillText.parameters(skill)[2].details.ends_with("Действует 5 ходов."), "A five-turn duration reads naturally")


func _check_enemy_skill_text() -> void:
	var hit: SkillEffectData = SkillEffectData.new()
	hit.magnitude = 1.2
	var weakness: SkillEffectData = SkillEffectData.new()
	weakness.kind = SkillEffectData.Kind.MODIFY_STAT
	weakness.modified_stat = Constants.CombatStat.STRENGTH
	weakness.magnitude = 0.3
	weakness.duration = 2
	var skill: SkillData = SkillData.new()
	skill.effects = [hit, weakness]
	var enemy: Array[Dictionary] = SkillText.parameters(skill, 9, {}, true)
	var player: Array[Dictionary] = SkillText.parameters(skill, 9)
	story.check(enemy[0].details == "Наносит физический урон панде или её питомцу."
		and enemy[1].details == "Снижает силу у панды или её питомца на 2 хода."
		and player[0].details == "Наносит физический урон одному врагу."
		and player[1].details == "Снижает силу у одного врага на 2 хода.",
		"Enemy descriptions name the panda or pet as their recipient without changing the shop's player-facing wording")
	story.check(enemy[0].formula == "×1.2 = 11" and enemy[0].formula == player[0].formula
		and enemy[0].icon == player[0].icon and enemy[0].effect_icon == player[0].effect_icon
		and enemy[1].formula == "−30%" and enemy[1].effect_icon == SkillText.DEBUFF,
		"Changing text perspective preserves the same whole-number calculation, source-stat icon and effect symbols")
	hit.kind = SkillEffectData.Kind.POISON
	hit.duration = 2
	hit.target = SkillEffectData.Target.ALL_OPPONENTS
	weakness.target = SkillEffectData.Target.SELF
	weakness.modifier_sign = 1
	enemy = SkillText.parameters(skill, 9, {}, true)
	story.check(enemy[0].details == "Наносит урон ядом панде и её питомцу каждый ход. Действует 2 хода."
		and enemy[1].details == "Повышает силу у себя на 2 хода.",
		"Enemy mass damage distinguishes both player-side recipients while a self buff still describes its actual owner")
	story.check(hit.target == SkillEffectData.Target.ALL_OPPONENTS and weakness.target == SkillEffectData.Target.SELF,
		"Presentation context never rewrites the skill's authored targeting")


func _check_modifier_icons_and_targets() -> void:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.kind = SkillEffectData.Kind.MODIFY_STAT
	effect.modified_stat = Constants.CombatStat.PHYSICAL_DEFENSE
	effect.modifier_sign = -1
	effect.magnitude = 0.3
	effect.duration = 2
	effect.target = SkillEffectData.Target.OPPONENT
	var skill: SkillData = SkillData.new()
	skill.effects = [effect]
	var parameter: Dictionary = SkillText.parameters(skill)[0]
	story.check(parameter.value == "−30%" and SkillText.modifier_icon(effect) == SkillText.DEBUFF
		and parameter.effect_icon == SkillText.DEBUFF
		and parameter.details == "Снижает физическую защиту у одного врага на 2 хода."
		and parameter.icon == SkillText.stat_icon(Constants.CombatStat.PHYSICAL_DEFENSE)
		and SkillText.behavior(skill) == "−30% — Снижает физическую защиту у одного врага на 2 хода.",
		"A defense reduction is named explicitly and explains its enemy recipient without target-icon decoding")
	effect.modified_stat = Constants.CombatStat.MAGIC_DEFENSE
	effect.modifier_sign = 1
	effect.target = SkillEffectData.Target.SELF
	parameter = SkillText.parameters(skill)[0]
	story.check(parameter.value == "+30%" and SkillText.modifier_icon(effect) == SkillText.BUFF
		and parameter.effect_icon == SkillText.BUFF
		and parameter.details == "Повышает магическую защиту у себя на 2 хода."
		and parameter.icon == SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE)
		and parameter.icon != SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and parameter.icon != SkillText.stat_icon(Constants.CombatStat.PHYSICAL_DEFENSE),
		"A self magic-defense buff has a readable label and a magical shield distinct from magic and physical defense")
	effect.modified_stat = Constants.CombatStat.STRENGTH
	effect.modifier_sign = -1
	effect.target = SkillEffectData.Target.ALL_OPPONENTS
	parameter = SkillText.parameters(skill)[0]
	story.check(parameter.value == "−30%" and SkillText.modifier_icon(effect) == SkillText.DEBUFF
		and parameter.icon == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
		and parameter.details == "Снижает силу у всех врагов на 2 хода.",
		"Mass weakening names the strength stat, not an outgoing damage or vulnerability multiplier")


func _check_modifiers_only_change_stats() -> void:
	var effect: SkillEffectData = SkillEffectData.new()
	effect.id = "fixture_stat_modifier"
	effect.display_name = "Изменение характеристики"
	effect.kind = SkillEffectData.Kind.MODIFY_STAT
	effect.magnitude = 0.2
	effect.duration = 2
	for stat: Constants.CombatStat in [Constants.CombatStat.STRENGTH, Constants.CombatStat.MAGIC,
			Constants.CombatStat.PHYSICAL_DEFENSE, Constants.CombatStat.MAGIC_DEFENSE]:
		effect.modified_stat = stat
		story.check(effect.validate().is_empty(), "A modifier accepts the actual combat stat: " + SkillText.stat_name(stat))
	# Resource serialization uses integer IDs. These IDs are not combat stats.
	for invalid_stat: int in [0, 3, 5, 6, 8, 9, 10, 11]:
		effect.set("modified_stat", invalid_stat)
		story.check(not effect.validate().is_empty(), "A modifier rejects missing, summoning, damage and vulnerability stat IDs: " + str(invalid_stat))
	story.check(Constants.CombatStat.PHYSICAL_DEFENSE == 4 and Constants.CombatStat.MAGIC_DEFENSE == 7,
		"Both defense IDs remain stable in authored resources")
	effect.modified_stat = Constants.CombatStat.STRENGTH
	effect.kind = SkillEffectData.Kind.WEAKEN
	story.check(effect.validate().is_empty() and effect.changes_stat() and effect.is_debuff(),
		"Weakening follows the same explicit stat-only modifier contract")


func _check_whole_stat_text() -> void:
	story.check(SkillText.stat_number(5.0) == "5" and SkillText.stat_number(0.0) == "0",
		"Whole player stats display as 5 and 0, never as 5.0 and 0.0")
	story.check(SkillText.stat_number(5.4) == "5" and SkillText.stat_number(5.5) == "6",
		"The stat display rounds to whole values without changing the precision of combat calculations")


func _check_reward_for_accuracy() -> void:
	var reward: BattleReward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 9, 100, 7, 2, 100, 100)
	story.check(reward.stars == 3 and reward.money == 108 and reward.enemy_money == 7,
		"Nine correct answers, one mistake and two offensive skills give 3 stars, 108 base coins and 7 bounty coins")
	reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 7, 100, 0, 0, 100, 100)
	story.check(reward.stars == 2 and reward.money == 63, "Seventy percent accuracy gives 2 stars and the unchanged mistake penalty")
	reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 6, 100, 0, 0, 100, 100)
	story.check(reward.stars == 1 and reward.money == 56, "A victory below seventy percent still gives one star")
	reward = BattleBalance.reward(Constants.BattleOutcome.VICTORY, 10, 10, 100, 0, 10, 100, 100)
	story.check(reward.money == 160 and is_equal_approx(reward.combo_multiplier, 1.6),
		"Offensive skill bonuses retain their 1.6 cap")
	reward = BattleBalance.reward(Constants.BattleOutcome.DEFEAT, 10, 3, 100, 7, 2, 25, 100)
	story.check(reward.stars == 0 and reward.money == 5 and reward.enemy_money == 7,
		"Defeat pays twenty percent of proportional damage and retains earned bounties without awarding stars")
	reward = BattleBalance.reward(Constants.BattleOutcome.ACTIVE, 10, 10, 100, 7, 2, 100, 100)
	story.check(reward.stars == 0 and reward.money == 0 and reward.enemy_money == 0,
		"An active battle cannot produce a reward")
