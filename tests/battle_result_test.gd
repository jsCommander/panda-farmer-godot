extends Node

# --- Constants ---

const RESULT: PackedScene = preload("res://components/ui/dialog_battle_result/dialog_battle_result.tscn")
const RESOLUTIONS: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]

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
	PD.visit_level(DR.campaign.zones[0].levels[0].id)
	var profile_before: Dictionary = PD.serialize()
	_test_tiers()
	_test_previous_rewards()
	_test_star_icons()
	await _test_layouts()
	_check(PD.serialize() == profile_before, "Formatting and displaying results cannot mutate the live profile")
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Battle result: %d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _session(level: CampaignLevelData, correct: int, total: int, won: bool = true) -> BattleSession:
	var session: BattleSession = BattleSession.new()
	session.start(level.create_encounter(), 1, 42)
	session.turns = total
	session.correct_answers = correct
	session.state = Constants.BattleState.VICTORY if won else Constants.BattleState.DEFEAT
	session.kill_coins_earned = 17
	session.reward = BattleBalance.reward(session)
	return session


func _data(session: BattleSession, profile: StateFixture = null) -> Dictionary:
	var current: StateFixture = profile if profile != null else StateFixture.new()
	var access: Array[bool] = []
	for index: int in DR.campaign.zones.size():
		access.append(current.campaign.is_zone_unlocked(index))
	return BattleText.result(session, current.campaign, access)


