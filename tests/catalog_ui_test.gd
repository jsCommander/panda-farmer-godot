extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String


# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile to protect real saves.")
		get_tree().quit(1)
		return
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			_output = argument.trim_prefix("--output=")
	if not _output.is_empty():
		DirAccess.make_dir_recursive_absolute(_output)
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	PD.restore({})
	_check_skill_parameters()
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	await _test_level_rewards(map.map_ui)
	var manager: DialogManager = map.dialog_manager
	_check(map.ui.actions.get_child_count() == 3 and map.ui.actions.get_node_or_null("SkillsButton") == null,
		"The map has one shop entrance, codex and menu, with no duplicate skills button")
	_check(map.ui.get_node("%CodexButton").icon == preload("res://assets/battle/icons/rough/book.png"),
		"The map's codex button uses the generated book PNG")
	_capture("00-map-single-shop")
	await _click(map.ui.get_node("%CodexButton"))
	var codex: BaseDialog = manager.current_dialog
	_check(codex != null and get_tree().paused, "Codex opens and pauses through a pointer press")
	_check(codex.get_node("Book/Content/Header/Icon").texture == preload("res://assets/battle/icons/rough/book.png"),
		"The codex header uses the same generated book PNG as its map button")
	_check(codex._buttons.size() == 35 and codex.get_node("%Entries").get_child_count() == 5,
		"All thirty-five species including bosses are grouped into five zones")
	for zone: ZoneData in DR.campaign.zones:
		_check(DR.zone_enemies(zone).size() == 7, "Six unique species and one boss: " + zone.id)
	for enemy: CombatantData in DR.enemies.values():
		_check(not enemy.description.is_empty(), "Authored monster description: " + enemy.id)
	_check(codex.get_node("%EnemyName").text == "???" and codex.get_node("%Skills").get_child_count() == 0,
		"A fresh profile reveals no monster name or skills")
	_check(codex.get_node("%EnemyPortrait").self_modulate == Color.BLACK and codex.get_node("%Health").text == "???",
		"An undiscovered selection has black artwork and unknown stats")
	_check(codex.get_node("%EnemyDescription").text == "???" and codex.get_node("%EnemyDescription").visible,
		"An unknown creature shows a concealed description rather than an empty field")
	_check(codex.get_node("%UnknownSkills").is_visible_in_tree() and codex.get_node("%UnknownSkills").text == "???",
		"Unknown skills have one generic placeholder without revealing their count or content")
	_check_visible_labels(codex, ["Title", "ZoneName", "EnemyName", "Health", "Attack", "Defense", "ParameterValue", "Behavior", "UnknownSkills", "EnemyDescription", "Marker"],
		"Codex")
	_check_codex_layout(codex, Vector2i(1280, 720))
	_capture("01-codex-undiscovered")
	for id: String in ["forest_goblin", "forest_mushroom_round", "forest_sprout_round", "forest_acorn"]:
		PD.campaign.encountered_enemy_ids.append(id)
	StateFixture.refresh_live()
	await _click(codex._buttons["forest_mushroom_round"])
	var enemy: CombatantData = DR.enemies["forest_mushroom_round"]
	_check(codex.get_node("%EnemyName").text == enemy.display_name
		and codex.get_node("%Health").text == str(enemy.max_health)
		and codex.get_node("%EnemyDescription").text == enemy.description,
		"Selecting a discovered species shows the source name, HP and description")
	_check(codex.get_node("%Skills").get_child_count() == enemy.skills.size()
		and codex.get_node("%Skills").get_child(0).get_node("%Behavior").text == SkillText.behavior(enemy.skills[0]),
		"The codex separates real numerical parameters from plain-language descriptions, like the shop")
	_check_codex_skill(codex.get_node("%Skills").get_child(0), enemy.skills[0], enemy.attack)
	_check(not codex.get_node("%UnknownSkills").is_visible_in_tree(), "Discovered skills replace the concealed placeholder")
	_check(codex.get_node("%Skills").get_child(0).get_node_or_null("%Description") == null
		and codex.get_node("%Skills").get_child(0).get_node_or_null("%Facts") == null,
		"A monster skill has no legacy numeric prose or duplicate description")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		_check_codex_layout(codex, resolution)
		var bounds: Rect2 = codex.get_viewport_rect()
		for tile: CatalogTile in codex._buttons.values():
			_check(bounds.encloses(tile.get_global_rect()), "Every species is visible without catalog scrolling at " + str(resolution))
			_check(codex.get_node("%CatalogSection").get_global_rect().encloses(tile.get_global_rect()),
				"Every species fits its catalog backplate at " + str(resolution))
			_check(not tile.show_ownership and not tile.has_theme_stylebox_override("normal")
				and not tile.get_node("%EquippedBadge").visible,
				"Shop ownership/equipment styling does not change the discovery-only codex")
		_check(bounds.encloses(codex.get_node("%EnemyDescription").get_global_rect()), "Monster description stays on screen: " + str(resolution))
		if resolution == Vector2i(960, 540):
			_capture("20-codex-960x540")
	get_window().size = Vector2i(1280, 720)
	await _layout()
	_capture("02-codex-discovered")
	await _click(codex._buttons["forest_boss"])
	_check(codex.get_node("%EnemyName").text == "???" and codex.get_node("%Skills").get_child_count() == 0
		and codex.get_node("%EnemyPortrait").self_modulate == Color.BLACK
		and codex.get_node("%EnemyDescription").text == "???" and codex.get_node("%UnknownSkills").is_visible_in_tree(),
		"Selecting an unknown entry clears all previously revealed details")
	_check(codex._zone_labels[1].text == "???", "Locked zone titles stay concealed")
	await _click(codex._buttons["forest_mushroom_round"])
	_check(not codex.get_node("%UnknownSkills").is_visible_in_tree() and codex.get_node("%EnemyDescription").text == enemy.description
		and codex.get_node("%Skills").get_child_count() == enemy.skills.size(),
		"Returning to a discovered creature restores its real description and skills")
	var codex_profile: Dictionary = PD.serialize().duplicate(true)
	for id: String in codex._buttons:
		if not PD.campaign.encountered_enemy_ids.has(id):
			PD.campaign.encountered_enemy_ids.append(id)
	StateFixture.refresh_live()
	var revealed_profile: Dictionary = PD.serialize().duplicate(true)
	get_window().size = Vector2i(960, 540)
	await _layout()
	for id: String in codex._buttons:
		await _click(codex._buttons[id])
		var species: CombatantData = DR.enemies[id]
		_check_codex_layout(codex, Vector2i(960, 540))
		_check(codex.get_node("%EnemyName").text == species.display_name
			and codex.get_node("%Health").text == str(species.max_health)
			and codex.get_node("%Attack").text == str(species.attack)
			and codex.get_node("%Defense").text == str(species.defense)
			and codex.get_node("%EnemyDescription").text == species.description,
			"The new codex layout preserves each species' real name, stats and description: " + id)
		_check(codex.get_node("%Skills").get_child_count() == species.skills.size()
			and not codex.get_node("%UnknownSkills").is_visible_in_tree(),
			"Every discovered species keeps all of its real skills: " + id)
		for index: int in species.skills.size():
			_check_codex_skill(codex.get_node("%Skills").get_child(index), species.skills[index], species.attack)
	_check(PD.serialize() == revealed_profile, "Browsing all thirty-five species does not mutate saved state")
	get_window().size = Vector2i(1280, 720)
	await _click(codex._buttons["forest_boss"])
	_capture("21-codex-boss")
	# Exercise more than one card without changing any authored monster or skill resource.
	await _click(codex._buttons["forest_mushroom_round"])
	var extra_skill: SkillDescription = load("res://components/ui/skill_description.tscn").instantiate()
	codex.get_node("%Skills").add_child(extra_skill)
	extra_skill.configure(DR.skills["heal"], enemy.attack)
	await _layout()
	_check(codex.get_node("%Skills").get_child_count() == 2,
		"A UI-only two-skill fixture exercises independent skill backplates without changing game data")
	_check_codex_skill(extra_skill, DR.skills["heal"], enemy.attack)
	_check_codex_layout(codex, Vector2i(1280, 720))
	_capture("22-codex-individual-skill-cards-test-fixture")
	get_window().size = Vector2i(960, 540)
	await _layout()
	_check_codex_layout(codex, Vector2i(960, 540))
	_capture("23-codex-individual-skill-cards-960x540-test-fixture")
	_check(PD.serialize() == revealed_profile, "The multiple-card fixture leaves saved state unchanged")
	get_window().size = Vector2i(1280, 720)
	await _click(codex._buttons["forest_boss"])
	PD.restore(codex_profile)
	StateFixture.refresh_live()
	await _layout()
	_check_codex_layout(codex, Vector2i(1280, 720))
	_check(codex.get_node("%EnemyName").text == "???" and codex.get_node("%UnknownSkills").is_visible_in_tree()
		and codex.get_node("%EnemyDescription").text == "???" and codex.get_node("%Skills").get_child_count() == 0,
		"Restoring discovery re-conceals the selected boss without leaving revealed data behind")
	await _click(codex.get_node("%CloseButton"))
	_check(not manager.is_open and not get_tree().paused, "Codex closes and restores pause state")
	await _click(map.ui.get_node("%ShopButton"))
	var shop: BaseDialog = manager.current_dialog
	var panda_health_row: EquipmentStatRow = shop.get_node("%EquipmentHealthStat")
	var panda_attack_row: EquipmentStatRow = shop.get_node("%EquipmentAttackStat")
	var panda_defense_row: EquipmentStatRow = shop.get_node("%EquipmentDefenseStat")
	_check(shop.get_node("%Equipment").visible and not shop.get_node("%LoadoutPanel").visible,
		"Shop shortcut opens the equipment tab")
	_check(shop.get_node("%Tabs") is TabContainer and shop.get_node("%Tabs").get_tab_count() == 2,
		"Equipment and skills are real tabs sharing one content surface")
	_check(shop.get_node_or_null("%ShopStars") == null
		and not map.ui.panda_status.has_node("WalletPanel/Wallet/Stars"),
		"Neither the shop nor map wallet displays an accumulated star count")
	_check(shop._buttons.size() == DR.items.size() and shop.item_groups.get_child_count() == 6
		and shop._groups[""].heading.text == "Общее", "Equipment is listed in common and five explicit location groups")
	_check(shop._selected_id == "carrot", "A fresh profile without purchases still selects the first catalog item")
	var before: Dictionary = PD.serialize().duplicate(true)
	await _click(shop._buttons["sword"])
	_check(PD.serialize() == before, "Selecting an item neither spends money nor equips it")
	_check(shop.get_node("%ItemAttack").text == "+1" and panda_attack_row.change_label.text == "+1"
		and panda_attack_row.value_label.text == str(PD.player.stats.value("strength"))
		and shop.get_node("%PandaPreview").rig.hand_item.self_modulate == Color.WHITE,
		"Unowned bonuses reveal only the difference while the main value stays at the currently equipped stat")
	_check(shop.get_node("%ItemName").text == DR.items["sword"].display_name
		and shop.get_node("%ItemDescription").text.is_empty(),
		"An unlocked item shows its name and stats without redundant prose")
	_check(shop.get_node("%ItemAttack").accessibility_name == "Сила: +1"
		and panda_attack_row.value_label.accessibility_name.contains("сейчас")
		and panda_attack_row.stat_name_label.text == "Сила",
		"Item bonuses keep accessible meanings while the panda list explicitly names every stat")
	_check(shop._buttons["sword"].tooltip_text == DR.items["sword"].display_name
		and shop._buttons["sword"].accessibility_name == DR.items["sword"].display_name
		and not shop._buttons["sword"].equipped_badge.visible,
		"An unowned tile reveals its name and has no redundant question badge")
	_check(shop.get_node("%ItemAction").disabled and shop.get_node("%ItemAction").text == "Купить за 65"
		and shop.get_node("%ItemAction").tooltip_text == "Не хватает 65 монет"
		and shop.get_node("%ItemAction").icon == preload("res://assets/battle/icons/rough/coin.png"),
		"An unaffordable item keeps one price; its shortage is available as a tooltip")
	_check_equipped_markers(shop)
	await _click(shop.get_node("%ItemAction"))
	_check(PD.serialize() == before, "A disabled shortage button cannot spend money or equip an item")
	_capture("12-item-missing-coins")
	_check_visible_labels(shop, ["Title", "ShopMoney", "StatName", "StatValue", "StatChange",
		"ItemName", "ItemDescription", "ItemHealth", "ItemAttack", "ItemDefense", "Marker", "ParameterValue", "GroupHeading"],
		"Equipment")
	PD.player.money = 1000
	StateFixture.refresh_live()
	_check(not shop.get_node("%ItemAction").disabled and shop.get_node("%ItemAction").text == "Купить за 65"
		and shop.get_node("%ItemAction").icon == preload("res://assets/battle/icons/rough/coin.png"),
		"An affordable purchase restores its price and coin icon on the same button")
	await _layout()
	_capture("13-item-buy-price")
	await _click(shop.get_node("%ItemAction"))
	_check(PD.player.money == 935 and PD.player.equipment_slot("hand").item_id == "sword",
		"Only the explicit Buy action spends the listed price and equips the purchase")
	_check(shop.get_node("%ItemName").text == DR.items["sword"].display_name
		and shop.get_node("%ItemDescription").text.is_empty(),
		"Buying retains the actual name without adding filler text")
	_check_equipped_markers(shop)
	_check(not panda_attack_row.change_label.visible and not panda_health_row.change_label.visible
		and not panda_defense_row.change_label.visible
		and panda_attack_row.value_label.text == str(PD.player.stats.value("strength")),
		"Only actually equipping the item updates the main stat; the zero difference is hidden")
	await _click(shop._buttons["farmer_hat"])
	await _click(shop.get_node("%ItemAction"))
	await _click(shop._buttons["bottle"])
	await _click(shop.get_node("%ItemAction"))
	await _click(shop._buttons["sword"])
	await _click(shop.get_node("%ItemAction"))
	before = PD.serialize().duplicate(true)
	await _click(shop._buttons["bottle"])
	_check(PD.serialize() == before, "Owned try-on does not replace saved equipment")
	_check(panda_health_row.value_label.text == "8" and panda_health_row.change_label.text == "+2"
		and panda_attack_row.value_label.text == "6" and panda_attack_row.change_label.text == "-1"
		and panda_defense_row.value_label.text == "1" and panda_defense_row.change_label.text == "+2",
		"Try-on preserves the current equipped stats and shows the bottle-minus-sword difference only in the change column")
	_check(panda_attack_row.change_label.get_theme_color("font_color").r > 0.6
		and panda_health_row.change_label.get_theme_color("font_color").g > 0.4,
		"Losses are red and gains are green, without multiplying the inherited text color")
	_check(shop.get_node("%PandaPreview").rig.hand_item.texture == DR.items["bottle"].texture,
		"The panda wears the selected preview, not the saved equipment")
	_check(shop.get_node("%ItemHealth").text == "+3" and shop.get_node("%ItemDefense").text == "+2"
		and not shop.get_node("%ItemAttack").get_parent().visible,
		"Item bonuses use icons and signed values, omitting zero bonuses")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		_check_tabs_centered(shop, resolution)
		_check_equipment_layout(shop, resolution)
		_check_equipped_markers(shop)
		for tile: CatalogTile in shop._buttons.values():
			shop.catalog_scroll.ensure_control_visible(tile)
			await _layout()
			_check(shop.get_viewport_rect().encloses(tile.get_global_rect()), "Every equipment tile can be scrolled fully on screen: " + str(resolution))
			_check(shop.get_node("%CatalogSection").get_global_rect().encloses(tile.get_global_rect()),
				"Scrolled equipment tiles fit the catalog card without clipping: " + str(resolution))
		shop.catalog_scroll.ensure_control_visible(shop._buttons[shop._selected_id])
		await _layout()
		_check(shop.get_viewport_rect().encloses(shop.get_node("%ItemAction").get_global_rect()), "Item action remains on screen")
		_check(shop.get_node("%ItemSection").get_global_rect().encloses(shop.get_node("%ItemAction").get_global_rect()),
			"Item action stays visible inside its own detail card: " + str(resolution))
		_check(not shop.get_node("%PreviewSection").get_global_rect().intersects(shop.get_node("%ItemSection").get_global_rect()),
			"Preview and selected-item blocks do not overlap: " + str(resolution))
		_check(shop.get_node("%PreviewSection").get_global_rect().encloses(shop.get_node("%PandaPreview").get_global_rect()),
			"The panda preview fits inside its card: " + str(resolution))
		if resolution == Vector2i(960, 540):
			_capture("09-equipment-960x540")
	get_window().size = Vector2i(1280, 720)
	await _layout()
	_capture("03-equipment-comparison")
	shop.select_item("rootbreaker")
	await _layout()
	_check(shop.get_node("%ItemAction").disabled and not shop.get_node("%ItemAction").visible,
		"A locked item's unavailable action does not repeat the unlock instruction")
	_check(shop.get_node("%ItemName").text == DR.items["rootbreaker"].display_name
		and shop.get_node("%ItemDescription").text.contains("Лесная тропинка")
		and shop.get_node("%ItemAttack").text == "?" and shop.get_node("%ItemIcon").material == CatalogTile.CONCEALED,
		"A locked item keeps its name and description-based source while concealing artwork and stats")
	_check(panda_attack_row.change_label.text == "?" and panda_attack_row.change_label.visible
		and panda_attack_row.value_label.text == str(PD.player.stats.value("strength")),
		"A locked comparison keeps the panda's real current stat and conceals the unknown change")
	_capture("04-equipment-unknown")
	var wallet: int = PD.player.money
	PD.player.money = 0
	StateFixture.refresh_live()
	_check(shop.get_node("%ItemDescription").text.contains("2★")
		and shop.get_node_or_null("%ItemSource") == null
		and shop.get_node("%ItemAction").disabled,
		"The unlock condition appears only in the description, never in a catalog heading")
	await _layout()
	_check_equipment_layout(shop, Vector2i(1280, 720))
	_capture("11-item-missing-both")
	PD.player.money = wallet
	PD.campaign.level_ratings[DR.campaign.all_levels()[0].id] = 2
	StateFixture.refresh_live()
	_check(shop.get_node("%ItemAction").text == "Купить за 60" and not shop.get_node("%ItemAction").disabled,
		"Exactly two stars in the source lesson allow its coin purchase")
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		PD.campaign.level_ratings[lesson.id] = 0
	PD.campaign.unlocked_item_ids.clear()
	PD.campaign.unlocked_skill_ids.clear()
	StateFixture.refresh_live()
	await _click_tab(shop, 1)
	var loadout: SkillLoadout = shop.get_node("%LoadoutPanel")
	_check(loadout.visible and not shop.get_node("%Equipment").visible, "Tabs switch the same modal without stacking windows")
	_check(loadout._selected_slot == -1 and loadout._buttons.size() == 4
		and loadout.ordinary_button.get_index() == 0 and loadout.ordinary_button.button_pressed,
		"Skills open with the first ordinary-attack row selected, ahead of charged cards")
	_check(loadout.ordinary_button.slot_name.text == "Обычная атака" and loadout.slots[0].slot_name.text == "Навык",
		"The ordinary attack and charged skill have distinct, requested captions")
	_capture("26-skills-ordinary-first")
	await _click(loadout.slots[0])
	_check(loadout._buttons.size() == 26, "Attack slot includes five legacy, one free and twenty zonal skills")
	before = PD.serialize().duplicate(true)
	await _click(loadout._buttons["lightning"])
	_check(PD.serialize() == before and loadout.get_node("%SkillName").text == DR.skills["lightning"].display_name,
		"Selecting a skill only changes the detail panel")
	_check_visible_labels(loadout, ["SlotName", "SkillName", "TriggerLabel", "SkillBehavior", "ParameterValue", "Marker", "GroupHeading"], "Skills")
	_check(loadout.get_node("%SkillBehavior").text == SkillText.behavior(DR.skills["lightning"])
		and loadout.get_node("%SkillStats").get_child(0).get_node("ParameterValue").text == "4",
		"Skill rules are on the right and numerical damage is below the picture")
	_capture("05-skills-attack")
	var skill_wallet: int = PD.player.money
	PD.player.money = 0
	StateFixture.refresh_live()
	before = PD.serialize().duplicate(true)
	_check(loadout.get_node("%SkillAction").disabled and loadout.get_node("%SkillAction").text == "Купить за 45"
		and loadout.get_node("%SkillAction").tooltip_text == "Не хватает 45 монет"
		and loadout.get_node("%SkillAction").icon == preload("res://assets/battle/icons/rough/coin.png"),
		"Skill coin shortages are on the same compact button as equipment shortages")
	await _click(loadout.get_node("%SkillAction"))
	_check(PD.serialize() == before, "A disabled skill purchase cannot spend money or change the slot")
	_capture("14-skill-missing-coins")
	PD.player.money = skill_wallet
	StateFixture.refresh_live()
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		_check_tabs_centered(shop, resolution)
		_check_skill_layout(loadout, resolution)
		_check(loadout.get_node("%SkillSection").get_global_rect().encloses(loadout.get_node("%SkillAction").get_global_rect()),
			"Skill action stays visible inside its own detail card: " + str(resolution))
		for slot: SkillSlotButton in loadout.slots:
			_check(loadout.get_node("%SlotsSection").get_global_rect().encloses(slot.get_global_rect()),
				"All three current slots fit their own card: " + str(resolution))
		for tile: CatalogTile in loadout._buttons.values():
			loadout.catalog_scroll.ensure_control_visible(tile)
			await _layout()
			_check(loadout.get_viewport_rect().encloses(tile.get_global_rect()), "Every grouped skill can be scrolled fully on screen: " + str(resolution))
			_check(loadout.get_node("%CatalogSection").get_global_rect().encloses(tile.get_global_rect()),
				"Scrolled skill tiles fit the catalog card without clipping: " + str(resolution))
		loadout.catalog_scroll.ensure_control_visible(loadout._buttons[loadout._selected_id])
		await _layout()
		if resolution == Vector2i(960, 540):
			_capture("08-skills-960x540")
	get_window().size = Vector2i(1280, 720)
	await _layout()
	await _click(loadout.get_node("%SkillAction"))
	_check(PD.player.skill_slots[0].skill_id == "lightning", "Explicit skill purchase still assigns the correct typed slot")
	_check(not loadout.get_node("%SkillAction").visible,
		"An already equipped skill has no redundant Selected status button")
	_check_skill_layout(loadout, Vector2i(1280, 720))
	_check(loadout._buttons["lightning"].get_node("%EquippedBadge").visible
		and not loadout._buttons["fireball"].get_node("%EquippedBadge").visible,
		"Only the equipped skill has a check; the bought but unequipped skill keeps only its green border")
	before = PD.serialize().duplicate(true)
	await _click_at(loadout._buttons["lightning"].get_node("%EquippedBadge").get_global_rect().get_center())
	_check(PD.serialize() == before and loadout._selected_id == "lightning",
		"Clicking the equipped badge still selects the tile without modifying the loadout")
	await _click(loadout._buttons["fireball"])
	_check(PD.serialize() == before and loadout.get_node("%SkillAction").text == "Назначить",
		"Selecting an owned skill previews it without moving the equipped checkmark")
	_check_skill_markers(loadout)
	_capture("19-skill-ownership-and-equipment")
	await _click(loadout.get_node("%SkillAction"))
	_check(PD.player.skill_slots[0].skill_id == "fireball" and PD.player.money == before.player.money,
		"Explicitly assigning an owned skill moves the checkmark without charging again")
	_check_skill_markers(loadout)
	await _click(loadout._buttons["lightning"])
	await _click(loadout.get_node("%SkillAction"))
	_check(PD.serialize() == before, "Reassigning the previous skill restores the loadout without changing ownership")
	_check_skill_markers(loadout)
	await _click(loadout.slots[1])
	_check(loadout._buttons.size() == 4 and loadout._selected_slot == 1, "Support filters to the three legacy skills and magic shield")
	await _click(loadout._buttons["shield"])
	_capture("06-skills-support")
	await _click(loadout.slots[2])
	_check(loadout._buttons.size() == 24, "Ultimate includes three legacy, one free and twenty zonal skills")
	loadout.select_skill("wild_growth")
	await _layout()
	_check(loadout.get_node("%SkillAction").disabled and not loadout.get_node("%SkillAction").visible
		and loadout.get_node("%SkillBehavior").text.contains("3★"),
		"A locked zonal skill puts its unlock condition in its description, not on a redundant button")
	_capture("07-skills-ultimate")
	skill_wallet = PD.player.money
	PD.player.money = 0
	StateFixture.refresh_live()
	_check(loadout.get_node("%SkillAction").disabled and not loadout.get_node("%SkillAction").visible
		and loadout.get_node_or_null("%SkillSource") == null,
		"There is no extra source/price heading or impossible action for a locked skill")
	await _layout()
	_check_skill_layout(loadout, Vector2i(1280, 720))
	_capture("15-skill-missing-both")
	PD.player.money = skill_wallet
	StateFixture.refresh_live()
	before = PD.serialize().duplicate(true)
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		for skill: SkillData in DR.loadout_skills():
			loadout.select_slot(skill.slot.kind)
			loadout.select_skill(skill.id)
			await _layout()
			_check_skill_layout(loadout, resolution)
			_check(not loadout.get_node("%SkillAction").visible or loadout.get_node("%SkillSection").get_global_rect().encloses(loadout.get_node("%SkillAction").get_global_rect()),
				"Even the longest skill details keep the action visible: " + skill.id + " at " + str(resolution))
			if resolution == Vector2i(1280, 720):
				if skill.id == "meteor":
					_capture("16-skill-multiple-effects")
				elif skill.id == "fireball":
					_capture("17-skill-damage-and-ticks")
				elif skill.id == "thorns":
					_capture("18-skill-damage-and-charges")
			elif resolution == Vector2i(960, 540) and skill.id == "meteor":
				_capture("24-skill-multiple-effects-960x540")
	get_window().size = Vector2i(1280, 720)
	_check(PD.serialize() == before, "Browsing every typed skill leaves saved state unchanged")
	# The longest description must also fit when its explicit Assign action is visible.
	PD.campaign.owned_skill_ids.append("ice")
	PD.player.skill_slots[2].skill_id = "ice"
	StateFixture.refresh_live()
	loadout.select_slot(2)
	loadout.select_skill("meteor")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720)]:
		get_window().size = resolution
		await _layout()
		_check(loadout.get_node("%SkillAction").visible and loadout.get_node("%SkillAction").text == "Назначить",
			"The UI-only unequipped meteor fixture keeps its explicit action")
		_check_skill_layout(loadout, resolution)
		if resolution == Vector2i(960, 540):
			_capture("25-skill-multiple-effects-with-action-960x540-test-fixture")
	PD.restore(before)
	StateFixture.refresh_live()
	await _layout()
	_check(PD.serialize() == before, "The unequipped meteor fixture restores complete test state")
	await _test_slot_rows(loadout)
	await _click_tab(shop, 0)
	_check(shop._selected_id == "rootbreaker", "Switching tabs preserves the chosen equipment")
	for id: String in shop._buttons:
		shop.select_item(id)
		await _layout()
		_check_equipped_markers(shop)
		_check(shop.get_node("%ItemName").text == DR.items[id].display_name,
			"Each item reveals its name before purchase: " + id)
		_check(shop._buttons[id].tooltip_text == DR.items[id].display_name,
			"Each item tooltip uses the same revealed name: " + id)
		_check(shop.get_node("%ItemSection").get_global_rect().encloses(shop.get_node("%ItemAction").get_global_rect()),
			"Every item description keeps its explicit action visible: " + id)
	_check(PD.serialize() == before, "Browsing every item leaves saved state unchanged")
	shop.select_item("sword")
	await _layout()
	await _click(shop.get_node("%ItemAction"))
	_check(PD.player.equipment_slot("hand").item_id.is_empty(), "An equipped item's explicit Remove action unequips only its slot")
	_check_equipped_markers(shop)
	await _click(shop.get_node("%ItemAction"))
	_check(PD.player.equipment_slot("hand").item_id == "sword", "The same action equips the owned item again without charging")
	await _click(shop.get_node("%CloseButton"))
	_check(PD.player.equipment_slot("hand").item_id == "sword", "Closing the modal discards visual try-on")
	before = PD.serialize().duplicate(true)
	await _click(map.ui.get_node("%ShopButton"))
	shop = manager.current_dialog
	_check(shop._selected_id == "sword" and shop._buttons["sword"].button_pressed
		and shop.get_node("%PandaPreview").rig.hand_item.texture == DR.items["sword"].texture,
		"Opening the shop selects the equipped hand item rather than the cheaper owned hat")
	_check(PD.serialize() == before, "Selecting the equipped item on open does not mutate saved state")
	_capture("10-shop-default-hand")
	await _click_tab(manager.current_dialog, 1)
	_check(manager.current_dialog.get_node("%LoadoutPanel").visible, "The single shop entrance gives access to skills through its tab")
	await _click(manager.current_dialog.get_node("%CloseButton"))
	SB.item_equip_requested.emit("bottle", "hand")
	before = PD.serialize().duplicate(true)
	await _click(map.ui.get_node("%ShopButton"))
	shop = manager.current_dialog
	_check(shop._selected_id == "bottle" and shop.get_node("%PandaPreview").rig.hand_item.texture == DR.items["bottle"].texture,
		"Reopening selects the newly equipped hand item, not the previous sword")
	_check(PD.serialize() == before, "Reopening preserves equipment and wallet")
	await _click(shop.get_node("%CloseButton"))
	SB.item_unequip_requested.emit("hand")
	await _click(map.ui.get_node("%ShopButton"))
	shop = manager.current_dialog
	_check(shop._selected_id == "farmer_hat", "An empty hand falls back to the equipped head item")
	await _click(shop.get_node("%CloseButton"))
	SB.item_unequip_requested.emit("head")
	before = PD.serialize().duplicate(true)
	await _click(map.ui.get_node("%ShopButton"))
	shop = manager.current_dialog
	_check(shop._selected_id == "farmer_hat" and PD.serialize() == before,
		"With no equipment, the first owned item is previewed without equipping it")
	PD.campaign.owned_item_ids.assign(DR.items.keys())
	for id: String in shop._buttons:
		shop.select_item(id)
		await _layout()
		_check_equipment_layout(shop, Vector2i(1280, 720))
		var description: Label = shop.get_node("%ItemDescription")
		_check(description.text.is_empty() and not description.visible,
			"Revealed equipment needs no prose repeating its numerical bonuses: " + id)
	PD.restore(before)
	StateFixture.refresh_live()
	await _layout()
	_check_equipped_markers(shop)
	await _click(shop.get_node("%CloseButton"))
	map.queue_free()
	await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Catalog UI: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_slot_rows(loadout: SkillLoadout) -> void:
	var before: Dictionary = PD.serialize()
	var count: int = PD.player.skill_slots.size()
	var extra: SkillSlotData = PD.player.skill_slot("support").duplicate()
	extra.id = "extra_support"
	extra.skill_id = ""
	PD.player.skill_slots.append(extra)
	StateFixture.refresh_live()
	await _layout()
	_check(loadout.slots.size() == count + 1 and loadout.slots[count].skill_name.text == "Не назначен",
		"The loadout creates one row per resource slot, including an additional empty slot of an existing kind")
	# Exercise the extra row's signals without claiming it fits the approved three-slot geometry.
	loadout.slots[count].pressed.emit()
	loadout._buttons["heal"].pressed.emit()
	loadout.skill_action.pressed.emit()
	_check(PD.player.skill_slot("extra_support").skill_id == "heal"
		and PD.player.skill_slot("support").skill_id == "heal" and PD.player.money == before.player.money,
		"Assign requests address the selected concrete slot without charging or replacing its same-kind neighbour")
	PD.restore(before)
	StateFixture.refresh_live()
	await _layout()
	_check(loadout.slots.size() == count and PD.serialize() == before,
		"Restoring the normal array removes only the extra UI fixture and restores saved state exactly")


