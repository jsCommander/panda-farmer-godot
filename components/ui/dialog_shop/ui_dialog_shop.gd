class_name ShopDialog extends BaseDialog

# --- Constants ---

const Shipyard = preload("res://components/ui/ui_shipyard.gd")

# --- Exports ---

@export_enum("Вещи", "Навыки", "Рецепты") var initial_tab: int = 0

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var close_button: Button = %CloseButton
@onready var captain: Control = %Captain
@onready var yard: Shipyard = %Shipyard
@onready var orders: Label = %Orders
@onready var accept: Button = %Accept
@onready var lesson: Label = %Lesson
@onready var camp: PandaCamp = %Camp
@onready var pen: PetPen = %PetPen
@onready var back: Button = %Back
@onready var blank_map: TextureRect = %BlankMap
@onready var content_view: Control = %Content
@onready var dusk: TextureRect = %Dusk
@onready var chest_art: Control = %ChestArt
@onready var gem_note: TextureRect = %GemNote
@onready var recipe_paper: TextureRect = %RecipePaper
@onready var empty_chest: Label = %EmptyChest
@onready var notes: TextureRect = %Notes
@onready var item_section: PanelContainer = %ItemSection
@onready var sparks: CPUParticles2D = %Sparks
@onready var tabs: TabContainer = %Tabs
@onready var recipes: ItemList = %Recipes
@onready var recipe_hint: Label = %RecipeHint
@onready var loadout: SkillLoadout = %LoadoutPanel
@onready var item_action: Button = %ItemAction
@onready var item_growth: HBoxContainer = %ItemGrowth
@onready var item_level_title: Label = %ItemLevel
@onready var item_experience_bar: ProgressBar = %ItemExperienceBar
@onready var item_groups: BuildCatalog = %ItemGroups
@onready var catalog_scroll: ScrollContainer = %CatalogScroll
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
var _deck_orders_given: bool = false
var _from_forge: bool = false


# --- Lifecycle ---

func _ready() -> void:
	close_button.pressed.connect(_on_exit)
	accept.pressed.connect(_on_accept)
	yard.returned.connect(_on_dismiss)
	yard.changed.connect(camp.refresh_crew)
	camp.opened.connect(_on_station)
	camp.pet_room.visibility_changed.connect(_on_room_changed)
	back.pressed.connect(_on_return)
	item_action.pressed.connect(_on_item_action_pressed)
	item_experience_bar.max_value = Constants.EQUIPMENT_LEVEL_XP
	item_groups.entry_selected.connect(select_item)
	SB.player_changed.connect(_on_player_changed)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		if captain.visible or yard.visible:
			get_viewport().set_input_as_handled()
			if yard.visible:
				_on_dismiss()
			return
		if not back.visible:
			get_viewport().set_input_as_handled()
			_on_exit()
			return
	if back.visible and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_on_return()
		return
	super._unhandled_key_input(event)


# --- Handlers ---

func _on_room_changed() -> void:
	var inside: bool = camp.pet_room.visible
	close_button.text = "На палубу" if inside else "На остров"
	close_button.visible = inside or not PD.campaign.first_landing
	_update_lesson()

func _on_exit() -> void:
	if camp.pet_room.visible:
		camp.enter_deck()
	elif PD.campaign.first_landing and not PD.ready_to_land():
		_update_lesson()
	else:
		camp.area.walk_to_gangway()


func _on_accept() -> void:
	_on_dismiss()
	_update_lesson()


func _on_dismiss() -> void:
	captain.hide()
	yard.hide()
	camp.area.frame_dialog(false)
	camp.process_mode = Node.PROCESS_MODE_INHERIT
	close_button.show()


