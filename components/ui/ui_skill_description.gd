class_name SkillDescription extends PanelContainer

# --- Exports ---

@export var show_description: bool = false
@export var show_art: bool = true

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var title: Label = %Title
@onready var description: Label = %Description
@onready var skill_stats: SkillParameters = %SkillStats
@onready var rarity_frame: RarityFrame = %RarityFrame
@onready var art_section: MarginContainer = %ArtSection

# --- Public ---

func configure(skill: SkillData, caster_attack: int = -1, stats: Dictionary[int, int] = {},
		known: bool = true, enemy_skill: bool = false, artwork: Texture2D = null) -> void:
	art_section.visible = show_art and skill != null
	if skill == null:
		rarity_frame.hide()
		icon.texture = null
		icon.material = null
		title.text = "Нет подходящих навыков"
		description.text = ""
		description.hide()
		skill_stats.configure(null)
		return
	icon.texture = artwork
	rarity_frame.visible = show_art and not enemy_skill
	rarity_frame.configure(skill.rarity, known)
	icon.material = null if known else CatalogTile.CONCEALED
	title.text = skill.display_name
	var summoning: bool = skill.has_pet()
	description.text = ""
	if known and (summoning or show_description):
		description.text = skill.description
	description.visible = not description.text.is_empty()
	skill_stats.configure(null if summoning else skill, caster_attack, stats, known, enemy_skill)