func _test_level_rewards(ui: MapUI) -> void:
	var before: Dictionary = PD.serialize().duplicate(true)
	var card: MapLevelCard = ui.level_card
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		for stars: int in 4:
			for lesson: CampaignLevelData in DR.campaign.all_levels():
				PD.campaign.level_ratings[lesson.id] = stars
			PD.campaign.unlocked_item_ids.clear()
			PD.campaign.unlocked_skill_ids.clear()
			StateFixture.refresh_live()
			# Includes the lesson with three rewards, not only a two-icon example.
			for lesson_index: int in [0, 5]:
				var lesson: CampaignLevelData = DR.campaign.zones[0].levels[lesson_index]
				if lesson_index == 5:
					for prerequisite: CampaignLevelData in DR.campaign.zones[0].levels.slice(0, 5):
						PD.campaign.level_ratings[prerequisite.id] = maxi(1, stars)
				ui.show_level_preview(lesson)
				await _layout()
				_check(card.rewards_section.is_visible_in_tree() and card.rewards.get_child_count() == lesson.all_unlocks().size()
					and card.get_node_or_null("%RewardDetails") == null,
					"A level has only its bottom reward icons, without the old explanatory list")
				_check(card.get_viewport_rect().encloses(card.get_global_rect())
					and card.get_global_rect().encloses(card.rewards_section.get_global_rect())
					and card.level_description.get_global_rect().end.y < card.rewards_section.get_global_rect().position.y
					and card.rewards_section.get_global_rect().end.y < card.play_button.get_global_rect().position.y,
					"Reward icons stay below the description and above Play at " + str(resolution))
				for index: int in lesson.all_unlocks().size():
					var reward: BaseGameData = lesson.all_unlocks()[index]
					var icon: LevelReward = card.rewards.get_child(index)
					var unlocked: bool = stars >= lesson.unlock_rating(reward)
					var art: Texture2D = (reward as ItemData).texture if reward is ItemData else (reward as SkillData).icon_texture
					_check(icon.texture == art and icon.material == (null if unlocked else CatalogTile.CONCEALED)
						and icon.check_badge.visible == unlocked and icon.check_badge.scene_file_path == "res://components/ui/check_badge.tscn",
						"An exact result reveals only its reward and the common check badge: %s at %d★" % [reward.id, stars])
					_check(card.rewards.get_global_rect().encloses(icon.get_global_rect())
						and icon.get_global_rect().encloses(icon.check_badge.get_global_rect()),
						"Each reward and its corner check fit their own bounds")
				if resolution == Vector2i(1280, 720) or (resolution == Vector2i(960, 540) and lesson_index == 5):
					_capture("24-rewards-%d-%d-stars-%dx%d" % [lesson_index, stars, resolution.x, resolution.y])
	PD.restore(before)
	ui.hide_level_preview()
	get_window().size = Vector2i(1280, 720)
	await _layout()
	_check(PD.serialize() == before, "Reward review restores the isolated fixture without purchasing anything")


