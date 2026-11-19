extends BaseDialog

# --- Constants ---

const TILE: PackedScene = preload("res://components/ui/catalog_tile.tscn")
const GROUP: PackedScene = preload("res://components/ui/catalog_group.tscn")

# --- Exports ---

@export_enum("Вещи", "Навыки") var initial_tab: int = 0

# --- @onready ---

@onready var close_button: Button = %CloseButton
@onready var tabs: TabContainer = %Tabs
@onready var item_action: Button = %ItemAction
@onready var item_groups: VBoxContainer = %ItemGroups
@onready var catalog_scroll: ScrollContainer = %CatalogScroll
@onready var shop_coins: Label = %ShopCoins
@onready var shop_stars: Label = %ShopStars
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
@onready var item_summoning: SkillParameter = %ItemSummoning
@onready var equipment_magic: EquipmentStatRow = %EquipmentMagic
@onready var equipment_summoning: EquipmentStatRow = %EquipmentSummoning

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
	_add_group("", "Общее")
	for zone: ZoneData in DR.campaign.zones:
		_add_group(zone.id, zone.display_name)
	var items: Array[CosmeticData] = []
	items.assign(DR.cosmetics.values())
	items.sort_custom(func(a: CosmeticData, b: CosmeticData) -> bool: return a.price < b.price)
	for item: CosmeticData in items:
		var tile: CatalogTile = TILE.instantiate()
		tile.custom_minimum_size = Vector2(112, 112)
		tile.show_ownership = true
		tile.button_group = _selection
		_groups[ProgressionUtils.zone_id(item, DR.campaign)].add_entry(tile)
		tile.pressed.connect(select_item.bind(item.id))
		_buttons[item.id] = tile
	_selected_id = items[0].id
	for item: CosmeticData in items:
		if PD.profile.owned_cosmetics.has(item.id):
			_selected_id = item.id
			break
	for slot: int in [Constants.CosmeticSlot.HAND, Constants.CosmeticSlot.HEAD]:
		var equipped_id: String = PD.profile.equipped_cosmetics.get(slot, "")
		if _buttons.has(equipped_id):
			_selected_id = equipped_id
			break
	SB.profile_changed.connect(_on_profile_changed)
	select_tab(initial_tab)
	_refresh()
	close_button.grab_focus()
	_scroll_to_selection.call_deferred()


# --- Handlers ---

func _on_profile_changed() -> void:
	if is_inside_tree() and not _closing:
		_refresh()


func _on_item_action_pressed() -> void:
	var item: CosmeticData = DR.cosmetics[_selected_id]
	if not PD.profile.owned_cosmetics.has(item.id):
		SB.cosmetic_purchase_requested.emit(item.id)
	elif PD.profile.equipped_cosmetics.get(item.slot) == item.id:
		SB.cosmetic_unequip_requested.emit(item.slot)
	else:
		SB.cosmetic_equip_requested.emit(item.id)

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
	catalog_scroll.ensure_control_visible(_groups[ProgressionUtils.zone_id(DR.cosmetics[_selected_id], DR.campaign)].heading)
	catalog_scroll.ensure_control_visible(_buttons[_selected_id])


func _refresh() -> void:
	shop_coins.text = str(PD.profile.coins)
	shop_stars.text = str(PD.profile.total_stars())
	for id: String in _buttons:
		var item: CosmeticData = DR.cosmetics[id]
		var item_owned: bool = PD.profile.owned_cosmetics.has(id)
		var item_known: bool = item_owned or PD.profile.is_content_unlocked(item, DR.campaign)
		_buttons[id].configure(item.texture, item.display_name, not item_known,
			PD.profile.equipped_cosmetics.get(item.slot) == id, item_owned, true)
		_buttons[id].set_pressed_no_signal(id == _selected_id)
	var selected: CosmeticData = DR.cosmetics[_selected_id]
	var owned: bool = PD.profile.owned_cosmetics.has(_selected_id)
	var equipped: bool = PD.profile.equipped_cosmetics.get(selected.slot) == _selected_id
	var unlocked: bool = owned or PD.profile.is_content_unlocked(selected, DR.campaign)
	item_name.text = selected.display_name
	item_icon.texture = selected.texture
	item_icon.material = null if unlocked else CatalogTile.CONCEALED
	item_description.text = "" if unlocked else ProgressionUtils.unlock_text(selected, DR.campaign)
	item_description.visible = not item_description.text.is_empty()
	_show_bonus(item_health_stat, item_health, selected.health_bonus, unlocked, "Здоровье")
	_show_bonus(item_attack_stat, item_attack, selected.attack_bonus, unlocked, "Сила")
	_show_bonus(item_defense_stat, item_defense, selected.defense_bonus, unlocked, "Защита")
	_show_secondary_bonus(item_magic, Constants.CombatStat.MAGIC, selected.magic_bonus, unlocked)
	_show_secondary_bonus(item_summoning, Constants.CombatStat.SUMMONING, selected.summoning_bonus, unlocked)
	item_action.text = ("Снять" if equipped else "Надеть") if owned else "Купить за %d" % selected.price
	item_action.icon = null if owned else preload("res://assets/battle/icons/rough/coin.png")
	item_action.accessibility_name = item_action.text if owned else "Купить за %d монет" % selected.price
	var missing_coins: int = maxi(0, selected.price - PD.profile.coins)
	item_action.visible = unlocked
	item_action.tooltip_text = "Не хватает %d монет" % missing_coins if not owned and missing_coins > 0 else ""
	item_action.disabled = not owned and (missing_coins > 0 or not unlocked)
	var preview_items: Dictionary[int, String] = PD.profile.equipped_cosmetics.duplicate()
	preview_items[selected.slot] = _selected_id
	panda_preview.configure(preview_items, -1 if unlocked else selected.slot)
	var base: BattleData = DR.campaign.zones[0].encounter
	var current: Vector3i = Vector3i(base.player.max_health + EquipmentUtils.health(PD.profile, DR.cosmetics), base.hit_damage + EquipmentUtils.attack(PD.profile, DR.cosmetics), base.player.defense + EquipmentUtils.defense(PD.profile, DR.cosmetics))
	var previous: CosmeticData = DR.cosmetics.get(PD.profile.equipped_cosmetics.get(selected.slot, ""))
	var delta: Vector3i = Vector3i.ZERO
	delta = Vector3i(selected.health_bonus, selected.attack_bonus, selected.defense_bonus)
	if previous != null:
		delta -= Vector3i(previous.health_bonus, previous.attack_bonus, previous.defense_bonus)
	equipment_health_stat.configure("Здоровье", preload("res://assets/battle/icons/rough/heart.png"),
		current.x, delta.x, unlocked)
	equipment_attack_stat.configure("Сила", SkillText.stat_icon(Constants.CombatStat.STRENGTH),
		current.y, delta.y, unlocked)
	equipment_defense_stat.configure("Защита", preload("res://assets/battle/icons/rough/defense.png"),
		current.z, delta.z, unlocked)
	equipment_magic.configure("Магия", SkillText.stat_icon(Constants.CombatStat.MAGIC),
		base.player.magic + EquipmentUtils.magic(PD.profile, DR.cosmetics),
		selected.magic_bonus - (previous.magic_bonus if previous != null else 0), unlocked)
	equipment_summoning.configure("Призыв", SkillText.stat_icon(Constants.CombatStat.SUMMONING),
		base.player.summoning + EquipmentUtils.summoning(PD.profile, DR.cosmetics),
		selected.summoning_bonus - (previous.summoning_bonus if previous != null else 0), unlocked)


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
