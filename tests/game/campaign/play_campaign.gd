extends Node

# --- @onready ---

@onready var story: ScenarioFixture = %Fixture

# --- Lifecycle ---

func _ready() -> void:
	if story.safe:
		_run.call_deferred()

# --- Private ---

func _run() -> void:
	if OS.get_cmdline_user_args().has("--island-reveal-only"):
		await story.reset_case("boss_opens_next_island")
		await _check_boss_opens_next_island()
		await story.finish()
		return
	await story.reset_case("select_level")
	await _check_select_level()
	await story.reset_case("browse_island_chain")
	await _check_browse_island_chain()
	await story.reset_case("follow_direct_interisland_route")
	await _check_follow_direct_interisland_route()
	await story.reset_case("locked_level")
	await _check_locked_level()
	await story.reset_case("boss_opens_next_island")
	await _check_boss_opens_next_island()
	await story.reset_case("open_shop")
	await _check_open_shop()
	await story.reset_case("shop_groups_by_rarity")
	await _check_shop_groups_by_rarity()
	await story.reset_case("try_item")
	await _check_try_item()
	await story.reset_case("read_item_details")
	await _check_read_item_details()
	await story.reset_case("equipment_overlay_fit")
	await _check_equipment_overlay_fit()
	await story.reset_case("carry_hanging_lantern")
	await _check_carry_hanging_lantern()
	await story.reset_case("buy_item")
	await _check_buy_item()
	await story.reset_case("locked_item")
	await _check_locked_item()
	await story.reset_case("insufficient_money")
	await _check_insufficient_money()
	await story.reset_case("reequip_owned_item")
	await _check_reequip_owned_item()
	await story.reset_case("removed_item_not_for_sale")
	await _check_removed_item_not_for_sale()
	await story.reset_case("magic_equipment_strengthens_pet")
	await _check_magic_equipment_strengthens_pet()
	await story.reset_case("assign_skill")
	await _check_assign_skill()
	await story.reset_case("buy_zonal_ordinary_attack")
	await _check_buy_zonal_ordinary_attack()
	await story.reset_case("first_summon_requires_level")
	await _check_first_summon_requires_level()
	await story.reset_case("read_enemy_skills")
	await _check_read_enemy_skills()
	await story.reset_case("codex_portrait_scale")
	await _check_codex_portrait_scale()
	await story.reset_case("read_buffs_and_debuffs")
	await _check_read_buffs_and_debuffs()
	await story.reset_case("buy_and_summon_pet")
	await _check_buy_and_summon_pet()
	await story.reset_case("start_selected_level")
	await _check_start_selected_level()
	await story.finish()


func _check_select_level() -> void:
	PD.campaign.level_ratings["forest_nouns"] = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level("forest_adjectives")
	story.check(story.map_ui.level_card.level_title.text == "Большие и маленькие", "Card describes the selected lesson")
	story.check(not story.map_ui.level_card.play_button.disabled, "Selected available lesson can be started")
	story.check(PD.selected_level_id == "forest_adjectives", "Selection is not silently replaced with the first level")


func _check_locked_level() -> void:
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.select_level("forest_adjectives")
	story.check(story.map_ui.level_card.play_button.disabled, "Unfinished prerequisite keeps Play disabled")
	story.check(story.map_ui.level_card.unlock_label.is_visible_in_tree()
		and story.map_ui.level_card.unlock_label.text.contains("Лесная тропинка"), "Card explains which lesson to complete")
	await story.click(story.map_ui.level_card.play_button)
	story.check(get_tree().current_scene == story.map and PD.serialize() == before, "Clicking disabled Play cannot start combat or change progress")


func _check_browse_island_chain() -> void:
	for level: CampaignLevelData in DR.campaign.all_levels():
		PD.campaign.level_ratings[level.id] = 1
	PD.campaign.last_level_id = "forest_boss"
	story.refresh_player()
	await story.open_map()
	var forest: MapIsland = story.map_canvas.get_node("Forest") as MapIsland
	var robots: MapIsland = story.map_canvas.get_node("Robots") as MapIsland
	var lab: MapIsland = story.map_canvas.get_node("Lab") as MapIsland
	var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(is_equal_approx(robots.position.x - forest.get_rect().end.x, 280.0)
		and absf(robots.position.y - forest.position.y) <= 230.0,
		"The next island continues to the right across a navigable sea gap")
	story.check(story.map_canvas.size == camera.world_size
		and Rect2(Vector2.ZERO, camera.world_size).encloses(lab.get_rect()),
		"The scrollable canvas and camera include the final island")
	await story.select_level("robots_nouns")
	var robot_marker: LevelMarker = story.marker("robots_nouns")
	story.check(PD.campaign.last_level_id == "robots_nouns"
		and panda.position.is_equal_approx(robot_marker.position + robot_marker.size * 0.5 + robots.position),
		"Choosing the next island moves the panda along the real route and remembers the destination")
	await story.click(story.map_ui.level_card.close_button)
	var saved: Dictionary = PD.serialize()
	await _pan_map_to(lab.get_global_rect().get_center())
	story.check(PD.serialize() == saved and not story.map_ui.is_level_preview_visible(),
		"Browsing forward along the chain neither selects a lesson nor moves the panda or progress")
	await story.capture("map-island-browsing")
	await _pan_map_to(camera.world_size * 2.0)
	var sea: TextureRect = story.map.get_node("Sea") as TextureRect
	var visible: Rect2 = get_viewport().get_visible_rect()
	var to_world: Transform2D = story.map_canvas.get_canvas_transform().affine_inverse()
	story.check(camera.position.is_equal_approx(camera.world_size)
		and sea.get_global_rect().has_point(to_world * visible.position)
		and sea.get_global_rect().has_point(to_world * visible.end),
		"Panning to the map boundary clamps the camera and keeps sea artwork behind the full viewport")
	await story.select_level("lab_boss")
	story.check(PD.selected_level_id == "lab_boss" and PD.campaign.last_level_id == "lab_boss"
		and story.map_ui.level_card.level_title.text == DR.level_by_id("lab_boss").display_name,
		"The final island remains selectable after a long horizontal scroll")
	await story.click(story.map_ui.level_card.close_button)
	await story.capture("map-lab-arrival")