func _layout() -> void:
	for frame: int in 4:
		await get_tree().process_frame


func _click(control: Control) -> void:
	var ancestor: Node = control.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			(ancestor as ScrollContainer).ensure_control_visible(control)
			await _layout()
		ancestor = ancestor.get_parent()
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	await _click_at(point)


func _click_tab(shop: BaseDialog, index: int) -> void:
	var bar: TabBar = shop.get_node("%Tabs").get_tab_bar()
	await _click_at(bar.get_global_transform_with_canvas() * bar.get_tab_rect(index).get_center())


func _check_tabs_centered(shop: BaseDialog, resolution: Vector2i) -> void:
	var bar: TabBar = shop.get_node("%Tabs").get_tab_bar()
	var left: float = bar.get_tab_rect(0).position.x
	var right: float = bar.get_tab_rect(1).end.x
	var center: Vector2 = bar.get_global_transform_with_canvas() * Vector2((left + right) * 0.5, 0)
	_check(absf(center.x - shop.get_viewport_rect().get_center().x) <= 1.0,
		"The tab pair is centered on the screen at " + str(resolution))


func _check_codex_layout(codex: BaseDialog, resolution: Vector2i) -> void:
	var column: VBoxContainer = codex.get_node("%EntryColumn")
	var section: HBoxContainer = codex.get_node("%EntrySection")
	var catalog: Control = codex.get_node("%CatalogSection")
	var visuals: PanelContainer = codex.get_node("%EnemyVisuals")
	var art: Control = codex.get_node("%EnemyArtSection")
	var stats_section: Control = codex.get_node("%EnemyStatsSection")
	var stats: HBoxContainer = codex.get_node("%EnemyStats")
	var portrait: Control = codex.get_node("%EnemyPortrait")
	var details_section: PanelContainer = codex.get_node("%DetailsSection")
	var details: VBoxContainer = codex.get_node("%Details")
	var title: Control = codex.get_node("%EnemyName")
	var scroll: ScrollContainer = codex.get_node("%DetailsScroll")
	var description: Control = codex.get_node("%EnemyDescription")
	var skills_section: MarginContainer = codex.get_node("%SkillsSection")
	var skills_scroll: ScrollContainer = codex.get_node("%SkillsScroll")
	var skills_body: VBoxContainer = skills_scroll.get_child(0)
	var skills: Control = codex.get_node("%Skills")
	var context: String = "Codex at " + str(resolution) + ": " + codex._selected_id
	_check_split_sections(section, visuals, art, stats_section, details_section, context)
	_check(codex.get_viewport_rect().encloses(column.get_global_rect())
		and catalog.get_global_rect().end.x < visuals.get_global_rect().position.x
		and absf(catalog.get_global_rect().position.y - visuals.get_global_rect().position.y) <= 1.0
		and absf(catalog.get_global_rect().end.y - column.get_global_rect().end.y) <= 1.0,
		context + ": the grouped catalog remains left of the matching detail cards")
	_check(art.is_ancestor_of(portrait) and stats_section.is_ancestor_of(stats)
		and art.get_global_rect().encloses(portrait.get_global_rect())
		and portrait.size.x >= 340 and portrait.size.y >= 140 and portrait.size.y < column.size.y * 0.5
		and portrait.get_global_rect().end.y < stats.get_global_rect().position.y
		and absf(stats.get_global_rect().get_center().x - portrait.get_global_rect().get_center().x) <= 1.0,
		context + ": compact monster art sits above centered stats without filling the full-height column")
	_check(details.get_child(0) == title and details.get_child(1) == scroll
		and scroll.get_child_count() == 1 and scroll.get_child(0) == description
		and not details_section.is_ancestor_of(skills)
		and portrait.get_global_rect().end.x < title.get_global_rect().position.x
		and absf(portrait.get_global_rect().position.y - title.get_global_rect().position.y) <= 1.0
		and title.get_global_rect().end.y < description.get_global_rect().position.y,
		context + ": the upper-right card contains only the title and description")
	_check(details_section.get_global_rect().encloses(details.get_global_rect())
		and scroll.get_global_rect().encloses(description.get_global_rect()) and scroll.scroll_vertical == 0,
		context + ": the complete description fits beside the monster without scrolling")
	_check(column.get_child_count() == 2 and column.get_child(0) == section and column.get_child(1) == skills_section
		and skills_section.is_ancestor_of(skills) and skills_section.is_ancestor_of(codex.get_node("%UnknownSkills"))
		and skills_section.get_global_rect().position.y - section.get_global_rect().end.y >= 18.0
		and absf(skills_section.get_global_rect().position.x - section.get_global_rect().position.x) <= 1.0
		and absf(skills_section.size.x - section.size.x) <= 1.0 and absf(skills_section.size.y - section.size.y) <= 1.0,
		context + ": individual skill cards stay below the preview, with equal upper/lower viewing areas")
	_check(skills_scroll.get_global_rect().encloses(skills_body.get_global_rect()) and skills_scroll.scroll_vertical == 0,
		context + ": all skills or the unknown placeholder fit without scrolling (scroll %s, body %s)" % [skills_scroll.get_global_rect(), skills_body.get_global_rect()])
	_check(skills_section.theme_type_variation.is_empty()
		and skills.get_parent() == skills_body,
		context + ": the skill list has no encompassing white backplate")
	var cards: Array[PanelContainer] = []
	if codex.get_node("%UnknownSkillsSection").visible:
		cards.append(codex.get_node("%UnknownSkillsSection"))
		_check(skills.get_child_count() == 0 and codex.get_node("%UnknownSkills").text == "???",
			context + ": unknown abilities use one generic card without revealing the real count")
	else:
		for child: PanelContainer in skills.get_children():
			cards.append(child)
	var previous_bottom: float = skills_section.get_global_rect().position.y - 16.0
	for card: PanelContainer in cards:
		var style: StyleBoxFlat = card.get_theme_stylebox("panel") as StyleBoxFlat
		_check(style == visuals.get_theme_stylebox("panel") and style.shadow_size == 0
			and card.find_children("*", "PanelContainer", true, true).is_empty(),
			context + ": each skill has its own flat white backplate, without nested panels")
		_check(skills_scroll.get_global_rect().encloses(card.get_global_rect())
			and absf(card.get_global_rect().position.x - section.get_global_rect().position.x) <= 1.0
			and absf(card.size.x - section.size.x) <= 1.0
			and card.get_global_rect().position.y - previous_bottom >= 16.0
			and is_equal_approx(card.size.y, ceilf(card.get_combined_minimum_size().y)),
			context + ": skill cards keep natural content height, full width and visible gaps")
		for content: Control in card.get_children():
			_check(card.get_global_rect().encloses(content.get_global_rect()),
				context + ": the skill icon and text fit their own card")
		previous_bottom = card.get_global_rect().end.y
		if card is SkillDescription:
			_check_visible_labels(card, ["Title", "ParameterValue", "Behavior"], context + ": skill card")
			_check(card.get_node_or_null("%Facts") == null,
				context + ": the old numeric label formatter cannot reappear in skill cards")
	var last_right: float = stats.get_global_rect().position.x
	for value_name: String in ["Health", "Attack", "Defense"]:
		var value: Label = codex.get_node("%" + value_name)
		var pair: HBoxContainer = value.get_parent()
		var icon: Control = pair.get_child(0)
		_check(stats_section.get_global_rect().encloses(pair.get_global_rect())
			and pair.get_global_rect().position.x >= last_right
			and icon.get_global_rect().end.x < value.get_global_rect().position.x
			and absf(icon.get_global_rect().get_center().y - value.get_global_rect().get_center().y) <= 1.0
			and value.accessibility_name.ends_with(": " + value.text),
			context + ": the inline icon/value pair fits below the monster with accessible meaning: " + value_name)
		last_right = pair.get_global_rect().end.x


