extends Node

# --- Constants ---

const HAND_GRIPS: String = "res://tests/equipment_hand_grips.json"
const AUTHORED_SWORD_GRIP: Vector2 = Vector2(40, 188)

# --- @onready ---

@onready var portrait: SubViewport = %Portrait
@onready var rig: PandaRig = %PandaRig

# --- State ---

var _checks: int = 0
var _failures: int = 0
var _output: String = ""
var _captures: Array[Dictionary] = []
var _art_bounds: Dictionary[Texture2D, Rect2] = {}
var _art_edges: Dictionary[Texture2D, PackedVector2Array] = {}
var _hand_grips: Dictionary[String, Dictionary] = {}
var _grip_reference: Vector2 = Vector2.ZERO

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
	var before: Dictionary = PD.serialize().duplicate(true)
	var grips: Variant = JSON.parse_string(FileAccess.get_file_as_string(HAND_GRIPS))
	_check(grips is Dictionary, "Hand grip annotations are valid JSON")
	if grips is Dictionary:
		_hand_grips.assign(grips)
	_check(_hand_grips.size() == 20, "All twenty generated hand items have anatomical grip annotations")
	rig.apply_items({Constants.EquipmentSlotKind.HAND: "sword"})
	_grip_reference = rig.to_local(_texture_point(rig.hand_item, AUTHORED_SWORD_GRIP))
	_test_rejects_shoulder_pose()
	var eyes: AnimatedSprite2D = rig.get_node("Eyes")
	eyes.stop()
	eyes.frame = 0
	var items: Array[ItemData] = []
	items.assign(DR.items.values())
	items.sort_custom(func(a: ItemData, b: ItemData) -> bool: return a.id < b.id)
	var heads: Array[ItemData] = []
	var hands: Array[ItemData] = []
	await _capture("bare", {}, "Без экипировки")
	for item: ItemData in items:
		var image: Image = item.texture.get_image()
		_art_bounds[item.texture] = Rect2(image.get_used_rect())
		_art_bounds[item.texture].position -= Vector2(item.texture.get_size()) * 0.5
		_art_edges[item.texture] = _edge_points(image)
	for item: ItemData in items:
		var equipment: Dictionary[int, String] = {item.slot: item.id}
		await _capture(item.id, equipment, item.display_name)
		if item.slot == Constants.EquipmentSlotKind.HEAD:
			heads.append(item)
		else:
			hands.append(item)
	# Inspect every combination geometrically; capture each hand with a themed head.
	for head: ItemData in heads:
		for hand: ItemData in hands:
			rig.apply_items({Constants.EquipmentSlotKind.HEAD: head.id, Constants.EquipmentSlotKind.HAND: hand.id})
			_check(rig.head_item.texture == head.texture and rig.hand_item.texture == hand.texture,
				"Both slots stay independent: " + head.id + "/" + hand.id)
			_check_bounds(head.id + "/" + hand.id)
	for index: int in hands.size():
		var hand: ItemData = hands[index]
		var zone_id: String = ProgressionUtils.zone_id(hand, DR.campaign)
		var themed: Array[ItemData] = heads.filter(func(head: ItemData) -> bool:
			return ProgressionUtils.zone_id(head, DR.campaign) == zone_id)
		var head: ItemData = themed[index % themed.size()]
		await _capture("pair-" + hand.id, {Constants.EquipmentSlotKind.HEAD: head.id,
			Constants.EquipmentSlotKind.HAND: hand.id}, head.display_name + " + " + hand.display_name)
	await _test_shop(items)
	await _test_battle(items)
	_check(items.size() == 51, "Every legacy and zonal equipment item was fitted")
	_check(PD.serialize() == before, "Fitting never purchases, equips or changes saved state")
	if not _output.is_empty():
		var manifest: FileAccess = FileAccess.open(_output.path_join("manifest.json"), FileAccess.WRITE)
		_check(manifest != null, "The visual review manifest can be written")
		if manifest != null:
			manifest.store_string(JSON.stringify(_captures, "\t"))
			manifest.close()
	AM.shutdown()
	await get_tree().create_timer(0.15, true, false, true).timeout
	print("Equipment fit: %d items, %d combinations, %d checks, %d failures" % [items.size(), heads.size() * hands.size(), _checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _capture(id: String, items: Dictionary[int, String], title: String) -> void:
	rig.apply_items(items)
	_check_bounds(id)
	for slot: int in items:
		var sprite: Sprite2D = rig.head_item if slot == Constants.EquipmentSlotKind.HEAD else rig.hand_item
		var item: ItemData = DR.items[items[slot]]
		_check(sprite.texture == item.texture and sprite.offset == item.offset
			and sprite.scale == item.item_scale and is_equal_approx(sprite.rotation_degrees, item.rotation_degrees),
			"The real rig applies the Resource fitting: " + item.id)
		if item.id not in ["glasses", "red_visor"]:
			_check_eye_clearance(sprite, item.id)
		if slot == Constants.EquipmentSlotKind.HAND:
			_check_grip(sprite, item.id)
			if not ProgressionUtils.zone_id(item, DR.campaign).is_empty():
				_check_hand_grip(sprite, item.id)
	for frame: int in 2:
		await get_tree().process_frame
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		return
	RenderingServer.force_draw(false)
	_check(portrait.get_texture().get_image().save_png(_output.path_join(id + ".png")) == OK, "Capture " + id)
	_captures.append({"id": id, "title": title, "items": items, "file": id + ".png"})


func _check_bounds(context: String) -> void:
	var bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(portrait.size)).grow(-8.0)
	for sprite: Sprite2D in [rig.head_item, rig.hand_item]:
		if sprite.texture == null:
			continue
		var art: Rect2 = _art_bounds[sprite.texture]
		art.position += sprite.offset
		_check(bounds.encloses(sprite.get_global_transform() * art),
			"All visible artwork fits the portrait without cropping transparent gutters: " + context)


func _check_eye_clearance(sprite: Sprite2D, id: String) -> void:
	var eyes: AnimatedSprite2D = rig.get_node("Eyes")
	var image: Image = eyes.sprite_frames.get_frame_texture("blink", 0).get_image()
	var artwork: Image = sprite.texture.get_image()
	var clear: bool = true
	for x: int in range(4, image.get_width(), 6):
		for y: int in range(4, image.get_height(), 6):
			if image.get_pixel(x, y).a < 0.95:
				continue
			var eye_point: Vector2 = eyes.to_global(Vector2(x, y) - Vector2(image.get_size()) * 0.5)
			var pixel: Vector2i = Vector2i(sprite.to_local(eye_point) - sprite.offset + Vector2(artwork.get_size()) * 0.5)
			if Rect2i(Vector2i.ZERO, artwork.get_size()).has_point(pixel) and artwork.get_pixelv(pixel).a > 0.4:
				clear = false
	_check(clear, "Only the authored glasses/transparent visor may overlay the original eyes: " + id)


func _check_grip(sprite: Sprite2D, id: String) -> void:
	var hand: Sprite2D = rig.get_node("RightHand")
	var palm: Image = hand.texture.get_image()
	var artwork: Image = sprite.texture.get_image()
	var overlap: int = 0
	for x: int in range(2, palm.get_width(), 4):
		for y: int in range(2, palm.get_height(), 4):
			if palm.get_pixel(x, y).a < 0.95:
				continue
			var point: Vector2 = hand.to_global(Vector2(x, y) - Vector2(palm.get_size()) * 0.5 + hand.offset)
			var pixel: Vector2i = Vector2i(sprite.to_local(point) - sprite.offset + Vector2(artwork.get_size()) * 0.5)
			if Rect2i(Vector2i.ZERO, artwork.get_size()).has_point(pixel) and artwork.get_pixelv(pixel).a > 0.4:
				overlap += 1
	_check(overlap >= 20, "The item intersects the foreground paw; handle placement is checked separately: " + id)


func _check_hand_grip(sprite: Sprite2D, id: String) -> void:
	_check(_hand_grips.has(id), "Every new hand item has an individually marked handle: " + id)
	if not _hand_grips.has(id):
		return
	var rule: Dictionary = _hand_grips[id]
	var source: Vector2 = Vector2(rule.grip[0], rule.grip[1])
	var grip: Vector2 = _texture_point(sprite, source)
	var local_grip: Vector2 = rig.to_local(grip)
	var artwork: Image = sprite.texture.get_image()
	_check(artwork.get_pixelv(Vector2i(source)).a > 0.9,
		"The annotated grip is on the solid handle, not transparent artwork padding: " + id)
	_check(local_grip.distance_to(_grip_reference) <= 6.0,
		"The handle sits in the same lower palm as the original sword, not at the elbow: " + id)
	var hand: Sprite2D = rig.get_node("RightHand")
	var palm: Image = hand.texture.get_image()
	var pixel: Vector2i = Vector2i(hand.to_local(grip) - hand.offset + Vector2(palm.get_size()) * 0.5)
	_check(Rect2i(Vector2i.ZERO, palm.get_size()).has_point(pixel) and palm.get_pixelv(pixel).a > 0.95,
		"The original foreground fingers conceal the annotated handle grip: " + id)
	var start: Vector2 = _texture_point(sprite, Vector2(rule.guide_start[0], rule.guide_start[1]))
	var end: Vector2 = _texture_point(sprite, Vector2(rule.guide_end[0], rule.guide_end[1]))
	var direction: Vector2 = (rig.to_local(end) - rig.to_local(start)).normalized()
	var expected: Vector2 = Vector2(rule.direction[0], rule.direction[1]).normalized()
	_check(direction.dot(expected) >= 0.99,
		"Weapons extend forward from the palm; the lantern hangs from its upper handle: " + id)


func _test_rejects_shoulder_pose() -> void:
	# This old pose passed paw overlap despite pointing the club back up along the forearm.
	rig.apply_items({Constants.EquipmentSlotKind.HAND: "rootbreaker"})
	var rule: Dictionary = _hand_grips["rootbreaker"]
	var point: Vector2 = Vector2(rule.grip[0], rule.grip[1])
	_check(rig.to_local(_texture_point(rig.hand_item, point)).distance_to(_grip_reference) <= 6.0,
		"The corrected club meets the original sword's actual palm grip")
	rig.hand_item.offset = Vector2(-34, -181)
	rig.hand_item.scale = Vector2(0.6, 0.6)
	rig.hand_item.rotation_degrees = -123.0
	var old_grip: Vector2 = rig.to_local(_texture_point(rig.hand_item, point))
	var old_neck: Vector2 = rig.to_local(_texture_point(rig.hand_item, Vector2(rule.guide_end[0], rule.guide_end[1])))
	_check(old_grip.distance_to(_grip_reference) > 6.0
		and (old_neck - old_grip).normalized().dot(Vector2.RIGHT) < 0.5,
		"The regression check rejects the previously accepted shoulder/forearm pose")
	rig.apply_items({})


func _texture_point(sprite: Sprite2D, pixel: Vector2) -> Vector2:
	return sprite.to_global(pixel - sprite.texture.get_size() * 0.5 + sprite.offset)


func _test_shop(items: Array[ItemData]) -> void:
	var before: Dictionary = PD.serialize().duplicate(true)
	if not _output.is_empty() and DisplayServer.get_name() != "headless":
		# Unlock appearance for visual review without buying/equipping or enabling save writes.
		for lesson: CampaignLevelData in DR.campaign.all_levels():
			PD.campaign.level_ratings[lesson.id] = 3
	StateFixture.refresh_live()
	var map: BaseLevel = load(Constants.MAP_SCENE).instantiate()
	get_tree().root.add_child(map)
	get_tree().current_scene = map
	SB.shop_requested.emit()
	for frame: int in 4:
		await get_tree().process_frame
	var shop: BaseDialog = map.dialog_manager.current_dialog
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1920, 1080)]:
		get_window().size = resolution
		for frame: int in 4:
			await get_tree().process_frame
		for item: ItemData in items:
			shop.select_item(item.id)
			for frame: int in 4:
				await get_tree().process_frame
			if resolution == Vector2i(1280, 720) and _hand_grips.has(item.id) and not _output.is_empty() and DisplayServer.get_name() != "headless":
				for frame: int in 4:
					await get_tree().process_frame
				_check(shop.get_node("%ItemIcon").material == null and shop.panda_preview.rig.hand_item.material == null,
					"The shop review shows actual unlocked artwork, not a silhouette: " + item.id)
				RenderingServer.force_draw(false)
				_check(get_viewport().get_texture().get_image().save_png(_output.path_join("shop-" + item.id + ".png")) == OK,
					"Shop grip capture " + item.id)
			var preview: EquipmentPreview = shop.get_node("%PandaPreview")
			var sprite: Sprite2D = preview.rig.head_item if item.slot == Constants.EquipmentSlotKind.HEAD else preview.rig.hand_item
			var bounds: Rect2 = _visible_bounds(sprite)
			_check((shop.get_node("%PreviewSection") as Control).get_global_rect().encloses(bounds),
				"The fitted item remains entirely inside the real shop preview at %s: %s, preview=%s art=%s" % [resolution, item.id, (shop.get_node("%PreviewSection") as Control).get_global_rect(), bounds])
	shop.close_dialog({})
	map.queue_free()
	for frame: int in 4:
		await get_tree().process_frame
	PD.restore(before)
	_check(PD.serialize() == before, "The unlocked shop screenshot fixture restores isolated state exactly")


