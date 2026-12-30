class_name BuildCatalog extends VBoxContainer

# --- Constants ---

const GROUP: PackedScene = preload("res://components/ui/ui_catalog_group.tscn")
const TILE: PackedScene = preload("res://components/ui/ui_catalog_tile.tscn")

# --- Signals ---

signal entry_selected(id: String)

# --- Exports ---

@export var gem_case: bool = false

# --- State ---

var _entries: Dictionary[String, Entry] = {}
var _active_tile: CatalogTile
var _active_id: String = ""

class Entry extends RefCounted:
	# --- State ---

	var tint: Color = Color.WHITE
	var id: String
	var title: String
	var artwork: Texture2D
	var rarity: Constants.Rarity
	var section: int = -1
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
		if a.section != b.section:
			return a.section < b.section
		if a.price != b.price:
			return a.price < b.price
		return a.title.naturalnocasecmp_to(b.title) < 0)
	var group: CatalogGroup
	var previous: int = -1
	for entry: Entry in ordered:
		if group == null or (not gem_case and entry.section != previous):
			group = GROUP.instantiate() as CatalogGroup
			add_child(group)
			group.configure(SkillText.ELEMENT_NAMES[entry.section] if entry.section >= 0 and not gem_case else "", 3 if gem_case else 4)
			previous = entry.section
		var tile: CatalogTile = TILE.instantiate() as CatalogTile
		tile.custom_minimum_size = Vector2(112, 112)
		tile.theme_type_variation = &"BuildCatalogTile"
		tile.show_ownership = true
		group.add_entry(tile)
		if gem_case:
			tile.prepare_gem(entry.id, entry.tint)
		tile.pressed.connect(_on_tile_pressed.bind(entry.id, tile))
		entry.tiles.append(tile)


func refresh_entry(id: String, known: bool, equipped: bool, purchased: bool) -> void:
	var entry: Entry = _entries[id]
	for tile: CatalogTile in entry.tiles:
		tile.configure(entry.artwork, entry.title, not known, equipped, purchased, true, entry.rarity)
		if known and not gem_case:
			tile.artwork.self_modulate = entry.tint


func select_entry(id: String) -> void:
	for entry: Entry in _entries.values():
		for tile: CatalogTile in entry.tiles:
			tile.set_pressed_no_signal(entry.id == id)
			if gem_case:
				tile.highlight_gem(entry.id == id)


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

static func entry_from(content: BaseGameData) -> Entry:
	assert(content is ItemData or content is SkillData, "Build catalog requires an item or player skill: " + content.resource_path)
	var entry: Entry = Entry.new()
	entry.id = content.id
	if content is ItemData:
		var item: ItemData = content as ItemData
		entry.title = item.display_name
		entry.artwork = item.texture
		if item.slot in [Constants.EquipmentSlotKind.BODY, Constants.EquipmentSlotKind.FEET]:
			entry.tint = Crafting.COLORS[Crafting.affinity(item)]
		entry.rarity = item.rarity
		entry.price = item.price
	else:
		var skill: SkillData = content as SkillData
		entry.section = skill.element
		entry.title = skill.display_name
		entry.artwork = skill.icon_texture
		entry.rarity = skill.rarity
		entry.price = skill.price
	return entry
