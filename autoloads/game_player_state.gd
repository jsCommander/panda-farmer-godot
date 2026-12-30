class_name GamePlayerState extends Node

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var SD: GameSaveData = Services.require(Constants.SERVICE_SAVE_DATA) as GameSaveData
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager

# --- State ---

var player: PlayerData
var effective_stats: CharacterData
var campaign: CampaignData
var selected_level_id: String = ""
var learning_language: String = Constants.DEFAULT_LEARNING_LANGUAGE
var _language_profiles: Dictionary = {}
var _initialized: bool = false
var _forge_picker: QuestionPicker
var _forge_question: QuestionPicker.Result
var _forge_id: String
var _forge_hits: int

# --- Lifecycle ---

func _ready() -> void:
	SB.first_landing_requested.connect(_on_first_landing_requested)
	SB.twig_requested.connect(_on_twig_requested)
	SB.rescue_requested.connect(_on_rescue_requested)
	SB.trainer_rescue_requested.connect(_on_trainer_rescue_requested)
	SB.ship_upgrade_requested.connect(_on_ship_upgrade_requested)
	SB.recipe_requested.connect(_on_recipe_requested)
	SB.recipes_announced.connect(_on_recipes_announced)
	SB.craft_requested.connect(_on_craft_requested)
	SB.forge_answer.connect(_on_forge_answer)
	SB.forge_cancelled.connect(_on_forge_cancelled)
	SB.item_equip_requested.connect(_on_item_equip_requested)
	SB.item_unequip_requested.connect(_on_item_unequip_requested)
	SB.skill_equip_requested.connect(_on_skill_equip_requested)
	SB.execute_dev_console_command.connect(_on_execute_dev_console_command)
	SB.learning_progress_completed.connect(_on_learning_progress_completed)
	SB.save_export_requested.connect(_on_save_export_requested)
	SB.save_import_preview_requested.connect(_on_save_import_preview_requested)
	SB.save_import_requested.connect(_on_save_import_requested)
	SB.zone_reveal_completed.connect(_on_zone_reveal_completed)
	SB.learning_language_requested.connect(_on_learning_language_requested)

# --- Handlers ---

func _on_twig_requested() -> void:
	if _loadout_locked() or not campaign.first_landing or PlayerData.TWIG.id in campaign.owned_item_ids:
		return
	campaign.owned_item_ids.append(PlayerData.TWIG.id)
	_commit()


func _on_rescue_requested(smith: bool) -> void:
	if _loadout_locked() or campaign.first_landing or campaign.rescued(smith) or not campaign.guard_defeated(smith):
		return
	if smith:
		campaign.smith_rescued = true
	else:
		campaign.merchant_rescued = true
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit()


func _on_trainer_rescue_requested() -> void:
	if _loadout_locked() or campaign.first_landing or campaign.trainer_rescued \
			or campaign.level_state(CampaignData.TRAINER_GUARD) < Constants.LevelState.COMPLETED:
		return
	campaign.trainer_rescued = true
	if CampaignData.FIRST_PET not in campaign.owned_skill_ids:
		campaign.owned_skill_ids.append(CampaignData.FIRST_PET)
	campaign.unlock_reward(DR.skill_by_id(CampaignData.FIRST_PET))
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit()


func _on_first_landing_requested() -> void:
	if not campaign.first_landing or _loadout_locked() or not ready_to_land():
		return
	campaign.first_landing = false
	_commit()


