extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	_check_equipment_bonus()
	_check_defense_reduces_damage()
	_check_shield_after_defense()
	_check_keep_best_rating()
	_check_reward_for_accuracy()
	await story.finish()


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


func _check_defense_reduces_damage() -> void:
	var hit: SkillEffectData = SkillEffectData.new()
	hit.kind = SkillEffectData.Kind.DAMAGE
	hit.power = 8
	var skill: SkillData = SkillData.new()
	skill.effects = [hit]
	var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
	var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
	story.check(result.damage == [5] and result.opponents[0].health == 15, "Eight damage minus three defense removes five HP")
	story.check(target.health == 20 and target.data.defense == 3, "Pure calculation does not mutate live health or permanent defense")


func _check_shield_after_defense() -> void:
	var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
	var shield: SkillEffectData = SkillEffectData.new()
	shield.kind = SkillEffectData.Kind.SHIELD
	target.gain_shield(shield, 2, 0)
	var hit: SkillEffectData = SkillEffectData.new()
	hit.kind = SkillEffectData.Kind.DAMAGE
	hit.power = 8
	var skill: SkillData = SkillData.new()
	skill.effects = [hit]
	var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
	story.check(result.damage == [3] and result.opponents[0].health == 17, "Eight minus three defense minus two shield removes three HP")
	story.check(result.opponents[0].shield_amount() == 0 and result.opponents[0].data.defense == 3, "Shield is spent, permanent defense is not")
	story.check(target.health == 20 and target.shield_amount() == 2, "Live inputs remain unchanged until their owner applies the result")


func _check_keep_best_rating() -> void:
	story.check(CampaignBalance.best_rating(3, 1) == 3, "A one-star replay cannot replace an existing three-star result")
	story.check(CampaignBalance.best_rating(1, 2) == 2, "A better replay improves the stored result")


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