func _check_codex_skill(card: SkillDescription, skill: SkillData, caster_attack: int) -> void:
	var stats: HFlowContainer = card.get_node("%SkillStats")
	var behavior: Label = card.get_node("%Behavior")
	_check(card.get_node("%Icon").texture == skill.icon_texture
		and card.get_node("%Title").text == skill.display_name
		and behavior.text == SkillText.behavior(skill),
		"Codex skill artwork, name and plain-language description match the source: " + skill.id)
	var digits: RegEx = RegEx.new()
	digits.compile("[0-9]")
	_check(digits.search(behavior.text) == null and not behavior.text.contains(":"),
		"No damage/healing/shield labels or numerical duplicates in codex prose: " + skill.id)
	_check(not behavior.text.contains("·") and not behavior.text.contains("\n") and behavior.text.ends_with("."),
		"Codex descriptions use complete sentences, not disconnected rule fragments: " + skill.id)
	_check(card.get_node_or_null("%Facts") == null and card.get_node_or_null("%Description") == null,
		"Codex skills have neither the legacy Facts formatter nor a repeated description: " + skill.id)
	_check(card.get_global_rect().encloses(stats.get_global_rect())
		and card.get_global_rect().encloses(behavior.get_global_rect())
		and card.get_node("%Title").get_global_rect().end.y < stats.get_global_rect().position.y
		and stats.get_global_rect().end.y < behavior.get_global_rect().position.y,
		"Icon/value parameters and rules fit the skill's own card: " + skill.id)
	_check_parameter_widgets(stats, skill, caster_attack, "Codex: " + skill.id)
	_check_visible_labels(card, ["Title", "ParameterValue", "Behavior"], "Codex: " + skill.id)