func _on_ship_upgrade_requested(level: int) -> void:
	if _loadout_locked() or campaign.first_landing or level != campaign.ship_level or level >= CampaignData.MAX_SHIP_LEVEL:
		return
	if level == 0 and not campaign.merchant_rescued:
		SB.ship_upgrade_result.emit("Освободи торговца в Живом лесу. У него есть доски.")
		return
	if level > 0:
		var materials: Dictionary[String, int] = campaign.refit_materials()
		if materials.is_empty():
			SB.ship_upgrade_result.emit("Не хватает материалов. Победи ещё несколько отрядов.")
			return
		for key: String in materials:
			campaign.stock[key] -= materials[key]
	campaign.ship_level = CampaignData.REPAIRED_SHIP_LEVEL if level == 0 else CampaignData.MAX_SHIP_LEVEL
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit()
	SB.ship_upgrade_result.emit("Корабль починен! Слева лавка, справа кузница." if level == 0 else "Комната питомцев готова!")

func _on_learning_language_requested(language_id: String) -> void:
	if language_id == learning_language:
		return
	if _loadout_locked():
		SB.learning_language_completed.emit("Сменить язык можно только на карте.")
		return
	if not DR.has_course(language_id):
		SB.learning_language_completed.emit("Этот учебный курс недоступен.")
		return
	var data: Dictionary = serialize()
	var target: Dictionary = data.language_profiles.get(language_id, {})
	if target.is_empty():
		var fresh: Dictionary = _fresh_save()
		target = {"player": fresh.player, "campaign": fresh.campaign}
	data.language_profiles[learning_language] = {"player": data.player, "campaign": data.campaign}
	data.language_profiles.erase(language_id)
	data.learning_language = language_id
	data.player = target.player
	data.campaign = target.campaign
	# Do not replace the live course until both progress slots are safely written.
	if SD.save_data(data) != OK:
		SB.learning_language_completed.emit("Не удалось сохранить прохождения. Проверьте свободное место и попробуйте ещё раз.")
		return
	restore(data)
	selected_level_id = ""
	SB.player_changed.emit()
	SB.learning_language_completed.emit("")


func _on_zone_reveal_completed(id: String) -> void:
	if not campaign.pending_zone_reveal_ids.has(id):
		return
	campaign.pending_zone_reveal_ids.erase(id)
	_commit()


func _on_learning_progress_completed(progress: Dictionary) -> void:
	player.set_learning_progress(progress)
	_commit()


func _on_recipes_announced() -> void:
	if not campaign.aboard(false) or _loadout_locked():
		return
	for id: String in available_recipes():
		if id not in campaign.announced_recipes:
			campaign.announced_recipes.append(id)
	_commit()


func _on_recipe_requested(id: String) -> void:
	if not campaign.aboard(false) or _loadout_locked() or id not in available_recipes():
		return
	var content: BaseGameData = recipe_content(id)
	var cost: int = Crafting.price(content)
	if player.money < cost:
		SB.workshop_result.emit("Не хватает монет. Победи монстров.")
		return
	player.money -= cost
	campaign.recipes.append(id)
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit()
	SB.workshop_result.emit("Рецепт куплен. Загляни в кузницу.")


func _on_item_equip_requested(id: String, slot_id: String) -> void:
	var item: ItemData = DR.item_by_id(id)
	if _loadout_locked() or item == null or not campaign.owned_item_ids.has(id):
		return
	var slot: EquipmentSlotData = player.equipment_slot(slot_id)
	if slot == null or slot.kind != item.slot or slot.item_id == id:
		return
	slot.item_id = id
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit(true)


func _on_item_unequip_requested(slot_id: String) -> void:
	var slot: EquipmentSlotData = player.equipment_slot(slot_id)
	if _loadout_locked() or slot == null or slot.item_id.is_empty():
		return
	slot.item_id = ""
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit(true)


func _on_skill_equip_requested(slot_id: String, id: String) -> void:
	if slot_id == "pet" and not campaign.trainer_rescued:
		return
	var skill: SkillData = DR.skill_by_id(id)
	if _loadout_locked() or skill == null or not campaign.owned_skill_ids.has(id):
		return
	var slot: SkillSlotData = player.skill_slot(slot_id)
	if slot == null:
		return
	for other: SkillSlotData in player.skill_slots:
		if other != slot and other.skill == skill:
			other.skill = slot.skill
			break
	slot.skill = skill
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit()


