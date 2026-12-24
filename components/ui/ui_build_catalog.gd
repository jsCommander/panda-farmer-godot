class_name BuildCatalog extends VBoxContainer

# --- Constants ---

const GROUP: PackedScene = preload("res://components/ui/ui_catalog_group.tscn")
const TILE: PackedScene = preload("res://components/ui/ui_catalog_tile.tscn")

# --- Signals ---

signal entry_selected(id: String)

# --- State ---

var _entries: Dictionary[String, Entry] = {}
var _active_tile: CatalogTile
var _active_id: String = ""

class Entry extends RefCounted:
	# --- State ---

	var id: String
	var title: String
	var artwork: Texture2D
	var rarity: Constants.Rarity
	var price: int
	var tiles: Array[CatalogTile] = []

# --- Handlers ---

func _on_tile_pressed(id: String, tile: CatalogTile) -> void:
	_active_id = id
	_active_tile = tile
	entry_selected.emit(id)

# --- Public ---

func configure(entries: Array[Entry]) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_entries.clear()
	_active_tile = null
	_active_id = ""
	var ordered: Array[Entry] = entries.duplicate()
	for entry: Entry in ordered:
		_entries[entry.id] = entry
	ordered.sort_custom(func(a: Entry, b: Entry) -> bool:
		if a.rarity != b.rarity:
			return a.rarity < b.rarity
		if a.price != b.price:
			return a.price < b.price
		return a.title.naturalnocasecmp_to(b.title) < 0)
	for rarity: int in Constants.Rarity.values():
		var group: CatalogGroup
		for entry: Entry in ordered:
			if entry.rarity != rarity:
				continue
			if group == null:
				group = GROUP.instantiate() as CatalogGroup
				add_child(group)
				group.configure(Constants.RARITY_NAMES[rarity], 4)
			var tile: CatalogTile = TILE.instantiate() as CatalogTile
			tile.custom_minimum_size = Vector2(112, 112)
			tile.theme_type_variation = &"BuildCatalogTile"
			tile.show_ownership = true
			group.add_entry(tile)
			tile.pressed.connect(_on_tile_pressed.bind(entry.id, tile))
			entry.tiles.append(tile)


func refresh_entry(id: String, known: bool, equipped: bool, purchased: bool) -> void:
	var entry: Entry = _entries[id]
	for tile: CatalogTile in entry.tiles:
		tile.configure(entry.artwork, entry.title, not known, equipped, purchased, true, entry.rarity)


func select_entry(id: String) -> void:
	for entry: Entry in _entries.values():
		for tile: CatalogTile in entry.tiles:
			tile.set_pressed_no_signal(entry.id == id)


func entry_control(id: String) -> CatalogTile:
	return _active_tile if _active_id == id else _entries[id].tiles[0]


func has_entry(id: String) -> bool:
	return _entries.has(id)


func entry_ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(_entries.keys())
	return result


func entry_tiles(id: String) -> Array[CatalogTile]:
	return _entries[id].tiles.duplicate()

static func entry_from(content: BaseGameData, catalog: MapCatalog) -> Entry:
	assert(content is ItemData or content is SkillData, "Build catalog requires an item or player skill: " + content.resource_path)
	var entry: Entry = Entry.new()
	entry.id = content.id
	if content is ItemData:
		var item: ItemData = content as ItemData
		entry.title = item.display_name
		entry.artwork = catalog.textures.get(item.texture_path)
		entry.rarity = item.rarity
		entry.price = item.price
	else:
		var skill: SkillData = content as SkillData
		entry.title = skill.display_name
		entry.artwork = catalog.skill_icon(skill)
		entry.rarity = skill.rarity
		entry.price = SkillPricing.purchase_price(skill.effects, catalog.companion(skill))
	return entry