func _check_parameter_widgets(stats: HFlowContainer, skill: SkillData, caster_attack: int, context: String,
		caster_stats: Dictionary[int, int] = {}) -> void:
	var parameters: Array[Dictionary] = SkillText.parameters(skill, caster_attack, caster_stats)
	_check(stats.scene_file_path == "res://components/ui/skill_parameters.tscn",
		context + ": codex and shop use the same parameter rendering component")
	_check(stats.get_child_count() == parameters.size(), context + ": every numerical parameter has its own icon/value pair")
	var numeric: RegEx = RegEx.new()
	numeric.compile("^[+−-]?[0-9]+$")
	for index: int in parameters.size():
		var row: HBoxContainer = stats.get_child(index)
		var icon: TextureRect = row.get_node("Icon")
		var value: Label = row.get_node("ParameterValue")
		_check(icon.texture == parameters[index].icon and value.text == parameters[index].value
			and row.tooltip_text == parameters[index].meaning and value.accessibility_name == parameters[index].meaning
			and row.get_meta("effect_id") == parameters[index].effect_id and row.get_meta("metric") == parameters[index].metric,
			context + ": icon, real value, units and effect identity are preserved")
		_check(numeric.search(value.text) != null and row.get_child_count() == 2
			and row.get_child(0) == icon and row.get_child(1) == value,
			context + ": only an icon and a number, never a visible stat-name label")
		_check(stats.get_global_rect().encloses(row.get_global_rect())
			and icon.get_global_rect().end.x < value.get_global_rect().position.x
			and absf(icon.get_global_rect().get_center().y - value.get_global_rect().get_center().y) <= 1.0,
			context + ": each icon and number fit on the same line")