func _test_tiers() -> void:
	var level: CampaignLevelData = DR.campaign.zones[0].levels[0]
	var cases: Array[Dictionary] = [
		{"correct": 6, "total": 10, "won": true, "stars": 1},
		{"correct": 7, "total": 10, "won": true, "stars": 2},
		{"correct": 8, "total": 10, "won": true, "stars": 2},
		{"correct": 9, "total": 10, "won": true, "stars": 3},
		{"correct": 10, "total": 10, "won": true, "stars": 3},
		{"correct": 10, "total": 10, "won": false, "stars": 0},
		{"correct": 0, "total": 0, "won": false, "stars": 0},
		{"correct": 0, "total": 0, "won": true, "stars": 1},
		{"correct": 6999, "total": 10000, "won": true, "stars": 1},
		{"correct": 7000, "total": 10000, "won": true, "stars": 2},
		{"correct": 8999, "total": 10000, "won": true, "stars": 2},
		{"correct": 9000, "total": 10000, "won": true, "stars": 3},
	]
	for fixture: Dictionary in cases:
		var session: BattleSession = _session(level, fixture.correct, fixture.total, fixture.won)
		var data: Dictionary = _data(session)
		_check(data.stars == fixture.stars and data.tiers.size() == 2, "The attempt rating comes from the real reward; the list has only item/skill tiers: " + str(fixture))
		_check(data.stats == "Верно: %d из %d   ·   Ошибок: %d" % [fixture.correct, fixture.total, fixture.total - fixture.correct],
			"The summary distinguishes correct answers from mistakes, not defeated enemies")
		_check(data.coins == "+%d" % (session.reward.coins + session.reward.enemy_coins)
			and data.coin_details.contains(str(session.reward.enemy_coins)) and data.coin_details.contains(str(session.reward.coins)),
			"The coin total remains the real sum, independent of how its sources are displayed")
		for index: int in 2:
			var tier: BattleResultTier = data.tiers[index]
			_check(tier.stars == index + 2 and tier.unlocked == (fixture.stars >= index + 2)
				and not tier.requirement.contains("★") and not tier.requirement.to_lower().contains("побед"),
				"Only real rewards appear; star counts are kept separate from condition text")
	var narrow_accuracy: Dictionary = _data(_session(level, 6999, 10000))
	_check(narrow_accuracy.stars == 1 and not narrow_accuracy.tiers[0].unlocked,
		"69.99% cannot be rounded up to the two-star reward")
	var narrow_third: Dictionary = _data(_session(level, 8999, 10000))
	_check(narrow_third.stars == 2 and not narrow_third.tiers[1].unlocked
		and narrow_third.tiers[1].requirement == "Не менее 90% верных ответов",
		"89.99% cannot be rounded up to the three-star reward; only accuracy is required")
	var both: Dictionary = _data(_session(level, 6, 10))
	_check(both.tiers[0].requirement == "Не менее 70% верных ответов"
		and both.tiers[1].requirement == narrow_third.tiers[1].requirement,
		"Conditions stay neutral and unchanged, rather than adding red failure commentary")
	var exact: Dictionary = _data(_session(level, 9, 10))
	_check(exact.stars == 3 and exact.tiers[0].unlocked and exact.tiers[1].unlocked, "Exactly 90% earns three stars and both rewards")
	var defeat: Dictionary = _data(_session(level, 10, 10, false))
	_check(defeat.stars == 0 and not defeat.tiers[0].unlocked and not defeat.tiers[1].unlocked,
		"Even 100% accuracy cannot claim victory rewards after defeat")
	_check(is_finite(BattleBalance.TWO_STAR_ACCURACY) and is_finite(BattleBalance.THREE_STAR_ACCURACY)
		and BattleBalance.TWO_STAR_ACCURACY >= 0.0 and BattleBalance.THREE_STAR_ACCURACY <= 1.0
		and BattleBalance.THREE_STAR_ACCURACY >= BattleBalance.TWO_STAR_ACCURACY,
		"Shared balance thresholds are valid, ordered accuracy fractions")
	var boosted: BattleSession = _session(level, 8, 10)
	boosted.offensive_skills_triggered = 100
	boosted.reward = BattleBalance.reward(boosted)
	_check(is_equal_approx(boosted.reward.combo_multiplier, BattleBalance.MAX_SKILL_MULTIPLIER)
		and is_equal_approx(boosted.reward.accuracy_multiplier, 1.0 / (1.0 + 2 * BattleBalance.MISTAKE_PENALTY))
		and boosted.reward.coins == roundi(level.encounter.base_coins * boosted.reward.combo_multiplier * boosted.reward.accuracy_multiplier),
		"Removing the rules Resource preserves the coin multiplier cap and mistake penalty")
	for campaign_level: CampaignLevelData in DR.campaign.all_levels():
		var data: Dictionary = _data(_session(campaign_level, 9, 10))
		var rewards: Array[BaseGameData] = []
		for index: int in 2:
			var tier: BattleResultTier = data.tiers[index]
			for reward: BaseGameData in tier.rewards:
				_check(campaign_level.unlock_rating(reward) == index + 2 and campaign_level.unlocks_for_rating(index + 2).has(reward),
					"Every displayed reward is from this exact lesson and correct star tier: " + campaign_level.id)
				rewards.append(reward)
		_check(rewards == campaign_level.all_unlocks(), "All direct unlocks are shown in authored order, including both three-star skills: " + campaign_level.id)


func _test_previous_rewards() -> void:
	var level: CampaignLevelData = DR.campaign.zones[0].levels[0]
	var profile: StateFixture = StateFixture.new()
	profile.campaign.level_ratings[level.id] = 3
	var before: Dictionary = profile.serialize()
	var data: Dictionary = _data(_session(level, 6, 10), profile)
	_check(data.stars == 1 and data.tiers[0].unlocked and data.tiers[1].unlocked,
		"A weaker replay distinguishes this attempt from already unlocked content")
	_check(profile.serialize() == before, "Projecting current unlocks preserves saved records and ownership")
	profile.campaign.owned_item_ids.append(level.two_star_unlocks[0].id)
	data = _data(_session(level, 7, 10), profile)
	_check(data.tiers[0].unlocked and data.tiers[1].unlocked
		and profile.campaign.owned_item_ids.has(level.two_star_unlocks[0].id)
		and not profile.campaign.owned_skill_ids.has(level.three_star_unlocks[0].id),
		"Displaying unlocked content never implies that the item or skill was purchased")


