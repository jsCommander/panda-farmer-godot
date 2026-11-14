extends Node

var _leaving: bool = false


func _ready() -> void:
	AM.play_map_music()
	add_to_group("level")
	SB.level_requested.connect(_on_level_requested)


func _on_level_requested(id: String) -> void:
	if _leaving or not PD.select_level(id):
		return
	_leaving = true
	get_tree().change_scene_to_file.call_deferred(Constants.BATTLE_SCENE)