func _on_craft_requested(id: String) -> void:
	if not campaign.aboard(true) or _forge_picker != null or _loadout_locked():
		return
	var content: BaseGameData = recipe_content(id)
	if content == null or not can_forge(content):
		return
	var costs: Dictionary[String, int] = Crafting.cost(content, next_rank(content))
	for key: String in costs:
		if campaign.stock.get(key, 0) < costs[key]:
			SB.workshop_result.emit("Нужны материалы. Победи монстров.")
			return
	_forge_picker = QuestionPicker.new(campaign.learning_course.vocabulary(), player.learning_snapshot())
	_forge_question = _forge_picker.get_next_question()
	_forge_hits = 0
	_forge_id = id
	SB.forge_question.emit(_forge_question, _forge_hits, false)


func _on_forge_cancelled() -> void:
	_forge_picker = null
	_forge_question = null
	_forge_id = ""


func _on_forge_answer(slot: int) -> void:
	if _forge_picker == null or _loadout_locked() or slot < 0 or slot >= _forge_question.options.size():
		return
	var correct: bool = slot == _forge_question.correct_slot
	_forge_picker.record_answer(correct)
	player.set_learning_progress(_forge_picker.get_progress())
	_forge_hits += int(correct)
	if _forge_hits < Crafting.REQUIRED_HITS:
		_forge_question = _forge_picker.get_next_question()
		_commit()
		SB.forge_question.emit(_forge_question, _forge_hits, not correct)
		return
	var id: String = _forge_id
	var content: BaseGameData = recipe_content(id)
	_on_forge_cancelled()
	var rank: int = next_rank(content)
	var costs: Dictionary[String, int] = Crafting.cost(content, rank)
	for key: String in costs:
		campaign.stock[key] -= costs[key]
	if rank > 0:
		player.forge_ranks[id] = rank
	elif content is ItemData:
		campaign.owned_item_ids.append(id)
	else:
		campaign.owned_skill_ids.append(id)
	AM.play_ui_sfx(Constants.Sfx.CONFIRM)
	_commit(true)
	SB.workshop_result.emit("Новый ранг: " + Crafting.RANKS[rank] if rank > 0 else "Готово!")