func _test_star_icons() -> void:
	var rating: StarRating = load("res://components/ui/star_rating.tscn").instantiate()
	add_child(rating)
	for value: int in range(4):
		rating.value = value
		rating.show_unearned = true
		_check(_star_count(rating) == 3, "The existing map/level-card rating still shows all three slots by default")
		for index: int in 3:
			_check(rating.stars[index].modulate == (Color.WHITE if index < value else Color(1, 1, 1, 0.2)),
				"Existing unearned stars keep their original faded appearance")
		rating.show_unearned = false
		_check(_star_count(rating) == value, "The result shows exactly the earned count as actual star icons, without digits")
	rating.queue_free()


func _star_count(rating: StarRating) -> int:
	return rating.stars.filter(func(icon: TextureRect) -> bool: return icon.visible).size()


func _test_layouts() -> void:
	var map: BaseLevel = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	await _layout()
	var level: CampaignLevelData = DR.campaign.zones[0].levels[0]
	var gap: CampaignLevelData = DR.campaign.zones[0].levels[5]
	var cases: Array[Dictionary] = [
		{"id": "1-star", "session": _session(level, 6, 10)},
		{"id": "2-stars", "session": _session(level, 7, 10)},
		{"id": "3-stars", "session": _session(level, 9, 10)},
		{"id": "defeat", "session": _session(level, 5, 6, false)},
		{"id": "two-skills", "session": _session(gap, 9, 10)},
		{"id": "two-skills-locked", "session": _session(gap, 6, 10)},
		{"id": "below-90", "session": _session(level, 8999, 10000)},
	]
	var replay_profile: StateFixture = StateFixture.new()
	replay_profile.campaign.level_ratings[level.id] = 3
	cases.append({"id": "replay", "session": _session(level, 6, 10), "profile": replay_profile})
	var zone_profile: StateFixture = StateFixture.new()
	for lesson: CampaignLevelData in DR.campaign.zones[0].levels.slice(0, 6):
		zone_profile.campaign.level_ratings[lesson.id] = 1
	cases.append({"id": "zone-unlocked", "session": _session(DR.campaign.zones[0].levels[6], 9, 10), "profile": zone_profile})
	cases.append({"id": "legacy-boss", "session": _session(DR.campaign.zones[0].levels[6], 9, 10)})
	cases.append({"id": "space-two-skills", "session": _session(DR.campaign.zones[3].levels[5], 9, 10)})
	cases.append({"id": "necropolis-summoner", "session": _session(DR.campaign.zones[4].levels[6], 9, 10)})
	for resolution: Vector2i in RESOLUTIONS:
		get_window().size = resolution
		await _layout()
		for fixture: Dictionary in cases:
			var data: Dictionary = _data(fixture.session, fixture.get("profile", null))
			map.dialog_manager.open_dialog(RESULT, data, true)
			await _layout()
			var dialog: BattleResultDialog = map.dialog_manager.current_dialog
			_check_layout(dialog, fixture.id + " at " + str(resolution))
			_check(dialog.stars.value == fixture.session.reward.stars and _star_count(dialog.stars) == data.stars
				and dialog.reward_label.text == str(fixture.session.reward.coins + fixture.session.reward.enemy_coins)
				and dialog.continue_button.has_focus(), "The managed result shows the current attempt and keeps keyboard focus")
			var total: int = 0
			for tier: BattleResultTier in data.tiers:
				total += tier.rewards.size()
			_check(dialog.reward_rows.size() == total, "Each reward has its own table row, including both three-star skills")
			for row: BattleResultRow in dialog.reward_rows:
				var content_name: String = (row.content as ItemData).display_name if row.content is ItemData else (row.content as SkillData).display_name
				_check(row.data.rewards.has(row.content) and _star_count(row.stars) == row.data.stars,
					"Each table row has the exact reward and two or three real star icons")
				_check(row.reward_icon.artwork.material == (null if row.data.unlocked else LevelReward.CONCEALED)
					and not row.reward_icon.artwork.check_badge.visible
					and row.reward_icon.artwork.tooltip_text.contains(content_name)
					and row.reward_icon.get_node_or_null("%RewardName") == null,
					"Rewards are icon-only, with concealment preserved and the name available only as a tooltip")
			await _capture(fixture.id + "-%dx%d" % [resolution.x, resolution.y])
			map.dialog_manager.close_dialog()
			await _layout()
			_check(not get_tree().paused and not map.dialog_manager.is_open, "Closing a result restores pause ownership")
	get_window().size = Vector2i(1280, 720)
	map.queue_free()
	await _layout()


