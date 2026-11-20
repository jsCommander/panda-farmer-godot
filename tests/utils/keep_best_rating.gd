extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	story.check(CampaignBalance.best_rating(3, 1) == 3, "A one-star replay cannot replace an existing three-star result")
	story.check(CampaignBalance.best_rating(1, 2) == 2, "A better replay improves the stored result")
	await story.finish()
