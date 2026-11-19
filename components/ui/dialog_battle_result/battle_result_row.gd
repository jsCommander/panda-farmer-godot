class_name BattleResultRow extends PanelContainer

# --- @onready ---

@onready var reward_icon: BattleResultUnlock = %RewardIcon
@onready var stars: StarRating = %Stars
@onready var requirement_label: Label = %Requirement

# --- State ---

var data: BattleResultTier
var content: ContentRewardData

# --- Public ---

func configure(tier: BattleResultTier, reward: ContentRewardData) -> void:
	data = tier
	content = reward
	reward_icon.configure(reward, tier.unlocked)
	stars.value = tier.stars
	requirement_label.text = tier.requirement
