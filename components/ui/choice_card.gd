@tool
class_name ChoiceCard extends Backplate

signal activated


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	%ActionButton.pressed.connect(func() -> void: activated.emit())


func configure(title: String, description: String, image: Texture2D,
		icon: String = "", color: Color = Color.WHITE) -> void:
	%CardTitle.text = title
	%CardDescription.text = description
	%CardImage.texture = image
	%CardImage.visible = image != null
	%CardIcon.text = icon
	%CardIcon.modulate = color
	%CardIcon.visible = image == null


func set_action(text: String, unavailable: bool = false) -> void:
	%ActionButton.text = text
	%ActionButton.disabled = unavailable
	%ActionButton.tooltip_text = ""
	%Price.hide()


func configure_skill(skill: SkillData) -> void:
	configure(skill.display_name, SkillText.behavior(skill), skill.icon_texture, skill.icon, skill.color)


func set_price(amount: int, unavailable: bool = false) -> void:
	set_action("Купить", unavailable)
	%PriceAmount.text = str(amount)
	%Price.show()
	%ActionButton.tooltip_text = "Недостаточно монет" if unavailable else "Купить за %d монет" % amount


func set_stats(attack: int, defense: int) -> void:
	%EquipmentBonuses.show()
	%AttackBonus.text = "+%d" % attack
	%DefenseBonus.text = "+%d" % defense