func _check_boss_opens_next_island() -> void:
	var requested_zones: Array[String] = []
	var record_request: Callable = func(zone: ZoneData) -> void: requested_zones.append(zone.id)
	SB.zone_reveal_requested.connect(record_request)
	for level: CampaignLevelData in DR.zones["forest"].levels:
		if not level.is_boss:
			PD.campaign.level_ratings[level.id] = 1
	story.prepare_single_wave("forest_boss", [StoryBattle.enemy(5)], 0)
	story.refresh_player()
	await story.open_map()
	var next: LevelMarker = story.marker("robots_nouns")
	story.check(not next.visible and not PD.campaign.is_level_unlocked("robots_nouns"),
		"Completing ordinary lessons alone does not expose the next island")
	await _pan_map_to(next.get_global_rect().get_center())
	await story.click_at(next.get_global_transform_with_canvas() * (next.size * 0.5))
	story.check(story.map_ui.is_level_preview_visible() and not story.map_ui.level_card.play_button.visible
		and story.map_ui.level_card.unlock_label.text.contains("6/7"),
		"Clicking a concealed island explains the unfinished zone instead of offering Play")
	await story.capture("next-island-locked")
	await story.select_level("forest_boss")
	var save_path: String = story.save_fixture()
	await story.play_selected()
	await story.answer()
	var pending_save: Dictionary = SD.load_data()
	story.check(PD.campaign.pending_zone_reveal_ids == ["robots"]
		and pending_save.campaign.pending_zone_reveal_ids == ["robots"],
		"The real victory persists exactly one newly unlocked island before leaving the battle")
	story.check(requested_zones.is_empty(), "A victory queues the unlock without requesting a map animation inside the battle")
	await story.return_to_map(false)
	var island: MapIsland = story.map_canvas.get_node("Robots") as MapIsland
	var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	var panda_position: Vector2 = panda.position
	var island_position: Vector2 = island.position
	var island_size: Vector2 = island.size
	var visual: TextureRect = island.get_node("%IslandVisual") as TextureRect
	var particle_pool: EffectPool = story.map.get_node("%EffectPool") as EffectPool
	var original_camera_position: Vector2 = panda.global_position + camera.follow_target_offset
	story.check(not story.marker("robots_nouns").visible
		and island.reveal_material.get_shader_parameter("reveal_progress") == 0.0
		and not story.map_ui.actions.visible,
		"The newly unlocked island stays a black silhouette and map controls are withheld during the camera approach")
	if await story.until(func() -> bool: return visual.scale != Vector2.ONE,
		"Camera reaches the island before its appearance effect starts"):
		if story.check(visual.get_parent() == island and visual.size == island_size,
			"The zone animates its own full-size artwork inside its scene"):
			var forest_visual: TextureRect = story.map_canvas.get_node("Forest/IslandVisual") as TextureRect
			story.check(visual.material != forest_visual.material, "Each zone owns an independent reveal material")
			story.check(island.reveal_material.get_shader_parameter("reveal_progress") == 0.0
				and AM.get("_sfx_playing").values().has(Constants.Sfx.ISLAND_CHARGE),
				"The charge sound starts while the island is still a black silhouette")
			story.check(camera.global_position.distance_to(island.get_global_rect().get_center()) < 1.0
				and not story.marker("robots_nouns").visible,
				"The camera frames the destination without exposing its level markers early")
			if await story.until(func() -> bool:
				return is_equal_approx(visual.scale.x, 1.16),
				"The black island grows beyond its authored size"):
				story.check(not visual.position.is_zero_approx()
					and island.position == island_position and island.size == island_size
					and island.reveal_material.get_shader_parameter("reveal_progress") == 0.0,
					"At its authored growth peak the black island shakes without changing map geometry")
				await story.capture("island-reveal-anticipation")
			var pan: InputEventPanGesture = InputEventPanGesture.new()
			pan.position = get_viewport().get_visible_rect().size * 0.5
			pan.delta = Vector2(100, 0)
			get_viewport().push_input(pan, true)
			var cancel: InputEventKey = InputEventKey.new()
			cancel.keycode = KEY_ESCAPE
			cancel.pressed = true
			get_viewport().push_input(cancel, true)
			await story.click_at(story.map_ui.shop_button.get_global_transform_with_canvas() * (story.map_ui.shop_button.size * 0.5))
			story.check(not story.map.dialog_manager.is_open and not get_tree().paused
				and camera.global_position.distance_to(island.get_global_rect().get_center()) < 1.0
				and panda.position == panda_position,
				"Panning, Escape and the shop cannot interrupt the reveal or move the panda")
			if await story.until(func() -> bool:
				return float(island.reveal_material.get_shader_parameter("reveal_progress")) > 0.45,
				"A radial color reveal follows the anticipation"):
				story.check(particle_pool.active_count == 1 and not story.marker("robots_nouns").visible
					and AM.get("_sfx_playing").values().has(Constants.Sfx.ISLAND_REVEAL),
					"The appearance burst emits sparkles and its sound while the lesson details remain concealed")
				await story.capture("island-reveal-color")
	await story.until(func() -> bool: return story.map_ui.actions.visible, "Opening finishes and restores map control")
	story.check(requested_zones == ["robots"], "PD requests the newly opened zone through SB exactly once when the map is ready")
	story.check(PD.campaign.pending_zone_reveal_ids.is_empty()
		and SD.load_data().campaign.pending_zone_reveal_ids.is_empty()
		and island.position == island_position and island.size == island_size and island.scale == Vector2.ONE
		and visual.position == Vector2.ZERO and visual.scale == Vector2.ONE and is_zero_approx(visual.rotation)
		and island.reveal_material.get_shader_parameter("reveal_progress") == 1.0 and island.zone_label.text == island.zone.display_name
		and camera.global_position.distance_to(original_camera_position) < 1.0 and camera.zoom == Vector2.ONE
		and panda.position == panda_position,
		"The reveal is acknowledged in the isolated save, restores authored geometry and returns the camera without moving the panda")
	await story.select_level("robots_nouns")
	story.check(PD.campaign.level_ratings["forest_boss"] == 3 and story.marker("robots_nouns").visible
		and not story.map_ui.level_card.play_button.disabled,
		"Finishing the zone opens the next island through the actual result and map controls")
	await story.capture("next-island-unlocked")
	await story.open_shop()
	await story.close_shop()
	story.check(not save_path.is_empty(), "Reveal persistence used an explicitly isolated fixture")
	var restored: Dictionary = SD.load_data()
	SD.enabled = false
	SD.save_path = SD.SAVE_PATH
	await story.reset_case("reopen_revealed_island")
	PD.restore(restored)
	await story.open_map()
	island = story.map_canvas.get_node("Robots") as MapIsland
	story.check(PD.campaign.pending_zone_reveal_ids.is_empty() and island.reveal_material.get_shader_parameter("reveal_progress") == 1.0
		and story.marker("robots_nouns").visible and story.map_ui.actions.visible and requested_zones == ["robots"],
		"Reloading the acknowledged unlock keeps the island visible without replaying its cinematic")
	await story.reset_case("interrupt_island_appearance")
	PD.restore(pending_save)
	await story.open_map(false)
	island = story.map_canvas.get_node("Robots") as MapIsland
	await story.until(func() -> bool: return island.island_visual.scale != Vector2.ONE,
		"An unacknowledged saved unlock starts its appearance on a fresh map")
	story.check(PD.campaign.pending_zone_reveal_ids == ["robots"] and not story.map_ui.actions.visible,
		"An in-progress appearance is not acknowledged early")
	await story.reset_case("resume_island_appearance")
	story.check(not AM.get("_sfx_playing").values().has(Constants.Sfx.ISLAND_CHARGE)
		and not AM.get("_sfx_playing").values().has(Constants.Sfx.ISLAND_REVEAL),
		"Removing a map during its cinematic releases both island sounds")
	PD.restore(pending_save)
	await story.open_map()
	story.check(PD.campaign.pending_zone_reveal_ids.is_empty() and story.marker("robots_nouns").visible
		and PD.player.money == pending_save.player.money and PD.campaign.level_ratings["forest_boss"] == 3
		and requested_zones == ["robots", "robots", "robots"],
		"An interrupted appearance completes on reload without granting rewards again")
	SB.zone_reveal_requested.disconnect(record_request)


func _check_follow_direct_interisland_route() -> void:
	for level: CampaignLevelData in DR.campaign.all_levels():
		PD.campaign.level_ratings[level.id] = 1
	PD.campaign.last_level_id = "lava_boss"
	story.refresh_player()
	await story.open_map()
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	panda.travel_duration = 3.0
	panda.max_travel_duration = 3.0
	var lava: MapIsland = story.map_canvas.get_node("Lava") as MapIsland
	var dinosaurs: MapIsland = story.map_canvas.get_node("Dinosaurs") as MapIsland
	var path: PackedVector2Array = [lava.position + Vector2(1340, 440), dinosaurs.position + Vector2(220, 440)]
	for destination: String in ["dinosaurs_nouns", "lava_boss"]:
		var marker: LevelMarker = story.marker(destination)
		await _pan_map_to(marker.get_global_rect().get_center())
		story.press(marker)
		var follows_path: bool = true
		var samples: int = 0
		var deadline: int = Time.get_ticks_msec() + 5000
		while not story.map_ui.is_level_preview_visible() and Time.get_ticks_msec() < deadline:
			var distance: float = INF
			for segment: int in range(path.size() - 1):
				distance = minf(distance, panda.position.distance_to(Geometry2D.get_closest_point_to_segment(
					panda.position, path[segment], path[segment + 1])))
			follows_path = follows_path and distance < 0.1
			samples += 1
			await get_tree().process_frame
		story.check(samples > 1 and follows_path and story.map_ui.is_level_preview_visible()
			and PD.campaign.last_level_id == destination and panda.position.distance_to(path[-1]) < 0.1,
			"The real panda follows the direct sea crossing between the rightmost boss and the next leftmost lesson, in either direction: " + destination)
		await story.click(story.map_ui.level_card.close_button)
		path.reverse()


func _pan_map_to(point: Vector2) -> void:
	var camera: MapCamera = story.map.get_node("%MapCamera") as MapCamera
	var event: InputEventPanGesture = InputEventPanGesture.new()
	event.position = get_viewport().get_visible_rect().size * 0.5
	event.delta = (point - camera.get_screen_center_position()) * camera.zoom / camera.scroll_step
	get_viewport().push_input(event, true)
	await story.frames()


func _check_open_shop() -> void:
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	story.check(story.shop.get_node("%ItemGroups").get_child_count() > 0, "Shop displays its item catalog")
	story.check(get_tree().paused, "Shop owns modal input while it is open")
	await story.close_shop()
	story.check(PD.serialize() == before and get_tree().current_scene == story.map, "Browsing and closing the shop preserves the campaign")