func _check_layout(dialog: BattleResultDialog, context: String) -> void:
	var panel: Control = dialog.get_node("Panel")
	_check(get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "The entire result stays on screen: " + context)
	_check(dialog.title_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and absf(dialog.title_label.get_global_rect().get_center().x - panel.get_global_rect().get_center().x) < 1.0
		and dialog.title_label.get_theme_font_size("font_size") >= 96,
		"Victory is large and centered rather than pushed into the corner: " + context)
	_check(dialog.reward_label.get_theme_font_size("font_size") >= 64 and dialog.stars.icon_size >= 64
		and dialog.reward_row.is_ancestor_of(dialog.reward_label) and dialog.reward_row.is_ancestor_of(dialog.stars)
		and absf(dialog.reward_label.get_global_rect().get_center().y - dialog.stars.get_global_rect().get_center().y) < 1.0
		and not dialog.reward_label.text.begins_with("+") and dialog.get_node_or_null("%StarCount") == null
		and dialog.title_label.get_global_rect().end.y < dialog.reward_row.get_global_rect().position.y,
		"Large coin and star counts share one row immediately below the title: " + context)
	_check(dialog.get_node_or_null("%CompletionReward") == null
		and dialog.get_node_or_null("%CoinDetails") == null and dialog.get_node_or_null("%ResultStats") == null,
		"The rejected completion, coin breakdown and statistics blocks are absent, not merely hidden: " + context)
	var previous: Control = dialog.reward_row
	for row: BattleResultRow in dialog.reward_rows:
		_check(panel.get_global_rect().encloses(row.get_global_rect())
			and previous.get_global_rect().end.y < row.get_global_rect().position.y,
			"The content list is below the large totals with no overlaps: " + context)
		previous = row
		_check(row.requirement_label.text == row.data.requirement
			and row.requirement_label.theme_type_variation != &"ResultMissing"
			and row.get_node_or_null("%Outcome") == null and row.get_node_or_null("%Availability") == null
			and row.get_node_or_null("%CheckBadge") == null,
			"Only the neutral requirement appears beside each item or skill, without status commentary: " + context)
		_check(row.get_global_rect().encloses(row.reward_icon.get_global_rect())
			and row.reward_icon.get_global_rect().end.x < row.stars.get_global_rect().position.x
			and row.stars.get_global_rect().end.x < row.requirement_label.get_global_rect().position.x,
			"Table columns are strictly reward icon, real star icons, then condition: " + context)
	_check(previous.get_global_rect().end.y < dialog.continue_button.get_global_rect().position.y
		and panel.get_global_rect().encloses(dialog.continue_button.get_global_rect())
		and panel.get_global_rect().encloses(dialog.retry_button.get_global_rect()),
		"Both actions stay below the complete reward list: " + context)
	var labels: Array[Node] = dialog.find_children("*", "Label", true, false)
	for node: Node in labels:
		var label: Label = node as Label
		if not label.is_visible_in_tree() or label.text.is_empty():
			continue
		for unwanted: String in ["Прохождение уровня", "За врагов", "За победу", "За урон", "нужна победа", "превышен", "нужно", "открыто в магазине", "Время ответов", "Пройти уровень", " мин"]:
			_check(not label.text.to_lower().contains(unwanted.to_lower()),
				"No rejected commentary or repeated reward breakdown is displayed: " + context + "/" + unwanted)
		var height: float = label.get_line_count() * label.get_line_height()
		_check(label.size.y + 1.0 >= height and panel.get_global_rect().encloses(label.get_global_rect()),
			"Every visible label has enough height and stays inside the panel: " + context + "/" + str(label.name))


func _layout() -> void:
	for frame: int in 4:
		await get_tree().process_frame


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
