extends Node

# --- State ---

var _checks: int = 0
var _failures: int = 0


# --- Lifecycle ---

func _ready() -> void:
	if SD.enabled:
		push_error("Use -- --test-profile.")
		get_tree().quit(1)
		return
	_run.call_deferred()


# --- Private ---

func _run() -> void:
	_check(DR.cosmetics.size() == 51, "Sixteen legacy and thirty-five zonal equipment items")
	for item: CosmeticData in DR.cosmetics.values():
		_check(item.validate().is_empty() and item.health_bonus + item.attack_bonus + item.defense_bonus
			+ item.magic_bonus + item.summoning_bonus > 0, "Every item grants valid, useful combat stats: " + item.id)
		_check(item.texture.resource_path.begins_with("res://assets/images/items/"), "Only existing drawn item artwork is used: " + item.id)
	var base: BattleData = DR.campaign.zones[0].levels[0].create_encounter()
	var profile: CampaignProfile = CampaignProfile.new()
	profile.restore({"version": 3, "owned_cosmetics": ["sword", "farmer_hat"],
		"equipped_cosmetics": {"0": "farmer_hat", "1": "sword"}}, DR.campaign, DR.skills, DR.cosmetics)
	var geared: BattleData = EquipmentUtils.apply(base, profile, DR.cosmetics)
	_check(geared.hit_damage == 6 and geared.equipment_armor == 1 and geared.player.max_health == 8
		and base.hit_damage == 5 and base.equipment_armor == 0 and base.player.max_health == 5
		and geared.player != base.player,
		"Legacy owned/equipped items grant stats through a disposable battle configuration")
	var restored: CampaignProfile = CampaignProfile.new()
	restored.restore(profile.serialize(), DR.campaign, DR.skills, DR.cosmetics)
	_check(EquipmentUtils.attack(restored, DR.cosmetics) == 1 and EquipmentUtils.defense(restored, DR.cosmetics) == 1
		and EquipmentUtils.health(restored, DR.cosmetics) == 3,
		"HP, attack and defense survive the existing save format without storing derived stats")
	var session: BattleSession = BattleSession.new()
	session.start(geared, 1, 42)
	var wrong: int = (session.options.find(session.entry) + 1) % 3
	var turn: BattleTurn = session.answer(wrong)
	_check(turn.player_damage == 1 and session.armor == 1 and session.player_health == 7,
		"Equipment defense is permanent and ordinary damage has a one-HP floor")
	session.finish_turn()
	session.answer((session.options.find(session.entry) + 1) % 3)
	session.finish_turn()
	_check(session.player_health == 6 and session.armor == 1, "Repeated hits never consume defense")
	var health_before_pack: int = session.player_health
	while session.pack_index == 0:
		session.answer(session.options.find(session.entry))
		session.finish_turn()
	_check(session.armor == 1 and session.player_health == mini(8, health_before_pack + geared.pack_healing),
		"Next pack retains permanent defense and caps rest healing at the equipped HP maximum")
	session.player_health = 7
	_check(session._activate_skill(DR.skills["heal"], 1, 0).healing == 1 and session.player_health == 8,
		"Skill healing also uses the increased HP maximum without overhealing")
	session.start(geared, 2, 42)
	_check(session.player_health == 8 and base.player.max_health == 5,
		"Restart restores equipped max HP without mutating the panda source resource")
	_test_permanent_defense(geared)
	for armor: int in [0, 1, 2, 7]:
		var config: BattleData = base.duplicate()
		config.equipment_armor = armor
		session.start(config, 1, 42, DR.campaign.default_skills, DR.campaign.skill_slots)
		while not session.is_finished() and session.turns < 70:
			session.answer((session.options.find(session.entry) + 1) % 3)
			session.finish_turn()
		_check(session.state == Constants.BattleState.DEFEAT and session.packs_completed == 0, "Even maximum defense cannot sustain only wrong answers")
	# Shop gates are server-side as well as labels; no money is charged on refusal.
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	PD.profile.coins = 1000
	SB.cosmetic_purchase_requested.emit("necropolis_bone_hammer")
	_check(PD.profile.coins == 1000 and not PD.profile.owned_cosmetics.has("necropolis_bone_hammer"), "Late zonal equipment cannot bypass its exact-level result with coins")
	SB.cosmetic_purchase_requested.emit("bone")
	_check(PD.profile.coins == 955 and PD.profile.equipped_cosmetics.get(Constants.CosmeticSlot.HAND) == "bone", "Affordable early item auto-equips with its listed price")
	SB.cosmetic_purchase_requested.emit("bone")
	_check(PD.profile.coins == 955, "Duplicate item purchase cannot charge twice")
	SB.cosmetic_unequip_requested.emit(Constants.CosmeticSlot.HAND)
	_check(EquipmentUtils.attack(PD.profile, DR.cosmetics) == 0 and EquipmentUtils.health(PD.profile, DR.cosmetics) == 0,
		"Removing an item removes attack and HP bonuses")
	PD.profile.restore({}, DR.campaign, DR.skills, DR.cosmetics)
	# Every loadout must beat the actual roster within its basic-hit-only bound,
	# with no purchases and both challenge policies. HP/armor are species-specific.
	for attack: SkillData in DR.loadout_skills():
		if attack.slot.kind != Constants.SkillKind.ATTACK:
			continue
		for support: SkillData in DR.loadout_skills():
			if support.slot.kind != Constants.SkillKind.SUPPORT:
				continue
			for ultimate: SkillData in DR.loadout_skills():
				if ultimate.slot.kind != Constants.SkillKind.ULTIMATE:
					continue
				for accept: bool in [false, true]:
					for gear: Vector2i in [Vector2i.ZERO, Vector2i(1, 1), Vector2i(4, 2)]:
						var config: BattleData = base.duplicate()
						config.hit_damage += gear.x
						config.equipment_armor = gear.y
						var turn_budget: int = 0
						for size: int in config.waves.sizes:
							for slot: int in size:
								var enemy: CombatantData = config.enemies[slot % config.enemies.size()]
								turn_budget += ceili(float(enemy.max_health) / maxi(1, config.hit_damage - enemy.defense))
						session.start(config, 1, 42, [attack, support, ultimate], DR.campaign.skill_slots)
						while not session.is_finished() and session.turns < turn_budget:
							if session.state == Constants.BattleState.CHOOSING_CHALLENGE:
								session.choose_challenge(accept)
							else:
								session.answer(session.options.find(session.entry))
								session.finish_turn()
						_check(session.state == Constants.BattleState.VICTORY and session.turns <= turn_budget,
							"Nine packs beat the roster's basic-hit bound for every gear/skill/challenge combination")
	AM.shutdown()
	await get_tree().create_timer(0.1).timeout
	print("Equipment tests: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_permanent_defense(source: BattleData) -> void:
	var config: BattleData = source.duplicate()
	config.waves = null
	config.replenish_enemies = false
	config.defeat_target = 1
	config.equipment_armor = 2
	var enemy: CombatantData = source.enemies[0].duplicate()
	enemy.attack = 4
	enemy.max_health = 100
	enemy.skills = [DR.skills["basic_attack"]]
	config.enemies = [enemy]
	var session: BattleSession = BattleSession.new()
	session.start(config, 1, 42)
	for hit: int in 2:
		var turn: BattleTurn = session.answer((session.options.find(session.entry) + 1) % 3)
		_check(turn.player_damage == 2 and session.armor == 2,
			"Every four-damage hit is reduced by permanent defense without spending it")
		session.finish_turn()
	session.shield = 3
	var health: int = session.player_health
	var blocked: BattleTurn = session.answer((session.options.find(session.entry) + 1) % 3)
	_check(blocked.player_damage == 0 and session.shield == 1 and session.armor == 2 and session.player_health == health,
		"Skill shields absorb only the post-defense damage and are separate from defense")
	session.finish_turn()
	var partial: BattleTurn = session.answer((session.options.find(session.entry) + 1) % 3)
	_check(partial.player_damage == 1 and session.shield == 0 and session.armor == 2,
		"A depleted skill shield leaves permanent defense intact")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
