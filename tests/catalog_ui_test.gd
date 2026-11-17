extends Node

var _checks: int = 0
var _failures: int = 0
var _output: String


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


func _run() -> void:
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	var map: Node = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	var manager: DialogManager = map.dialog_manager
	_check(map.ui.actions.get_child_count() == 3 and map.ui.actions.get_node_or_null("SkillsButton") == null,
		"The map has one shop entrance, codex and menu, with no duplicate skills button")
	await _capture("00-map-single-shop")
	await _click(map.ui.get_node("%CodexButton"))
	var codex: BaseDialog = manager.current_dialog
	_check(codex != null and get_tree().paused, "Codex opens and pauses through a pointer press")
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
	_check(codex.get_node("%EnemyDescription").text.is_empty() and not codex.get_node("%EnemyDescription").visible,
		"An unknown creature does not repeat an explanation below its concealed data")
	_check_visible_labels(codex, ["Title", "ZoneName", "EnemyName", "Health", "Attack", "Defense", "Facts", "EnemyDescription", "Marker"],
		"Codex")
	await _capture("01-codex-undiscovered")
	for id: String in ["forest_goblin", "forest_mushroom_round", "forest_sprout_round", "forest_acorn"]:
		PD.profile.encountered_enemies[id] = 1
	SB.profile_changed.emit()
	await _click(codex._buttons["forest_mushroom_round"])
	var enemy: CombatantData = DR.enemies["forest_mushroom_round"]
	_check(codex.get_node("%EnemyName").text == enemy.display_name
		and codex.get_node("%Health").text == str(enemy.max_health)
		and codex.get_node("%EnemyDescription").text == enemy.description,
		"Selecting a discovered species shows the source name, HP and description")
	_check(codex.get_node("%Skills").get_child_count() == enemy.skills.size()
		and codex.get_node("%Skills").get_child(0).get_node("%Facts").text == SkillText.facts(enemy.skills[0], enemy.attack),
		"The codex shows semantic facts from real combat skills")
	_check(codex.get_node("%Skills").get_child(0).get_node_or_null("%Description") == null,
		"A monster skill has one effect explanation, not duplicate prose and facts")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		var bounds: Rect2 = codex.get_viewport_rect()
		for tile: CatalogTile in codex._buttons.values():
			_check(bounds.encloses(tile.get_global_rect()), "Every species is visible without catalog scrolling at " + str(resolution))
		_check(bounds.encloses(codex.get_node("%EnemyDescription").get_global_rect()), "Monster description stays on screen: " + str(resolution))
	get_window().size = Vector2i(1280, 720)
	await _layout()
	await _capture("02-codex-discovered")
	await _click(codex._buttons["forest_boss"])
	_check(codex.get_node("%EnemyName").text == "???" and codex.get_node("%Skills").get_child_count() == 0
		and codex.get_node("%EnemyPortrait").self_modulate == Color.BLACK,
		"Selecting an unknown entry clears all previously revealed details")
	_check(codex._zone_labels[1].text == "???", "Locked zone titles stay concealed")
	await _click(codex.get_node("%CloseButton"))
	_check(not manager.is_open and not get_tree().paused, "Codex closes and restores pause state")
	await _click(map.ui.get_node("%ShopButton"))
	var shop: BaseDialog = manager.current_dialog
	_check(shop.get_node("%Equipment").visible and not shop.get_node("%LoadoutPanel").visible,
		"Shop shortcut opens the equipment tab")
	_check(shop.get_node("%Tabs") is TabContainer and shop.get_node("%Tabs").get_tab_count() == 2,
		"Equipment and skills are real tabs sharing one content surface")
	_check(shop._buttons.size() == 16, "The compact equipment catalog contains all sixteen items")
	var before: Dictionary = PD.profile.serialize().duplicate(true)
	await _click(shop._buttons["sword"])
	_check(PD.profile.serialize() == before, "Selecting an item neither spends money nor equips it")
	_check(shop.get_node("%ItemHealth").text == "???" and shop.get_node("%ItemAttack").text == "???"
		and shop.get_node("%ItemDefense").text == "???" and shop.get_node("%AttackDelta").text == "???"
		and shop.get_node("%PandaPreview").rig.hand_item.self_modulate == Color.BLACK,
		"Unowned bonuses stay unknown even in the panda preview and comparison")
	_check(shop.get_node("%ItemName").text == "???" and shop.get_node("%ItemDescription").text.is_empty(),
		"An unknown item conceals its name and description, not only its numbers")
	_check(shop.get_node("%ItemHealth").accessibility_name == "Здоровье: ???"
		and shop.get_node("%EquipmentAttack").accessibility_name.contains("бонус неизвестен"),
		"Icon-only stats retain accessible meanings without revealing unknown bonuses")
	_check(shop._buttons["sword"].tooltip_text == "???" and shop._buttons["sword"].accessibility_name == "???"
		and shop._buttons["sword"].get_node("%Marker").text.is_empty(),
		"An unknown item leaks no name through its tooltip or accessibility name, and has no redundant question badge")
	_check_visible_labels(shop, ["Title", "ShopCoins", "ShopStars", "EquipmentHealth", "EquipmentAttack", "EquipmentDefense",
		"HealthDelta", "AttackDelta", "DefenseDelta", "ItemName", "ItemDescription", "ItemHealth", "ItemAttack", "ItemDefense", "ItemRequirement", "Marker"],
		"Equipment")
	PD.profile.coins = 1000
	SB.profile_changed.emit()
	await _click(shop.get_node("%ItemAction"))
	_check(PD.profile.coins == 935 and PD.profile.equipped_cosmetics.get(Constants.CosmeticSlot.HAND) == "sword",
		"Only the explicit Buy action spends the listed price and equips the purchase")
	_check(shop.get_node("%ItemName").text == DR.cosmetics["sword"].display_name
		and shop.get_node("%ItemDescription").text == DR.cosmetics["sword"].description,
		"Buying reveals the actual name and authored description immediately")
	_check(not shop.get_node("%AttackDelta").visible and not shop.get_node("%HealthDelta").visible
		and not shop.get_node("%DefenseDelta").visible,
		"Zero equipment changes are not shown as extra numbers")
	await _click(shop._buttons["farmer_hat"])
	await _click(shop.get_node("%ItemAction"))
	await _click(shop._buttons["bottle"])
	await _click(shop.get_node("%ItemAction"))
	await _click(shop._buttons["sword"])
	await _click(shop.get_node("%ItemAction"))
	before = PD.profile.serialize().duplicate(true)
	await _click(shop._buttons["bottle"])
	_check(PD.profile.serialize() == before, "Owned try-on does not replace saved equipment")
	_check(shop.get_node("%EquipmentHealth").text == "10" and shop.get_node("%HealthDelta").text == "+2"
		and shop.get_node("%EquipmentAttack").text == "5" and shop.get_node("%AttackDelta").text == "-1"
		and shop.get_node("%EquipmentDefense").text == "3" and shop.get_node("%DefenseDelta").text == "+2",
		"Comparison subtracts the current sword before adding bottle bonuses, including negative attack")
	_check(shop.get_node("%AttackDelta").get_theme_color("font_color").r > 0.6
		and shop.get_node("%HealthDelta").get_theme_color("font_color").g > 0.4,
		"Losses are red and gains are green, without multiplying the inherited text color")
	_check(shop.get_node("%PandaPreview").rig.hand_item.texture == DR.cosmetics["bottle"].texture,
		"The panda wears the selected preview, not the saved equipment")
	_check(shop.get_node("%ItemHealth").text == "+3" and shop.get_node("%ItemDefense").text == "+2"
		and not shop.get_node("%ItemAttack").get_parent().visible,
		"Item bonuses use icons and signed values, omitting zero bonuses")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768)]:
		get_window().size = resolution
		await _layout()
		for tile: CatalogTile in shop._buttons.values():
			_check(shop.get_viewport_rect().encloses(tile.get_global_rect()), "All equipment tiles remain on screen: " + str(resolution))
			_check(shop.get_node("%CatalogSection").get_global_rect().encloses(tile.get_global_rect()),
				"Equipment tiles fit the catalog card without clipping: " + str(resolution))
		_check(shop.get_viewport_rect().encloses(shop.get_node("%ItemAction").get_global_rect()), "Item action remains on screen")
		_check(shop.get_node("%ItemSection").get_global_rect().encloses(shop.get_node("%ItemAction").get_global_rect()),
			"Item action stays visible inside its own detail card: " + str(resolution))
		_check(not shop.get_node("%PreviewSection").get_global_rect().intersects(shop.get_node("%ItemSection").get_global_rect()),
			"Preview and selected-item blocks do not overlap: " + str(resolution))
		_check(shop.get_node("%PreviewSection").get_global_rect().encloses(shop.get_node("%PandaPreview").get_global_rect()),
			"The panda preview fits inside its card: " + str(resolution))
		if resolution == Vector2i(960, 540):
			await _capture("09-equipment-960x540")
	get_window().size = Vector2i(1280, 720)
	await _layout()
	await _capture("03-equipment-comparison")
	await _click(shop._buttons["demon_sword"])
	_check(shop.get_node("%ItemAction").disabled and shop.get_node("%ItemRequirement").text == "Нужно 24 ★",
		"Late items preserve star gates and unknown stats")
	_check(shop.get_node("%ItemName").text == "???" and not shop.get_node("%ItemDescription").visible
		and shop.get_node("%ItemHealth").text == "???" and shop.get_node("%ItemDefense").text == "???",
		"Switching from an owned item to an unknown one clears the previous name, prose and bonuses")
	await _capture("04-equipment-unknown")
	await _click_tab(shop, 1)
	var loadout: SkillLoadout = shop.get_node("%LoadoutPanel")
	_check(loadout.visible and not shop.get_node("%Equipment").visible, "Tabs switch the same modal without stacking windows")
	_check(loadout._buttons.size() == 5, "Attack slot shows five matching skills")
	before = PD.profile.serialize().duplicate(true)
	await _click(loadout._buttons["lightning"])
	_check(PD.profile.serialize() == before and loadout.get_node("%SkillName").text == DR.skills["lightning"].display_name,
		"Selecting a skill only changes the detail panel")
	_check_visible_labels(loadout, ["SlotName", "SkillName", "TriggerLabel", "SkillFacts", "SkillRequirement", "Marker"], "Skills")
	_check(loadout.get_node("%SkillFacts").text == SkillText.facts(DR.skills["lightning"], 6),
		"The selected skill has a single factual effect body")
	await _capture("05-skills-attack")
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		await _layout()
		_check(loadout.get_node("%SkillSection").get_global_rect().encloses(loadout.get_node("%SkillAction").get_global_rect()),
			"Skill action stays visible inside its own detail card: " + str(resolution))
		for slot: SkillSlotButton in loadout.slots:
			_check(loadout.get_node("%SlotsSection").get_global_rect().encloses(slot.get_global_rect()),
				"All three current slots fit their own card: " + str(resolution))
		for tile: CatalogTile in loadout._buttons.values():
			_check(loadout.get_viewport_rect().encloses(tile.get_global_rect()), "Every matching skill is visible: " + str(resolution))
			_check(loadout.get_node("%CatalogSection").get_global_rect().encloses(tile.get_global_rect()),
				"Skill tiles fit the catalog card without clipping: " + str(resolution))
		if resolution == Vector2i(960, 540):
			await _capture("08-skills-960x540")
	get_window().size = Vector2i(1280, 720)
	await _layout()
	await _click(loadout.get_node("%SkillAction"))
	_check(PD.profile.skill_slots[0] == "lightning", "Explicit skill purchase still assigns the correct typed slot")
	_check(not loadout.get_node("%SkillAction").visible,
		"An already equipped skill has no redundant Selected status button")
	await _click(loadout.get_node("%Slot2Button"))
	_check(loadout._buttons.size() == 3 and loadout._selected_slot == 1, "Support slot filters to three matching skills")
	await _click(loadout._buttons["shield"])
	await _capture("06-skills-support")
	await _click(loadout.get_node("%Slot3Button"))
	_check(loadout._buttons.size() == 3, "Ultimate slot filters to three matching skills")
	await _click(loadout._buttons["ice"])
	await _capture("07-skills-ultimate")
	before = PD.profile.serialize().duplicate(true)
	for skill: SkillData in DR.loadout_skills():
		loadout.select_slot(skill.slot.kind)
		loadout.select_skill(skill.id)
		await _layout()
		_check(not loadout.get_node("%SkillAction").visible or loadout.get_node("%SkillSection").get_global_rect().encloses(loadout.get_node("%SkillAction").get_global_rect()),
			"Even the longest skill details keep the action visible: " + skill.id)
	_check(PD.profile.serialize() == before, "Browsing every typed skill leaves the profile unchanged")
	await _click_tab(shop, 0)
	_check(shop._selected_id == "demon_sword", "Switching tabs preserves the chosen equipment")
	for id: String in shop._buttons:
		await _click(shop._buttons[id])
		var owned: bool = PD.profile.owned_cosmetics.has(id)
		_check(shop.get_node("%ItemName").text == (DR.cosmetics[id].display_name if owned else "???"),
			"Each item reveals its name only after purchase: " + id)
		_check(shop._buttons[id].tooltip_text == (DR.cosmetics[id].display_name if owned else "???"),
			"Each item tooltip respects the same name concealment: " + id)
		_check(shop.get_node("%ItemSection").get_global_rect().encloses(shop.get_node("%ItemAction").get_global_rect()),
			"Every item description keeps its explicit action visible: " + id)
	_check(PD.profile.serialize() == before, "Browsing every item leaves the profile unchanged")
	await _click(shop._buttons["sword"])
	await _click(shop.get_node("%ItemAction"))
	_check(not PD.profile.equipped_cosmetics.has(Constants.CosmeticSlot.HAND), "An equipped item's explicit Remove action unequips only its slot")
	await _click(shop.get_node("%ItemAction"))
	_check(PD.profile.equipped_cosmetics.get(Constants.CosmeticSlot.HAND) == "sword", "The same action equips the owned item again without charging")
	await _click(shop.get_node("%CloseButton"))
	_check(PD.profile.equipped_cosmetics.get(Constants.CosmeticSlot.HAND) == "sword", "Closing the modal discards visual try-on")
	await _click(map.ui.get_node("%ShopButton"))
	await _click_tab(manager.current_dialog, 1)
	_check(manager.current_dialog.get_node("%LoadoutPanel").visible, "The single shop entrance gives access to skills through its tab")
	await _click(manager.current_dialog.get_node("%CloseButton"))
	map.queue_free()
	await get_tree().process_frame
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Catalog UI: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _layout() -> void:
	for frame: int in 4:
		await get_tree().process_frame


func _click(control: Control) -> void:
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	await _click_at(point)


func _click_tab(shop: BaseDialog, index: int) -> void:
	var bar: TabBar = shop.get_node("%Tabs").get_tab_bar()
	await _click_at(bar.get_global_transform_with_canvas() * bar.get_tab_rect(index).get_center())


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
	await RenderingServer.frame_post_draw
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
