@tool
class_name ChoiceCard extends Backplate

# --- Signals ---

signal activated

# --- @onready ---

@onready var action_button: Button = %ActionButton
@onready var card_title: Label = %CardTitle
@onready var card_description: Label = %CardDescription
@onready var card_image: TextureRect = %CardImage
@onready var card_icon: Label = %CardIcon
@onready var price: HBoxContainer = %Price
@onready var price_amount: Label = %PriceAmount
@onready var equipment_bonuses: HBoxContainer = %EquipmentBonuses
@onready var attack_bonus: Label = %AttackBonus
@onready var defense_bonus: Label = %DefenseBonus

# --- Lifecycle ---

func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		return
	action_button.pressed.connect(func() -> void: activated.emit())


# --- Public ---

func configure(title: String, description: String, image: Texture2D,
		icon: String = "", color: Color = Color.WHITE) -> void:
	card_title.text = title
	card_description.text = description
	card_image.texture = image
	card_image.visible = image != null
	card_icon.text = icon
	card_icon.modulate = color
	card_icon.visible = image == null


func set_action(text: String, unavailable: bool = false) -> void:
	action_button.text = text
	action_button.disabled = unavailable
	action_button.accessibility_name = text
	action_button.accessibility_description = ""
	price.hide()


func configure_skill(skill: SkillData) -> void:
	configure(skill.display_name, SkillText.behavior(skill), skill.icon_texture, skill.icon, skill.color)


func set_price(amount: int, unavailable: bool = false) -> void:
	set_action("Купить", unavailable)
	price_amount.text = str(amount)
	price.show()
	action_button.accessibility_name = "Купить за %d монет" % amount
	action_button.accessibility_description = "Недостаточно монет" if unavailable else ""


func set_stats(attack: int, defense: int) -> void:
	equipment_bonuses.show()
	attack_bonus.text = "+%d" % attack
	defense_bonus.text = "+%d" % defense
