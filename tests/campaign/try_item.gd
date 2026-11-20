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
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("sword")
	var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
	story.check(preview.rig.hand_item.texture == DR.items["sword"].texture, "Fitting shows the selected sword on the preview panda")
	story.check((story.shop.get_node("%ItemAttack") as Label).text == "+1", "Fitting shows the sword's strength bonus")
	story.check(PD.serialize() == before, "Fitting neither spends money nor buys or equips the sword")
	await story.capture("try-sword")
	await story.close_shop()
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(panda.rig.hand_item.texture == null, "Unpurchased fitting is not worn on the map")
	await story.finish()