func _on_station(station: WalkArea.Place) -> void:
	match station:
		PandaCamp.Station.GANGWAY:
			close_dialog({"land": true})
		PandaCamp.Station.DOOR:
			_on_exit()
		PandaCamp.Station.CHEST:
			if PD.campaign.first_landing:
				SB.twig_requested.emit()
			select_tab(station)
		PandaCamp.Station.MAGIC:
			if PD.campaign.first_landing and not PD.player.is_item_equipped(PlayerData.TWIG.id):
				_show_captain()
			else:
				select_tab(station)
		PandaCamp.Station.CAPTAIN:
			_show_captain()
		PandaCamp.Station.HELM:
			if not PD.campaign.has_chart():
				camp.hide()
				lesson.hide()
				close_button.hide()
				blank_map.show()
				back.text = "На палубу"
				back.show()
				create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(
					blank_map, "scale", Vector2.ONE, 0.55).from(Vector2(0.035, 0.78))
			else:
				close_dialog({"sail": true, "location": camp.area.location})
		PandaCamp.Station.MERCHANT, PandaCamp.Station.SMITH:
			close_dialog({"workshop": station, "location": camp.area.passage_return(station)})
		PandaCamp.Station.PETS:
			back.text = "К тренеру" if camp.pet_room.visible else "На палубу"
			lesson.hide()
			camp.hide()
			close_button.hide()
			back.show()
			pen.visit()
		_:
			select_tab(station)


func _on_return() -> void:
	blank_map.hide()
	if _from_forge:
		close_dialog({})
		return
	lesson.hide()
	pen.hide()
	content_view.hide()
	back.hide()
	close_button.show()
	dusk.modulate = Color.WHITE
	camp.resume()
	_on_room_changed()
	if PD.campaign.first_landing and PD.ready_to_land() and not _deck_orders_given:
		_show_captain()


func _on_player_changed() -> void:
	if is_visible_in_tree() and not _closing:
		if lesson.visible:
			_update_lesson()
		_refresh()
		if content_view.visible:
			sparks.position = Vector2(280, 475) if tabs.current_tab == 0 else Vector2(260, 440)
			sparks.restart()


func _on_tab_changed(index: int) -> void:
	if index == 2:
		recipes.clear()
		var bag: CampaignData = PD.campaign
		var supply: Array[String] = []
		for key: String in bag.stock:
			if bag.stock[key] > 0:
				supply.append("%s × %d" % [Crafting.label(key), bag.stock[key]])
		recipe_hint.text = "В запасе: " + " · ".join(supply) if not supply.is_empty() else ""
		if bag.recipes.is_empty():
			recipe_hint.text += ("\n" if not supply.is_empty() else "") + "За первым рецептом загляни к слону."
		recipe_hint.visible = not recipe_hint.text.is_empty()
		for id: String in bag.recipes:
			var content: BaseGameData = PD.recipe_content(id)
			var entry: BuildCatalog.Entry = BuildCatalog.entry_from(content)
			var cost: String = "Создано"
			if PD.can_forge(content):
				var rank: int = PD.next_rank(content)
				cost = ("↑ " if rank else "") + Crafting.cost_text(content, rank)
			var row: int = recipes.add_item(entry.title + "    —    " + cost, entry.artwork, false)
			recipes.set_item_icon_modulate(row, entry.tint)
	if index == 0:
		_build_item_catalog()
		_scroll_to_selection.call_deferred()
	_refresh()


func _on_item_action_pressed() -> void:
	var item: ItemData = DR.item_by_id(_selected_id)
	var slot: EquipmentSlotData = PD.player.equipment_slot_for_kind(item.slot)
	if slot == null:
		return
	if not PD.campaign.owned_item_ids.has(item.id):
		return
	elif slot.item_id == item.id:
		SB.item_unequip_requested.emit(slot.id)
	else:
		SB.item_equip_requested.emit(item.id, slot.id)
		if PD.campaign.first_landing and PD.player.is_item_equipped(PlayerData.TWIG.id):
			_on_return()
			_show_captain()


# --- Public ---

func close_dialog(data: Dictionary) -> void:
	if PD.campaign.first_landing:
		if not data.get("land", false) or captain.visible or camp.pet_room.visible or not PD.ready_to_land():
			return
		SB.first_landing_requested.emit()
		if PD.campaign.first_landing:
			return
	super.close_dialog(data)


func set_data(data: Dictionary) -> void:
	if data.has("equipment"):
		_from_forge = true
		select_tab(data.equipment)
		back.text = "В кузницу"
		var id: String = data.get("crafted", "")
		if not id.is_empty():
			if data.equipment == PandaCamp.Station.CHEST:
				select_item(id)
			else:
				loadout.select_crafted(DR.skill_by_id(id))
		return
	if PD.campaign.first_landing:
		_show_captain()
		return
	if data.has("location"):
		camp.area.arrive(data.location)
	if data.has("tab") or initial_tab != 0:
		select_tab(data.get("tab", initial_tab))


