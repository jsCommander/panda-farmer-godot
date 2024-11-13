extends Control

@onready var progress_bar: ProgressBar = %ProgressBar
@onready var star_count: Label = %StarCount

func _ready() -> void:
	GM.star_count_changed.connect(_update_star_count)
	GM.game_state_changed.connect(_update_visibility)
	GM.progress_changed.connect(_update_progress)
	_update_visibility(GM.current_state)
	_update_star_count(GM.game_data.star_count)
	_update_progress(GM.get_current_progress())

func _update_star_count(_star_count: int):
	self.star_count.text = str(_star_count)

func _update_visibility(game_state: GameManager.GameState):
	match game_state:
		GameManager.GameState.SHOP:
			self.visible = false
		_:
			self.visible = true

func _update_progress(percent: int):
	progress_bar.value = percent