func _on_execute_dev_console_command(command: Constants.DevConsoleCommand) -> void:
	if not Constants.is_dev_console_enabled():
		SB.dev_console_command_executed.emit(command, ERR_UNAUTHORIZED)
		return
	var data: Dictionary = serialize()
	match command:
		Constants.DevConsoleCommand.OPEN_ISLANDS:
			var chart: CampaignData = campaign.create_state()
			chart.dev_coordinates.clear()
			for zone: ZoneData in chart.zones:
				chart.dev_coordinates.append(zone.id)
			chart.dev_coordinates.append(CampaignData.LIBRARY_TEMPLATE.id)
			chart.pending_zone_reveal_ids.clear()
			chart.ensure_library(player.question_progress, DR.data.items, DR.data.skills)
			data.campaign = chart.serialize()
			var saved: Error = SD.save_data(data)
			if saved == OK:
				chart.unlocks = player.unlocks
				campaign = chart
				SB.player_changed.emit()
			SB.dev_console_command_executed.emit(command, saved)
			return
		Constants.DevConsoleCommand.RESET_PROGRESS:
			data = _fresh_save()
		Constants.DevConsoleCommand.GRANT_RESOURCES:
			data.player.money = maxi(data.player.money, Constants.DEV_MONEY)
			data.player.unlocks.ship_level = CampaignData.MAX_SHIP_LEVEL
			data.player.unlocks.characters = PlayerData.Unlocks.CREW.duplicate()
			data.player.unlocks.recipes = Crafting.all_recipes()
			if CampaignData.FIRST_PET not in data.campaign.owned_skill_ids:
				data.campaign.owned_skill_ids.append(CampaignData.FIRST_PET)
			if CampaignData.FIRST_PET not in data.campaign.unlocked_skill_ids:
				data.campaign.unlocked_skill_ids.append(CampaignData.FIRST_PET)
			data.campaign.stock["wood"] = maxi(data.campaign.stock.get("wood", 0), 100)
			for region: int in Crafting.REGIONS.size():
				for key: String in Crafting.materials(region):
					data.campaign.stock[key] = maxi(data.campaign.stock.get(key, 0), 100)
		Constants.DevConsoleCommand.RESET_PURCHASES:
			var fresh: Dictionary = _fresh_save()
			data.campaign.owned_item_ids = fresh.campaign.owned_item_ids
			data.campaign.owned_skill_ids = fresh.campaign.owned_skill_ids
			if campaign.trainer_rescued:
				data.campaign.owned_skill_ids.append(CampaignData.FIRST_PET)
			data.player.equipment_slots = fresh.player.equipment_slots
			data.player.forge_ranks = {}
			data.player.skill_slots = fresh.player.skill_slots
		Constants.DevConsoleCommand.REVEAL_CODEX:
			data.campaign.encountered_enemy_ids = DR.enemy_ids()
		Constants.DevConsoleCommand.RESET_CODEX:
			data.campaign.encountered_enemy_ids = []
		Constants.DevConsoleCommand.RESET_ISLAND, Constants.DevConsoleCommand.RESET_ISLANDS:
			var edited: CampaignData = campaign.create_state()
			var current: ZoneData = edited.zone_for_level(edited.last_level_id)
			var islands: Array[ZoneData] = edited.zones.duplicate()
			if edited.library_zone != null:
				islands.append(edited.library_zone)
			for zone: ZoneData in islands:
				if campaign.is_zone_available(zone) and zone.id not in edited.dev_coordinates:
					edited.dev_coordinates.append(zone.id)
				if command == Constants.DevConsoleCommand.RESET_ISLAND and zone != current:
					continue
				edited.visited_zone_ids.erase(zone.id)
				for level: CampaignLevelData in zone.levels:
					edited.level_ratings.erase(level.id)
			edited.last_level_id = current.levels[0].id
			data.campaign = edited.serialize()
		_:
			SB.dev_console_command_executed.emit(command, ERR_INVALID_PARAMETER)
			return
	var replace: bool = command in [Constants.DevConsoleCommand.RESET_PROGRESS,
		Constants.DevConsoleCommand.RESET_PURCHASES, Constants.DevConsoleCommand.RESET_CODEX,
		Constants.DevConsoleCommand.RESET_ISLAND, Constants.DevConsoleCommand.RESET_ISLANDS]
	var error: Error = SD.replace_progress(data) if replace else SD.save_data(data)
	if error == OK:
		restore(data)
		if command in [Constants.DevConsoleCommand.RESET_PROGRESS, Constants.DevConsoleCommand.RESET_ISLAND, Constants.DevConsoleCommand.RESET_ISLANDS]:
			selected_level_id = ""
		SB.player_changed.emit()
	SB.dev_console_command_executed.emit(command, error)


func _on_save_export_requested(path: String) -> void:
	if SD.is_write_blocked():
		SB.save_export_completed.emit("Сохранение не загрузилось. Выберите резервную копию или загрузите сохранение из файла.")
		return
	var error: Error = SD.export_data(path, serialize())
	var message: String = ""
	if error == ERR_INVALID_PARAMETER:
		message = "Выберите другой файл: основное сохранение игры нельзя перезаписывать."
	elif error != OK:
		message = "Проверьте доступ к выбранной папке и свободное место, затем попробуйте ещё раз."
	SB.save_export_completed.emit(message)


func _on_save_import_preview_requested(path: String) -> void:
	var result: Dictionary = SD.read_import(path)
	if result.error.is_empty():
		result = _prepare_import(result.data)
	SB.save_import_previewed.emit(result)


