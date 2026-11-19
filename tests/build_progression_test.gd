extends Node

# --- Constants ---

const SHOP: PackedScene = preload("res://components/ui/dialog_shop/dialog_shop.tscn")
const FOREST_ITEMS: Array[String] = ["rootbreaker", "thicket_staff", "spore_wand", "grove_call", "bark_guard", "druid_wreath", "shepherd_hood"]
const PET_VIEW: PackedScene = preload("res://components/fighter/battle_pet.tscn")
const PETS: Array[PetData] = [preload("res://game_data/pet/forest/grove.tres"),
	preload("res://game_data/pet/robots/pet.tres"), preload("res://game_data/pet/ocean/pet.tres"),
	preload("res://game_data/pet/space/pet.tres"), preload("res://game_data/pet/necropolis/pet.tres")]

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
	_test_unlocks()
	_test_stars_and_waves()
	await _test_pet_views()
	await _test_shop()
	await _test_pet_battle()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Build progression: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_unlocks() -> void:
	PD.restore({})
	PD.player.money = 10000
	for level: CampaignLevelData in DR.campaign.all_levels():
		PD.campaign.level_ratings[level.id] = 3 if level.id != "meadow" else 0
	StateFixture.refresh_live()
	var before: Dictionary = PD.serialize()
	SB.item_purchase_requested.emit("rootbreaker", "hand")
	SB.skill_purchase_requested.emit("heavy_root", "attack")
	_check(PD.serialize() == before, "Perfect ratings on other levels cannot replace this level's result")
	PD.campaign.level_ratings["meadow"] = 2
	StateFixture.refresh_live()
	SB.item_purchase_requested.emit("rootbreaker", "hand")
	_check(PD.campaign.owned_item_ids.has("rootbreaker") and PD.player.money == 9940,
		"Two stars unlock the item, but buying still spends its coin price")
	before = PD.serialize()
	SB.skill_purchase_requested.emit("heavy_root", "attack")
	_check(PD.serialize() == before, "Two stars do not unlock the three-star skill")
	PD.campaign.level_ratings["meadow"] = 3
	StateFixture.refresh_live()
	SB.skill_purchase_requested.emit("heavy_root", "attack")
	_check(PD.campaign.owned_skill_ids.has("heavy_root") and PD.player.money == 9870
		and PD.player.skill_slots[0].skill_id == "heavy_root", "Three stars unlock the skill for an explicit coin purchase and assignment")
	_check(PD.campaign.level_ratings["meadow"] == 3, "Purchases never spend stars")
	PD.restore({})
	for level: CampaignLevelData in DR.campaign.zones[0].levels:
		PD.campaign.level_ratings[level.id] = 1
	_check(PD.campaign.completed_levels(DR.campaign.zones[0]) == 7 and PD.campaign.is_zone_unlocked(1),
		"Seven one-star wins, including the boss, open zone two without a cumulative gate")
	PD.campaign.level_ratings["forest_boss"] = 0
	_check(not PD.campaign.is_zone_unlocked(1), "The previous boss remains a required one-star completion")
	_check(DR.ordinary_attacks().size() == 4, "Four ordinary attacks are available independently of charged slots")
	for skill: SkillData in DR.ordinary_attacks():
		SB.skill_equip_requested.emit("", skill.id)
		_check(PD.player.basic_attack_id == skill.id and PD.player.skill_slots.size() == 3,
			"A free ordinary attack occupies no fourth charged slot: " + skill.id)
	for level: CampaignLevelData in DR.campaign.zones[0].levels:
		_check(level.all_unlocks().size() == (3 if level.id == "forest_gaps" else 2), "Every forest level directly references its exact unlocks: " + level.id)


