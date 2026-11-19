extends Node

# --- State ---

var profile: CampaignProfile = CampaignProfile.new()
var selected_zone_id: String = ""
var selected_level_id: String = ""

# --- Lifecycle ---

func _ready() -> void:
	_restore_profile()
	SB.cosmetic_purchase_requested.connect(_on_purchase_requested)
	SB.cosmetic_equip_requested.connect(_on_equip_requested)
	SB.cosmetic_unequip_requested.connect(_on_unequip_requested)
	SB.skill_equip_requested.connect(_on_skill_equip_requested)
	SB.skill_purchase_requested.connect(_on_skill_purchase_requested)
	SB.execute_dev_console_command.connect(_on_execute_dev_console_command)

# --- Handlers ---

func _on_purchase_requested(id: String) -> void:
	var item: CosmeticData = DR.cosmetics.get(id)
	if item == null or profile.owned_cosmetics.has(id) or profile.coins < item.price:
		return
	if not profile.is_content_unlocked(item, DR.campaign):
		return
	profile.coins -= item.price
	profile.owned_cosmetics.append(id)
	profile.equipped_cosmetics[item.slot] = id
	AM.play_ui_sfx(Constants.Sfx.PURCHASE)
	_commit()


func _on_equip_requested(id: String) -> void:
	var item: CosmeticData = DR.cosmetics.get(id)
	if item == null or not profile.owned_cosmetics.has(id):
		return
	profile.equipped_cosmetics[item.slot] = id
	AM.play_ui_sfx(Constants.Sfx.EQUIP)
	_commit()


func _on_unequip_requested(slot: int) -> void:
	if profile.equipped_cosmetics.erase(slot):
		AM.play_ui_sfx(Constants.Sfx.EQUIP)
		_commit()


func _on_skill_equip_requested(slot: int, id: String) -> void:
	if slot == -1 and DR.skills.has(id) and DR.skills[id].ordinary_attack:
		profile.ordinary_attack = id
		AM.play_ui_sfx(Constants.Sfx.EQUIP)
		_commit()
		return
	if slot < 0 or slot >= profile.skill_slots.size() or not DR.skills.has(id):
		return
	if not profile.owned_skills.has(id) or DR.skills[id].slot == null or DR.skills[id].slot.kind != slot:
		return
	profile.skill_slots[slot] = id
	AM.play_ui_sfx(Constants.Sfx.EQUIP)
	_commit()


func _on_skill_purchase_requested(id: String) -> void:
	var skill: SkillData = DR.skills.get(id)
	if skill == null or skill.slot == null or profile.owned_skills.has(id) or profile.coins < skill.price:
		return
	if not profile.is_content_unlocked(skill, DR.campaign):
		return
	profile.coins -= skill.price
	profile.owned_skills.append(id)
	profile.skill_slots[skill.slot.kind] = id
	AM.play_ui_sfx(Constants.Sfx.PURCHASE)
	_commit()

func _on_execute_dev_console_command(command: Constants.DevConsoleCommand) -> void:
	if not Constants.is_dev_console_enabled():
		SB.dev_console_command_executed.emit(command, ERR_UNAUTHORIZED)
		return
	var data: Dictionary = profile.serialize()
	match command:
		Constants.DevConsoleCommand.RESET_PROGRESS:
			var fresh: CampaignProfile = CampaignProfile.new()
			fresh.restore({}, DR.campaign, DR.skills, DR.cosmetics)
			data = fresh.serialize()
		Constants.DevConsoleCommand.GRANT_RESOURCES:
			data.coins = maxi(data.coins, Constants.DEV_COINS)
			for level: CampaignLevelData in DR.campaign.all_levels():
				data.stars[level.id] = 3
		Constants.DevConsoleCommand.RESET_PURCHASES:
			data.owned_cosmetics.clear()
			data.equipped_cosmetics.clear()
			data.owned_skills.clear()
			data.skill_slots.clear()
			for skill: SkillData in DR.campaign.default_skills:
				data.owned_skills.append(skill.id)
				data.skill_slots.append(skill.id)
		Constants.DevConsoleCommand.REVEAL_CODEX:
			for id: String in DR.enemies:
				data.encountered_enemies[id] = 1
		Constants.DevConsoleCommand.RESET_CODEX:
			data.encountered_enemies.clear()
		_:
			SB.dev_console_command_executed.emit(command, ERR_INVALID_PARAMETER)
			return
	var resets_progress: bool = command in [Constants.DevConsoleCommand.RESET_PROGRESS,
		Constants.DevConsoleCommand.RESET_PURCHASES, Constants.DevConsoleCommand.RESET_CODEX]
	var error: Error = SD.replace_progress(data) if resets_progress else SD.save_data(data)
	if error == OK:
		profile.restore(data, DR.campaign, DR.skills, DR.cosmetics)
		if command == Constants.DevConsoleCommand.RESET_PROGRESS:
			selected_zone_id = ""
			selected_level_id = ""
		SB.profile_changed.emit()
	SB.dev_console_command_executed.emit(command, error)