func _on_save_import_requested(data: Dictionary) -> void:
	var result: Dictionary = _prepare_import(data)
	if not result.error.is_empty():
		SB.save_import_completed.emit(result.error)
		return
	# Persist first: a failed write must leave the live profile untouched.
	var error: Error = SD.import_progress(result.data)
	if error != OK:
		SB.save_import_completed.emit("Не удалось применить сохранение. Проверьте свободное место и попробуйте ещё раз.")
		return
	restore(result.data)
	selected_level_id = ""
	SB.player_changed.emit()
	SB.save_import_completed.emit("")

# --- Public ---

func ready_to_land() -> bool:
	for id: String in Crafting.STARTERS:
		if not player.is_skill_equipped(id):
			return false
	return player.is_item_equipped(PlayerData.TWIG.id)

func available_recipes() -> Array[String]:
	var result: Array[String] = []
	for id: String in player.unlocks.recipes:
		var content: BaseGameData = recipe_content(id)
		if content is SkillData and content.has_pet() and not campaign.trainer_rescued:
			continue
		if id not in campaign.recipes and not Crafting.owned(content, campaign):
			result.append(id)
	return result


func recipe_content(id: String) -> BaseGameData:
	return DR.data.items.get(id, DR.data.skills.get(id))

func initialize() -> void:
	if _initialized:
		return
	assert(DR.data.player != null and DR.data.campaign != null, "Load the game data before restoring the player profile.")
	_restore_saved_state()
	_initialized = true


func request_next_zone_reveal() -> void:
	if campaign.pending_zone_reveal_ids.is_empty():
		return
	SB.zone_reveal_requested.emit(DR.zone_by_id(campaign.pending_zone_reveal_ids.front()))


func serialize() -> Dictionary:
	return {"version": SaveMigration.SAVE_VERSION, "learning_language": learning_language,
		"player": player.serialize(), "campaign": campaign.serialize(), "language_profiles": _language_profiles.duplicate(true)}


func next_rank(content: BaseGameData) -> int:
	return player.forge_ranks.get(content.id, 0) + 1 if Crafting.owned(content, campaign) else 0


func can_forge(content: BaseGameData) -> bool:
	if content is SkillData and content.has_pet() and not campaign.trainer_rescued:
		return false
	if Crafting.owned(content, campaign):
		return Crafting.upgradable(content) and next_rank(content) <= Crafting.MAX_RANK
	return content.id in campaign.recipes


func restore(data: Dictionary) -> void:
	_on_forge_cancelled()
	_restore_profile(data)


func select_level(id: String) -> bool:
	var zone: ZoneData = campaign.zone_for_level(id)
	if zone == null or not campaign.can_start_battle(id):
		return false
	selected_level_id = id
	campaign.last_level_id = id
	_enter_zone(zone)
	_commit()
	return true


func visit_level(id: String) -> void:
	var zone: ZoneData = campaign.zone_for_level(id)
	if zone == null or not campaign.is_level_unlocked(id):
		return
	var moved: bool = campaign.last_level_id != id
	campaign.last_level_id = id
	if _enter_zone(zone) or moved:
		_commit()


func selected_level() -> CampaignLevelData:
	return battle_level(selected_level_id)


func battle_level(id: String) -> CampaignLevelData:
	var authored: CampaignLevelData = DR.level_by_id(id)
	return authored if authored != null else campaign.level_by_id(id)


func ensure_library() -> void:
	if campaign.ensure_library(player.question_progress, DR.data.items, DR.data.skills):
		_commit()


func record_encounters(battle: BattleLevel, level_id: String) -> void:
	if not _matches_level(battle, level_id) or battle.state == Constants.BattleState.RESOLVING:
		return
	var changed: bool = false
	for slot: int in battle.enemy_health.size():
		if battle.enemy_health[slot] <= 0:
			continue
		var id: String = battle.enemy_data(slot).id
		if DR.has_enemy(id) and not campaign.encountered_enemy_ids.has(id):
			campaign.encountered_enemy_ids.append(id)
			changed = true
	if changed:
		_commit()