func _config() -> BattleData:
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	config.player = config.player.duplicate()
	config.player.max_health = 100
	config.hit_damage = 1
	config.waves = null
	config.replenish_enemies = false
	config.enemies = []
	for source: CombatantData in DR.campaign.zones[0].levels[0].encounter.enemies:
		var enemy: CombatantData = source.duplicate()
		enemy.max_health = 100
		enemy.attack = 1
		enemy.defense = 0
		enemy.skills = [DR.skills["basic_attack"]]
		config.enemies.append(enemy)
	config.defeat_target = config.enemies.size()
	return config


func _test_stars_and_waves() -> void:
	for correct_count: int in [6, 7, 8, 9, 10]:
		var session: BattleSession = BattleSession.new()
		session.start(_config(), 1, 42)
		for index: int in 10:
			var correct: int = session.options.find(session.entry)
			session.answer(correct if index < correct_count else (correct + 1) % session.options.size())
			session.finish_turn()
		session.state = Constants.BattleState.VICTORY
		var reward: BattleReward = BattleBalance.reward(session)
		_check(reward.stars == (1 if correct_count < 7 else (2 if correct_count < 9 else 3)),
			"Only answer accuracy determines stars: 70% for two and 90% for three, without any time requirement")
	var config: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	var session: BattleSession = BattleSession.new()
	session.start(config, 1, 42)
	var damage: int = session.hit_damage()
	for index: int in config.waves.sizes.size():
		session.enemy_health.fill(0)
		session.state = Constants.BattleState.RESOLVING
		session.finish_turn()
		_check(session.state != Constants.BattleState.CHOOSING_CHALLENGE and session.hit_damage() == damage
			and session.question_deck == config.deck and not session.choose_challenge(true),
			"Every wave advances without a choice, hidden stat bonus or deck switch: " + str(index))
	_check(session.state == Constants.BattleState.VICTORY, "The ninth uninterrupted wave ends the battle")


func _test_pet_views() -> void:
	var pet: BattlePet = PET_VIEW.instantiate()
	get_tree().root.add_child(pet)
	_check(pet.find_children("*", "Label", true, false) == [pet.health_display.value_label]
		and pet.get_node_or_null("%PetName") == null,
		"Pets show only the shared health value, never a name or growth-counter caption")
	_check(pet.shadow.scene_file_path == "res://components/effects/ground_shadow.tscn"
		and pet.shadow.get_parent() == pet.artwork.get_parent()
		and pet.shadow.get_index() < pet.artwork.get_index(),
		"Pet art shares its moving visual root with the common fighter ground shadow, drawn underneath")
	for content: PetData in PETS:
		var state: BattlePetState = BattlePetState.new()
		var previous_width: float = 0.0
		for form: int in 3:
			state.summon(content, 1)
			pet.display(state)
			var image: Image = pet.artwork.texture.get_image()
			var feet: Vector2 = pet.artwork.to_global(Vector2(image.get_width() * 0.5, image.get_used_rect().end.y))
			_check(pet.is_visible_in_tree() and pet.shadow.is_visible_in_tree() and pet.artwork.texture == content.forms[form].texture,
				"Every pet form has its actual artwork and a visible shadow: %s/%d" % [content.id, form + 1])
			_check(pet.shadow.global_position.distance_to(feet) <= 1.0,
				"The shadow sits on the artwork's actual ground line: %s/%d" % [content.id, form + 1])
			_check(pet.shadow.scale.x > previous_width and pet.shadow.color.a > 0.0 and pet.shadow.color.a < 1.0,
				"The translucent ground shadow grows with the form: %s/%d" % [content.id, form + 1])
			_check(state.actor.health == form + 3 and pet.health_display.value_label.text == str(form + 3),
				"Every zonal pet displays the actual 3/4/5 HP of its form: %s/%d" % [content.id, form + 1])
			previous_width = pet.shadow.scale.x
		var power: int = state.actor.attack_power()
		state.actor.health = 1
		state.summon(content, 1)
		pet.display(state)
		_check(state.actor.health == 5 and state.actor.attack_power() == power
			and pet.find_children("*", "Label", true, false) == [pet.health_display.value_label],
			"Repeated summons heal without extra stats, names or growth captions: " + content.id)
	var separation: Vector2 = pet.shadow.global_position - pet.artwork.global_position
	pet.strike(0.2)
	# Step the real tween deterministically: a slow first headless frame may skip the whole lunge.
	pet._motion.pause()
	pet._motion.custom_step(0.06)
	_check(pet.visual.position.x > 0.0
		and (pet.shadow.global_position - pet.artwork.global_position).is_equal_approx(separation),
		"The shadow follows the pet during an actual attack lunge")
	pet.reset()
	_check(not pet.is_visible_in_tree() and pet.visual.position == Vector2.ZERO and not pet.ailment_effect.visible,
		"Reset cancels the lunge and hides the complete pet presentation")
	pet.display(null)
	_check(not pet.shadow.is_visible_in_tree(), "No shadow remains without a summoned pet")
	pet.queue_free()
	await _layout()


