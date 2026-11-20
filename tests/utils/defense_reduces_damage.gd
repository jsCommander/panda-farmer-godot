extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var hit: SkillEffectData = SkillEffectData.new()
	hit.kind = SkillEffectData.Kind.DAMAGE
	hit.power = 8
	var skill: SkillData = SkillData.new()
	skill.effects = [hit]
	var target: BattleCombatantState = StoryBattle.actor(20, 1, 3)
	var result: SkillEffectResult = BattleBalance.apply(skill, StoryBattle.actor(20, 1), [target], 0, 1)
	story.check(result.damage == [5] and result.opponents[0].health == 15, "Eight damage minus three defense removes five HP")
	story.check(target.health == 20 and target.data.defense == 3, "Pure calculation does not mutate live health or permanent defense")
	await story.finish()
