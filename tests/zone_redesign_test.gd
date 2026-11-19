extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String = ""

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
	_check(DR.campaign.validate().is_empty(), "The complete five-zone campaign validates")
	_test_content_and_math()
	_test_bosses()
	await _test_catalogs()
	await _test_battle_views()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Zone redesign: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_content_and_math() -> void:
	var profile: StateFixture = StateFixture.new()
	profile.restore({}, DR.campaign, DR.skills, DR.items)
	for zone_index: int in DR.campaign.zones.size():
		var zone: ZoneData = DR.campaign.zones[zone_index]
		var items: int = 0
		var skills: int = 0
		var math_levels: int = 0
		for level: CampaignLevelData in zone.levels:
			var math: bool = level.topic_tag.begins_with("Математика")
			math_levels += int(math)
			for question: LearningEntry in level.deck.question_entries():
				if not math:
					_check(not question.answer.is_valid_int(), "A verbal lesson is not a second disguised math lesson: " + level.id)
					continue
				var source: String = question.prompt.replace("−", "-").replace("×", "*")
				var expression: Expression = Expression.new()
				_check(expression.parse(source) == OK and int(expression.execute()) == int(question.answer), "Authored math answer is exact: " + question.prompt)
				var parts: PackedStringArray = source.split(" ")
				_check(parts.size() == 3 or (zone_index == 4 and parts.size() == 5), "Only the last zone may contain multi-operation expressions")
				for index: int in range(1, parts.size(), 2):
					_check(parts[index] in ["+", "-", "*"], "No division, powers or hidden operations")
					if parts[index] == "*":
						_check(int(parts[index - 1]) <= 10 and int(parts[index + 1]) <= 10, "Multiplication stays within the table")
					else:
						_check(int(parts[index - 1]) <= 40 and int(parts[index + 1]) <= 40 and int(question.answer) <= 40,
							"Addition/subtraction operands and results stay through forty")
			_check(level.all_unlocks().size() == (3 if zone.levels.find(level) == 5 else 2), "Each lesson directly exposes its exact unlocks: " + level.id)
			for content: BaseGameData in level.all_unlocks():
				items += int(content is ItemData)
				skills += int(content is SkillData)
				var rating: int = level.unlock_rating(content)
				_check(rating == (2 if content is ItemData else 3), "Equipment is a two-star unlock; skills need three stars")
				_check(not profile.campaign.is_content_unlocked(content), "Content cannot unlock from another lesson's stars")
				profile.campaign.level_ratings[level.id] = rating - 1
				profile.campaign.refresh_unlocks(DR.items, DR.skills)
				_check(not profile.campaign.is_content_unlocked(content), "A lower rating cannot unlock this Resource: " + content.id)
				profile.campaign.level_ratings[level.id] = rating
				profile.campaign.refresh_unlocks(DR.items, DR.skills)
				_check(profile.campaign.is_content_unlocked(content), "Its own exact result unlocks the Resource: " + content.id)
				profile.restore({})
		_check(items == 7 and skills == 8 and math_levels == 1, "Each zone has seven items, eight charged skills and exactly one math lesson: " + zone.id)
		_check(DR.zone_enemies(zone).size() == 7, "Six species and one boss remain grouped in the codex: " + zone.id)
	_check(DR.campaign.zones[4].display_name == "Некрополь" and not DR.campaign.zones[4].levels[6].topic_tag.contains("математ"),
		"The final island and its verbal boss are Necropolis")
	_check(DR.skills["basic_summon"].price == 0 and profile.campaign.is_content_unlocked(DR.skills["basic_summon"])
		and DR.skills["basic_pet_power"].price == 0, "The summoner's basic gameplay never requires a three-star achievement")


