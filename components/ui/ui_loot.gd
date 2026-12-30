extends HBoxContainer

# --- @onready ---

@onready var ore: VBoxContainer = %Ore
@onready var wood: VBoxContainer = %Wood
@onready var wood_count: Label = %WoodCount
@onready var gate_key: VBoxContainer = %GateKey
@onready var metal: TextureRect = %Metal
@onready var ore_name: Label = %OreName
@onready var ore_count: Label = %OreCount
@onready var essence: VBoxContainer = %Essence
@onready var bottle: TextureRect = %Bottle
@onready var essence_name: Label = %EssenceName
@onready var essence_count: Label = %EssenceCount
@onready var coins: VBoxContainer = %Coins
@onready var coin_count: Label = %CoinCount

# --- Public ---

func configure(region: int, ore_amount: int, essence_amount: int, coin_amount: int, preview: bool = false, has_key: bool = false, wood_amount: int = 0) -> void:
	gate_key.visible = has_key
	wood.visible = preview or wood_amount > 0
	wood_count.visible = not preview
	wood_count.text = "×%d" % wood_amount
	var keys: Array[String] = Crafting.materials(region)
	ore.visible = preview or ore_amount > 0
	essence.visible = preview or essence_amount > 0
	coins.visible = coin_amount > 0
	visible = gate_key.visible or ore.visible or essence.visible or coins.visible or wood.visible
	metal.self_modulate = Crafting.METALS[floori(region / 5.0)]
	bottle.self_modulate = Crafting.COLORS[region % 5]
	ore_name.text = Crafting.label(keys[0])
	essence_name.text = Crafting.label(keys[1]).replace(" эссенция ", "\nэссенция ")
	ore_count.visible = not preview
	essence_count.visible = not preview
	ore_count.text = "×%d" % ore_amount
	essence_count.text = "×%d" % essence_amount
	coin_count.text = "×%d" % coin_amount