func _check_shop_groups_by_rarity() -> void:
	story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)], 0)
	PD.player.money = 100
	PD.campaign.level_ratings["forest_nouns"] = 2
	PD.campaign.owned_item_ids.append("lab_sample_tongs")
	PD.campaign.owned_skill_ids.append("lab_caustic_splash")
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	var catalog: BuildCatalog = story.shop.get_node("%ItemGroups") as BuildCatalog
	var headings: Array[String] = []
	for child: Node in catalog.get_children():
		var group: CatalogGroup = child as CatalogGroup
		headings.append(group.heading.text)
		story.check(group.visible and group.entries.columns == 4,
			"Equipment rarity groups are populated and retain the four-column layout")
	story.check(headings == ["Обычный", "Необычный", "Редкий", "Эпический"],
		"The equipment catalog groups by ascending rarity and omits empty legendary and mythic groups")
	var tile: CatalogTile = await story.select_item("rootbreaker")
	var copies: Array[CatalogTile] = catalog.entry_tiles("rootbreaker")
	story.check(copies.size() == 1
		and (tile.get_parent().get_parent() as CatalogGroup).heading.text == "Обычный",
		"A weapon recommended for multiple builds appears once in its rarity group")
	var common_color: Color = (tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color
	var action: Button = story.shop.get_node("%ItemAction") as Button
	await story.click(action)
	story.check(PD.player.money == 40 and PD.campaign.owned_item_ids.count("rootbreaker") == 1,
		"Buying through a rarity group still uses the original price and one ownership ID")
	story.check(tile.equipped_badge.visible and tile.button_pressed
		and (tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == common_color,
		"The tile reflects equipment and selection without replacing its rarity border with a purchase color")
	await story.click(action)
	await story.click(action)
	story.check(PD.player.money == 40 and PD.campaign.owned_item_ids.count("rootbreaker") == 1
		and PD.player.equipment_slot("hand").item_id == "rootbreaker",
		"Reequipping an item in its rarity group neither charges again nor duplicates ownership")
	await story.select_item("lab_sample_tongs")
	var preview_frame: RarityFrame = story.shop.get_node("%ItemRarityFrame") as RarityFrame
	story.check((preview_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color.is_equal_approx(Color(0.64, 0.3, 0.85, 1))
		and (story.shop.get_node("%ItemAttack") as Label).text == "+12",
		"Known laboratory equipment has a purple epic frame and its unchanged authored bonus: color=%s bonus=%s title=%s" % [
			(preview_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color,
			(story.shop.get_node("%ItemAttack") as Label).text, (story.shop.get_node("%ItemName") as Label).text])
	await story.capture("rarity-catalog-epic-equipment")
	await story.select_item("lava_basalt_hammer")
	story.check((preview_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color == common_color,
		"A locked item's frame remains neutral rather than revealing its rarity")
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
	var skill_headings: Array[String] = []
	for child: Node in loadout.skill_catalog.get_children():
		var group: CatalogGroup = child as CatalogGroup
		skill_headings.append(group.heading.text)
	story.check(skill_headings == ["Обычный", "Необычный", "Редкий", "Эпический"]
		and not loadout.skill_catalog.has_entry("common_heal"),
		"Skills use the same rarity order while still offering only the selected slot's category")
	var skill_tile: CatalogTile = await story.select_skill(loadout, "Едкий бульон")
	story.check((skill_tile.get_parent().get_parent() as CatalogGroup).heading.text == "Эпический"
		and (skill_tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color.is_equal_approx(Color(0.64, 0.3, 0.85, 1))
		and (loadout.skill_description.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color.is_equal_approx(Color(0.64, 0.3, 0.85, 1))
		and (loadout.skill_stats.get_child(0) as SkillEffectRow).formula.parameter_value.text == "×0.8 = 4",
		"The skill list and detail share the epic frame and keep the original damage formula in the epic group: tile=%s detail=%s formula=%s group=%s" % [
			(skill_tile.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color,
			(loadout.skill_description.rarity_frame.get_theme_stylebox("panel") as StyleBoxFlat).border_color,
			(loadout.skill_stats.get_child(0) as SkillEffectRow).formula.parameter_value.text,
			(skill_tile.get_parent().get_parent() as CatalogGroup).heading.text])
	await story.capture("rarity-catalog-epic-skill")
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("support"))])
	story.check(loadout.skill_catalog.entry_tiles("common_heal").size() == 1
		and (loadout.skill_catalog.entry_control("common_heal").get_parent().get_parent() as CatalogGroup).heading.text == "Обычный",
		"Shared healing appears once in the common group regardless of its build recommendations")
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
	await story.select_skill(loadout, "Едкий бульон")
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	var battle_card: BattleSkillCard = story.skill_card("attack")
	var battle_frame_color: Color = battle_card.frame_material.get_shader_parameter("frame_color")
	story.check(battle_frame_color.is_equal_approx(Color(0.64, 0.3, 0.85, 1))
		and battle_card.skill_icon.texture == DR.skills["lab_caustic_splash"].icon_texture,
		"The equipped epic skill keeps its illustration and uses a purple tint on the original handmade frame in combat")
	await story.capture("rarity-battle-frame")


func _check_try_item() -> void:
	PD.player.money = 100
	PD.campaign.level_ratings["forest_nouns"] = 2
	story.refresh_player()
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("rootbreaker")
	var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
	story.check(preview.rig.hand_item.texture == DR.items["rootbreaker"].texture, "Fitting shows the selected club on the preview panda")
	story.check((story.shop.get_node("%ItemAttack") as Label).text == "+3", "Fitting shows the warrior weapon's strength bonus")
	story.check(PD.serialize() == before, "Fitting neither spends money nor buys or equips the weapon")
	await story.capture("equipment-separate-defenses")
	await story.close_shop()
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(panda.rig.hand_item.texture == null, "Unpurchased fitting is not worn on the map")


func _check_equipment_overlay_fit() -> void:
	PD.campaign.owned_item_ids.append_array(["robots_tesla_coil", "space_astronaut_helmet"])
	story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(200)], 0)
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
	var action: Button = story.shop.get_node("%ItemAction") as Button
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	await story.select_item("robots_tesla_coil")
	await story.click(action)
	await story.select_item("space_astronaut_helmet")
	await story.click(action)
	_check_equipment_pose(preview.rig, "robots_tesla_coil", "space_astronaut_helmet", Vector2(255, 380), Vector2(-164, 155))
	for sprite: Sprite2D in [preview.rig.hand_item, preview.rig.head_item]:
		var image: Image = sprite.texture.get_image()
		var used: Rect2 = Rect2(image.get_used_rect())
		used.position += sprite.offset - Vector2(image.get_size()) * 0.5
		var fits: bool = true
		for corner: Vector2 in [used.position, Vector2(used.end.x, used.position.y), used.end, Vector2(used.position.x, used.end.y)]:
			fits = fits and preview.get_global_rect().grow(1.0).has_point(sprite.get_global_transform_with_canvas() * corner)
		story.check(fits, "The visible equipment silhouette fits inside the shop preview")
	await story.capture("equipment-fit-preview")
	await story.click(action)
	story.check(panda.rig.head_item.texture == null and panda.rig.left_ear.visible and panda.rig.right_ear.visible
		and panda.rig.hand_item.texture == DR.items["robots_tesla_coil"].texture,
		"Taking off a helmet clears the real map rig and restores both ears without removing its weapon")
	await story.click(action)
	await story.select_item("robots_tesla_coil")
	await story.click(action)
	story.check(panda.rig.hand_item.texture == null and panda.rig.head_item.texture == DR.items["space_astronaut_helmet"].texture,
		"Taking off a weapon clears its sprite without dropping the equipped helmet")
	await story.click(action)
	await story.close_shop()
	story.check(panda.rig.hand_item.texture == DR.items["robots_tesla_coil"].texture
		and panda.rig.head_item.texture == DR.items["space_astronaut_helmet"].texture
		and not panda.rig.left_ear.visible and not panda.rig.right_ear.visible,
		"The map receives both equipped items and the helmet's ear-concealment setting")
	await story.select_level("forest_nouns")
	await story.play_selected()
	await story.answer()
	var battle_rig: PandaRig = story.battle.player.visual.get_child(0) as PandaRig
	story.check(battle_rig.hand_item.texture == DR.items["robots_tesla_coil"].texture
		and battle_rig.head_item.texture == DR.items["space_astronaut_helmet"].texture,
		"Starting combat carries the same equipment into the battle rig")
	await story.capture("equipment-fit-battle")


func _check_carry_hanging_lantern() -> void:
	PD.campaign.owned_item_ids.append("necropolis_necromancer_lantern")
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	var action: Button = story.shop.get_node("%ItemAction") as Button
	await story.select_item("necropolis_necromancer_lantern")
	await story.click(action)
	var preview: EquipmentPreview = story.shop.get_node("%PandaPreview") as EquipmentPreview
	var item: Sprite2D = preview.rig.hand_item
	var grip: Vector2 = Vector2(265, 78) - item.texture.get_size() * 0.5 + item.offset
	var held: Vector2 = preview.rig.to_local(item.to_global(grip))
	var top: Vector2 = preview.rig.to_local(item.to_global(Vector2.UP)) - preview.rig.to_local(item.global_position)
	story.check(item.texture == DR.items["necropolis_necromancer_lantern"].texture
		and held.distance_to(Vector2(-150, 120)) < 0.1 and top.normalized().distance_to(Vector2.UP) < 0.001,
		"Hanging equipment rotates around its carrying loop and hangs down instead of pointing forward like a weapon")
	await story.capture("hanging-necromancer-lantern")
	await story.close_shop()


func _check_equipment_pose(rig: PandaRig, hand_id: String, head_id: String, grip: Vector2, expected: Vector2, expected_top: Vector2 = Vector2.RIGHT) -> void:
	story.check(rig.hand_item.texture == DR.items[hand_id].texture and rig.head_item.texture == DR.items[head_id].texture,
		"The actual equipped weapon and headwear reach the shared panda rig")
	var point: Vector2 = grip - rig.hand_item.texture.get_size() * 0.5 + rig.hand_item.offset
	var held: Vector2 = rig.to_local(rig.hand_item.to_global(point))
	story.check(held.distance_to(expected) < 0.1,
		"The authored handle or carrying loop lies in the near paw, including the hand anchor's rotation: " + hand_id)
	story.check(rig.hand_item.texture.get_image().get_pixelv(Vector2i(grip)).a > 0.95,
		"The grip lands on the real solid handle, not an adjacent transparent pixel: " + hand_id)
	var paw: Sprite2D = rig.get_node("RightHand") as Sprite2D
	var paw_image: Image = paw.texture.get_image()
	var paw_pixel: Vector2 = paw.to_local(rig.to_global(held)) - paw.offset + Vector2(paw_image.get_size()) * 0.5
	story.check(Rect2(Vector2.ZERO, Vector2(paw_image.get_size())).has_point(paw_pixel)
		and paw_image.get_pixelv(Vector2i(paw_pixel)).a > 0.95,
		"The near paw's actual opaque silhouette covers the handle's grip: " + hand_id)
	var top: Vector2 = rig.to_local(rig.hand_item.to_global(Vector2.UP)) - rig.to_local(rig.hand_item.global_position)
	story.check(top.normalized().distance_to(expected_top) < 0.001,
		("The carried item hangs vertically down from its handle, not sideways: " if expected_top == Vector2.UP
		else "The weapon points forward toward the enemy while its grip stays in the paw: ") + hand_id)
	var held_bounds: Rect2 = Rect2(rig.hand_item.texture.get_image().get_used_rect())
	held_bounds.position += rig.hand_item.offset - rig.hand_item.texture.get_size() * 0.5
	var to_rig: Transform2D = rig.global_transform.affine_inverse() * rig.hand_item.global_transform
	story.check((to_rig * held_bounds).end.y <= rig.standing_point().y,
		"The held item stays above the soles instead of dragging below the ground: " + hand_id)
	var face_parts: Array[Sprite2D] = [rig.get_node("EyesBackground") as Sprite2D, rig.get_node("Mouth") as Sprite2D]
	for sprite: Sprite2D in [rig.head_item, rig.hand_item]:
		var item_image: Image = sprite.texture.get_image()
		var overlaps: int = 0
		for part: Sprite2D in face_parts:
			var face: Image = part.texture.get_image()
			var to_item: Transform2D = sprite.global_transform.affine_inverse() * part.global_transform
			for y: int in face.get_height():
				for x: int in face.get_width():
					if face.get_pixel(x, y).a < 0.5:
						continue
					var local: Vector2 = Vector2(x, y) - Vector2(face.get_size()) * 0.5 + part.offset
					var pixel: Vector2 = to_item * local - sprite.offset + Vector2(item_image.get_size()) * 0.5
					if Rect2(Vector2.ZERO, Vector2(item_image.get_size())).has_point(pixel) and item_image.get_pixelv(Vector2i(pixel)).a >= 0.5:
						overlaps += 1
		story.check(overlaps == 0, "Neither headwear nor the held item overlaps actual eye or mouth pixels: %s (%d pixels)" % [sprite.texture.resource_path, overlaps])
	var image: Image = rig.head_item.texture.get_image()
	var brow: Vector2 = rig.head_item.to_local(rig.to_global(Vector2(0, -154))) - rig.head_item.offset + Vector2(image.get_size()) * 0.5
	story.check(image.get_pixelv(Vector2i(brow)).a > 0.2,
		"The front brim actually rests on the forehead instead of floating above the head")
	story.check(rig.left_ear.visible == not DR.items[head_id].hide_ears and rig.right_ear.visible == not DR.items[head_id].hide_ears,
		"Each headwear Resource controls ear concealment without adding a back equipment layer")
	story.check(rig.head_item.get_index() > rig.get_node("Body").get_index()
		and rig.hand_item.get_parent().get_index() < rig.get_node("RightHand").get_index(),
		"The front-only headwear remains over the head while the near paw occludes the weapon's grip")


func _check_read_item_details() -> void:
	PD.campaign.owned_item_ids.append("druid_wreath")
	story.refresh_player()
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("druid_wreath")
	var item: ItemData = DR.items["druid_wreath"]
	var description: Label = story.shop.get_node("%ItemDescription") as Label
	var icon: TextureRect = story.shop.get_node("%ItemIcon") as TextureRect
	var stats: HBoxContainer = story.shop.get_node("%ItemStats") as HBoxContainer
	var section: Control = story.shop.get_node("%ItemSection") as Control
	var details: ScrollContainer = story.shop.get_node("%DescriptionScroll") as ScrollContainer
	story.check(description.is_visible_in_tree() and description.text == item.description
		and not description.text.is_empty() and icon.texture == item.texture,
		"An owned item displays its own artwork and authored description")
	_check_item_stats_row(stats, section)
	story.check(icon.get_global_rect().end.y <= stats.get_global_rect().position.y
		and stats.get_global_rect().end.y <= details.get_global_rect().position.y,
		"Item details read top to bottom: artwork, horizontal stats, then description")
	var health: Label = story.shop.get_node("%ItemHealth") as Label
	var magic: SkillParameter = story.shop.get_node("%ItemMagic") as SkillParameter
	var defense: SkillParameter = story.shop.get_node("%ItemMagicDefense") as SkillParameter
	story.check(health.text == "+2" and magic.parameter_value.text == "+1"
		and defense.parameter_value.text == "+2" and magic.is_visible_in_tree()
		and defense.is_visible_in_tree() and not (story.shop.get_node("%ItemAttackStat") as Control).visible,
		"A multi-stat item shows its nonzero bonuses and hides the zero-strength entry")
	await story.capture("item-details")
	await story.select_item("lava_amber_crown")
	var locked: Label = story.shop.get_node("%ItemDescription") as Label
	story.check(locked.text.contains("2★") and not locked.text.contains(DR.items["lava_amber_crown"].description),
		"A locked item's requirement replaces the description rather than leaking hidden content")
	_check_item_stats_row(story.shop.get_node("%ItemStats") as HBoxContainer,
		story.shop.get_node("%ItemSection") as Control)
	await story.capture("item-details-locked")
	story.check(PD.serialize() == before, "Reading known and locked item details never changes purchases, wallet or equipped gear")


func _check_item_stats_row(stats: HBoxContainer, section: Control) -> void:
	var previous: Rect2
	var count: int = 0
	for child: Node in stats.get_children():
		var stat: Control = child as Control
		if not stat.visible:
			continue
		var bounds: Rect2 = stat.get_global_rect()
		story.check(section.get_global_rect().grow(1.0).encloses(bounds),
			"Every item stat stays inside its card without horizontal clipping")
		if count > 0:
			story.check(is_equal_approx(bounds.get_center().y, previous.get_center().y)
				and previous.end.x <= bounds.position.x,
				"Visible item stats share one row and never overlap or stack vertically")
		previous = bounds
		count += 1
	story.check(count > 0, "The selected item has a visible stat row")


func _check_buy_item() -> void:
	PD.player.money = 100
	PD.campaign.level_ratings["forest_nouns"] = 2
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	var tile: CatalogTile = await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	var description: Label = story.shop.get_node("%ItemDescription") as Label
	story.check(description.is_visible_in_tree() and description.text == DR.items["rootbreaker"].description,
		"An unlocked item shows its description before purchase, not only after ownership")
	await story.click(action)
	story.check(PD.player.money == 40, "Buying the 60-coin club from 100 coins leaves 40")
	story.check(PD.campaign.owned_item_ids.count("rootbreaker") == 1
		and PD.player.equipment_slot("hand").item_id == "rootbreaker", "Purchased weapon is owned once and immediately equipped")
	story.check(action.text == "Снять" and tile.equipped_badge.visible, "Catalog updates to the equipped state")
	story.check(PD.effective_stats.strength == 8 and PD.effective_stats.max_health == 5, "The warrior weapon adds strength, not health or free defense")
	await story.close_shop()
	var panda: MapPanda = story.map.get_node("%PandaAnchor") as MapPanda
	story.check(panda.rig.hand_item.texture == DR.items["rootbreaker"].texture, "Bought weapon remains visible on the map panda")


func _check_locked_item() -> void:
	PD.player.money = 1000
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	var explanation: Label = story.shop.get_node("%ItemDescription") as Label
	story.check(not action.is_visible_in_tree(), "Locked item offers no purchase action even with enough money")
	story.check(explanation.text.contains("2★") and explanation.text.contains("Лесная тропинка"), "Shop explains the exact unlock requirement")
	story.check(PD.serialize() == before, "Inspecting locked equipment changes neither wallet nor ownership")


func _check_insufficient_money() -> void:
	PD.player.money = 59
	PD.campaign.level_ratings["forest_nouns"] = 2
	story.refresh_player()
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	story.check(action.disabled and action.tooltip_text == "Не хватает 1 монет", "One missing coin disables the purchase and explains why")
	await story.click(action)
	story.check(PD.serialize() == before, "Clicking the disabled purchase cannot spend money or acquire the club")


func _check_reequip_owned_item() -> void:
	PD.campaign.owned_item_ids.append("rootbreaker")
	PD.player.equipment_slot("hand").item_id = "rootbreaker"
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	await story.select_item("rootbreaker")
	var action: Button = story.shop.get_node("%ItemAction") as Button
	await story.click(action)
	story.check(PD.player.equipment_slot("hand").item_id.is_empty() and PD.effective_stats.strength == 5, "Remove restores the unequipped stats")
	story.check(action.text == "Надеть" and not action.disabled, "Owned equipment can be worn with an empty wallet")
	await story.click(action)
	story.check(PD.player.equipment_slot("hand").item_id == "rootbreaker" and PD.effective_stats.strength == 8, "Wear restores the club and its bonus")
	story.check(PD.player.money == 0 and PD.campaign.owned_item_ids.count("rootbreaker") == 1, "Reequipping does not charge or duplicate ownership")


func _check_removed_item_not_for_sale() -> void:
	PD.player.money = 1000
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	var catalog: BuildCatalog = story.shop.get_node("%ItemGroups") as BuildCatalog
	story.check(not catalog.has_entry("sword") and catalog.has_entry("rootbreaker")
		and PD.player.equipment_slot("hand").item_id.is_empty()
		and PD.player.equipment_slot("head").item_id.is_empty(),
		"A new panda is unequipped and sees the zonal catalog without the old starter assortment")
	var before: Dictionary = PD.serialize()
	SB.item_purchase_requested.emit("sword", "hand")
	story.check(PD.serialize() == before, "The state owner rejects a direct purchase request for a removed item")


func _check_magic_equipment_strengthens_pet() -> void:
	story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)], 0)
	PD.campaign.level_ratings["forest_quiz"] = 3
	PD.player.money = 80
	PD.player.skill_slot("tactic").skill = DR.skills["summoner_first_helper"]
	PD.campaign.owned_skill_ids.append("summoner_first_helper")
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	await story.select_item("grove_call")
	var magic: SkillParameter = story.shop.get_node("%ItemMagic") as SkillParameter
	var comparison: EquipmentStatRow = story.shop.get_node("%EquipmentMagic") as EquipmentStatRow
	var action: Button = story.shop.get_node("%ItemAction") as Button
	story.check(magic.is_visible_in_tree() and magic.parameter_value.text == "+2"
		and magic.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and comparison.value_label.text == "5" and comparison.change_label.text == "+2"
		and not story.shop.has_node("%ItemSummoning") and not story.shop.has_node("%EquipmentSummoning"),
		"The totem previews two magic using the shared magic icon and no separate summoning rows")
	story.check(PD.effective_stats.magic == 5 and action.text == "Купить за 80",
		"Previewing the totem preserves base magic and the normal 80-coin price")
	await story.click(action)
	story.check(PD.player.money == 0 and PD.campaign.owned_item_ids.count("grove_call") == 1
		and PD.player.equipment_slot("hand").item_id == "grove_call"
		and PD.effective_stats.magic == 7 and PD.effective_stats.strength == 7,
		"Buying the hybrid totem once equips both strength and intellect")
	await story.click(action)
	story.check(PD.effective_stats.magic == 5 and action.text == "Надеть",
		"Removing the owned totem removes its two magic")
	await story.click(action)
	story.check(PD.effective_stats.magic == 7 and PD.player.money == 0,
		"Reequipping the owned totem restores magic without another payment")
	await story.close_shop()
	story.check(story.map_ui.panda_status.magic_stat.parameter_value.text == "7"
		and not story.map_ui.panda_status.has_node("%SummoningStat"),
		"The map shows the equipped magic value without a summoning stat")
	await story.select_level("forest_nouns")
	await story.play_selected()
	for answer: int in 4:
		await story.answer()
	await story.use_skill("tactic")
	story.check(story.battle.pet != null and story.battle.pet.health == 10
		and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 8.0
		and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 8.0,
		"The equipped seven magic gives the summoned pet ten HP and eight strength and magic through the real support control")
	await story.capture("magic-equipment-pet")