func select_tab(index: int) -> void:
	back.text = "На палубу"
	camp.hide()
	close_button.hide()
	back.show()
	dusk.modulate = Color(0.52,0.46,0.61)
	chest_art.visible = index == PandaCamp.Station.CHEST
	gem_note.visible = index == PandaCamp.Station.MAGIC
	recipe_paper.visible = index == PandaCamp.Station.RECIPES
	tabs.offset_left = 280.0 if recipe_paper.visible else 70.0
	tabs.offset_right = 1640.0 if recipe_paper.visible else 1838.0
	tabs.current_tab = index
	content_view.show()
	_on_tab_changed(index)
	_update_lesson()
	var reveal: Tween = create_tween().set_parallel()
	reveal.tween_property(content_view, "scale", Vector2.ONE, 0.24).from(Vector2(0.78, 0.88)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	reveal.tween_property(content_view, "modulate:a", 1.0, 0.16).from(0.0)


func select_item(id: String) -> void:
	assert(item_groups.has_entry(id), "Выбирай только полученные предметы из сундука.")
	_selected_id = id
	_refresh()
	_scroll_to_selection.call_deferred()


# --- Private ---

func _show_captain() -> void:
	camp.area.frame_dialog(true)
	camp.process_mode = Node.PROCESS_MODE_DISABLED
	close_button.hide()
	if not PD.campaign.first_landing:
		yard.present()
		return
	captain.show()
	lesson.hide()
	camp.marker.point_at(camp.area, WalkArea.Place.NONE)
	if PD.ready_to_land():
		_deck_orders_given = true
		orders.text = "Теперь ты готов, юнга! Спускайся по трапу и разведай, что творится на острове. Начни с причала — там тебя ждёт Росток."
	elif PD.player.is_item_equipped(PlayerData.TWIG.id):
		orders.text = "Отлично, юнга! Теперь ты вооружён. Осталось пробудить магию. Нажми на амулет и вставь камни «Огненный шар» и «Лечение»."
	elif PlayerData.TWIG.id in PD.campaign.owned_item_ids:
		orders.text = "Палку ты нашёл. Теперь открой сундук, выбери её и нажми «Надеть»."
	else:
		orders.text = "Опять риф! На берег без оружия не пущу. Открой сундук и возьми мою палку. Только не сломай — это запасная мачта!"
	accept.text = "Есть, капитан!"


func _update_lesson() -> void:
	var locked: bool = PD.campaign.first_landing and not PD.ready_to_land()
	if PD.campaign.first_landing and not camp.pet_room.visible:
		close_button.hide()
	close_button.disabled = locked and not camp.pet_room.visible
	camp.area.set_gangway_open(not locked)
	lesson.visible = PD.campaign.first_landing and not captain.visible and not pen.visible and not camp.pet_room.visible
	var armed: bool = PD.player.is_item_equipped(PlayerData.TWIG.id)
	var target: WalkArea.Place = WalkArea.Place.NONE
	if lesson.visible and not content_view.visible:
		target = WalkArea.Place.GANGWAY
		if locked:
			target = WalkArea.Place.MAGIC if armed else WalkArea.Place.CHEST
	camp.marker.point_at(camp.area, target)
	if not lesson.visible:
		return
	if content_view.visible:
		if tabs.current_tab == PandaCamp.Station.CHEST:
			lesson.text = "Палка в лапах. Вернись на палубу." if armed else "Выбери палку и нажми «Надеть»"
		else:
			var missing: String = "Лечение" if PD.player.is_skill_equipped("mage_fireball") else "Огненный шар"
			lesson.text = "Пустое гнездо → «%s» → «Вставить»" % missing if locked else "Оба камня на месте. Вернись на палубу."
	elif not armed:
		lesson.text = "Открой сундук и возьми палку"
	elif locked:
		lesson.text = "Нажми на амулет и вставь камни навыков"
	else:
		lesson.text = "Спустись по трапу"


func _build_item_catalog() -> void:
	var entries: Array[BuildCatalog.Entry] = []
	for id: String in PD.campaign.owned_item_ids:
		var item: ItemData = DR.item_by_id(id)
		var entry: BuildCatalog.Entry = BuildCatalog.entry_from(item)
		if Crafting.upgradable(item):
			entry.rarity = PD.player.forge_ranks.get(id, 0) as Constants.Rarity
		entries.append(entry)
	entries.sort_custom(func(a: BuildCatalog.Entry, b: BuildCatalog.Entry) -> bool: return a.price < b.price)
	item_groups.configure(entries)
	empty_chest.visible = entries.is_empty()
	notes.visible = not entries.is_empty()
	item_section.visible = not entries.is_empty()
	if entries.is_empty():
		_selected_id = ""
		panda_preview.configure(PD.player.equipped_items())
		var stats: CharacterData = PD.effective_stats
		equipment_health_stat.configure("Здоровье", preload("res://assets/images/icons/rough/heart.png"), stats.max_health, 0)
		equipment_attack_stat.configure("Сила", SkillText.stat_icon(Constants.CombatStat.STRENGTH), stats.strength, 0)
		equipment_defense_stat.configure("Физическая защита", SkillText.stat_icon(Constants.CombatStat.PHYSICAL_DEFENSE), stats.physical_defense, 0)
		equipment_magic_defense.configure("Магическая защита", SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE), stats.magic_defense, 0)
		equipment_magic.configure("Интеллект", SkillText.stat_icon(Constants.CombatStat.MAGIC), stats.magic, 0)
		return
	_selected_id = entries[0].id
	# Prefer the hand item, preserving the catalog's initial selection.
	for kind: int in [Constants.EquipmentSlotKind.HAND, Constants.EquipmentSlotKind.HEAD]:
		var slot: EquipmentSlotData = PD.player.equipment_slot_for_kind(kind)
		var equipped_id: String = slot.item_id if slot != null else ""
		if item_groups.has_entry(equipped_id):
			_selected_id = equipped_id
			break


