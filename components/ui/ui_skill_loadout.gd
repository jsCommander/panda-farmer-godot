class_name SkillLoadout extends HBoxContainer

# --- Constants ---

const SLOT_BUTTON: PackedScene = preload("res://components/ui/ui_skill_slot_button.tscn")
const SOCKETS: Array[Vector2] = [Vector2(268, 205), Vector2(128, 340), Vector2(409, 340), Vector2(268, 474)]

# --- @onready ---

@onready var SB: GameSignalBus = Services.require(Constants.SERVICE_SIGNAL_BUS) as GameSignalBus
@onready var DR: GameDataRegistry = Services.require(Constants.SERVICE_DATA_REGISTRY) as GameDataRegistry
@onready var PD: GamePlayerState = Services.require(Constants.SERVICE_PLAYER_STATE) as GamePlayerState
@onready var slot_list: TextureRect = %Slots
@onready var AM: GameAudioManager = Services.require(Constants.SERVICE_AUDIO) as GameAudioManager
@onready var skill_action: Button = %SkillAction
@onready var skill_catalog: BuildCatalog = %SkillGroups
@onready var catalog_scroll: ScrollContainer = %CatalogScroll
@onready var skill_scroll: ScrollContainer = %SkillScroll
@onready var skill_description: SkillDescription = %SkillDescription
@onready var skill_name: Label = skill_description.title
@onready var skill_icon: TextureRect = skill_description.icon
@onready var skill_behavior: Label = %SkillBehavior
@onready var skill_level_label: Label = %SkillLevel
@onready var skill_stats: SkillParameters = skill_description.skill_stats
@onready var pet_skill_description: SkillDescription = %PetSkillDescription


# --- State ---

var _selected_slot: int = -1
var _selected_id: String = ""
var slots: Array[SkillSlotButton] = []

# --- Lifecycle ---

func _ready() -> void:
	skill_description.description.add_theme_font_override("font", preload("res://game_kit/fonts/inter_medium.tres"))
	_build_slots()
	skill_catalog.entry_selected.connect(select_skill)
	skill_action.pressed.connect(_on_action_pressed)
	SB.player_changed.connect(_on_player_changed)
	visibility_changed.connect(_on_visibility_changed)
	select_slot(0)


# --- Handlers ---

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		return
	_on_player_changed()


func _on_player_changed() -> void:
	if is_visible_in_tree() and _selected_slot >= 0:
		_refresh()


func _on_inserted(id: String, index: int) -> void:
	_selected_slot = index
	select_skill(id)
	if not skill_action.disabled:
		_on_action_pressed()


func _on_action_pressed() -> void:
	var slot_id: String = PD.player.skill_slots[_selected_slot].id
	if PD.campaign.owned_skill_ids.has(_selected_id):
		SB.skill_equip_requested.emit(slot_id, _selected_id)
		if PD.player.skill_slot(slot_id).skill == DR.skill_by_id(_selected_id):
			AM.play_ui_sfx(Constants.Sfx.MAGIC)
			var pulse: Tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pulse.tween_property(slots[_selected_slot], "scale", Vector2.ONE, 0.35).from(Vector2.ONE * 1.5)

# --- Public ---

func select_crafted(skill: SkillData) -> void:
	var first: int = -1
	for index: int in PD.player.skill_slots.size():
		var slot: SkillSlotData = PD.player.skill_slots[index]
		if not slot.accepts(skill):
			continue
		if first < 0:
			first = index
		if slot.skill == null or slot.skill == skill:
			first = index
			break
	select_slot(first)
	select_skill(skill.id)


func select_slot(index: int) -> void:
	if index < 0 or index >= slots.size():
		return
	_selected_slot = index
	var rule: SkillSlotData = PD.player.skill_slots[index]
	_selected_id = rule.skill.id if rule.skill != null else ""
	var entries: Array[BuildCatalog.Entry] = []
	for skill: SkillData in DR.find_skills(rule.accepts):
		if skill.has_pet() and not PD.campaign.trainer_rescued:
			continue
		if skill.id not in PD.campaign.owned_skill_ids:
			continue
		var entry: BuildCatalog.Entry = BuildCatalog.entry_from(skill)
		entry.tint = Crafting.COLORS[skill.element]
		entries.append(entry)
	skill_catalog.configure(entries)
	if not skill_catalog.has_entry(_selected_id) and not entries.is_empty():
		_selected_id = entries[0].id
	_refresh()
	skill_scroll.scroll_vertical = 0
	_scroll_to_selection()