func _check_assign_skill() -> void:
	PD.campaign.owned_skill_ids.append("mage_lightning")
	await story.open_map()
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	var attack_index: int = PD.player.skill_slots.find(PD.player.skill_slot("attack"))
	await story.click(loadout.slots[attack_index])
	await story.select_skill(loadout, "Молния")
	story.check(loadout.skill_scroll.is_ancestor_of(loadout.skill_name)
		and loadout.skill_scroll.is_ancestor_of(loadout.skill_icon)
		and loadout.skill_scroll.is_ancestor_of(loadout.skill_stats)
		and loadout.skill_scroll.is_ancestor_of(loadout.skill_behavior)
		and loadout.skill_scroll.is_ancestor_of(loadout.skill_action)
		and loadout.skill_scroll.find_children("*", "ScrollContainer", true, false).is_empty(),
		"The entire selected-skill card shares one scroll without a nested effect-list scroll")
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	story.check(PD.player.skill_slot("attack").skill.id == "mage_lightning" and PD.player.money == 0, "Assign selects the owned skill without a purchase")
	story.check(loadout.slots.size() == 5 and not loadout.has_node("%SkillBudget")
		and not SkillText.behavior(DR.skills["summoner_first_helper"]).contains("бюджет"),
		"The real loadout shows five slots without exposing internal balancing budgets in its labels or skill explanations")
	var damage_parameter: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	story.check(damage_parameter.formula.parameter_value.is_visible_in_tree()
		and damage_parameter.formula.parameter_value.text == "×2 = 10"
		and damage_parameter.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and damage_parameter.effect_icon.texture == preload("res://assets/battle/icons/skills/lightning.png")
		and damage_parameter.formula.get_child_count() == 2
		and damage_parameter.theme_type_variation == &"SkillEffectCard"
		and damage_parameter.get_theme_stylebox("panel") is StyleBoxFlat
		and damage_parameter.get_child_count() == 1
		and damage_parameter.effect_icon.get_parent() == damage_parameter.description.get_parent()
		and damage_parameter.effect_icon.get_parent().get_parent() == damage_parameter.formula.get_parent()
		and damage_parameter.effect_icon.size == Vector2(72, 72)
		and damage_parameter.formula.icon.size == Vector2(40, 40)
		and damage_parameter.formula.parameter_value.get_theme_font_size("font_size") == 32
		and damage_parameter.description.get_theme_font_size("font_size") == 26
		and damage_parameter.description.text == "Наносит урон молнией одному врагу."
		and damage_parameter.effect_icon.get_global_rect().end.x <= damage_parameter.description.get_global_rect().position.x
		and damage_parameter.description.get_global_rect().end.y <= damage_parameter.formula.get_global_rect().position.y
		and damage_parameter.effect_icon.get_global_rect().end.y <= damage_parameter.formula.get_global_rect().position.y
		and damage_parameter.get_global_rect().encloses(damage_parameter.effect_icon.get_global_rect())
		and damage_parameter.get_global_rect().encloses(damage_parameter.formula.get_global_rect())
		and damage_parameter.get_global_rect().encloses(damage_parameter.description.get_global_rect()),
		"Each mini-card shows a large damage symbol beside the description, then a separate source-stat formula below")
	var formula_bounds: Rect2 = damage_parameter.formula.icon.get_global_rect().merge(
		damage_parameter.formula.parameter_value.get_global_rect())
	story.check(absf(formula_bounds.get_center().x - damage_parameter.get_global_rect().get_center().x) <= 1.0,
		"The source-stat icon and calculation form one centered row inside the effect mini-card")
	for slot: SkillSlotButton in loadout.slots:
		story.check(slot.is_visible_in_tree() and story.shop.get_global_rect().encloses(slot.get_global_rect()),
			"Every skill-slot control remains visible inside the dialog: " + slot.slot_name.text)
	var visible_slot_ids: Array[String] = []
	for child: Node in loadout.slot_list.get_children():
		if child is SkillSlotButton:
			visible_slot_ids.append(PD.player.skill_slots[loadout.slots.find(child)].id)
	story.check(visible_slot_ids == ["basic_attack", "attack", "ultimate", "tactic", "support"],
		"The loadout keeps the ordinary attack above attack, ultimate, buff/debuff and defensive support")
	await story.capture("five-skill-slots")
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	var card: BattleSkillCard = story.skill_card("attack")
	story.check(card.skill_icon.texture == DR.skills["mage_lightning"].icon_texture, "Battle shows the skill chosen in the shop")