func _test_shop() -> void:
	PD.restore({})
	var map: BaseLevel = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	map.open_modal(SHOP)
	await _layout()
	var shop: BaseDialog = map.dialog_manager.current_dialog
	shop.select_item("grove_call")
	await _layout()
	_check(shop.item_name.text == DR.items["grove_call"].display_name and shop.item_icon.material == CatalogTile.CONCEALED,
		"A locked item keeps its actual name above a black silhouette")
	_check(shop.item_description.text.contains("Лесные запасы") and shop.item_description.text.contains("2★"),
		"A locked item puts its exact source/result in the description")
	_check(shop.item_action.disabled and not shop.item_action.visible and shop.item_summoning.parameter_value.text == "?",
		"Closed summoning stats are questions; there is no redundant unavailable action")
	await _capture("shop-locked-summoner-item")
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels:
		PD.campaign.level_ratings[lesson.id] = 3
	StateFixture.refresh_live()
	for id: String in FOREST_ITEMS:
		shop.select_item(id)
		await _layout()
		_check(shop.panda_preview.rig.head_item.material == null and shop.panda_preview.rig.hand_item.material == null,
			"Unowned preview uses the actual art without concealment: " + id)
		await _capture("equipment-fit-" + id)
	for lesson: CampaignLevelData in DR.campaign.all_levels():
		PD.campaign.level_ratings[lesson.id] = 0
	PD.campaign.unlocked_item_ids.clear()
	PD.campaign.unlocked_skill_ids.clear()
	StateFixture.refresh_live()
	shop.select_tab(1)
	var loadout: SkillLoadout = shop.get_node("%LoadoutPanel")
	_check(loadout._selected_slot == -1 and loadout.ordinary_button.get_index() == 0
		and loadout.slots[0].slot_name.text == "Навык", "The first selection is Ordinary attack, followed by Skill")
	loadout.select_slot(-1)
	await _layout()
	_check(loadout._buttons.size() == 4, "Ordinary-attack selector shows exactly the four free options")
	loadout.select_skill("weakening_strike")
	loadout.skill_action.pressed.emit()
	_check(PD.player.basic_attack_id == "weakening_strike", "The selector assigns the ordinary attack through the player state system")
	await _capture("shop-ordinary-attacks")
	loadout.select_slot(0)
	loadout.select_skill("summon_grove")
	await _layout()
	_check(loadout.skill_behavior.text.contains("3★") and loadout.skill_action.disabled and loadout.skill_icon.material == CatalogTile.CONCEALED,
		"A closed summon has a silhouette and its exact three-star source in the description")
	await _capture("shop-summon-skill")
	map.dialog_manager.close_dialog()
	map.queue_free()
	await _layout()


