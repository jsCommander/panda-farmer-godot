class_name CatalogGroup extends VBoxContainer

# --- @onready ---

@onready var heading: Label = %GroupHeading
@onready var entries: GridContainer = %GroupEntries

# --- Public ---

func configure(title: String, columns: int) -> void:
	heading.text = title
	heading.visible = not title.is_empty()
	entries.columns = columns


func add_entry(tile: CatalogTile) -> void:
	entries.add_child(tile)


func entry_count() -> int:
	return entries.get_child_count()