func _check_buy_zonal_ordinary_attack() -> void:
	story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)], 0)
	PD.campaign.level_ratings["forest_nouns"] = 3
	PD.player.money = 40
	story.refresh_player()
	await story.open_map()
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	await story.click(loadout.ordinary_button)
	await story.select_skill(loadout, "Удар корнем")
	story.check(loadout.skill_catalog.entry_ids().size() == 11
		and loadout.skill_catalog.get_child_count() == 4 and PD.campaign.owned_skill_ids.size() == 5
		and not PD.campaign.owned_skill_ids.has("mage_magic_bolt"),
		"A new profile owns exactly five starters; all eleven ordinary attacks remain available in four rarity groups without removed cards")
	var damage: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	var guard: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
	story.check(loadout.skill_action.text == "Купить за 40" and not loadout.skill_action.disabled
		and not PD.campaign.owned_skill_ids.has("warrior_root_tap"),
		"Three stars open the forest ordinary attack for purchase rather than granting it for free")
	story.check(loadout.skill_icon.texture == preload("res://assets/battle/icons/skills/cards/forest/warrior_root_tap.png")
		and loadout.skill_icon.texture != damage.effect_icon.texture
		and loadout.skill_icon.texture != damage.formula.icon.texture
		and loadout.skill_icon.texture != guard.effect_icon.texture
		and loadout.skill_icon.texture != guard.formula.icon.texture,
		"The forest skill has its own illustration distinct from damage, buff and source-stat symbols")
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	story.check(PD.player.money == 0 and PD.campaign.owned_skill_ids.count("warrior_root_tap") == 1
		and PD.player.skill_slot("basic_attack").skill == DR.skills["warrior_root_tap"]
		and PD.player.skill_slot("attack").skill.id == "mage_fireball"
		and PD.campaign.owned_skill_ids.has("warrior_strike")
		and PD.campaign.owned_skill_ids.size() == 6,
		"Buying the zonal ordinary attack equips only its slot and preserves the starter skills")
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	await story.answer()
	story.check(story.last_result.events.any(func(event: BattleSimulationResult.Event) -> bool:
		return (event is BattleSimulationResult.SkillUsed
			and (event as BattleSimulationResult.SkillUsed).source_slot == Constants.BATTLE_PLAYER_SLOT
			and (event as BattleSimulationResult.SkillUsed).skill == DR.skills["warrior_root_tap"])),
		"One correct answer immediately uses the purchased ordinary attack without charging a skill card first")


