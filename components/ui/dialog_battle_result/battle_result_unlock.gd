class_name BattleResultUnlock extends HBoxContainer

# --- @onready ---

@onready var artwork: LevelReward = %Artwork

# --- Public ---

func configure(reward: ContentRewardData, unlocked: bool) -> void:
	# Names remain in the accessible tooltip, not in the table's icon-only column.
	artwork.configure(reward, unlocked, false)
