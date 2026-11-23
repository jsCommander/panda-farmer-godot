extends BaseDialog

# --- Constants ---

const TILE: PackedScene = preload("res://components/ui/ui_catalog_tile.tscn")
const GROUP: PackedScene = preload("res://components/ui/ui_catalog_group.tscn")

# --- Exports ---

@export_enum("Вещи", "Навыки") var initial_tab: int = 0

# --- @onready ---

@onready var close_button: Button = %CloseButton
@onready var tabs: TabContainer = %Tabs
@onready var item_action: Button = %ItemAction
@onready var item_groups: VBoxContainer = %ItemGroups
@onready var catalog_scroll: ScrollContainer = %CatalogScroll
@onready var shop_money: Label = %ShopMoney
@onready var item_name: Label = %ItemName
@onready var item_icon: TextureRect = %ItemIcon
@onready var item_description: Label = %ItemDescription
@onready var item_health: Label = %ItemHealth
@onready var item_attack: Label = %ItemAttack
@onready var item_defense: Label = %ItemDefense
@onready var panda_preview: EquipmentPreview = %PandaPreview
@onready var item_health_stat: HBoxContainer = %ItemHealthStat
@onready var item_attack_stat: HBoxContainer = %ItemAttackStat
@onready var item_defense_stat: HBoxContainer = %ItemDefenseStat
@onready var equipment_health_stat: EquipmentStatRow = %EquipmentHealthStat
@onready var equipment_attack_stat: EquipmentStatRow = %EquipmentAttackStat
@onready var equipment_defense_stat: EquipmentStatRow = %EquipmentDefenseStat
@onready var item_magic: SkillParameter = %ItemMagic
@onready var equipment_magic: EquipmentStatRow = %EquipmentMagic
@onready var equipment_magic_defense: EquipmentStatRow = %EquipmentMagicDefense
@onready var item_magic_defense: SkillParameter = %ItemMagicDefense

# --- State ---

var _selected_id: String = ""
var _buttons: Dictionary[String, CatalogTile] = {}
var _groups: Dictionary[String, CatalogGroup] = {}
var _selection: ButtonGroup = ButtonGroup.new()


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(func() -> void: close_dialog({}))
	tabs.set_tab_title(0, "Вещи")
	tabs.set_tab_title(1, "Навыки")
	tabs.set_tab_icon(0, preload("res://assets/battle/icons/rough/wardrobe.png"))
	tabs.set_tab_icon(1, preload("res://assets/battle/icons/rough/skills.png"))
	item_action.pressed.connect(_on_item_action_pressed)
	for zone: ZoneData in DR.campaign.zones:
		_add_group(zone.id, zone.display_name)
	var items: Array[ItemData] = []
	items.assign(DR.items.values())
	items.sort_custom(func(a: ItemData, b: ItemData) -> bool: return a.price < b.price)
	for item: ItemData in items:
		var tile: CatalogTile = TILE.instantiate()
		tile.custom_minimum_size = Vector2(112, 112)
		tile.show_ownership = true
		tile.button_group = _selection
		_groups[ProgressionUtils.zone_id(item, DR.campaign)].add_entry(tile)
		tile.pressed.connect(select_item.bind(item.id))
		_buttons[item.id] = tile
	_selected_id = items[0].id
	for item: ItemData in items:
		if PD.campaign.owned_item_ids.has(item.id):
			_selected_id = item.id
			break
	# Prefer the hand item, preserving the catalog's initial selection.
	for kind: int in [Constants.EquipmentSlotKind.HAND, Constants.EquipmentSlotKind.HEAD]:
		var slot: EquipmentSlotData = PD.player.equipment_slot_for_kind(kind)
		var equipped_id: String = slot.item_id if slot != null else ""
		if _buttons.has(equipped_id):
			_selected_id = equipped_id
			break
	SB.player_changed.connect(_on_player_changed)
	select_tab(initial_tab)
	_refresh()
	close_button.grab_focus()
	_scroll_to_selection.call_deferred()


# --- Handlers ---

func _on_player_changed() -> void:
	if is_inside_tree() and not _closing:
		_refresh()


func _on_item_action_pressed() -> void:
	var item: ItemData = DR.items[_selected_id]
	var slot: EquipmentSlotData = PD.player.equipment_slot_for_kind(item.slot)
	if slot == null:
		return
	if not PD.campaign.owned_item_ids.has(item.id):
		SB.item_purchase_requested.emit(item.id, slot.id)
	elif slot.item_id == item.id:
		SB.item_unequip_requested.emit(slot.id)
	else:
		SB.item_equip_requested.emit(item.id, slot.id)

# --- Public ---

func select_tab(index: int) -> void:
	tabs.current_tab = index


func select_item(id: String) -> void:
	_selected_id = id
	_refresh()
	_scroll_to_selection.call_deferred()


# --- Private ---

func _add_group(id: String, title: String) -> void:
	var group: CatalogGroup = GROUP.instantiate()
	item_groups.add_child(group)
	group.configure(title, 4)
	_groups[id] = group


