extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	PD.campaign.owned_skill_ids.append("lightning")
	await story.open_map()
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	var attack_index: int = PD.player.skill_slots.find(PD.player.skill_slot("attack"))
	await story.click(loadout.slots[attack_index])
	await story.select_catalog_entry(loadout.skill_groups, loadout.catalog_scroll, "Молния")
	await story.click(loadout.skill_action)
	story.check(PD.player.skill_slot("attack").skill.id == "lightning" and PD.player.money == 0, "Assign selects the owned skill without a purchase")
	await story.capture("assigned-lightning")
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	var card: BattleSkillCard = story.skill_card("attack")
	story.check(card.skill_icon.texture == DR.skills["lightning"].icon_texture, "Battle shows the skill chosen in the shop")
	await story.finish()
