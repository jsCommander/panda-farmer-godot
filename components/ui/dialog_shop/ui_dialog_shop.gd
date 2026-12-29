class_name ShopDialog extends BaseDialog

# --- Exports ---

@export_enum("Вещи", "Навыки") var initial_tab: int = 0

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var close_button: Button = %CloseButton
@onready var tabs: TabContainer = %Tabs
@onready var loadout: SkillLoadout = %LoadoutPanel
@onready var item_action: Button = %ItemAction
@onready var item_growth: HBoxContainer = %ItemGrowth
@onready var item_level_title: Label = %ItemLevel
@onready var item_experience_bar: ProgressBar = %ItemExperienceBar
@onready var item_groups: BuildCatalog = %ItemGroups
@onready var catalog_scroll: ScrollContainer = %CatalogScroll
@onready var shop_money: Label = %ShopMoney
@onready var item_name: Label = %ItemName
@onready var item_icon: TextureRect = %ItemIcon
@onready var item_rarity_frame: RarityFrame = %ItemRarityFrame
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


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(func() -> void: close_dialog({}))
	tabs.set_tab_title(0, "Вещи")
	tabs.set_tab_title(1, "Навыки")
	tabs.set_tab_icon(0, preload("res://assets/images/icons/rough/wardrobe.png"))
	tabs.set_tab_icon(1, preload("res://assets/images/icons/rough/skills.png"))
	item_action.pressed.connect(_on_item_action_pressed)
	item_experience_bar.max_value = Constants.EQUIPMENT_LEVEL_XP
	item_groups.entry_selected.connect(select_item)
	SB.player_changed.connect(_on_player_changed)
	select_tab(initial_tab)
	tabs.tab_changed.connect(_on_tab_changed)
	_on_tab_changed(tabs.current_tab)


# --- Handlers ---

func _on_player_changed() -> void:
	if is_visible_in_tree() and not _closing:
		_refresh()


func _on_tab_changed(index: int) -> void:
	if index == 0 and _selected_id.is_empty():
		_build_item_catalog()
		_scroll_to_selection.call_deferred()
	_refresh()


func _on_item_action_pressed() -> void:
	var item: ItemData = DR.item_by_id(_selected_id)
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

func set_data(data: Dictionary) -> void:
	var tab: int = data.get("tab", initial_tab)
	if tabs.current_tab == tab:
		_refresh()
	else:
		select_tab(tab)
	close_button.grab_focus()


func select_tab(index: int) -> void:
	tabs.current_tab = index


func select_item(id: String) -> void:
	_selected_id = id
	_refresh()
	_scroll_to_selection.call_deferred()


# --- Private ---

func _build_item_catalog() -> void:
	var entries: Array[BuildCatalog.Entry] = []
	for id: String in DR.item_ids():
		entries.append(BuildCatalog.entry_from(DR.item_by_id(id)))
	entries.sort_custom(func(a: BuildCatalog.Entry, b: BuildCatalog.Entry) -> bool: return a.price < b.price)
	item_groups.configure(entries)
	_selected_id = entries[0].id
	for entry: BuildCatalog.Entry in entries:
		if PD.campaign.owned_item_ids.has(entry.id):
			_selected_id = entry.id
			break
	# Prefer the hand item, preserving the catalog's initial selection.
	for kind: int in [Constants.EquipmentSlotKind.HAND, Constants.EquipmentSlotKind.HEAD]:
		var slot: EquipmentSlotData = PD.player.equipment_slot_for_kind(kind)
		var equipped_id: String = slot.item_id if slot != null else ""
		if item_groups.has_entry(equipped_id):
			_selected_id = equipped_id
			break


func _scroll_to_selection() -> void:
	for frame: int in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	catalog_scroll.ensure_control_visible(item_groups.entry_control(_selected_id))