func _edge_points(image: Image) -> PackedVector2Array:
	var points: PackedVector2Array = []
	var center: Vector2 = Vector2(image.get_size()) * 0.5
	for x: int in image.get_width():
		var top: int = 0
		while top < image.get_height() and image.get_pixel(x, top).a <= 0.4:
			top += 1
		if top == image.get_height():
			continue
		var bottom: int = image.get_height() - 1
		while image.get_pixel(x, bottom).a <= 0.4:
			bottom -= 1
		points.append(Vector2(x, top) - center)
		points.append(Vector2(x + 1, top) - center)
		points.append(Vector2(x, bottom + 1) - center)
		points.append(Vector2(x + 1, bottom + 1) - center)
	return points


func _test_battle(items: Array[ItemData]) -> void:
	var level: BattleLevel = load(Constants.BATTLE_SCENE).instantiate()
	level.use_campaign_selection = false
	level.use_profile_equipment = false
	level.use_profile_skills = true
	level.record_rewards = false
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	for frame: int in 4:
		await get_tree().process_frame
	var player: BattleFighter = level.get_node("%Player")
	var battle_rig: PandaRig = player.visual.get_child(0) as PandaRig
	var hud: BattleUI = level.ui as BattleUI
	var protected: Array[Control] = [hud.question_panel, hud.answers, hud.battle_progress, hud.skill_hand]
	for item: ItemData in items:
		battle_rig.apply_items({item.slot: item.id})
		var sprite: Sprite2D = battle_rig.head_item if item.slot == Constants.EquipmentSlotKind.HEAD else battle_rig.hand_item
		for control: Control in protected:
			_check(not _overlaps_control(sprite, control), "Equipped art never goes behind or over battle HUD " + control.name + ": " + item.id)
		for frame: int in 2:
			await get_tree().process_frame
		if not _output.is_empty() and DisplayServer.get_name() != "headless":
			RenderingServer.force_draw(false)
			var file: String = "battle-" + item.id + ".png"
			_check(get_viewport().get_texture().get_image().save_png(_output.path_join(file)) == OK, "Battle capture " + item.id)
			for capture: Dictionary in _captures:
				if capture.id == item.id:
					capture["battle_file"] = file
	level.queue_free()
	for frame: int in 4:
		await get_tree().process_frame


func _overlaps_control(sprite: Sprite2D, control: Control) -> bool:
	var bounds: Rect2 = control.get_global_rect().grow(2.0)
	if not _visible_bounds(sprite).intersects(bounds):
		return false
	var image: Image = sprite.texture.get_image()
	var center: Vector2 = Vector2(image.get_size()) * 0.5
	var local_bounds: Rect2 = sprite.get_global_transform().affine_inverse() * bounds
	local_bounds.position += center - sprite.offset
	var pixels: Rect2i = Rect2i(local_bounds.grow(1.0)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for x: int in range(pixels.position.x, pixels.end.x):
		for y: int in range(pixels.position.y, pixels.end.y):
			if image.get_pixel(x, y).a > 0.4 and bounds.has_point(sprite.to_global(Vector2(x, y) + Vector2.ONE * 0.5 - center + sprite.offset)):
				return true
	return false


func _visible_bounds(sprite: Sprite2D) -> Rect2:
	var points: PackedVector2Array = _art_edges[sprite.texture]
	var result: Rect2 = Rect2(sprite.to_global(points[0] + sprite.offset), Vector2.ZERO)
	for point: Vector2 in points:
		result = result.expand(sprite.to_global(point + sprite.offset))
	return result


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
