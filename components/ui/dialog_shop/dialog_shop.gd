extends BaseDialog

const TILE: PackedScene = preload("res://components/ui/catalog_tile.tscn")

@export_enum("Вещи", "Навыки") var initial_tab: int = 0

var _selected_id: String = ""
var _buttons: Dictionary[String, CatalogTile] = {}
var _selection: ButtonGroup = ButtonGroup.new()


func _ready() -> void:
	%CloseButton.pressed.connect(func() -> void: close_dialog({}))
	%Tabs.set_tab_title(0, "Вещи")
	%Tabs.set_tab_title(1, "Навыки")
	%Tabs.set_tab_icon(0, preload("res://assets/battle/icons/rough/wardrobe.png"))
	%Tabs.set_tab_icon(1, preload("res://assets/battle/icons/rough/skills.png"))
	%ItemAction.pressed.connect(_activate_item)
	var items: Array[CosmeticData] = []
	items.assign(DR.cosmetics.values())
	items.sort_custom(func(a: CosmeticData, b: CosmeticData) -> bool: return a.price < b.price)
	for item: CosmeticData in items:
		var tile: CatalogTile = TILE.instantiate()
		tile.custom_minimum_size = Vector2(112, 112)
		tile.show_ownership = true
		tile.button_group = _selection
		%ItemGrid.add_child(tile)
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
	SB.profile_changed.connect(_refresh)
	select_tab(initial_tab)
	_refresh()
	%CloseButton.grab_focus()


func select_tab(index: int) -> void:
	%Tabs.current_tab = index


func select_item(id: String) -> void:
	_selected_id = id
	_refresh()


func _refresh() -> void:
	%ShopCoins.text = str(PD.profile.coins)
	%ShopStars.text = str(PD.profile.total_stars())
	for id: String in _buttons:
		var item: CosmeticData = DR.cosmetics[id]
		var owned: bool = PD.profile.owned_cosmetics.has(id)
		_buttons[id].configure(item.texture, item.display_name, not owned, PD.profile.equipped_cosmetics.get(item.slot) == id, owned)
		_buttons[id].set_pressed_no_signal(id == _selected_id)
	var selected: CosmeticData = DR.cosmetics[_selected_id]
	var owned: bool = PD.profile.owned_cosmetics.has(_selected_id)
	var equipped: bool = PD.profile.equipped_cosmetics.get(selected.slot) == _selected_id
	%ItemName.text = selected.display_name if owned else "???"
	%ItemIcon.texture = selected.texture
	%ItemIcon.self_modulate = Color.WHITE if owned else Color.BLACK
	%ItemIcon.material = null if owned else CatalogTile.CONCEALED
	%ItemDescription.text = selected.description if owned else ""
	%ItemDescription.visible = not %ItemDescription.text.is_empty()
	_show_bonus(%ItemHealth, selected.health_bonus, owned, "Здоровье")
	_show_bonus(%ItemAttack, selected.attack_bonus, owned, "Атака")
	_show_bonus(%ItemDefense, selected.defense_bonus, owned, "Защита")
	%ItemAction.text = ("Снять" if equipped else "Надеть") if owned else "Купить за %d" % selected.price
	%ItemAction.icon = null if owned else preload("res://assets/battle/icons/rough/coin.png")
	%ItemAction.accessibility_name = %ItemAction.text if owned else "Купить за %d монет" % selected.price
	var missing_coins: int = maxi(0, selected.price - PD.profile.coins)
	var missing_stars: int = maxi(0, selected.required_stars - PD.profile.total_stars())
	if not owned:
		if missing_stars > 0 and missing_coins > 0:
			%ItemAction.text = "Не хватает %d ★ и %d" % [missing_stars, missing_coins]
			%ItemAction.accessibility_name = "Не хватает %d звёзд и %d монет" % [missing_stars, missing_coins]
		elif missing_stars > 0:
			%ItemAction.text = "Не хватает %d" % missing_stars
			%ItemAction.icon = preload("res://assets/battle/icons/rough/star.png")
			%ItemAction.accessibility_name = "Не хватает %d звёзд" % missing_stars
		elif missing_coins > 0:
			%ItemAction.text = "Не хватает %d" % missing_coins
			%ItemAction.accessibility_name = "Не хватает %d монет" % missing_coins
	%ItemAction.disabled = not owned and (missing_coins > 0 or missing_stars > 0)
	var preview_items: Dictionary[int, String] = PD.profile.equipped_cosmetics.duplicate()
	preview_items[selected.slot] = _selected_id
	%PandaPreview.configure(preview_items, -1 if owned else selected.slot)
	var base: BattleData = DR.campaign.zones[0].encounter
	var current: Vector3i = Vector3i(base.player.max_health + EquipmentUtils.health(PD.profile, DR.cosmetics), base.hit_damage + EquipmentUtils.attack(PD.profile, DR.cosmetics), base.player.defense + EquipmentUtils.defense(PD.profile, DR.cosmetics))
	var previous: CosmeticData = DR.cosmetics.get(PD.profile.equipped_cosmetics.get(selected.slot, ""))
	var delta: Vector3i = Vector3i.ZERO
	if owned:
		delta = Vector3i(selected.health_bonus, selected.attack_bonus, selected.defense_bonus)
		if previous != null:
			delta -= Vector3i(previous.health_bonus, previous.attack_bonus, previous.defense_bonus)
	_show_stat(%EquipmentHealth, %HealthDelta, current.x, delta.x, owned, "Здоровье")
	_show_stat(%EquipmentAttack, %AttackDelta, current.y, delta.y, owned, "Атака")
	_show_stat(%EquipmentDefense, %DefenseDelta, current.z, delta.z, owned, "Защита")


func _show_bonus(value: Label, bonus: int, known: bool, stat_name: String) -> void:
	value.text = "%+d" % bonus if known else "???"
	value.get_parent().visible = not known or bonus != 0
	value.get_parent().tooltip_text = "%s: %s" % [stat_name, value.text]
	value.accessibility_name = value.get_parent().tooltip_text


func _show_stat(value: Label, change: Label, current: int, delta: int, known: bool, stat_name: String) -> void:
	value.text = str(current + delta) if known else str(current)
	change.text = ("+%d" % delta if delta > 0 else str(delta)) if known else "???"
	change.visible = not known or delta != 0
	value.accessibility_name = "%s после замены: %s" % [stat_name, value.text] if known else "%s сейчас: %s · бонус неизвестен" % [stat_name, value.text]
	change.accessibility_name = "%s: изменение %s" % [stat_name, change.text]
	value.get_parent().get_parent().tooltip_text = value.accessibility_name
	var color: Color = Color(0.4, 0.49, 0.4)
	if known and delta != 0:
		color = Color(0.2, 0.48, 0.27) if delta > 0 else Color(0.7, 0.24, 0.2)
	change.add_theme_color_override("font_color", color)


func _activate_item() -> void:
	var item: CosmeticData = DR.cosmetics[_selected_id]
	if not PD.profile.owned_cosmetics.has(item.id):
		SB.cosmetic_purchase_requested.emit(item.id)
	elif PD.profile.equipped_cosmetics.get(item.slot) == item.id:
		SB.cosmetic_unequip_requested.emit(item.slot)
	else:
		SB.cosmetic_equip_requested.emit(item.id)
