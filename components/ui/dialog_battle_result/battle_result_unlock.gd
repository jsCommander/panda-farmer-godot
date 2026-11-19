class_name BattleResultUnlock extends HBoxContainer

# --- @onready ---

@onready var artwork: LevelReward = %Artwork

# --- Public ---

func configure(content: BaseGameData, rating: int, unlocked: bool) -> void:
	# Names remain in the accessible tooltip, not in the table's icon-only column.
	artwork.configure(content, rating, unlocked, false)