func _check_first_summon_requires_level() -> void:
	story.prepare_single_wave("forest_verbs", [StoryBattle.enemy(5)], 0)
	var summon: SkillData = DR.skills["summoner_first_helper"]
	story.check(PD.player.skill_slot("tactic").skill == DR.skills["mage_arcane_shield"]
		and PD.campaign.owned_skill_ids.size() == 5
		and not PD.campaign.owned_skill_ids.has(summon.id)
		and not PD.campaign.is_content_unlocked(summon),
		"The starter loadout has magic shield, not a free or unlocked summon")
	PD.campaign.level_ratings["forest_nouns"] = 1
	PD.campaign.level_ratings["forest_adjectives"] = 1
	story.refresh_player()
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
	story.check(loadout.skill_stats.is_visible_in_tree() and loadout.skill_stats.get_child_count() == 2,
		"The available starter support shows its two real effect cards")
	await story.select_skill(loadout, "Первый помощник")
	story.check(not loadout.skill_action.is_visible_in_tree()
		and not loadout.skill_stats.visible and loadout.skill_stats.get_child_count() == 0
		and loadout.skill_behavior.text.contains("3★")
		and loadout.skill_behavior.text.contains("Кто что делает")
		and PD.serialize() == before,
		"The locked summon shows its level requirement without an effects block or placeholder")
	await story.capture("locked-summon-without-effects")
	await story.select_skill(loadout, "Магический щит")
	story.check(loadout.skill_stats.is_visible_in_tree() and loadout.skill_stats.get_child_count() == 2,
		"Returning to an available skill restores its effect cards after the locked selection")
	await story.close_shop()
	await story.select_level("forest_verbs")
	await story.play_selected()
	await story.answer()
	story.check(story.battle.waves_completed == 1 and story.battle.state == Constants.BattleState.VICTORY,
		"One short wave completes the lesson through its real answer control")
	await story.return_to_map()
	story.check(PD.campaign.level_ratings["forest_verbs"] == 3
		and PD.campaign.is_content_unlocked(summon)
		and not PD.campaign.owned_skill_ids.has(summon.id)
		and PD.player.skill_slot("tactic").skill.id == "mage_arcane_shield",
		"Three stars unlock the summon without granting or equipping it automatically")
	await story.open_shop()
	tabs = story.shop.get_node("%Tabs") as TabContainer
	tab_bar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	loadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
	await story.select_skill(loadout, "Первый помощник")
	story.check(loadout.skill_action.is_visible_in_tree() and not loadout.skill_action.disabled
		and loadout.skill_action.text == "Взять"
		and loadout.skill_stats.is_visible_in_tree() and loadout.skill_stats.get_child_count() == 1,
		"After the level reward, the first summon reveals its effect and is obtainable at its unchanged zero price")
	await story.capture("unlocked-summon-effects")
	var money: int = PD.player.money
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	story.check(PD.campaign.owned_skill_ids.count(summon.id) == 1
		and PD.player.skill_slot("tactic").skill == summon
		and PD.player.skill_slot("attack").skill.id == "mage_fireball"
		and PD.player.money == money,
		"Obtaining the unlocked summon equips support without changing attack or spending money")
	await story.close_shop()


