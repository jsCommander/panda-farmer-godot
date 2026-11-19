extends Node

# --- State ---

var player: PlayerData
var campaign: CampaignData
var selected_zone_id: String = ""
var selected_level_id: String = ""

# --- Lifecycle ---

func _ready() -> void:
	_restore_saved_state()
	SB.item_purchase_requested.connect(_on_item_purchase_requested)
	SB.item_equip_requested.connect(_on_item_equip_requested)
	SB.item_unequip_requested.connect(_on_item_unequip_requested)
	SB.skill_equip_requested.connect(_on_skill_equip_requested)
	SB.skill_purchase_requested.connect(_on_skill_purchase_requested)
	SB.execute_dev_console_command.connect(_on_execute_dev_console_command)

# --- Handlers ---

func _on_item_purchase_requested(id: String, slot_id: String) -> void:
	var item: ItemData = DR.items.get(id)
	if _loadout_locked() or item == null or campaign.owned_item_ids.has(id) or player.money < item.price:
		return
	var slot: EquipmentSlotData = player.equipment_slot(slot_id)
	if slot == null or slot.kind != item.slot or not campaign.is_content_unlocked(item):
		return
	player.money -= item.price
	campaign.owned_item_ids.append(id)
	slot.item_id = id
	AM.play_ui_sfx(Constants.Sfx.PURCHASE)
	_commit(true)


func _on_item_equip_requested(id: String, slot_id: String) -> void:
	var item: ItemData = DR.items.get(id)
	if _loadout_locked() or item == null or not campaign.owned_item_ids.has(id):
		return
	var slot: EquipmentSlotData = player.equipment_slot(slot_id)
	if slot == null or slot.kind != item.slot or slot.item_id == id:
		return
	slot.item_id = id
	AM.play_ui_sfx(Constants.Sfx.EQUIP)
	_commit(true)


func _on_item_unequip_requested(slot_id: String) -> void:
	var slot: EquipmentSlotData = player.equipment_slot(slot_id)
	if _loadout_locked() or slot == null or slot.item_id.is_empty():
		return
	slot.item_id = ""
	AM.play_ui_sfx(Constants.Sfx.EQUIP)
	_commit(true)


func _on_skill_equip_requested(slot_id: String, id: String) -> void:
	var skill: SkillData = DR.skills.get(id)
	if _loadout_locked() or skill == null or not campaign.owned_skill_ids.has(id):
		return
	if slot_id.is_empty():
		if not skill.ordinary_attack:
			return
		player.basic_attack_id = id
	else:
		var slot: SkillSlotData = player.skill_slot(slot_id)
		if slot == null or skill.slot == null or slot.kind != skill.slot.kind:
			return
		slot.skill_id = id
	AM.play_ui_sfx(Constants.Sfx.EQUIP)
	_commit()


func _on_skill_purchase_requested(id: String, slot_id: String) -> void:
	var skill: SkillData = DR.skills.get(id)
	if _loadout_locked() or skill == null or skill.slot == null or campaign.owned_skill_ids.has(id) or player.money < skill.price:
		return
	if not campaign.is_content_unlocked(skill):
		return
	var slot: SkillSlotData = player.skill_slot(slot_id)
	if slot == null or slot.kind != skill.slot.kind:
		return
	player.money -= skill.price
	campaign.owned_skill_ids.append(id)
	slot.skill_id = id
	AM.play_ui_sfx(Constants.Sfx.PURCHASE)
	_commit(true)


func _on_execute_dev_console_command(command: Constants.DevConsoleCommand) -> void:
	if not Constants.is_dev_console_enabled():
		SB.dev_console_command_executed.emit(command, ERR_UNAUTHORIZED)
		return
	var data: Dictionary = serialize()
	match command:
		Constants.DevConsoleCommand.RESET_PROGRESS:
			data = _fresh_save()
		Constants.DevConsoleCommand.GRANT_RESOURCES:
			data.player.money = maxi(data.player.money, Constants.DEV_MONEY)
			var granted: CampaignData = campaign.create_state()
			for level: CampaignLevelData in granted.all_levels():
				granted.level_ratings[level.id] = 3
			granted.refresh_unlocks(DR.items, DR.skills)
			data.campaign = granted.serialize()
		Constants.DevConsoleCommand.RESET_PURCHASES:
			var fresh: Dictionary = _fresh_save()
			data.campaign.owned_item_ids = fresh.campaign.owned_item_ids
			data.campaign.owned_skill_ids = fresh.campaign.owned_skill_ids
			data.player.equipment_slots = fresh.player.equipment_slots
			data.player.skill_slots = fresh.player.skill_slots
			data.player.basic_attack_id = fresh.player.basic_attack_id
		Constants.DevConsoleCommand.REVEAL_CODEX:
			data.campaign.encountered_enemy_ids = DR.enemies.keys()
		Constants.DevConsoleCommand.RESET_CODEX:
			data.campaign.encountered_enemy_ids = []
		_:
			SB.dev_console_command_executed.emit(command, ERR_INVALID_PARAMETER)
			return
	var replace: bool = command in [Constants.DevConsoleCommand.RESET_PROGRESS,
		Constants.DevConsoleCommand.RESET_PURCHASES, Constants.DevConsoleCommand.RESET_CODEX]
	var error: Error = SD.replace_progress(data) if replace else SD.save_data(data)
	if error == OK:
		restore(data)
		if command == Constants.DevConsoleCommand.RESET_PROGRESS:
			selected_zone_id = ""
			selected_level_id = ""
		SB.player_changed.emit()
	SB.dev_console_command_executed.emit(command, error)