func _refresh() -> void:
	shop_money.text = str(PD.player.money)
	if tabs.current_tab != 0 or _selected_id.is_empty():
		return
	for id: String in item_groups.entry_ids():
		var item_owned: bool = PD.campaign.owned_item_ids.has(id)
		var item_known: bool = item_owned or PD.campaign.unlocked_item_ids.has(id)
		item_groups.refresh_entry(id, item_known, PD.player.is_item_equipped(id), item_owned)
	item_groups.select_entry(_selected_id)
	var selected: ItemData = DR.item_by_id(_selected_id)
	var owned: bool = PD.campaign.owned_item_ids.has(_selected_id)
	var equipped: bool = PD.player.is_item_equipped(_selected_id)
	var unlocked: bool = owned or PD.campaign.is_content_unlocked(selected)
	item_name.text = selected.display_name
	item_icon.texture = selected.texture
	item_icon.material = null if unlocked else CatalogTile.CONCEALED
	item_rarity_frame.configure(selected.rarity, unlocked)
	item_description.text = selected.description if unlocked else ProgressionUtils.unlock_text(selected, PD.campaign)
	if unlocked and selected.basic_attack != null:
		var attack: SkillData = selected.basic_attack
		item_description.text = "%s: %s\n%s" % [attack.display_name, attack.description, selected.description]
	var item_level: int = PD.player.equipment_level(selected.id)
	_refresh_growth(selected.id, item_level, selected.earns_experience and owned)
	var health: int = selected.health_at_level(item_level)
	var strength: int = selected.strength_bonus + selected.growth_bonus(Constants.CombatStat.STRENGTH, item_level)
	var defense: int = selected.physical_defense_bonus + selected.growth_bonus(Constants.CombatStat.PHYSICAL_DEFENSE, item_level)
	var magic_defense: int = selected.magic_defense_bonus + selected.growth_bonus(Constants.CombatStat.MAGIC_DEFENSE, item_level)
	var magic: int = selected.magic_bonus + selected.growth_bonus(Constants.CombatStat.MAGIC, item_level)
	item_description.visible = not item_description.text.is_empty()
	_show_bonus(item_health_stat, item_health, health, unlocked, "Здоровье")
	_show_bonus(item_attack_stat, item_attack, strength, unlocked, "Сила")
	_show_bonus(item_defense_stat, item_defense, defense, unlocked, "Физическая защита")
	_show_secondary_bonus(item_magic_defense, Constants.CombatStat.MAGIC_DEFENSE, magic_defense, unlocked)
	_show_secondary_bonus(item_magic, Constants.CombatStat.MAGIC, magic, unlocked)
	var price: int = selected.price
	item_action.text = ("Снять" if equipped else "Надеть") if owned else "Купить за %d" % price
	item_action.icon = null if owned else preload("res://assets/images/icons/rough/coin.png")
	item_action.accessibility_name = item_action.text if owned else "Купить за %d монет" % price
	var missing_money: int = maxi(0, price - PD.player.money)
	item_action.visible = unlocked
	item_action.accessibility_description = "Не хватает %d монет" % missing_money if not owned and missing_money > 0 else ""
	var target: EquipmentSlotData = PD.player.equipment_slot_for_kind(selected.slot)
	item_action.disabled = target == null or (not owned and (missing_money > 0 or not unlocked))
	var preview_items: Dictionary[int, String] = PD.player.equipped_items()
	preview_items[selected.slot] = _selected_id
	panda_preview.configure(preview_items, -1 if unlocked else selected.slot)
	var stats: CharacterData = PD.effective_stats
	var current: Vector3i = Vector3i(stats.value("max_health"), stats.value("strength"), stats.value("physical_defense"))
	var previous: ItemData = DR.item_by_id(target.item_id) if target != null else null
	var delta: Vector3i = Vector3i.ZERO
	delta = Vector3i(health, strength, defense)
	var previous_magic: int = 0
	var previous_magic_defense: int = 0
	if previous != null:
		var previous_level: int = PD.player.equipment_level(previous.id)
		delta -= Vector3i(previous.health_at_level(previous_level),
			previous.strength_bonus + previous.growth_bonus(Constants.CombatStat.STRENGTH, previous_level),
			previous.physical_defense_bonus + previous.growth_bonus(Constants.CombatStat.PHYSICAL_DEFENSE, previous_level))
		previous_magic = previous.magic_bonus + previous.growth_bonus(Constants.CombatStat.MAGIC, previous_level)
		previous_magic_defense = previous.magic_defense_bonus + previous.growth_bonus(Constants.CombatStat.MAGIC_DEFENSE, previous_level)
	equipment_health_stat.configure("Здоровье", preload("res://assets/images/icons/rough/heart.png"),
		current.x, delta.x, unlocked)
	equipment_attack_stat.configure("Сила", SkillText.stat_icon(Constants.CombatStat.STRENGTH),
		current.y, delta.y, unlocked)
	equipment_defense_stat.configure("Физическая защита", preload("res://assets/images/icons/rough/defense.png"),
		current.z, delta.z, unlocked)
	equipment_magic_defense.configure("Магическая защита", SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE),
		stats.magic_defense, magic_defense - previous_magic_defense, unlocked)
	equipment_magic.configure("Интеллект", SkillText.stat_icon(Constants.CombatStat.MAGIC),
		stats.value("magic"),
		magic - previous_magic, unlocked)


func _refresh_growth(id: String, level: int, show_progress: bool) -> void:
	item_growth.visible = show_progress
	if not show_progress:
		return
	var experience: int = PD.player.equipment_experience.get(id, 0)
	var progress: int = experience % Constants.EQUIPMENT_LEVEL_XP
	item_level_title.text = ProgressionUtils.experience_label(level, progress, Constants.EQUIPMENT_LEVEL_XP)
	item_experience_bar.value = progress
	item_experience_bar.accessibility_name = "Прогресс до следующего уровня"


func _show_secondary_bonus(row: SkillParameter, stat: Constants.CombatStat, bonus: int, known: bool = true) -> void:
	var value: String = "%+d" % bonus if known else "?"
	row.configure({"icon": SkillText.stat_icon(stat), "value": value,
		"meaning": SkillText.stat_name(stat) + ": " + value, "effect_id": "", "metric": "stat"})
	row.visible = not known or bonus != 0


func _show_bonus(row: Control, value: Label, bonus: int, known: bool, stat_name: String) -> void:
	value.text = "%+d" % bonus if known else "?"
	row.visible = not known or bonus != 0
	value.accessibility_name = "%s: %s" % [stat_name, value.text]