func _test_bosses() -> void:
	for zone: ZoneData in DR.campaign.zones:
		var level: CampaignLevelData = zone.levels[6]
		var config: BattleData = level.create_encounter()
		_check(config.boss_phases.size() == 3 and config.waves == null and config.validate().is_empty(), "Each boss has three valid consecutive groups: " + zone.id)
		var session: BattleSession = BattleSession.new()
		session.start(config, 1, 42, StateFixture.default_skills(), DR.player_template.skill_slots)
		for phase_index: int in 3:
			_check(session.finish_boss_entry(), "The phase summons its helpers before answers become available")
			var phase: BossPhaseData = config.boss_phases[phase_index]
			_check(session.alive_count() == phase.helpers.size() + 1 and not phase.helpers.is_empty()
				and phase.boss.defeated_texture != null, "Every form, including the final one, has helpers and a weakened pose")
			if phase_index > 0:
				var previous: CombatantData = config.boss_phases[phase_index - 1].boss
				_check(phase.boss.max_health > previous.max_health and phase.boss.attack >= previous.attack
					and phase.boss.defense >= previous.defense, "Each consecutive form is stronger")
			session.enemy_health[Constants.BOSS_SLOT] = 0
			session.state = Constants.BattleState.RESOLVING
			session.finish_turn()
			_check(session.state == Constants.BattleState.AWAITING_ANSWER and session.pack_index == phase_index,
				"A defeated boss cannot skip living helpers")
			session.enemy_health.fill(0)
			session.state = Constants.BattleState.RESOLVING
			session.finish_turn()
			if phase_index < 2:
				_check(session.state == Constants.BattleState.BOSS_TRANSITION and session.advance_boss_phase(), "Only clearing the entire group advances the form")
			else:
				_check(session.state == Constants.BattleState.VICTORY, "Victory requires clearing form three and all its helpers")


func _test_catalogs() -> void:
	PD.restore({})
	for id: String in DR.enemies:
		PD.campaign.encountered_enemy_ids.append(id)
	var map: BaseLevel = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	SB.shop_requested.emit()
	await _layout()
	var shop: BaseDialog = map.dialog_manager.current_dialog
	_check(shop.item_groups.get_child_count() == 6 and shop.find_children("*", "OptionButton", true, false).is_empty(),
		"The shop lists common content and five location groups directly, without zone selectors")
	for zone: ZoneData in DR.campaign.zones:
		var item: ItemData = zone.levels[3].two_star_unlocks[0] as ItemData
		shop.select_item(item.id)
		await _layout()
		var group: CatalogGroup = shop._groups[zone.id]
		_check(group.entry_count() == 7 and group.heading.text == zone.display_name
			and shop.item_description.text.contains("2★") and shop.item_icon.material == CatalogTile.CONCEALED,
			"Each location has seven silhouette entries, visible names and description-based unlocking: " + zone.id)
		_check(shop._buttons.values().all(func(tile: CatalogTile) -> bool: return tile.visible),
			"Selecting an item never filters out entries from other locations")
		_check(shop.catalog_scroll.get_global_rect().encloses(shop._buttons[item.id].get_global_rect()),
			"The catalog scrolls to the selected item's actual location group")
		await _capture("shop-" + zone.id)
		for lesson: CampaignLevelData in zone.levels:
			var equipment: ItemData = lesson.two_star_unlocks[0] as ItemData
			PD.campaign.owned_item_ids.append(equipment.id)
			shop.select_item(equipment.id)
			await _layout()
			_check(shop.panda_preview.rig.head_item.material == null and shop.panda_preview.rig.hand_item.material == null,
				"The real panda previews the generated item without a silhouette: " + equipment.id)
			_check_eye_clearance(shop.panda_preview.rig, equipment.id)
			await _capture("equipment-" + equipment.id)
	shop.select_tab(1)
	var loadout: SkillLoadout = shop.get_node("%LoadoutPanel")
	for zone: ZoneData in DR.campaign.zones:
		loadout.select_slot(0)
		var skill: SkillData = zone.levels[3].three_star_unlocks[0] as SkillData
		loadout.select_skill(skill.id)
		await _layout()
		_check(loadout._groups[zone.id].entry_count() == 4 and loadout._groups[zone.id].heading.text == zone.display_name
			and loadout.skill_groups.get_child_count() == 6, "Charged attacks retain five explicit location groups and common skills")
		_check(loadout.catalog_scroll.get_global_rect().encloses(loadout._buttons[skill.id].get_global_rect()),
			"Rebuilding the skill slot waits for layout before scrolling to the selected group")
		await _capture("skills-" + zone.id)
	loadout.select_slot(1)
	_check(loadout._groups[""].visible and loadout._groups.values().filter(
		func(group: CatalogGroup) -> bool: return group.visible).size() == 1,
		"A support slot shows only its populated common group, not five empty headings")
	loadout.select_slot(-1)
	_check(loadout._groups[""].entry_count() == 4 and loadout._groups.values().filter(
		func(group: CatalogGroup) -> bool: return group.visible).size() == 1,
		"The separate ordinary-attack selection stays in the common group")
	shop.close_dialog({})
	await _layout()
	map.map_ui.codex_requested.emit()
	await _layout()
	var codex: BaseDialog = map.dialog_manager.current_dialog
	for zone: ZoneData in DR.campaign.zones:
		codex._on_entry_pressed(zone.levels[6].boss_entry().id)
		await _layout()
		_check(codex.enemy_name.text == zone.levels[6].boss_entry().display_name, "Codex uses the actual new boss resource: " + zone.id)
		await _capture("codex-" + zone.id)
	codex.close_dialog({})
	map.queue_free()
	await _layout()