func complete_battle(battle: BattleLevel, level_id: String, skill_uses: Dictionary[String, int] = {}) -> bool:
	var level: CampaignLevelData = battle_level(level_id)
	if level == null or battle.reward == null or battle.reward.claimed or not battle.is_finished():
		return false
	if not _matches_level(battle, level_id):
		return false
	claim_enemy_money(battle, level_id)
	battle.reward.claimed = true
	var zone: ZoneData = campaign.zone_for_level(level_id)
	var keys: Array[String] = Crafting.materials(Crafting.region(zone.id))
	campaign.stock[keys[0]] = mini(Constants.MAX_PROGRESSION_COUNTER, campaign.stock.get(keys[0], 0) + battle.ore_found)
	if battle.state == Constants.BattleState.VICTORY:
		campaign.stock["wood"] = mini(Constants.MAX_PROGRESSION_COUNTER, campaign.stock.get("wood", 0) + 1)
		campaign.stock[keys[1]] = mini(Constants.MAX_PROGRESSION_COUNTER, campaign.stock.get(keys[1], 0) + 1)
		_apply_equipment_experience()
		_apply_skill_experience(skill_uses)
	campaign.record_level_result(level_id, battle.reward.rating)
	if battle.state == Constants.BattleState.VICTORY and level_id == CampaignData.LIBRARY_KEEPER_ID:
		campaign.finish_library_cycle(player.question_progress, DR.data.items, DR.data.skills)
	elif level_id == CampaignData.LIBRARY_ENTRY_ID:
		if campaign.ensure_library(player.question_progress, DR.data.items, DR.data.skills):
			campaign.pending_zone_reveal_ids.append(campaign.library_zone.id)
	_commit(true)
	return true


func claim_enemy_money(battle: BattleLevel, level_id: String) -> int:
	var level: CampaignLevelData = battle_level(level_id)
	if level == null or not _matches_level(battle, level_id) or battle.state == Constants.BattleState.RESOLVING:
		return 0
	var amount: int = battle.enemy_money_earned - battle.enemy_money_claimed
	if amount <= 0:
		return 0
	battle.enemy_money_claimed = battle.enemy_money_earned
	player.money = CampaignBalance.money_after_reward(player.money, amount)
	_commit()
	return amount

# --- Private ---

func _apply_skill_experience(skill_uses: Dictionary[String, int]) -> void:
	for id: String in skill_uses:
		if campaign.owned_skill_ids.has(id) or player.weapon_attack(DR.data.items).id == id:
			var total: int = player.skill_experience.get(id, 0) + skill_uses[id]
			player.skill_experience[id] = mini(total, Constants.MAX_PROGRESSION_COUNTER)


func _apply_equipment_experience() -> void:
	for slot: EquipmentSlotData in player.equipment_slots:
		var item: ItemData = DR.item_by_id(slot.item_id)
		if item != null and item.earns_experience:
			player.equipment_experience[item.id] = mini(Constants.MAX_PROGRESSION_COUNTER,
				player.equipment_experience.get(item.id, 0) + 1)


func _enter_zone(zone: ZoneData) -> bool:
	var previous_count: int = player.unlocks.recipes.size()
	player.unlocks.add_recipes(Crafting.recipes_for(zone.id))
	if zone.id in campaign.visited_zone_ids:
		return player.unlocks.recipes.size() != previous_count
	campaign.visited_zone_ids.append(zone.id)
	return true


func _matches_level(battle: BattleLevel, level_id: String) -> bool:
	var level: CampaignLevelData = battle_level(level_id)
	return battle != null and level != null and campaign.is_level_unlocked(level_id) \
		and battle.question_pool == campaign.learning_questions(level) \
		and battle.uses_level(level) \
		and battle.player_stats == effective_stats \
		and battle.uses_loadout(player.skill_slots)