func _check_read_enemy_skills() -> void:
	PD.campaign.encountered_enemy_ids.append("forest_stump")
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.click(story.map_ui.codex_button)
	var codex: BaseDialog = story.map.dialog_manager.current_dialog
	if not story.check(codex != null, "The real codex control opens the encountered enemy's entry"):
		return
	var skills: VBoxContainer = codex.get_node("%Skills") as VBoxContainer
	if not story.check(skills.get_child_count() == 2, "The encountered stump lists its ordinary attack and special action"):
		return
	var description: SkillDescription = skills.get_child(1) as SkillDescription
	story.check(not description.rarity_frame.visible,
		"Enemy skill descriptions do not use player rarity frames")
	story.check(description.scene_file_path == "res://components/ui/dialog_codex/ui_codex_skill_card.tscn"
		and description.theme_type_variation == &"CatalogSection"
		and description.get_theme_stylebox("panel") is StyleBoxFlat
		and description.title.text == "Живая кора"
		and description.title.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and description.title.get_theme_font_size("font_size") == 44
		and description.description.is_visible_in_tree()
		and description.description.text == "Пень бьёт корнями и укрепляет свою физическую защиту на два ответа врагов."
		and description.icon.custom_minimum_size == Vector2(200, 200)
		and description.icon.texture == DR.skills["living_bark"].icon_texture,
		"Each codex skill has its own framed card with a large heading, short description and unique illustration")
	var damage: SkillEffectRow = description.skill_stats.get_child(0) as SkillEffectRow
	var armor: SkillEffectRow = description.skill_stats.get_child(1) as SkillEffectRow
	story.check(description.skill_stats.get_child_count() == 2
		and damage.description.text == "Наносит физический урон панде или её питомцу."
		and damage.formula.parameter_value.text == "×1 = 1"
		and damage.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.STRENGTH)
		and armor.formula.parameter_value.text == "+50%"
		and damage.scene_file_path == "res://components/ui/ui_skill_effect_row.tscn"
		and armor.scene_file_path == damage.scene_file_path
		and damage.theme_type_variation == &"SkillEffectCard" and armor.theme_type_variation == &"SkillEffectCard"
		and damage.get_global_rect().end.y <= armor.get_global_rect().position.y,
		"Enemy skills use the same separate effect mini-cards and calculate from the enemy's own strength, not the panda's")
	var formula_bounds: Rect2 = damage.formula.icon.get_global_rect().merge(damage.formula.parameter_value.get_global_rect())
	story.check(absf(formula_bounds.get_center().x - damage.get_global_rect().get_center().x) <= 1.0
		and description.title.get_global_rect().end.y <= description.description.get_global_rect().position.y
		and description.title.get_parent() == description.description.get_parent()
		and description.description.get_global_rect().end.y <= description.icon.get_global_rect().position.y
		and description.description.get_global_rect().end.y <= description.skill_stats.get_global_rect().position.y
		and description.icon.get_global_rect().end.x <= description.skill_stats.get_global_rect().position.x
		and description.get_global_rect().encloses(description.title.get_global_rect())
		and description.get_global_rect().encloses(description.description.get_global_rect())
		and description.get_global_rect().encloses(description.icon.get_global_rect())
		and description.get_global_rect().encloses(damage.get_global_rect())
		and description.get_global_rect().encloses(armor.get_global_rect()),
		"The heading and description sit above both columns; the lower row places the illustration left and effect subcards right")
	var entry_scroll: ScrollContainer = codex.get_node("%EntryScroll") as ScrollContainer
	story.check(entry_scroll.is_ancestor_of(description)
		and entry_scroll.find_children("*", "ScrollContainer", true, false).is_empty(),
		"The skill card stays inside the enemy entry's one scroll without adding a nested scroll")
	await story.capture("codex-two-column-skill-card")
	var entries: VBoxContainer = codex.get_node("%Entries") as VBoxContainer
	var catalog: ScrollContainer = codex.get_node("%Catalog") as ScrollContainer
	var concealed: CatalogTile
	for node: Node in entries.find_children("*", "Button", true, false):
		if node is not CatalogTile:
			continue
		var tile: CatalogTile = node as CatalogTile
		if tile.accessibility_name == "???":
			concealed = tile
			break
	if story.check(concealed != null, "The codex also contains an unencountered enemy"):
		story.check(not concealed.rarity_frame.visible, "Codex creatures retain their neutral non-rarity styling")
		catalog.ensure_control_visible(concealed)
		await story.frames()
		await story.click(concealed)
		story.check((codex.get_node("%EnemyName") as Label).text == "???" and skills.get_child_count() == 0
			and (codex.get_node("%UnknownSkillsSection") as Control).is_visible_in_tree(),
			"Selecting an unknown enemy clears all real skill descriptions instead of leaking names, artwork or calculations")
	await story.click(codex.get_node("%CloseButton") as Button)
	story.check(PD.serialize() == before, "Reading known and unknown enemy skills never changes purchases, loadout or campaign progress")


func _check_codex_portrait_scale() -> void:
	PD.campaign.encountered_enemy_ids.append("forest_boss")
	await story.open_map()
	var before: Dictionary = PD.serialize()
	await story.click(story.map_ui.codex_button)
	var codex: BaseDialog = story.map.dialog_manager.current_dialog
	var entries: VBoxContainer = codex.get_node("%Entries") as VBoxContainer
	var catalog: ScrollContainer = codex.get_node("%Catalog") as ScrollContainer
	var portrait: TextureRect = codex.get_node("%EnemyPortrait") as TextureRect
	var enemy: EnemyData = DR.enemies["forest_boss"]
	var selected: CatalogTile
	for node: Node in entries.find_children("*", "Button", true, false):
		if node is CatalogTile and (node as CatalogTile).accessibility_name == enemy.display_name:
			selected = node as CatalogTile
			break
	if not story.check(selected != null, "The codex contains the known creature"):
		return
	catalog.ensure_control_visible(selected)
	await story.frames()
	await story.click(selected)
	var art: AtlasTexture = portrait.texture as AtlasTexture
	if not story.check(art != null and art.atlas == enemy.texture and selected.artwork.texture == art,
		"Thumbnail and portrait share a silhouette-only view of the unchanged battle artwork"):
		return
	var visible: Rect2i = art.get_image().get_used_rect()
	story.check(visible.position == Vector2i.ZERO and Vector2(visible.size) == art.get_size()
		and art.region.size.x < enemy.texture.get_width(),
		"Transparent battle-canvas margins cannot shrink the catalog silhouette")
	var ratio: float = minf(portrait.size.x / art.get_width(), portrait.size.y / art.get_height())
	var tile_ratio: float = minf(selected.artwork.size.x / art.get_width(), selected.artwork.size.y / art.get_height())
	story.check(visible.size.y * ratio >= portrait.size.y * 0.95
		and visible.size.y * tile_ratio >= selected.artwork.size.y * 0.95,
		"The silhouette fills its portrait and thumbnail without stretching")
	await story.capture("codex-portrait")
	await story.click(codex.get_node("%CloseButton") as Button)
	story.check(PD.serialize() == before, "Comparing creature sizes in the codex changes no player progress")


