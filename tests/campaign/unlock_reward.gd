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
	await story.select_level("forest_nouns")
	await story.play_selected()
	await story.win_battle()
	await story.return_to_map()
	story.check(PD.campaign.is_content_unlocked(DR.items["rootbreaker"])
		and PD.campaign.is_content_unlocked(DR.skills["heavy_root"]), "Earned stars unlock the authored item and skill")
	story.check(not PD.campaign.owned_item_ids.has("rootbreaker")
		and not PD.campaign.owned_skill_ids.has("heavy_root"), "Unlocking does not grant a free purchase")
	await story.open_shop()
	await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	story.check(action.is_visible_in_tree() and not action.disabled and action.text == "Купить за 60", "Earned item is now purchasable in the real shop")
	var before: int = PD.player.money
	await story.click(action)
	story.check(PD.player.money == before - 60 and PD.player.equipment_slot("hand").item_id == "rootbreaker", "Unlocked equipment still requires its normal paid purchase")
	await story.capture("purchased-unlocked-item")
	await story.finish()
