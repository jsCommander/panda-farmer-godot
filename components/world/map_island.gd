@tool
class_name MapIsland extends TextureRect

signal layout_changed

@export var zone: ZoneData


func _ready() -> void:
	set_notify_transform(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		layout_changed.emit()


func markers() -> Array[LevelMarker]:
	var result: Array[LevelMarker] = []
	for child: Node in get_children():
		if child is LevelMarker:
			result.append(child)
	return result


func ordered_markers() -> Array[LevelMarker]:
	var result: Array[LevelMarker] = []
	if zone == null:
		return result
	var by_id: Dictionary[String, LevelMarker] = {}
	for marker: LevelMarker in markers():
		if marker.level != null:
			by_id[marker.level.id] = marker
	for level: CampaignLevelData in zone.levels:
		if by_id.has(level.id):
			result.append(by_id[level.id])
	return result


func refresh() -> void:
	var unlocked: bool = PD.profile.is_zone_unlocked(DR.campaign.zones.find(zone), DR.campaign)
	# Only the alpha silhouette remains: no art details or enemy/level spoilers.
	self_modulate = Color.WHITE if unlocked else Color.BLACK
	for marker: LevelMarker in markers():
		marker.visible = unlocked
	$Route.visible = unlocked
	$ZoneName/Name.text = zone.display_name if unlocked else Constants.HIDDEN_MAP_TITLE
	$ZoneName.reset_size()


func _get_configuration_warnings() -> PackedStringArray:
	if zone == null:
		return ["Assign this island's ZoneData resource."]
	var found: Dictionary[String, bool] = {}
	for marker: LevelMarker in markers():
		if marker.level == null or not zone.levels.has(marker.level):
			return ["Each marker must reference a level from this island's zone."]
		if found.has(marker.level.id):
			return ["Duplicate level marker: %s" % marker.level.id]
		found[marker.level.id] = true
	if found.size() != zone.levels.size():
		return ["Place one marker for every level in this island's zone."]
	return []