# --- Public ---

func loadout() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for id: String in profile.skill_slots:
		result.append(DR.skills[id])
	return result


func select_zone(id: String) -> bool:
	var zone: ZoneData = DR.zone_by_id(id)
	return select_level(zone.levels[0].id) if zone != null and not zone.levels.is_empty() else false


func select_level(id: String) -> bool:
	var zone: ZoneData = DR.zone_for_level(id)
	if zone == null or not profile.is_level_unlocked(id, DR.campaign):
		return false
	selected_level_id = id
	selected_zone_id = zone.id
	profile.last_level = id
	profile.last_zone = zone.id
	_commit()
	return true


func selected_level() -> CampaignLevelData:
	return DR.level_by_id(selected_level_id)


func selected_zone() -> ZoneData:
	return DR.zone_by_id(selected_zone_id)


func record_encounters(session: BattleSession) -> void:
	if session.state == Constants.BattleState.RESOLVING or not profile.is_level_unlocked(session.config.id, DR.campaign):
		return
	var changed: bool = false
	for slot: int in session.enemy_health.size():
		if session.enemy_health[slot] <= 0:
			continue
		var id: String = session.enemy_data(slot).id
		if not DR.enemies.has(id):
			continue
		if not profile.encountered_enemies.has(id):
			profile.encountered_enemies[id] = 1
			changed = true
	if changed:
		_commit()


func complete_battle(session: BattleSession, level_id: String) -> bool:
	var level: CampaignLevelData = DR.level_by_id(level_id)
	if level == null or session.reward == null or session.reward.claimed or not session.is_finished():
		return false
	if level.id != session.config.id:
		return false
	if not profile.is_level_unlocked(level_id, DR.campaign):
		return false
	claim_enemy_coins(session, level_id)
	session.reward.claimed = true
	profile.coins = mini(2_000_000_000, profile.coins + session.reward.coins)
	profile.stars[level_id] = maxi(profile.stars.get(level_id, 0), session.reward.stars)
	profile.last_zone = DR.zone_for_level(level_id).id
	profile.last_level = level_id
	_commit()
	return true


func claim_enemy_coins(session: BattleSession, level_id: String) -> int:
	var level: CampaignLevelData = DR.level_by_id(level_id)
	if level == null or session.config.id != level.id or session.state == Constants.BattleState.RESOLVING:
		return 0
	if not profile.is_level_unlocked(level_id, DR.campaign):
		return 0
	var amount: int = session.kill_coins_earned - session.kill_coins_claimed
	if amount <= 0:
		return 0
	session.kill_coins_claimed = session.kill_coins_earned
	profile.coins = mini(2_000_000_000, profile.coins + amount)
	_commit()
	return amount

# --- Private ---

func _restore_profile() -> void:
	var data: Dictionary = SD.load_data()
	profile.restore(data, DR.campaign, DR.skills, DR.cosmetics)
	if data.is_empty() and SD.enabled:
		# Replace both files now: a backup must never resurrect pre-reset progress.
		if SD.replace_progress(profile.serialize()) == OK:
			Log.log_info(name, "Started a fresh V%d campaign profile" % ProfileUtils.SAVE_VERSION)


func _commit() -> void:
	SD.save_data(profile.serialize())
	SB.profile_changed.emit()
