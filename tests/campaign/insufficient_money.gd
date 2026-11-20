extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.player.money = 64
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("sword")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	story.check(action.disabled and action.tooltip_text == "Не хватает 1 монет", "One missing coin disables the purchase and explains why")
	await story.click(action)
	story.check(PD.serialize() == before, "Clicking the disabled purchase cannot spend money or acquire the sword")
	await story.finish()