func _test_battle_views() -> void:
	PD.restore({})
	for zone: ZoneData in DR.campaign.zones:
		var summon: SkillData = zone.levels[3].three_star_unlocks[0] as SkillData
		var ultimate: SkillData = zone.levels[6].three_star_unlocks[0] as SkillData
		PD.campaign.owned_skill_ids.append_array([summon.id, ultimate.id])
		StateFixture.set_skills(PD.player, [summon.id, "heal", ultimate.id])
		for index: int in [3, 6]:
			var item: ItemData = zone.levels[index].two_star_unlocks[0] as ItemData
			PD.campaign.owned_item_ids.append(item.id)
			PD.player.equipment_slot_for_kind(item.slot).item_id = item.id
		StateFixture.refresh_live()
		var ordinary: BattleLevel = _level(zone.levels[0].create_encounter())
		await _layout()
		_check(ordinary.session != null, "The ordinary arena starts independently: " + zone.id)
		if ordinary.session != null:
			for pack: int in 8:
				ordinary.session.enemy_health.fill(0)
				ordinary.session.state = Constants.BattleState.RESOLVING
				ordinary.session.finish_turn()
			SB.battle_changed.emit(ordinary.session)
			SB.question_changed.emit(ordinary.session)
			await _layout()
			await _capture("zone-" + zone.id + "-mobs")
		ordinary.queue_free()
		await _layout()
		var boss: BattleLevel = _level(zone.levels[6].create_encounter())
		await _layout()
		_check(boss.session != null, "The boss arena starts independently: " + zone.id)
		if boss.session == null:
			boss.queue_free()
			await _layout()
			continue
		for phase: int in 3:
			_check(await _wait_for(func() -> bool: return boss.session.state == Constants.BattleState.AWAITING_ANSWER), "Actual phase presentation finishes: " + zone.id)
			await _capture("zone-" + zone.id + "-boss-form-" + str(phase + 1))
			boss.session.enemy_health[Constants.BOSS_SLOT] = 0
			SB.battle_changed.emit(boss.session)
			await _layout()
			await _capture("zone-" + zone.id + "-boss-weakened-" + str(phase + 1))
			boss.session.enemy_health.fill(0)
			boss.session.state = Constants.BattleState.RESOLVING
			SB.turn_presented.emit(boss.session.battle_id, boss.session.action_id)
		await _layout()
		_check(boss.session.state == Constants.BattleState.VICTORY, "The visible third form ends in victory only after helper cleanup")
		boss.dialog_manager.close_dialog()
		boss.queue_free()
		await _layout()


func _level(config: BattleData) -> BattleLevel:
	var level: BattleLevel = load(Constants.BATTLE_SCENE).instantiate()
	level.use_campaign_selection = false
	level.use_profile_equipment = true
	level.use_profile_skills = true
	level.record_rewards = false
	level.battle = config
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	return level


func _check_eye_clearance(rig: PandaRig, id: String) -> void:
	var eyes: AnimatedSprite2D = rig.get_node("Eyes")
	var image: Image = eyes.sprite_frames.get_frame_texture("blink", 0).get_image()
	var clear: bool = true
	for sprite: Sprite2D in [rig.head_item, rig.hand_item]:
		if sprite.texture == null:
			continue
		var artwork: Image = sprite.texture.get_image()
		for x: int in range(4, image.get_width(), 6):
			for y: int in range(4, image.get_height(), 6):
				if image.get_pixel(x, y).a < 0.95:
					continue
				var eye_point: Vector2 = eyes.to_global(Vector2(x, y) - Vector2(image.get_size()) * 0.5)
				var pixel: Vector2i = Vector2i(sprite.to_local(eye_point) - sprite.offset + Vector2(artwork.get_size()) * 0.5)
				if Rect2i(Vector2i.ZERO, artwork.get_size()).has_point(pixel) and artwork.get_pixelv(pixel).a > 0.4:
					clear = false
	_check(clear, "Equipment leaves both original eyes unobstructed: " + id)


func _layout() -> void:
	for frame: int in 4:
		await get_tree().process_frame


func _wait_for(predicate: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 6000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return predicate.call()


func _capture(label: String) -> void:
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	_check(get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png")) == OK, "Capture " + label)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
