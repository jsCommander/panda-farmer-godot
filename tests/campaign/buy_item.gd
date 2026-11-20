extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.player.money = 100
	await story.open_map()
	await story.open_shop()
	var tile: CatalogTile = await story.select_item("sword")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	await story.click(action)
	story.check(PD.player.money == 35, "Buying the 65-coin sword from 100 coins leaves 35")
	story.check(PD.campaign.owned_item_ids.count("sword") == 1
		and PD.player.equipment_slot("hand").item_id == "sword", "Purchased sword is owned once and immediately equipped")
	story.check(action.text == "Снять" and tile.equipped_badge.visible, "Catalog updates to the equipped state")
	story.check(PD.effective_stats.strength == 6 and PD.effective_stats.max_health == 6, "Equipped sword changes real player stats")
	await story.capture("purchased-sword")
	await story.close_shop()
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(panda.rig.hand_item.texture == DR.items["sword"].texture, "Bought sword remains visible on the map panda")
	await story.capture("map-with-sword")
	await story.finish()
