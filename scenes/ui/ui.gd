extends HBoxContainer

@onready var star_count := $Score/HBoxContainer/Label
@onready var combo_count := $Combo/Count
@onready var aura := $Combo/Sprite2D
@onready var progress := $Progress/ProgressBar

func _ready() -> void:
	GM.game_data.star_count_changed.connect(_update_star_count)
	GM.combo_changed.connect(_update_combo_count)
	GM.syllablies_data.progress_changed.connect(_update_progress)
	GM.game_state_changed.connect(_update_visibility)
	_update_visibility(GM.current_state)
	_update_star_count(GM.game_data.star_count)
	_update_combo_count(GM.current_combo)
	_update_progress(GM.syllablies_data.current_progress)

func _update_star_count(_star_count: int):
	self.star_count.text = str(_star_count)

func _update_combo_count(_combo_count: int):
	self.combo_count.text = "x" + str(_combo_count)
	aura.visible = GM.has_aura()
	aura.modulate = GM.get_combo_aura_color()
	
func _update_progress(percent: int):
	progress.value = percent

func _update_visibility(game_state: GameManager.GameState):
	match game_state:
		GameManager.GameState.SHOP:
			self.visible = false
		_:
			self.visible = true
