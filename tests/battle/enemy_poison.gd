extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var enemy: EnemyData = StoryBattle.enemy()
	enemy.skills = [DR.skills["poison_lead"]]
	await story.start_battle(StoryBattle.level([StoryBattle.wave([enemy])]))
	await story.answer(false)
	story.check(story.battle.session.player_health == 4 and story.battle.session.player_poison_turns == 2, "Enemy's skill wounds the player and applies two turns of poison")
	story.check(story.battle_ui.poison_status.is_visible_in_tree() and story.battle_ui.poison_count.text == "2", "HUD shows the actual poison")
	await story.capture("enemy-poison")
	await story.answer()
	story.check(story.battle.session.player_health == 3 and story.battle.session.player_poison_turns == 1, "Poison deals one damage on the following answer")
	await story.answer()
	story.check(story.battle.session.player_health == 2 and story.battle.session.player_poison_turns == 0
		and not story.battle_ui.poison_status.visible, "Second poison tick expires the effect and clears its HUD")
	await story.finish()
