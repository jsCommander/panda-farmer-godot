extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	# Given an already purchased sword, changing equipment is not another purchase.
	PD.campaign.owned_item_ids.append("sword")
	PD.player.equipment_slot("hand").item_id = "sword"
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	await story.select_item("sword")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	await story.click(action)
	story.check(PD.player.equipment_slot("hand").item_id.is_empty() and PD.effective_stats.strength == 5, "Remove restores the unequipped stats")
	story.check(action.text == "Надеть" and not action.disabled, "Owned equipment can be worn with an empty wallet")
	await story.click(action)
	story.check(PD.player.equipment_slot("hand").item_id == "sword" and PD.effective_stats.strength == 6, "Wear restores the sword and its bonus")
	story.check(PD.player.money == 0 and PD.campaign.owned_item_ids.count("sword") == 1, "Reequipping does not charge or duplicate ownership")
	await story.finish()