func _loadout_locked() -> bool:
	var level: BaseLevel = get_tree().get_first_node_in_group("level") as BaseLevel
	return level != null and level.in_battle


func _prepare_import(data: Dictionary) -> Dictionary:
	return SaveUtils.prepare_import(data, DR.data.player, DR.data.campaign, DR.data.items,
		DR.data.skills, DR.enemy_ids(), DR.data.courses)


func _fresh_save() -> Dictionary:
	var initial: PlayerData = DR.data.player.create_state()
	var initial_campaign: CampaignData = DR.data.campaign.create_state()
	initial_campaign.learning_course = DR.course_by_id(learning_language)
	var items: Dictionary[String, ItemData] = DR.data.items
	var skills: Dictionary[String, SkillData] = DR.data.skills
	initial_campaign.restore({}, items, skills, initial, DR.enemy_ids())
	initial.restore({}, initial_campaign, items, skills)
	return {"version": SaveMigration.SAVE_VERSION, "learning_language": learning_language,
		"player": initial.serialize(), "campaign": initial_campaign.serialize(), "language_profiles": _language_profiles.duplicate(true)}


func _restore_profile(data: Dictionary) -> bool:
	player = DR.data.player.create_state()
	campaign = DR.data.campaign.create_state()
	var items: Dictionary[String, ItemData] = DR.data.items
	var skills: Dictionary[String, SkillData] = DR.data.skills
	var enemy_ids: Array[String] = DR.enemy_ids()
	var saved: Dictionary = SaveMigration.migrate_save(data, player, campaign, skills, items, enemy_ids)
	var language_id: Variant = saved.get("learning_language", Constants.DEFAULT_LEARNING_LANGUAGE)
	learning_language = language_id if language_id is String and DR.has_course(language_id) else Constants.DEFAULT_LEARNING_LANGUAGE
	campaign.learning_course = DR.course_by_id(learning_language)
	_language_profiles.clear()
	var profiles: Dictionary = SaveUtils.dictionary(saved.get("language_profiles"))
	for id: String in profiles:
		if id != learning_language and DR.has_course(id):
			_language_profiles[id] = profiles[id].duplicate(true)
	var campaign_data: Dictionary = SaveUtils.dictionary(saved.get("campaign"))
	var player_data: Dictionary = SaveUtils.dictionary(saved.get("player"))
	if campaign_data.get("id", campaign.id) != campaign.id:
		Log.log_warn(name, "Saved campaign id does not match the loaded campaign.")
		campaign_data = {}
		player_data = {}
	campaign.restore(campaign_data, items, skills, player, enemy_ids,
		SaveUtils.dictionary(player_data.get("time_library")))
	player.restore(player_data, campaign, items, skills)
	effective_stats = CampaignBalance.effective_stats(player, player.equipped_resources(items))
	return saved != data or player_data.has("time_library") \
		or campaign_data.get("time_library") != campaign.serialize().get("time_library")


func _restore_saved_state() -> void:
	var template: CampaignData = DR.data.campaign
	var data: Dictionary = SD.load_data(template.id)
	var reconciled: bool = _restore_profile(data)
	if not SD.enabled or SD.is_write_blocked():
		return
	if data.is_empty():
		if SD.save_data(serialize()) == OK:
			Log.log_info(name, "Created player and campaign save V%d" % SaveMigration.SAVE_VERSION)
	elif reconciled:
		if SD.save_data(serialize()) == OK:
			Log.log_info(name, "Reconciled save V%d with current V%d content" % [int(data.get("version", 1)), SaveMigration.SAVE_VERSION])


func _commit(update_stats: bool = false) -> void:
	if update_stats:
		effective_stats = CampaignBalance.effective_stats(player, player.equipped_resources(DR.data.items))
	SD.save_data(serialize())
	SB.player_changed.emit()
