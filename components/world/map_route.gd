extends Node2D

var campaign: CampaignData


func configure(data: CampaignData) -> void:
	campaign = data
	queue_redraw()


func _draw() -> void:
	if campaign == null:
		return
	var levels: Array[CampaignLevelData] = campaign.all_levels()
	for index: int in range(levels.size() - 1):
		var start: Vector2 = levels[index].map_position
		var end: Vector2 = levels[index + 1].map_position
		var unlocked: bool = PD.profile.is_level_unlocked(levels[index + 1].id, campaign)
		draw_line(start, end, Color(1, 0.98, 0.9, 0.8), 15, true)
		draw_line(start, end, Color("c8b888") if unlocked else Color("bdc2b1"), 7, true)