func _scroll_to_selection() -> void:
	if _selected_id.is_empty():
		return
	for frame: int in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	catalog_scroll.ensure_control_visible(item_groups.entry_control(_selected_id))


func _refresh() -> void:
	if tabs.current_tab != 0 or _selected_id.is_empty():
		return
	for id: String in item_groups.entry_ids():
		item_groups.refresh_entry(id, true, PD.player.is_item_equipped(id), true)
	item_groups.select_entry(_selected_id)
	var selected: ItemData = PD.player.forged_item(DR.item_by_id(_selected_id))
	var equipped: bool = PD.player.is_item_equipped(_selected_id)
	item_name.text = selected.display_name
	item_icon.texture = selected.texture
	item_icon.self_modulate = BuildCatalog.entry_from(selected).tint
	var rank: int = PD.player.forge_ranks.get(selected.id, 0)
	item_rarity_frame.configure(rank as Constants.Rarity if Crafting.upgradable(selected) else selected.rarity)
	item_description.text = selected.description
	if selected.basic_attack != null:
		var attack: SkillData = selected.basic_attack
		item_description.text = "%s: %s\n%s" % [attack.display_name, attack.description, selected.description]
	if selected.id != PlayerData.TWIG.id:
		var element: int = Crafting.affinity(selected)
		item_description.text = "%s · Сейчас %d/10\n%s" % [Crafting.item_hint(selected), PD.player.affinity(element, DR.data.items), item_description.text]
		if Crafting.upgradable(selected):
			item_name.text += " · " + Crafting.RANKS[rank]
	var item_level: int = PD.player.equipment_level(selected.id)
	_refresh_growth(selected.id, item_level, selected.earns_experience)
	var health: int = selected.health_at_level(item_level)
	var strength: int = selected.strength_bonus + selected.growth_bonus(Constants.CombatStat.STRENGTH, item_level)
	var defense: int = selected.physical_defense_bonus + selected.growth_bonus(Constants.CombatStat.PHYSICAL_DEFENSE, item_level)
	var magic_defense: int = selected.magic_defense_bonus + selected.growth_bonus(Constants.CombatStat.MAGIC_DEFENSE, item_level)
	var magic: int = selected.magic_bonus + selected.growth_bonus(Constants.CombatStat.MAGIC, item_level)
	item_description.visible = not item_description.text.is_empty()
	_show_bonus(item_health_stat, item_health, health, "Здоровье")
	_show_bonus(item_attack_stat, item_attack, strength, "Сила")
	_show_bonus(item_defense_stat, item_defense, defense, "Физическая защита")
	_show_secondary_bonus(item_magic_defense, Constants.CombatStat.MAGIC_DEFENSE, magic_defense)
	_show_secondary_bonus(item_magic, Constants.CombatStat.MAGIC, magic)
	item_action.text = "Снять" if equipped else "Надеть"
	item_action.accessibility_name = item_action.text
	var target: EquipmentSlotData = PD.player.equipment_slot_for_kind(selected.slot)
	item_action.disabled = target == null
	var preview_items: Dictionary[int, String] = PD.player.equipped_items()
	preview_items[selected.slot] = _selected_id
	panda_preview.configure(preview_items)
	var stats: CharacterData = PD.effective_stats
	var current: Vector3i = Vector3i(stats.value("max_health"), stats.value("strength"), stats.value("physical_defense"))
	var previous: ItemData = DR.item_by_id(target.item_id) if target != null else null
	var delta: Vector3i = Vector3i.ZERO
	delta = Vector3i(health, strength, defense)
	var previous_magic: int = 0
	var previous_magic_defense: int = 0
	if previous != null:
		previous = PD.player.forged_item(previous)
		var previous_level: int = PD.player.equipment_level(previous.id)
		delta -= Vector3i(previous.health_at_level(previous_level),
			previous.strength_bonus + previous.growth_bonus(Constants.CombatStat.STRENGTH, previous_level),
			previous.physical_defense_bonus + previous.growth_bonus(Constants.CombatStat.PHYSICAL_DEFENSE, previous_level))
		previous_magic = previous.magic_bonus + previous.growth_bonus(Constants.CombatStat.MAGIC, previous_level)
		previous_magic_defense = previous.magic_defense_bonus + previous.growth_bonus(Constants.CombatStat.MAGIC_DEFENSE, previous_level)
	equipment_health_stat.configure("Здоровье", preload("res://assets/images/icons/rough/heart.png"),
		current.x, delta.x)
	equipment_attack_stat.configure("Сила", SkillText.stat_icon(Constants.CombatStat.STRENGTH),
		current.y, delta.y)
	equipment_defense_stat.configure("Физическая защита", preload("res://assets/images/icons/rough/defense.png"),
		current.z, delta.z)
	equipment_magic_defense.configure("Магическая защита", SkillText.stat_icon(Constants.CombatStat.MAGIC_DEFENSE),
		stats.magic_defense, magic_defense - previous_magic_defense)
	equipment_magic.configure("Интеллект", SkillText.stat_icon(Constants.CombatStat.MAGIC),
		stats.value("magic"), magic - previous_magic)


func _refresh_growth(id: String, level: int, show_progress: bool) -> void:
	item_growth.visible = show_progress
	if not show_progress:
		return
	var experience: int = PD.player.equipment_experience.get(id, 0)
	var progress: int = experience % Constants.EQUIPMENT_LEVEL_XP
	item_level_title.text = ProgressionUtils.experience_label(level, progress, Constants.EQUIPMENT_LEVEL_XP)
	item_experience_bar.value = progress
	item_experience_bar.accessibility_name = "Прогресс до следующего уровня"


func _show_secondary_bonus(row: SkillParameter, stat: Constants.CombatStat, bonus: int) -> void:
	var value: String = "%+d" % bonus
	row.configure({"icon": SkillText.stat_icon(stat), "value": value,
		"meaning": SkillText.stat_name(stat) + ": " + value, "effect_id": "", "metric": "stat"})
	row.visible = bonus != 0


func _show_bonus(row: Control, value: Label, bonus: int, stat_name: String) -> void:
	value.text = "%+d" % bonus
	row.visible = bonus != 0
	value.accessibility_name = "%s: %s" % [stat_name, value.text]