func select_skill(id: String) -> void:
	_selected_id = id
	_refresh()
	skill_scroll.scroll_vertical = 0
	_scroll_to_selection()


# --- Private ---

func _build_slots() -> void:
	for button: SkillSlotButton in slots:
		slot_list.remove_child(button)
		button.queue_free()
	slots.clear()
	for index: int in SOCKETS.size():
		var button: SkillSlotButton = SLOT_BUTTON.instantiate()
		button.position = SOCKETS[index] - Vector2(65, 65)
		button.pivot_offset = Vector2(65, 65)
		slot_list.add_child(button)
		button.pressed.connect(select_slot.bind(index))
		button.inserted.connect(_on_inserted.bind(index))
		slots.append(button)


func _scroll_to_selection() -> void:
	for frame: int in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree() or not skill_catalog.has_entry(_selected_id):
		return
	catalog_scroll.ensure_control_visible(skill_catalog.entry_control(_selected_id))


func _refresh() -> void:
	for index: int in slots.size():
		var rule: SkillSlotData = PD.player.skill_slots[index]
		slots[index].configure(rule.skill, rule)
		slots[index].set_pressed_no_signal(index == _selected_slot)
		slots[index].modulate = Color(1.42, 1.32, 1.14) if index == _selected_slot else Color.WHITE
	for id: String in skill_catalog.entry_ids():
		var skill_owned: bool = PD.campaign.owned_skill_ids.has(id)
		var known: bool = skill_owned or id in PD.campaign.recipes
		skill_catalog.refresh_entry(id, known, PD.player.is_skill_equipped(id), skill_owned)
	skill_catalog.select_entry(_selected_id)
	var selected: SkillData = DR.skill_by_id(_selected_id)
	skill_level_label.hide()
	if selected == null:
		skill_action.hide()
		skill_behavior.text = ""
		skill_behavior.hide()
		skill_description.configure(null)
		pet_skill_description.hide()
		pet_skill_description.configure(null)
		return
	var owned: bool = PD.campaign.owned_skill_ids.has(_selected_id)
	var unlocked: bool = owned or selected.id in PD.campaign.recipes
	var player: CharacterData = PD.effective_stats
	skill_behavior.text = "" if owned else Crafting.hint(selected, PD.campaign)
	skill_behavior.visible = not skill_behavior.text.is_empty()
	var attack: int = player.value("strength")
	var stats: Dictionary[int, int] = {Constants.CombatStat.STRENGTH: attack,
		Constants.CombatStat.MAGIC: player.value("magic")}
	var skill_level: int = PD.player.skill_level(selected)
	if owned and selected.can_upgrade:
		var experience: int = PD.player.skill_experience.get(selected.id, 0)
		var level_xp: int = selected.experience_per_level()
		skill_level_label.text = ProgressionUtils.level_label(skill_level)
		skill_level_label.show()
		skill_behavior.text = "Применения: %d/%d" % [experience % level_xp, level_xp]
		skill_behavior.show()
	var preview: SkillData = PD.player.combat_skill(selected, DR.data.items)
	if unlocked and not selected.has_pet():
		var affinity: int = PD.player.affinity(selected.element, DR.data.items)
		var summary: String = "%s ранг · %s %d/10\nПри 4: +15%% к силе.\nПри 8 и эпическом ранге: %s." % [
			Crafting.RANKS[preview.rarity], SkillText.element_name(selected), affinity, Crafting.SYNERGIES[selected.element]]
		skill_behavior.text = summary + ("\n" + skill_behavior.text if not skill_behavior.text.is_empty() else "")
		skill_behavior.show()
	skill_description.configure(preview, attack, stats, unlocked)
	skill_description.description.text = selected.description
	var pet: PetData = selected.pet if unlocked else null
	pet_skill_description.visible = pet != null
	pet_skill_description.configure(pet.actor.skills[0] if pet != null else null)
	var assigned: SkillData = PD.player.skill_slots[_selected_slot].skill
	var equipped: bool = assigned != null and assigned.id == _selected_id
	skill_action.text = "Вставить"
	if not equipped and PD.player.is_skill_equipped(_selected_id):
		skill_action.text = "Переместить" if assigned == null else "Поменять местами"
	skill_action.visible = owned and not equipped
	skill_action.accessibility_name = skill_action.text
	skill_action.disabled = equipped or not owned
