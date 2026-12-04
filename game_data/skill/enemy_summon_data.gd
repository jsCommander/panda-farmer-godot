class_name EnemySummonData extends Resource

# --- Exports ---

## Shared immutable variants, alternated when filling vacant enemy slots.
@export var variants: Array[EnemyData] = []
## Number of helpers to summon per cast, limited by vacant positions.
@export_range(0, 6) var count: int = 1

# --- Public ---

func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if count < 0:
		errors.append("Summon count must be nonnegative: " + resource_path)
	if variants.is_empty() or variants.has(null):
		errors.append("Summon requires at least one enemy variant: " + resource_path)
	for variant: EnemyData in variants:
		if variant != null and variant.role == Constants.EnemyRole.BOSS:
			errors.append("Summoned allies must use ordinary enemy positions, not the boss position: " + variant.id)
	return errors
