class_name SkillDescription extends PanelContainer

# --- Exports ---

@export var show_description: bool = false
@export var show_art: bool = true
@export var show_light_cost: bool = false

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var title: Label = %Title
@onready var description: Label = %Description
@onready var skill_stats: SkillParameters = %SkillStats
@onready var rarity_frame: RarityFrame = %RarityFrame
@onready var art_section: MarginContainer = %ArtSection
@onready var light_cost: LightCost = %LightCost if show_light_cost else null

# --- Public ---

func configure(skill: SkillData, caster_attack: int = -1, stats: Dictionary[int, int] = {},
		known: bool = true, enemy_skill: bool = false) -> void:
	art_section.visible = show_art and skill != null
	if show_light_cost:
		light_cost.configure(skill)
	if skill == null:
		rarity_frame.hide()
		icon.texture = null
		icon.material = null
		title.text = "Нет подходящих навыков"
		description.text = ""
		description.hide()
		skill_stats.configure(null)
		return
	icon.texture = skill.icon_texture
	rarity_frame.visible = show_art and not enemy_skill
	rarity_frame.configure(skill.rarity, known)
	icon.material = null if known else CatalogTile.CONCEALED
	title.text = skill.display_name
	var companion: bool = skill.has_pet()
	description.text = ""
	if known and (show_art or show_description):
		description.text = SkillText.element_name(skill)
		if companion or show_description:
			description.text += " · " + skill.description
		var hint: String = SkillText.element_hint(skill.pet.actor.skills[0] if companion else skill)
		if not hint.is_empty():
			description.text += (" " if companion or show_description else " · ") + hint
	description.visible = not description.text.is_empty()
	skill_stats.configure(null if companion else skill, caster_attack, stats, known, enemy_skill)
