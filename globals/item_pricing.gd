class_name ItemPricing extends RefCounted

# --- Public ---

static func price(health: int, strength: int, intellect: int, physical_defense: int, magic_defense: int) -> int:
	return (health * Constants.ITEM_STAT_PRICES["health_bonus"]
		+ strength * Constants.ITEM_STAT_PRICES["strength_bonus"]
		+ intellect * Constants.ITEM_STAT_PRICES["magic_bonus"]
		+ physical_defense * Constants.ITEM_STAT_PRICES["physical_defense_bonus"]
		+ magic_defense * Constants.ITEM_STAT_PRICES["magic_defense_bonus"])
