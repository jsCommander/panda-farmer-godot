extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.player.money = 1000
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	var explanation: Label = story.shop.get_node("%ItemDescription") as Label
	story.check(not action.is_visible_in_tree(), "Locked item offers no purchase action even with enough money")
	story.check(explanation.text.contains("2★") and explanation.text.contains("Лесная тропинка"), "Shop explains the exact unlock requirement")
	story.check(PD.serialize() == before, "Inspecting locked equipment changes neither wallet nor ownership")
	await story.capture("locked-item")
	await story.finish()
