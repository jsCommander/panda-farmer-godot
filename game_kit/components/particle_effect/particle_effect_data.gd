class_name ParticleEffectData extends EffectData

# --- State ---

var texture: Texture2D
var target: Vector2 = Vector2.ZERO
var artwork_forward: float = 0.0
var flight_time: float = 0.0
## World transform of the coordinate space used by authored particle motion.
var emission_space: Transform2D = Transform2D.IDENTITY
