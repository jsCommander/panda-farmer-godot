class_name EnemySummonData extends Resource

# --- Exports ---

## Shared immutable variants, alternated when filling vacant enemy slots.
@export var variants: Array[EnemyData] = []
## Number of helpers to summon per cast, limited by vacant positions.
@export_range(0, 6) var count: int = 1