# --- Public ---

func serialize() -> Dictionary:
	return {"version": ProfileUtils.SAVE_VERSION, "player": player.serialize(), "campaign": campaign.serialize()}


func restore(data: Dictionary) -> void:
	player = DR.player_template.create_state()
	campaign = DR.campaign.create_state()
	var saved: Dictionary = ProfileUtils.migrate_save(data, player, campaign, DR.skills)
	var campaign_data: Dictionary = ProfileUtils.dictionary(saved.get("campaign"))
	var player_data: Dictionary = ProfileUtils.dictionary(saved.get("player"))
	if campaign_data.get("id", campaign.id) != campaign.id:
		Log.log_warn(name, "Saved campaign id does not match the loaded campaign.")
		campaign_data = {}
		player_data = {}
	campaign.restore(campaign_data, DR.items, DR.skills, player, DR.enemies)
	player.restore(player_data, campaign, DR.items, DR.skills)


func loadout() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for slot: SkillSlotData in player.skill_slots:
		result.append(DR.skills.get(slot.skill_id))
	return result


func select_level(id: String) -> bool:
	var zone: ZoneData = DR.zone_for_level(id)
	if zone == null or not campaign.is_level_unlocked(id):
		return false
	selected_level_id = id
	selected_zone_id = zone.id
	campaign.last_level_id = id
	_commit()
	return true


func visit_level(id: String) -> void:
	var zone: ZoneData = DR.zone_for_level(id)
	if zone == null or not campaign.is_level_unlocked(id) or campaign.visited_zone_ids.has(zone.id):
		return
	campaign.visited_zone_ids.append(zone.id)
	_commit()


func selected_level() -> CampaignLevelData:
	return DR.level_by_id(selected_level_id)


func selected_zone() -> ZoneData:
	return DR.zone_by_id(selected_zone_id)


func record_encounters(session: BattleSession) -> void:
	if session.state == Constants.BattleState.RESOLVING or not campaign.is_level_unlocked(session.config.id):
		return
	var changed: bool = false
	for slot: int in session.enemy_health.size():
		if session.enemy_health[slot] <= 0:
			continue
		var id: String = session.enemy_data(slot).id
		if DR.enemies.has(id) and not campaign.encountered_enemy_ids.has(id):
			campaign.encountered_enemy_ids.append(id)
			changed = true
	if changed:
		_commit()


func complete_battle(session: BattleSession, level_id: String) -> bool:
	var level: CampaignLevelData = DR.level_by_id(level_id)
	if level == null or session.reward == null or session.reward.claimed or not session.is_finished():
		return false
	if level.id != session.config.id or not campaign.is_level_unlocked(level_id):
		return false
	claim_enemy_coins(session, level_id)
	session.reward.claimed = true
	player.money = mini(2_000_000_000, player.money + session.reward.coins)
	campaign.level_ratings[level_id] = maxi(campaign.level_ratings.get(level_id, 0), session.reward.stars)
	campaign.last_level_id = level_id
	campaign.refresh_unlocks(DR.items, DR.skills)
	_commit()
	return true


func claim_enemy_coins(session: BattleSession, level_id: String) -> int:
	# The existing battle still reports coin amounts; the persistent balance is money.
	var level: CampaignLevelData = DR.level_by_id(level_id)
	if level == null or session.config.id != level.id or session.state == Constants.BattleState.RESOLVING:
		return 0
	if not campaign.is_level_unlocked(level_id):
		return 0
	var amount: int = session.kill_coins_earned - session.kill_coins_claimed
	if amount <= 0:
		return 0
	session.kill_coins_claimed = session.kill_coins_earned
	player.money = mini(2_000_000_000, player.money + amount)
	_commit()
	return amount

# --- Private ---

func _loadout_locked() -> bool:
	var level: BaseLevel = get_tree().get_first_node_in_group("level") as BaseLevel
	return level != null and level.in_battle


func _fresh_save() -> Dictionary:
	var initial: PlayerData = DR.player_template.create_state()
	var initial_campaign: CampaignData = DR.campaign.create_state()
	initial_campaign.restore({}, DR.items, DR.skills, initial, DR.enemies)
	initial.restore({}, initial_campaign, DR.items, DR.skills)
	return {"version": ProfileUtils.SAVE_VERSION, "player": initial.serialize(), "campaign": initial_campaign.serialize()}


func _restore_saved_state() -> void:
	var data: Dictionary = SD.load_data()
	restore(data)
	if not SD.enabled:
		return
	if data.is_empty():
		if SD.replace_progress(serialize()) == OK:
			Log.log_info(name, "Created player and campaign save V%d" % ProfileUtils.SAVE_VERSION)
	elif not ProfileUtils.is_current_save(data):
		if SD.save_data(serialize()) == OK:
			Log.log_info(name, "Migrated save V%d to V%d" % [int(data.get("version", 1)), ProfileUtils.SAVE_VERSION])


func _commit(update_stats: bool = false) -> void:
	if update_stats:
		player.stats.update(player.base_stats, player.equipment_slots, DR.items)
	SD.save_data(serialize())
	SB.player_changed.emit()