func _scroll_to_selection() -> void:
	for frame: int in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	catalog_scroll.ensure_control_visible(_groups[ProgressionUtils.zone_id(DR.items[_selected_id], DR.campaign)].heading)
	catalog_scroll.ensure_control_visible(_buttons[_selected_id])


func _refresh() -> void:
	shop_money.text = str(PD.player.money)
	for id: String in _buttons:
		var item: ItemData = DR.items[id]
		var item_owned: bool = PD.campaign.owned_item_ids.has(id)
		var item_known: bool = item_owned or PD.campaign.is_content_unlocked(item)
		_buttons[id].configure(item.texture, item.display_name, not item_known,
			PD.player.is_item_equipped(id), item_owned, true)
		_buttons[id].set_pressed_no_signal(id == _selected_id)
	var selected: ItemData = DR.items[_selected_id]
	var owned: bool = PD.campaign.owned_item_ids.has(_selected_id)
	var equipped: bool = PD.player.is_item_equipped(_selected_id)
	var unlocked: bool = owned or PD.campaign.is_content_unlocked(selected)
	item_name.text = selected.display_name
	item_icon.texture = selected.texture
	item_icon.material = null if unlocked else CatalogTile.CONCEALED
	item_description.text = selected.description if unlocked else ProgressionUtils.unlock_text(selected, DR.campaign)
	item_description.visible = not item_description.text.is_empty()
	_show_bonus(item_health_stat, item_health, selected.health_bonus, unlocked, "Здоровье")
	_show_bonus(item_attack_stat, item_attack, selected.strength_bonus, unlocked, "Сила")
	_show_bonus(item_defense_stat, item_defense, selected.physical_defense_bonus, unlocked, "Физическая защита")
	_show_secondary_bonus(item_magic_defense, Constants.CombatStat.MAGIC_DEFENSE, selected.magic_defense_bonus, unlocked)
	_show_secondary_bonus(item_magic, Constants.CombatStat.MAGIC, selected.magic_bonus, unlocked)
	item_action.text = ("Снять" if equipped else "Надеть") if owned else "Купить за %d" % selected.price
	item_action.icon = null if owned else preload("res://assets/battle/icons/rough/coin.png")
	item_action.accessibility_name = item_action.text if owned else "Купить за %d монет" % selected.price
	var missing_money: int = maxi(0, selected.price - PD.player.money)
	item_action.visible = unlocked
	item_action.tooltip_text = "Не хватает %d монет" % missing_money if not owned and missing_money > 0 else ""
	var target: EquipmentSlotData = PD.player.equipment_slot_for_kind(selected.slot)
	item_action.disabled = target == null or (not owned and (missing_money > 0 or not unlocked))
	var preview_items: Dictionary[int, String] = PD.player.equipped_items()
	preview_items[selected.slot] = _selected_id
	panda_preview.configure(preview_items, -1 if unlocked else selected.slot)
	var stats: CharacterData = PD.effective_stats
	var current: Vector3i = Vector3i(stats.value("max_health"), stats.value("strength"), stats.value("physical_defense"))
	var previous: ItemData = DR.items.get(target.item_id) if target != null else null
	var delta: Vector3i = Vector3i.ZERO
	delta = Vector3i(selected.health_bonus, selected.strength_bonus, selected.physical_defense_bonus)
	if previous != null:
		delta -= Vector3i(previous.health_bonus, previous.strength_bonus, previous.physical_defense_bonus)
	equipment_health_stat.configure("Здоровье", preload("res://assets/battle/icons/rough/heart.png"),
		current.x, delta.x, unlocked)
	equipment_attack_stat.configure("Сила", SkillText.stat_icon(Constants.CombatStat.STRENGTH),
		current.y, delta.y, unlocked)
	equipment_defense_stat.configure("Физическая защита", preload("res://assets/battle/icons/rough/defense.png"),
		current.z, delta.z, unlocked)
	equipment_magic_defense.configure("Магическая защита", SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE),
		stats.magic_defense, selected.magic_defense_bonus - (previous.magic_defense_bonus if previous != null else 0), unlocked)
	equipment_magic.configure("Интеллект", SkillText.stat_icon(Constants.CombatStat.MAGIC),
		stats.value("magic"),
		selected.magic_bonus - (previous.magic_bonus if previous != null else 0), unlocked)


func _show_secondary_bonus(row: SkillParameter, stat: Constants.CombatStat, bonus: int, known: bool = true) -> void:
	var value: String = "%+d" % bonus if known else "?"
	row.configure({"icon": SkillText.stat_icon(stat), "value": value,
		"meaning": SkillText.stat_name(stat) + ": " + value, "effect_id": "", "metric": "stat"})
	row.visible = not known or bonus != 0


func _show_bonus(row: Control, value: Label, bonus: int, known: bool, stat_name: String) -> void:
	value.text = "%+d" % bonus if known else "?"
	row.visible = not known or bonus != 0
	row.tooltip_text = "%s: %s" % [stat_name, value.text]
	value.accessibility_name = row.tooltip_text