func _check_equipment_layout(shop: BaseDialog, resolution: Vector2i) -> void:
	var equipment: HBoxContainer = shop.get_node("%Equipment")
	var panda: PanelContainer = shop.get_node("%PandaSection")
	var stats: Control = shop.get_node("%StatsSection")
	var stat_list: VBoxContainer = shop.get_node("%EquipmentStats")
	var preview: Control = shop.get_node("%PreviewSection")
	var item: PanelContainer = shop.get_node("%ItemSection")
	var content: VBoxContainer = shop.get_node("%ItemContent")
	var catalog: Control = shop.get_node("%CatalogSection")
	var art_section: Control = shop.get_node("%ItemArtSection")
	var stats_section: Control = shop.get_node("%ItemStatsSection")
	var visuals: MarginContainer = shop.get_node("%ItemVisuals")
	var details_section: MarginContainer = shop.get_node("%ItemDetailsSection")
	var details: VBoxContainer = shop.get_node("%ItemDetails")
	var name_label: Label = shop.get_node("%ItemName")
	var bonuses: Control = shop.get_node("%ItemStats")
	var icon: Control = shop.get_node("%ItemIcon")
	var action: Control = shop.get_node("%ItemAction")
	var action_center: Control = shop.get_node("%ItemActionCenter")
	var description: Control = shop.get_node("%ItemDescription").get_parent()
	_check_stacked_sections(item, content, visuals, art_section, stats_section, details_section, name_label,
		"Equipment at " + str(resolution))
	_check_visual_card(panda, preview, stats, "Panda at " + str(resolution))
	_check(stats.is_ancestor_of(stat_list) and not preview.is_ancestor_of(stats)
		and preview.get_global_rect().end.y < stats.get_global_rect().position.y,
		"Panda preview is above its named stat list on the same backplate at " + str(resolution))
	_check(shop.get_viewport_rect().encloses(panda.get_global_rect())
		and panda.get_theme_stylebox("panel") == item.get_theme_stylebox("panel"),
		"Panda and equipment use the same card style and fit the screen at " + str(resolution))
	_check(equipment.get_child_count() == 3 and equipment.get_child(0) == panda
		and equipment.get_child(1) == catalog and equipment.get_child(2).is_ancestor_of(item)
		and panda.get_global_rect().end.x < catalog.get_global_rect().position.x
		and catalog.get_global_rect().end.x < item.get_global_rect().position.x,
		"Equipment uses three columns like skills: panda, item list, selected item at " + str(resolution))
	for column: Control in [panda, catalog, item]:
		_check(equipment.get_global_rect().encloses(column.get_global_rect())
			and shop.get_viewport_rect().encloses(column.get_global_rect())
			and absf(column.get_global_rect().position.y - panda.get_global_rect().position.y) <= 1.0
			and absf(column.get_global_rect().end.y - panda.get_global_rect().end.y) <= 1.0,
			"Each equipment-shop column spans both rows and remains on-screen at " + str(resolution))
	for group: CatalogGroup in shop._groups.values():
		_check(group.entries.columns == 4, "The central equipment list uses four tiles per row like skills")
	_check(art_section.is_ancestor_of(icon) and stats_section.is_ancestor_of(bonuses)
		and details_section.is_ancestor_of(details) and details.get_child_count() == 2
		and details.get_child(0) == description and details.get_child(1) == action_center,
		"The top item block holds the name, icon and bonuses; the lower block holds description and action at " + str(resolution))
	_check(name_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and name_label.get_global_rect().end.y < icon.get_global_rect().position.y
		and icon.size.x >= 340 and icon.size.y >= 140 and art_section.get_global_rect().encloses(icon.get_global_rect()),
		"The item title is centered above the large icon, matching the selected skill at " + str(resolution))
	_check(icon.get_global_rect().end.y < bonuses.get_global_rect().position.y
		and description.get_global_rect().end.y < action_center.get_global_rect().position.y
		and absf(bonuses.get_global_rect().get_center().x - icon.get_global_rect().get_center().x) <= 1.0
		and bonuses.get_global_rect().end.y < description.get_global_rect().position.y
		and stats_section.get_global_rect().encloses(bonuses.get_global_rect()),
		"Bonuses are centered under the icon, above the description and its compact action at " + str(resolution))
	_check(details_section.get_global_rect().encloses(action_center.get_global_rect()),
		"The action block stays inside the detail card even when the locked action is absent")
	if action.visible:
		_check(action_center.get_global_rect().encloses(action.get_global_rect())
		and action.size.x < action_center.size.x
		and action.size.x <= ceilf(action.get_combined_minimum_size().x)
		and action.size.y <= ceilf(action.get_combined_minimum_size().y)
		and action.get_global_rect().get_center().distance_to(action_center.get_global_rect().get_center()) <= 1.0,
			"The action stays at compact natural size in the center of its block at " + str(resolution))
	_check(shop.get_node_or_null("%ItemRequirement") == null, "There is no separate shortage label beside the purchase button")
	var row_names: Array[String] = ["EquipmentHealthStat", "EquipmentAttackStat", "EquipmentDefenseStat", "EquipmentMagic", "EquipmentSummoning"]
	var stat_names: Array[String] = ["Здоровье", "Сила", "Защита", "Магия", "Призыв"]
	var base: PlayerData = DR.player_template
	var current_stats: Array[int] = [
		base.base_value("max_health") + EquipmentUtils.bonus(PD.player, DR.items, "max_health"),
		base.base_value("strength") + EquipmentUtils.bonus(PD.player, DR.items, "strength"),
		base.base_value("defense") + EquipmentUtils.defense(PD.player, DR.items),
		base.base_value("magic") + EquipmentUtils.bonus(PD.player, DR.items, "magic"),
		base.base_value("summoning") + EquipmentUtils.bonus(PD.player, DR.items, "summoning"),
	]
	_check(stat_list.get_child_count() == row_names.size(), "All five panda stats have their own named list row")
	var value_column_offset: float = 0.0
	var change_column_offset: float = 0.0
	for index: int in row_names.size():
		var row: EquipmentStatRow = shop.get_node("%" + row_names[index])
		var change_column: MarginContainer = row.get_node("%ChangeColumn")
		_check(row.value_label.text == str(current_stats[index]),
			"Selecting any item keeps the main stat at its current equipped value: " + stat_names[index])
		_check(row.scene_file_path == "res://components/ui/equipment_stat_row.tscn"
			and stat_list.get_child(index) == row and row.stat_name_label.text == stat_names[index]
			and row.icon.texture != null and row.get_child_count() == 4
			and row.get_child(2) == row.value_label and row.get_child(3) == change_column,
			"Every panda stat uses the same icon/name/comparison component: " + stat_names[index])
		_check(stats.get_global_rect().encloses(row.get_global_rect())
			and row.get_global_rect().encloses(row.icon.get_global_rect())
			and row.get_global_rect().encloses(row.stat_name_label.get_global_rect())
			and row.get_global_rect().encloses(row.value_label.get_global_rect())
			and row.icon.get_global_rect().end.x < row.stat_name_label.get_global_rect().position.x
			and row.stat_name_label.get_global_rect().end.x < row.value_label.get_global_rect().position.x
			and absf(row.icon.get_global_rect().get_center().y - row.stat_name_label.get_global_rect().get_center().y) <= 1.0
			and absf(row.stat_name_label.get_global_rect().get_center().y - row.value_label.get_global_rect().get_center().y) <= 1.0,
			"The icon, visible name and result stay on one readable line: " + stat_names[index] + " at " + str(resolution))
		_check(is_equal_approx(row.value_label.position.x - row.stat_name_label.get_rect().end.x,
			float(row.get_theme_constant("separation")))
			and is_equal_approx(change_column.get_rect().end.x, row.size.x)
			and change_column.size.x >= 80.0
			and row.value_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
			and row.change_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
			and (row.stat_name_label.size_flags_horizontal & Control.SIZE_EXPAND) != 0,
			"The name fills spare space while values and changes use separate right-aligned columns")
		if index == 0:
			value_column_offset = row.value_label.position.x
			change_column_offset = change_column.position.x
		_check(is_equal_approx(row.value_label.position.x, value_column_offset)
			and is_equal_approx(change_column.position.x, change_column_offset),
			"Values and changes form aligned columns, including rows with hidden zero changes")
		if index > 0:
			var previous: Control = stat_list.get_child(index - 1)
			_check(previous.get_global_rect().end.y < row.get_global_rect().position.y,
				"Panda stat rows form a vertical list without overlap at " + str(resolution))
		if row.change_label.visible:
			_check(row.change_label.get_parent() == change_column
				and row.get_global_rect().encloses(row.change_label.get_global_rect())
				and row.change_label.get_global_rect().position.x > row.value_label.get_global_rect().end.x
				and absf(row.change_label.get_global_rect().get_center().y - row.value_label.get_global_rect().get_center().y) <= 1.0
				and row.change_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT
				and not row.change_label.text.contains("(") and not row.change_label.text.contains(")"),
				"Stat differences use the far-right column without parentheses: " + stat_names[index] + " at " + str(resolution))


func _check_equipped_markers(shop: BaseDialog) -> void:
	for id: String in shop._buttons:
		var item: ItemData = DR.items[id]
		var equipped: bool = PD.player.is_item_equipped(item.id)
		_check_catalog_state(shop._buttons[id], PD.campaign.owned_item_ids.has(id), equipped, "Equipment: " + id)


