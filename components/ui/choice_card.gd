class_name ChoiceCard extends PanelContainer

signal activated


func _ready() -> void:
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


func set_stats(attack: int, defense: int) -> void:
	%EquipmentBonuses.show()
	%AttackBonus.text = "+%d" % attack
	%DefenseBonus.text = "+%d" % defense
