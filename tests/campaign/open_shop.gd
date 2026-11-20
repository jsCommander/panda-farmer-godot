extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	story.check(story.shop.get_node("%ItemGroups").get_child_count() > 0, "Shop displays its item catalog")
	story.check(get_tree().paused, "Shop owns modal input while it is open")
	await story.capture("shop")
	await story.close_shop()
	story.check(PD.serialize() == before and get_tree().current_scene == story.map, "Browsing and closing the shop preserves the campaign")
	await story.finish()
