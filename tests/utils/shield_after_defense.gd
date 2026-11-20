extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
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
	await story.finish()