func _check_skill_layout(loadout: SkillLoadout, resolution: Vector2i) -> void:
	var slots_section: PanelContainer = loadout.get_node("%SlotsSection")
	var section: PanelContainer = loadout.get_node("%SkillSection")
	var content: VBoxContainer = loadout.get_node("%SkillContent")
	var catalog: Control = loadout.get_node("%CatalogSection")
	var art_section: Control = loadout.get_node("%SkillArtSection")
	var stats_section: Control = loadout.get_node("%SkillStatsSection")
	var visuals: MarginContainer = loadout.get_node("%SkillVisuals")
	var details_section: MarginContainer = loadout.get_node("%SkillDetailsSection")
	var icon: Control = loadout.get_node("%SkillIcon")
	var details: VBoxContainer = loadout.get_node("%SkillDetails")
	var title: Control = loadout.get_node("%SkillName")
	var facts: ScrollContainer = loadout.get_node("%FactsScroll")
	var behavior: Label = loadout.get_node("%SkillBehavior")
	var action_center: Control = loadout.get_node("%SkillActionCenter")
	var action: Control = loadout.get_node("%SkillAction")
	_check_skill_markers(loadout)
	for index: int in loadout.slots.size():
		_check(loadout.slots[index].tooltip_text == SkillText.behavior(DR.skills[PD.player.skill_slots[index].skill_id]),
			"Slot tooltips use the same plain-language description without numeric stats")
	_check(loadout.ordinary_button.get_global_rect().end.y < loadout.slots[0].get_global_rect().position.y
		and loadout.slots[0].slot_name.text == "Навык"
		and loadout.slots[0].get_global_rect().end.y < loadout.slots[2].get_global_rect().position.y
		and loadout.slots[2].get_global_rect().end.y < loadout.slots[1].get_global_rect().position.y,
		"Rows stay ordered Ordinary attack, Skill, Ultimate, Support at " + str(resolution))
	_check(loadout.get_child_count() == 3 and loadout.get_child(0) == slots_section
		and loadout.get_child(1) == catalog and loadout.get_child(2).is_ancestor_of(section)
		and slots_section.get_global_rect().end.x < catalog.get_global_rect().position.x
		and catalog.get_global_rect().end.x < section.get_global_rect().position.x,
		"Skills use three columns: current slots, skill list, selected skill at " + str(resolution))
	for column: Control in [slots_section, catalog, section]:
		_check(loadout.get_global_rect().encloses(column.get_global_rect())
			and loadout.get_viewport_rect().encloses(column.get_global_rect())
			and absf(column.get_global_rect().position.y - slots_section.get_global_rect().position.y) <= 1.0
			and absf(column.get_global_rect().end.y - slots_section.get_global_rect().end.y) <= 1.0,
			"Each skill-shop column spans both rows and remains on-screen at " + str(resolution))
	for group: CatalogGroup in loadout._groups.values():
		_check(group.entries.columns == 4, "The central skill list uses four tiles per row without horizontal scrolling")
	_check(section.get_child_count() == 1 and section.get_child(0) == content
		and content.get_child_count() == 2 and content.get_child(0) == visuals and content.get_child(1) == details_section
		and visuals.theme_type_variation.is_empty() and details_section.theme_type_variation.is_empty(),
		"The right column keeps one shared backing, with art/stats above the description")
	for panel: Node in section.find_children("*", "PanelContainer", true, false):
		_check(panel.name == "_focus" and panel.get_parent() is ScrollContainer,
			"The selected skill adds no nested backplates around the icon, stats or description")
	var style: StyleBoxFlat = section.get_theme_stylebox("panel") as StyleBoxFlat
	_check(section.theme_type_variation == &"CatalogSection" and style != null and style.shadow_size == 0,
		"The selected skill keeps the existing shared flat border and padding")
	var visual_content: VBoxContainer = visuals.get_child(0) as VBoxContainer
	_check(visual_content != null and visual_content.get_child_count() == 3
		and visual_content.get_child(0) == title and visual_content.get_child(1) == art_section
		and visual_content.get_child(2) == stats_section
		and title.get_global_rect().end.y < art_section.get_global_rect().position.y
		and art_section.get_global_rect().end.y < stats_section.get_global_rect().position.y
		and visuals.get_global_rect().end.y < details_section.get_global_rect().position.y
		and absf(visuals.size.x - details_section.size.x) <= 1.0,
		"The selected skill stacks its name, picture and stats in the top row, then description below at " + str(resolution))
	_check(icon.size.x >= 340 and icon.size.y >= 140 and art_section.get_global_rect().encloses(icon.get_global_rect())
		and section.get_global_rect().encloses(content.get_global_rect())
		and content.get_global_rect().encloses(visuals.get_global_rect())
		and content.get_global_rect().encloses(details_section.get_global_rect())
		and visuals.get_global_rect().encloses(title.get_global_rect())
		and visuals.get_global_rect().encloses(art_section.get_global_rect())
		and visuals.get_global_rect().encloses(stats_section.get_global_rect())
		and details_section.get_global_rect().encloses(details.get_global_rect())
		and details.get_child_count() == 2 and details.get_child(0) == facts and details.get_child(1) == action_center
		and facts.get_global_rect().end.y < action_center.get_global_rect().position.y,
		"The large skill picture, stats, description and compact action stay inside their right-column blocks at " + str(resolution))
	var selected: SkillData = DR.skills[loadout._selected_id]
	var known: bool = PD.campaign.owned_skill_ids.has(selected.id) or PD.campaign.is_content_unlocked(selected)
	_check(behavior.text == (SkillText.behavior(selected) if known else ProgressionUtils.unlock_text(selected, DR.campaign))
		and facts.get_global_rect().encloses(behavior.get_global_rect()) and facts.scroll_vertical == 0,
		"The complete plain-language description fits above the action without scrolling: " + loadout._selected_id + " at " + str(resolution))
	var base: PlayerData = DR.player_template
	var caster_stats: Dictionary[int, int] = {
		Constants.CombatStat.STRENGTH: base.base_value("strength") + EquipmentUtils.bonus(PD.player, DR.items, "strength"),
		Constants.CombatStat.MAGIC: base.base_value("magic") + EquipmentUtils.bonus(PD.player, DR.items, "magic"),
		Constants.CombatStat.SUMMONING: base.base_value("summoning") + EquipmentUtils.bonus(PD.player, DR.items, "summoning")}
	var parameters: Array[Dictionary] = []
	if known:
		parameters = SkillText.parameters(selected, caster_stats[Constants.CombatStat.STRENGTH], caster_stats)
	else:
		parameters.append({"icon": null, "value": "?", "meaning": "Эффекты скрыты"})
	var stats: HFlowContainer = loadout.get_node("%SkillStats")
	if known:
		_check_parameter_widgets(stats, selected, caster_stats[Constants.CombatStat.STRENGTH],
			"Shop: " + loadout._selected_id, caster_stats)
	_check(stats.get_child_count() == parameters.size(), "Every effect parameter has its own icon/value pair: " + loadout._selected_id)
	for index: int in parameters.size():
		var row: HBoxContainer = stats.get_child(index)
		_check(row.get_node("Icon").texture == parameters[index].icon
			and row.get_node("ParameterValue").text == parameters[index].value
			and row.tooltip_text == parameters[index].meaning
			and row.get_node("ParameterValue").accessibility_name == parameters[index].meaning
			and stats_section.get_global_rect().encloses(row.get_global_rect()),
			"Numerical skill parameters stay below the picture in the shared card, with accessible units: " + loadout._selected_id)
	_check(loadout.get_node_or_null("%SkillRequirement") == null, "Skills have no separate shortage label beside the action")
	if action.visible:
		_check(action_center.get_global_rect().encloses(action.get_global_rect())
			and action.size.x < action_center.size.x
			and action.size.x <= ceilf(action.get_combined_minimum_size().x)
			and action.size.y <= ceilf(action.get_combined_minimum_size().y)
			and action.get_global_rect().get_center().distance_to(action_center.get_global_rect().get_center()) <= 1.0,
			"The skill button is compact and centered below its effects at " + str(resolution))


func _check_stacked_sections(card: PanelContainer, content: VBoxContainer, visuals: MarginContainer,
		art: Control, stats: Control, details: MarginContainer, title: Label, context: String) -> void:
	_check(card.get_child_count() == 1 and card.get_child(0) == content
		and content.get_child_count() == 2 and content.get_child(0) == visuals and content.get_child(1) == details,
		context + ": art, stats, description and action share one backplate with two transparent rows")
	var nested_panels: Array[Node] = card.find_children("*", "PanelContainer", true, false)
	for panel: Node in nested_panels:
		_check(panel.name == "_focus" and panel.get_parent() is ScrollContainer,
			context + ": no authored nested backplates, only the engine's scroll focus overlay")
	_check(visuals.theme_type_variation.is_empty() and details.theme_type_variation.is_empty(),
		context + ": neither inner row paints a separate backplate")
	var visual_content: VBoxContainer = visuals.get_child(0) as VBoxContainer
	_check(visual_content != null and visual_content.get_child_count() == 3
		and visual_content.get_child(0) == title and visual_content.get_child(1) == art
		and visual_content.get_child(2) == stats,
		context + ": the name and picture remain above their stats in the upper row")
	_check(card.get_global_rect().encloses(content.get_global_rect())
		and content.get_global_rect().encloses(visuals.get_global_rect())
		and content.get_global_rect().encloses(details.get_global_rect())
		and visuals.get_global_rect().encloses(title.get_global_rect())
		and visuals.get_global_rect().encloses(art.get_global_rect())
		and visuals.get_global_rect().encloses(stats.get_global_rect())
		and title.get_global_rect().end.y < art.get_global_rect().position.y
		and art.get_global_rect().end.y < stats.get_global_rect().position.y
		and absf(art.size.x - stats.size.x) <= 1.0,
		context + ": both rows and the title/art/stat stack fit inside the common card")
	_check(details.get_global_rect().position.y - visuals.get_global_rect().end.y >= 18.0
		and absf(visuals.get_global_rect().position.x - details.get_global_rect().position.x) <= 1.0
		and absf(visuals.get_global_rect().end.x - details.get_global_rect().end.x) <= 1.0,
		context + ": the description stays below the artwork and stats with aligned edges and a readable gap")
	var style: StyleBoxFlat = card.get_theme_stylebox("panel") as StyleBoxFlat
	_check(card.theme_type_variation == &"CatalogSection" and style != null and style.shadow_size == 0,
		context + ": the one common backplate keeps the existing flat border and padding")


func _check_split_sections(row: HBoxContainer, visuals: PanelContainer, art: Control,
		stats: Control, details: PanelContainer, context: String) -> void:
	_check_visual_card(visuals, art, stats, context)
	_check(row.get_child_count() == 2 and row.get_child(0) == visuals and row.get_child(1) == details,
		context + ": a shared art/stats card beside the separate description card")
	_check(details.get_global_rect().position.x - visuals.get_global_rect().end.x >= 18.0
		and absf(visuals.get_global_rect().position.y - details.get_global_rect().position.y) <= 1.0
		and absf(visuals.get_global_rect().end.y - details.get_global_rect().end.y) <= 1.0,
		context + ": matching panel edges with a visible gap")
	var details_style: StyleBoxFlat = details.get_theme_stylebox("panel") as StyleBoxFlat
	_check(details.theme_type_variation == &"CatalogSection" and details_style != null and details_style.shadow_size == 0,
		context + ": description panel uses the existing border and padding without inner shadows")


func _check_visual_card(card: PanelContainer, art: Control, stats: Control, context: String) -> void:
	var content: VBoxContainer = card.get_child(0) as VBoxContainer
	_check(card.get_child_count() == 1 and content != null and content.get_child_count() == 2
		and content.get_child(0) == art and content.get_child(1) == stats
		and card.find_children("*", "PanelContainer", true, false).is_empty(),
		context + ": one backplate, image above stats, no nested backplates")
	_check(card.get_global_rect().encloses(art.get_global_rect()) and card.get_global_rect().encloses(stats.get_global_rect())
		and art.get_global_rect().end.y < stats.get_global_rect().position.y
		and absf(art.size.x - stats.size.x) <= 1.0,
		context + ": art and stats fit the same card in a consistent vertical stack")
	var style: StyleBoxFlat = card.get_theme_stylebox("panel") as StyleBoxFlat
	_check(card.theme_type_variation == &"CatalogSection" and style != null and style.shadow_size == 0,
		context + ": the common card style has no inner shadow")


