extends HBoxContainer

@onready var star_count := $Score/HBoxContainer/Label
@onready var combo_count := $Combo/Count
@onready var aura := $Combo/Sprite2D
@onready var progress := $Progress/ProgressBar

func _ready() -> void:
	Globals.gm.game_data.star_count_changed.connect(_update_star_count)
	Globals.gm.combo_changed.connect(_update_combo_count)
	Globals.gm.syllablies_data.progress_changed.connect(_update_progress)
	_update_star_count(Globals.gm.game_data.star_count)
	_update_combo_count(Globals.gm.current_combo)
	_update_progress(Globals.gm.syllablies_data.current_progress)

func _update_star_count(_star_count: int):
	self.star_count.text = str(_star_count)

func _update_combo_count(_combo_count: int):
	self.combo_count.text = "x" + str(_combo_count)
	aura.visible = Globals.gm.has_aura()
	aura.modulate = Globals.gm.get_combo_aura_color()
	
func _update_progress(percent: int):
	progress.value = percent
