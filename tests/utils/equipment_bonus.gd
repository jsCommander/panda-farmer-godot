extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	var player: PlayerData = PlayerData.new()
	player.strength = 5
	var hand: EquipmentSlotData = EquipmentSlotData.new()
	hand.kind = Constants.EquipmentSlotKind.HAND
	hand.item_id = "club"
	player.equipment_slots = [hand]
	var club: ItemData = ItemData.new()
	club.slot = Constants.EquipmentSlotKind.HAND
	club.strength_bonus = 2
	story.check(CampaignBalance.effective_stats(player, {"club": club}).strength == 7, "Five base strength plus two from equipment equals seven")
	hand.item_id = ""
	story.check(CampaignBalance.effective_stats(player, {"club": club}).strength == 5, "Removing equipment removes its bonus")
	story.check(player.strength == 5 and club.strength_bonus == 2, "Calculation never rewrites base stats or shared item data")
	await story.finish()