func _check_skill_parameters() -> void:
	for icon: Texture2D in [SkillText.TICKS, SkillText.CHARGES, SkillText.PIERCING]:
		_check(icon.resource_path.ends_with(".png") and icon.get_size() == Vector2(256, 256)
			and icon.get_image().detect_alpha() != Image.ALPHA_NONE,
			"Effect metrics use normalized, transparent generated PNG icons: " + icon.resource_path)
	var expected: Dictionary = {
		"fireball": ["2", "1", "2"], "lightning": ["4"], "drain": ["2", "+1"],
		"poison": ["1", "1", "3"], "chain": ["3"], "heal": ["+2"], "shield": ["2"],
		"renewal": ["+1", "2"], "meteor": ["1", "1", "1", "1"], "ice": ["4"], "thorns": ["2", "4"],
	}
	var digits: RegEx = RegEx.new()
	digits.compile("[0-9]")
	for skill: SkillData in DR.skills.values():
		var behavior: String = SkillText.behavior(skill)
		_check(digits.search(behavior) == null and not behavior.contains(":")
			and not behavior.contains("·") and not behavior.contains("\n")
			and not behavior.is_empty() and behavior.ends_with("."),
			"Every skill has connected, child-friendly sentences without numerical stats or rule separators: " + skill.id)
		var source_parameters: Array[Dictionary] = SkillText.parameters(skill, 6)
		var changed: SkillData = SkillData.new()
		changed.target_rule = skill.target_rule
		for effect: SkillEffectData in skill.effects:
			# External .tres effects can stay shared even with Resource.duplicate(true).
			var copy: SkillEffectData = effect.duplicate()
			copy.power += 7
			copy.duration += 9
			if copy.armor_piercing > 0:
				copy.armor_piercing += 3
			changed.effects.append(copy)
		_check(SkillText.behavior(changed) == behavior,
			"Changing damage, healing, ticks, charges or piercing amounts cannot leak numbers into prose: " + skill.id)
		_check(SkillText.parameters(skill, 6) == source_parameters,
			"Description fixtures never mutate real combat resources: " + skill.id)
	for skill: SkillData in DR.loadout_skills():
		var parameters: Array[Dictionary] = SkillText.parameters(skill, 6)
		var values: Array[String] = []
		for parameter: Dictionary in parameters:
			values.append(parameter.value)
			_check(parameter.icon != null and not parameter.meaning.is_empty(), "Every skill parameter has an icon and unit: " + skill.id)
			if parameter.metric == "ticks":
				_check(parameter.icon == SkillText.TICKS and parameter.meaning.contains("ответах"), "Ticks use the hourglass, not an attack count: " + skill.id)
			elif parameter.metric == "charges":
				_check(parameter.icon == SkillText.CHARGES and parameter.meaning.contains("срабатывания"), "Reflection uses charges, not answer ticks")
		if expected.has(skill.id):
			_check(values == expected[skill.id], "Real power, healing, tick and charge counts: " + skill.id)
		else:
			_check(not values.is_empty() and skill.validate().is_empty(), "Every new skill exposes its valid effect parameters: " + skill.id)
		_check(digits.search(SkillText.behavior(skill)) == null, "The right description does not repeat numeric stats: " + skill.id)
	_check_skill_descriptions()
	var attack_skill: SkillData = SkillData.new()
	attack_skill.effects = [DR.skill_effects["attack"]]
	_check(SkillText.parameters(attack_skill, 9)[0].value == "9", "Attack-scaled parameters use the actual equipped attack")
	attack_skill.effects = [DR.skill_effects["deep_piercing_attack"]]
	_check(SkillText.parameters(attack_skill, 9)[1].icon == SkillText.PIERCING
		and SkillText.parameters(attack_skill, 9)[1].value == str(DR.skill_effects["deep_piercing_attack"].armor_piercing),
		"Partial armor piercing has a distinct shield/arrow icon and the real amount")


func _check_skill_descriptions() -> void:
	var expected: Dictionary = {
		"fireball": "Наносит урон одному противнику и поджигает его, если удар отнял здоровье. Ожог отнимает здоровье после каждого ответа, несмотря на защиту.",
		"poison": "Наносит урон одному противнику и отравляет его, если удар отнял здоровье. Яд отнимает здоровье после каждого ответа, несмотря на защиту.",
		"lightning": "Бьёт живых противников по очереди, распределяя между ними урон. Этот урон не уменьшается защитой.",
		"chain": "Бьёт врага с наименьшим здоровьем. После победы над врагом оставшийся урон переходит к следующему. Этот урон не уменьшается защитой.",
		"drain": "Наносит урон одному противнику и восстанавливает себе здоровье.",
		"heal": "Восстанавливает себе здоровье.",
		"shield": "Даёт себе щит, который поглощает урон и ломается.",
		"renewal": "Восстанавливает себе здоровье и показывает правильный ответ на вопрос.",
		"ice": "Замораживает нападающих и отменяет их удары.",
		"thorns": "Бьёт в ответ, когда враг атакует. Ответный урон не уменьшается защитой.",
		"meteor": "Бьёт всех врагов и поджигает тех, кого ранит. Ожог отнимает здоровье после каждого ответа, несмотря на защиту. Даёт себе щит, который поглощает урон и ломается.",
		"root_snare": "Наносит урон одному противнику и ослабляет его, если удар отнял здоровье. Ослабленный противник временно бьёт слабее.",
		"cutting_teeth": "Наносит урон одному противнику. Частично пробивает защиту экипировки.",
		"forest_regeneration": "Наносит урон одному противнику и восстанавливает себе здоровье.",
	}
	for id: String in expected:
		_check(SkillText.behavior(DR.skills[id]) == expected[id],
			"The description explains actions, targets and special rules in ordinary sentences: " + id)
	var standalone: SkillData = SkillData.new()
	standalone.effects = [DR.skill_effects["burn"]]
	_check(SkillText.behavior(standalone).begins_with("Поджигает противника, если удар отнял здоровье."),
		"A standalone conditional status remains a complete sentence")
	var burn: SkillEffectData = DR.skill_effects["burn"].duplicate()
	burn.requires_wound = false
	standalone.effects = [burn]
	_check(SkillText.behavior(standalone).begins_with("Поджигает одного противника."),
		"An unconditional status does not falsely require a wound")
	burn.bypass_armor = false
	_check(SkillText.behavior(standalone).ends_with("Урон от ожога не уменьшается врождённой защитой."),
		"The description distinguishes innate defense bypass from full bypass")
	burn.bypass_defense = false
	burn.bypass_armor = true
	_check(SkillText.behavior(standalone).ends_with("Урон от ожога не уменьшается защитой экипировки."),
		"The description distinguishes equipment defense bypass from full bypass")


func _check_skill_markers(loadout: SkillLoadout) -> void:
	for id: String in loadout._buttons:
		var owned: bool = PD.campaign.owned_skill_ids.has(id)
		_check_catalog_state(loadout._buttons[id], owned, PD.player.is_skill_equipped(id), "Skill: " + id)


func _check_catalog_state(tile: CatalogTile, owned: bool, equipped: bool, context: String) -> void:
	var badge: CheckBadge = tile.equipped_badge
	var marker: Label = badge.marker
	_check(not equipped or owned, context + ": an equipped object is always owned and has a green border")
	_check(badge.visible == equipped and marker.is_visible_in_tree() == (equipped and tile.is_visible_in_tree())
		and marker.text == "✓",
		context + ": a checkmark means equipped, never just purchased or selected")
	_check(tile.show_ownership and tile.get_node_or_null("%PurchasedBadge") == null
		and tile.find_children("Marker", "Label", true, true).size() == 1,
		context + ": equipment and skills use one shared equipped badge, without a purchase checkmark")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var style: StyleBoxFlat = tile.get_theme_stylebox(state) as StyleBoxFlat
		_check(style.border_color == (CatalogTile.OWNED_BORDER if owned else CatalogTile.UNOWNED_BORDER)
			and style.border_width_left == 3 and style.border_width_top == 3
			and style.border_width_right == 3 and style.border_width_bottom == 3 and style.shadow_size == 0,
			context + ": the border stays green for owned and gray for unowned, even while selected or hovered: " + state)
	_check(tile.get_theme_stylebox("normal") != tile.get_theme_stylebox("pressed")
		and tile.get_theme_stylebox("normal").bg_color != tile.get_theme_stylebox("pressed").bg_color,
		context + ": preview selection changes only the fill, separately from ownership and equipment")
	var focus: StyleBoxFlat = tile.get_theme_stylebox("focus") as StyleBoxFlat
	_check(not focus.draw_center and focus.expand_margin_left > 0 and focus.border_color != CatalogTile.OWNED_BORDER,
		context + ": keyboard focus uses a separate neutral outer outline")
	if equipped:
		var style: StyleBoxFlat = badge.get_theme_stylebox("panel") as StyleBoxFlat
		var bounds: Rect2 = tile.get_global_rect()
		var circle: Rect2 = badge.get_global_rect()
		_check(style.bg_color == Color.WHITE and style.border_color.r < 0.1
			and style.border_width_left >= 2 and style.corner_radius_top_left >= badge.size.x * 0.5
			and is_equal_approx(badge.size.x, badge.size.y)
			and marker.text == "✓" and marker.get_theme_color("font_color").g > 0.5
			and marker.accessibility_name == "Экипировано",
			context + ": the equipped marker is the same white circle, black border and green check")
		_check(bounds.encloses(circle) and circle.get_center().x > bounds.get_center().x
			and circle.get_center().y < bounds.get_center().y
			and badge.mouse_filter == Control.MOUSE_FILTER_IGNORE and marker.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			context + ": the equipped badge stays inside the upper-right corner and never intercepts clicks")


func _click_at(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)
	await _layout()


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	# Render this viewport even if macOS is not presenting the test window.
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)


func _check_visible_labels(root: Node, allowed: Array[StringName], context: String) -> void:
	for node: Node in root.find_children("*", "Label", true, false):
		var label: Label = node as Label
		if label.is_visible_in_tree() and not label.text.is_empty():
			_check(allowed.has(label.name), "Only audited text is visible in %s: %s" % [context, label.get_path()])