func _check_read_buffs_and_debuffs() -> void:
	PD.campaign.owned_skill_ids.append_array(["warrior_armor_piercing_strike", "mage_arcane_shield", "poisoner_caustic_spores",
		"mage_fireball", "mage_tidal_wave", "mage_collapse", "mage_ice_storm", "warrior_blade_whirlwind"])
	await story.open_map()
	var status: PandaStatus = story.map_ui.panda_status
	story.check(status.magic_stat.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and status.magic_stat.icon.texture == preload("res://assets/battle/icons/stats/intelligence.png")
		and status.magic_stat.tooltip_text == "Интеллект: 5"
		and status.magic_defense_stat.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE)
		and status.magic_stat.icon.texture != status.magic_defense_stat.icon.texture
		and not status.defense_value.text.contains("/"),
		"Player stats give magical defense its own icon and value instead of merging both defenses")
	story.check(status.attack_value.text == "5" and status.magic_stat.parameter_value.text == "5"
		and status.defense_value.text == "0" and status.magic_defense_stat.parameter_value.text == "0"
		and not status.has_node("%SummoningStat"),
		"The map shows whole stat values without redundant decimal points or zeroes")
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
	await story.select_skill(loadout, "Пробивающий удар")
	var damage: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	var debuff: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
	story.check(loadout.skill_stats.get_child_count() == 2 and debuff.formula.parameter_value.text == "−30%"
		and debuff.effect_icon.texture == SkillText.DEBUFF
		and debuff.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.PHYSICAL_DEFENSE)
		and debuff.description.text == "Снижает физическую защиту у одного врага на 2 хода."
		and damage.get_global_rect().end.y <= debuff.get_global_rect().position.y,
		"Armor piercing lists damage above a shield icon and minus percentage, then explains whose defense falls and for how long")
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("tactic"))])
	await story.select_skill(loadout, "Магический щит")
	var buff: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	var magic_buff: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
	story.check(buff.formula.parameter_value.text == "+40%"
		and buff.effect_icon.texture == SkillText.BUFF
		and buff.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE)
		and buff.description.text == "Повышает магическую защиту у себя на 4 хода.",
		"Magic shield visibly buffs self magical defense rather than looking like enemy weakening or generic magic")
	story.check(magic_buff.formula.parameter_value.text == "+20%"
		and magic_buff.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and magic_buff.description.text == "Повышает интеллект у себя на 2 хода.",
		"The second magical-shield effect buffs the magic stat instead of showing a separate damage bonus")
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
	await story.select_skill(loadout, "Фаербол")
	var fire: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	var burn: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
	story.check(fire.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and burn.formula.icon.texture == SkillText.stat_icon(Constants.CombatStat.MAGIC)
		and fire.effect_icon.texture == preload("res://assets/battle/icons/skills/fireball.png")
		and burn.effect_icon.texture == fire.effect_icon.texture
		and fire.description.text == "Наносит огненный урон одному врагу."
		and burn.description.text == "Наносит огненный урон одному врагу каждый ход. Действует 2 хода.",
		"Fire hit and burn use the flame symbol above intellect calculations and describe immediate versus periodic damage")
	await story.select_skill(loadout, "Едкие споры")
	var hit: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	var poison: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
	story.check(hit.description.text == "Наносит физический урон всем врагам." and hit.formula.parameter_value.text == "×0.2 = 1"
		and poison.formula.parameter_value.text == "×0.2 = 1"
		and hit.formula.icon.texture == preload("res://assets/battle/icons/stats/strength.png")
		and poison.formula.icon.texture == preload("res://assets/battle/icons/stats/strength.png")
		and hit.effect_icon.texture == preload("res://assets/battle/icons/rough/attack.png")
		and poison.effect_icon.texture == preload("res://assets/battle/icons/skills/poison.png")
		and poison.description.text == "Наносит урон ядом всем врагам каждый ход. Действует 2 хода."
		and not poison.formula.tooltip_text.contains("пропадают")
		and hit.get_global_rect().end.y <= poison.get_global_rect().position.y,
		"The sword and green poison drop identify effects while both lower calculations use the biceps strength stat")
	await story.capture("skill-effect-list")
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("attack"))])
	await story.select_skill(loadout, "Прилив")
	var water: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	story.check(water.effect_icon.texture == preload("res://assets/battle/icons/damage/water.png")
		and water.formula.icon.texture == preload("res://assets/battle/icons/stats/intelligence.png")
		and water.description.text == "Наносит урон водой всем врагам.",
		"The tidal-wave card uses water above its independent intellect calculation")
	await story.click(loadout.slots[PD.player.skill_slots.find(PD.player.skill_slot("ultimate"))])
	await story.select_skill(loadout, "Коллапс")
	var magic_hit: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	story.check(magic_hit.effect_icon.texture == preload("res://assets/battle/icons/stats/magical_damage.png")
		and magic_hit.formula.icon.texture == preload("res://assets/battle/icons/stats/intelligence.png")
		and magic_hit.description.text == "Наносит магический урон одному врагу.",
		"Collapse distinguishes magical damage from the intellect icon used by its source calculation")
	await story.select_skill(loadout, "Вихрь клинков")
	var bleeding: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
	story.check(bleeding.effect_icon.texture == preload("res://assets/battle/icons/damage/bleeding.png")
		and bleeding.effect_icon.texture != preload("res://assets/battle/icons/skills/poison.png")
		and bleeding.formula.icon.texture == preload("res://assets/battle/icons/stats/strength.png")
		and bleeding.description.text == "Наносит урон кровотечением всем врагам каждый ход. Действует 2 хода.",
		"Bleeding has a red drop, not the poison symbol, and retains its physical source stat")
	await story.select_skill(loadout, "Ледяной шторм")
	var wave: SkillEffectRow = loadout.skill_stats.get_child(0) as SkillEffectRow
	var freeze: SkillEffectRow = loadout.skill_stats.get_child(1) as SkillEffectRow
	story.check(wave.effect_icon.texture == preload("res://assets/battle/icons/damage/water.png")
		and freeze.effect_icon.texture == preload("res://assets/battle/icons/skills/ice.png")
		and not freeze.formula.icon.visible
		and freeze.description.text == "Отменяет следующие атаки врагов.",
		"Ice is reserved for the separate freeze effect; its damage entry uses water and no fake freeze scaling")
	story.check(absf(freeze.formula.parameter_value.get_global_rect().get_center().x
		- freeze.get_global_rect().get_center().x) <= 1.0,
		"An unscaled effect also centers its calculation when there is no source-stat icon")
	await story.capture("damage-symbols-freeze")


func _check_buy_and_summon_pet() -> void:
	story.prepare_single_wave("forest_nouns", [StoryBattle.enemy(50)], 0)
	PD.campaign.level_ratings["robots_verbs"] = 3
	PD.campaign.owned_skill_ids.append("summoner_pet_strength")
	PD.player.money = 145
	story.refresh_player()
	var skill: SkillData = DR.skills["summoner_robot_spark"]
	story.check(skill.display_name == "Искра" and skill.display_name == skill.pet.display_name
		and skill.has_effect(SkillEffectData.Kind.SUMMON),
		"The zone skill is named after its pet and identifies summoning through its effect kind")
	await story.open_map()
	await story.open_shop()
	var tabs: TabContainer = story.shop.get_node("%Tabs") as TabContainer
	var tab_bar: TabBar = tabs.get_tab_bar()
	await story.click_at(tab_bar.get_global_transform_with_canvas() * tab_bar.get_tab_rect(1).get_center())
	var loadout: SkillLoadout = story.shop.get_node("%LoadoutPanel") as SkillLoadout
	var attack_index: int = PD.player.skill_slots.find(PD.player.skill_slot("attack"))
	await story.click(loadout.slots[attack_index])
	story.check(not loadout.skill_catalog.has_entry("summoner_robot_spark"), "The attacking catalog does not offer the summon")
	var tactic_index: int = PD.player.skill_slots.find(PD.player.skill_slot("tactic"))
	await story.click(loadout.slots[tactic_index])
	await story.select_skill(loadout, "Искра")
	story.check(loadout.skill_action.text == "Купить за 145" and not loadout.skill_action.disabled,
		"The renamed pet skill remains a normally priced zone unlock")
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	story.check(PD.player.money == 0 and PD.campaign.owned_skill_ids.count("summoner_robot_spark") == 1
		and PD.player.skill_slot("tactic").skill == skill
		and PD.player.skill_slot("attack").skill.id == "mage_fireball",
		"Buying a pet assigns its persistent ID to support without changing the attacking skill or charging twice")
	await story.click(loadout.slots[attack_index])
	await story.select_skill(loadout, "Сила помощника")
	loadout.skill_scroll.ensure_control_visible(loadout.skill_action)
	await story.frames()
	await story.click(loadout.skill_action)
	story.check(PD.player.skill_slot("attack").skill.id == "summoner_pet_strength"
		and PD.player.skill_slot("tactic").skill == skill,
		"The attack enhancement and support summon can be equipped together through the actual shop controls")
	await story.close_shop()
	await story.select_level("forest_nouns")
	await story.play_selected()
	for answer: int in 3:
		await story.answer()
	story.check(story.skill_card("tactic").disabled, "The purchased support summon still needs a fourth correct answer")
	await story.answer()
	await story.use_skill("tactic")
	story.check(story.battle.pet != null and story.battle.pet.health == 8
		and story.battle.pet.data != skill.pet.actor and story.battle.pet.data.id == skill.pet.actor.id
		and skill.pet.actor.max_health == 3
		and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 6.0
		and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 6.0,
		"The purchased zone skill summons an eight-HP pet with six strength and magic without changing its shared base stats")
	await story.use_skill("attack")
	story.check(story.battle.pet != null and story.battle.pet.stat_value(Constants.CombatStat.STRENGTH) == 9.0
		and story.battle.pet.stat_value(Constants.CombatStat.MAGIC) == 6.0,
		"After summoning, the independently charged attack buffs that living pet without replacing the summon")


func _check_start_selected_level() -> void:
	PD.campaign.level_ratings["forest_nouns"] = 1
	story.refresh_player()
	await story.open_map()
	await story.select_level("forest_adjectives")
	await story.play_selected()
	story.check(story.battle.level_id == "forest_adjectives", "Play starts the selected lesson rather than the default lesson")
	story.check(story.battle_ui.prompt_label.text == story.battle.question.text
		and not story.battle_ui.prompt_label.text.is_empty(), "Battle presents its actual learning question")
	story.check(story.battle.player_health == 5 and story.battle.hit_damage() == 5, "Battle starts with the prepared player's stats")
	story.check(story.battle_ui.answers.buttons.size() == 3 and not story.battle_ui.answers.buttons[0].disabled, "Player can answer using the three visible controls")
