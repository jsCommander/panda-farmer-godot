class_name SkillDescription extends PanelContainer

# --- Exports ---

@export var show_description: bool = false

# --- @onready ---

@onready var icon: TextureRect = %Icon
@onready var title: Label = %Title
@onready var description: Label = %Description
@onready var skill_stats: SkillParameters = %SkillStats
@onready var rarity_frame: RarityFrame = %RarityFrame

# --- Public ---

func configure(skill: SkillData, caster_attack: int = -1, stats: Dictionary[int, int] = {},
		known: bool = true, enemy_skill: bool = false) -> void:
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
	rarity_frame.visible = not enemy_skill
	rarity_frame.configure(skill.rarity, known)
	icon.material = null if known else CatalogTile.CONCEALED
	title.text = skill.display_name
	description.text = skill.description if show_description and known else ""
	description.visible = not description.text.is_empty()
	skill_stats.configure(skill, caster_attack, stats, known, enemy_skill)
