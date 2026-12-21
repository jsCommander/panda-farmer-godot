class_name GameContentCatalog extends Resource

# --- Exports ---

@export var items: Dictionary[String, String] = {}
@export var skills: Dictionary[String, String] = {}
@export var courses: Dictionary[String, String] = {}
@export var topics: Dictionary[String, String] = {}
@export var zones: Dictionary[String, String] = {}
@export var levels: Dictionary[String, String] = {}
@export var enemies: Dictionary[String, EnemyCatalogEntry] = {}

# --- Public ---

## Индекс игры хранит пути; явные наборы ресурсов используются в игровых фикстурах.
static func resolve(index: Dictionary, id: String) -> Resource:
	var entry: Variant = index.get(id)
	if entry is String:
		var resource: Resource = load(entry)
		assert(resource != null, "Catalog entry '%s' needs a loadable resource at '%s'." % [id, entry])
		return resource
	return entry as Resource
