@tool
@abstract
class_name BaseEnemyParts extends Resource

# --- Exports ---

@export var body_texture: Texture2D
@export var body_pivot: Vector2
@export var eyes_origin: Vector2
@export var eyes_texture: Texture2D
@export var pupils_texture: Texture2D
@export var mouth_texture: Texture2D
@export var lid_color: Color
## Circle center (x, y) and radius in canvas pixels.
@export var far_eye: Vector3
@export var near_eye: Vector3
## Upper and lower lid heights in radii, then tilt in degrees.
@export var far_lids: Vector3 = Vector3(-0.09, 1, 25)
@export var near_lids: Vector3 = Vector3(-0.09, 1, -25)
## Pupil travel in canvas pixels during an idle glance.
@export var glance: Vector2 = Vector2(8, -1.5)
## Left corner, quadratic control point and right corner of the upper lip.
@export var mouth: PackedVector2Array
@export var fang: bool = false

## Cropped layers use the bottom centre of the original frame as their origin.
@export var motion: AnimationLibrary
@export var full_canvas: bool = false
@export var body_offset: Vector2
@export var eyes_offset: Vector2
@export var pupils_offset: Vector2
@export var mouth_offset: Vector2
## Eye centres and half extents in the cropped eye layer.
@export var eye_regions: PackedVector4Array
@export var sclera_color: Color = Color.WHITE