func _test_pet_battle() -> void:
	PD.restore({})
	PD.player.money = 10000
	for level: CampaignLevelData in DR.campaign.all_levels():
		PD.campaign.level_ratings[level.id] = 3
	StateFixture.refresh_live()
	SB.item_purchase_requested.emit("grove_call", "hand")
	SB.item_purchase_requested.emit("shepherd_hood", "head")
	SB.skill_purchase_requested.emit("summon_grove", "attack")
	SB.skill_purchase_requested.emit("wild_growth", "ultimate")
	SB.skill_equip_requested.emit("", "weakening_strike")
	var level: BattleLevel = load(Constants.BATTLE_SCENE).instantiate()
	level.use_campaign_selection = false
	level.record_rewards = false
	level.battle = _config()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _layout()
	var session: BattleSession = level.session
	var pet: BattlePet = level.get_node("%Pet")
	_check(session != null, "The graphical pet fixture starts a valid battle")
	if session == null:
		level.queue_free()
		await _layout()
		return
	session.charges[2] = 5
	_check(not session.can_use_skill(2), "The visible ready ultimate cannot be wasted without a pet")
	for form: int in 3:
		for answer: int in 4:
			SB.answer_selected.emit(session.options.find(session.entry))
			_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "A real answer finishes presentation")
		if form > 0:
			var panda_health: int = session.player_health
			var health_before: int = session.pet.actor.health
			SB.answer_selected.emit((session.options.find(session.entry) + 1) % session.options.size())
			_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "Enemy attack on the pet finishes presentation")
			_check(session.player_health == panda_health and session.pet.actor.health == health_before - 1
				and pet.health_display.value_label.text == str(health_before - 1), "Enemy damage changes the pet's displayed HP, not the panda's")
			await _capture("forest-pet-wounded-form-" + str(form))
		SB.skill_use_requested.emit(0)
		_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "A real summon finishes presentation")
		_check(session.pet != null and session.pet.form == form, "One pet reaches the requested visible form: " + str(form + 1))
		_check(pet.shadow.is_visible_in_tree() and pet.find_children("*", "Label", true, false) == [pet.health_display.value_label]
			and session.pet.actor.health == form + 3 and pet.health_display.value_label.text == str(form + 3),
			"The actual battle shows a ground shadow and fully restored HP without name captions in form " + str(form + 1))
		await _capture("forest-pet-form-" + str(form + 1))
		for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
			get_window().size = resolution
			await _layout()
			var health_rect: Rect2 = pet.health_display.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, pet.health_display.size)
			var clear_of_cards: bool = true
			# The hand's transparent container extends beyond its cards; inspect the real artwork bounds.
			for battle_card: BattleSkillCard in level.ui.skill_hand.cards:
				var card_rect: Rect2 = battle_card.artwork.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, battle_card.artwork.size)
				clear_of_cards = clear_of_cards and not health_rect.intersects(card_rect)
			_check(get_viewport().get_visible_rect().encloses(health_rect) and clear_of_cards
				and health_rect.position.y > level.ui.answers.get_global_rect().end.y,
				"Pet HP stays inside the viewport and away from answers/cards: %d/%s" % [form + 1, resolution])
			await _capture("pet-hp-form-%d-%dx%d" % [form + 1, resolution.x, resolution.y])
		get_window().size = Vector2i(1280, 720)
		await _layout()
		if form == 0:
			SB.skill_use_requested.emit(2)
			_check(await _wait_for(func() -> bool: return pet.ailment_effect._boosted),
				"The pet's ultimate briefly shows an empowerment application")
			_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "First-form pet can receive the real ultimate")
			_check(session.pet.form == 0 and session.pet.actor.stat_modifier(Constants.CombatStat.STRENGTH) > 0,
				"Ultimate strongly buffs the existing first form without evolving it")
			_check(await _wait_for(func() -> bool: return not pet.ailment_effect.visible)
				and not pet.ailment_effect.is_processing() and not pet.status_effects._timed_badges.is_empty(),
				"The pet keeps its buff badge, not a persistent aura")
			SB.battle_changed.emit(session)
			_check(not pet.ailment_effect.visible, "Refreshing the pet never replays an unchanged empowerment")
			await _capture("forest-pet-first-form-ultimate")
	for answer: int in 4:
		SB.answer_selected.emit(session.options.find(session.entry))
		_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "Correct answers recharge the final-form healing card")
	_check(not session.can_use_skill(0) and session.is_skill_ready(0), "Full HP on the final form preserves a stored summon/heal charge")
	var power: int = session.pet.actor.attack_power()
	SB.answer_selected.emit((session.options.find(session.entry) + 1) % session.options.size())
	_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "The final form receives a real enemy hit")
	await _capture("forest-pet-final-wounded")
	SB.skill_use_requested.emit(0)
	_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "The final-form healing skill finishes presentation")
	_check(session.pet.form == 2 and session.pet.actor.health == 5 and session.pet.actor.attack_power() == power
		and pet.health_display.value_label.text == "5", "A real final-form skill click only restores HP, without growing any stats")
	await _capture("forest-pet-final-healed")
	var card: BattleSkillCard = level.ui.skill_hand.cards[0]
	var fighters: Array[BattleFighter] = []
	for index: int in 6:
		fighters.append(level.get_node("Arena/Enemy%d" % (index + 1)))
	session.skills[0] = DR.skills["heavy_root"]
	SB.battle_changed.emit(session)
	card.grab_focus()
	await _layout()
	var targets: Array[int] = session.skill_targets(0)
	var highlighted: Array[int] = []
	for index: int in fighters.size():
		if fighters[index].health_display.modulate != Color.WHITE:
			highlighted.append(index)
	_check(highlighted == targets and targets.size() == 1, "Focusing the real heavy-hit card highlights exactly its actual highest-health target")
	await _capture("forest-heavy-target-highlight")
	card.release_focus()
	session.skills[0] = DR.skills["root_wave"]
	SB.battle_changed.emit(session)
	card.grab_focus()
	await _layout()
	highlighted.clear()
	for index: int in fighters.size():
		if fighters[index].health_display.modulate != Color.WHITE:
			highlighted.append(index)
	_check(highlighted == session.skill_targets(0) and highlighted.size() == session.alive_count(),
		"Focusing the real area card highlights every living enemy and no dead slot")
	await _capture("forest-area-target-highlight")
	card.release_focus()
	await _layout()
	_check(fighters.all(func(enemy: BattleFighter) -> bool: return enemy.health_display.modulate == Color.WHITE),
		"Leaving the card clears every preview highlight")
	session.skills[0] = DR.skills["summon_grove"]
	var panda_health: int = session.player_health
	for remaining: int in [4, 3, 2, 1, 0]:
		SB.answer_selected.emit((session.options.find(session.entry) + 1) % session.options.size())
		_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "A real enemy strike resolves against the pet")
		_check(session.player_health == panda_health and ((session.pet == null and remaining == 0)
			or (session.pet != null and session.pet.actor.health == remaining)), "Pet damage and death never spill onto the panda")
	_check(not pet.is_visible_in_tree() and not pet.health_display.is_visible_in_tree(), "A dead pet and its HP display disappear together")
	await _capture("forest-pet-defeated")
	SB.answer_selected.emit((session.options.find(session.entry) + 1) % session.options.size())
	_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "The next strike returns to the panda")
	_check(session.player_health == panda_health - 1, "Without the pet, the next real enemy hit damages the panda normally")
	await _capture("forest-panda-after-pet-death")
	for answer: int in 4:
		SB.answer_selected.emit(session.options.find(session.entry))
		_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "Correct answers earn the next summon normally")
	SB.skill_use_requested.emit(0)
	_check(await _wait_for(func() -> bool: return session.state == Constants.BattleState.AWAITING_ANSWER), "A fresh summon finishes presentation after death")
	_check(session.pet != null and session.pet.form == 0 and session.pet.actor.health == 3
		and pet.health_display.value_label.text == "3", "The next real summon starts again from the first form with 3 HP")
	await _capture("forest-pet-resummoned")
	level.queue_free()
	await _layout()


func _layout() -> void:
	for frame: int in 4:
		await get_tree().process_frame


func _wait_for(predicate: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + 5000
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
