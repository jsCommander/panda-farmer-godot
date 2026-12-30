class_name SkillSlotButton extends Button

# --- Signals ---

signal inserted(id: String)

# --- @onready ---

@onready var skill_image: TextureRect = %SkillImage
@onready var gem: TextureRect = %Gem
@onready var skill_name: Label = %SkillName
@onready var slot_name: Label = %SlotName
@onready var trigger_label: Label = %TriggerLabel
@onready var light_cost: LightCost = %LightCost

# --- Lifecycle ---

func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return data is CatalogTile and not data.gem_id().is_empty()


func _drop_data(_position: Vector2, data: Variant) -> void:
	inserted.emit(data.gem_id())

# --- Public ---

func configure(skill: SkillData, rule: SkillSlotData) -> void:
	gem.visible = skill != null
	if skill != null:
		gem.self_modulate = Crafting.COLORS[skill.element]
	text = "+" if skill == null else ""
	accessibility_name = rule.display_name
	skill_image.texture = skill.icon_texture if skill != null else null
	skill_name.text = skill.display_name if skill != null else "Выбрать"
	slot_name.text = rule.display_name
	trigger_label.text = "Всегда рядом"
	trigger_label.visible = rule.kind == Constants.SkillKind.PET
	light_cost.configure(skill)
	accessibility_description = SkillText.behavior(skill) if skill != null else "Выбери навык для этого слота"
