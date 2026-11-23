extends SceneTree

# --- Constants ---

const SOURCE: String = "res://icon.svg"
const OUTPUT: String = "res://assets/application/icons"
const BACKGROUND: Color = Color("dbe9c6")
const MAIN_SIZE: int = 512
const ADAPTIVE_SIZE: int = 432
const ADAPTIVE_SAFE_RADIUS: float = 116.0

# --- Lifecycle ---

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--test-profile"):
		printerr("Use -- --test-profile when preparing launcher artwork.")
		quit(2)
		return
	var source: Image = Image.new()
	var loaded: Error = source.load_svg_from_string(FileAccess.get_file_as_string(SOURCE), 4.0)
	if loaded != OK:
		printerr("Cannot render original application artwork: " + SOURCE)
		quit(1)
		return
	var bounds: Rect2i = source.get_used_rect()
	var panda: Image = source.get_region(bounds)
	var center: Vector2 = Vector2(panda.get_size()) * 0.5
	var radius: float = 0.0
	for y: int in panda.get_height():
		for x: int in panda.get_width():
			if panda.get_pixel(x, y).a > 0.0:
				radius = maxf(radius, (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(center))
	assert(radius > 0.0, "Original application artwork must contain visible pixels: " + SOURCE)
	var directory: Error = DirAccess.make_dir_recursive_absolute(OUTPUT)
	if directory != OK:
		printerr("Cannot create launcher artwork directory: " + OUTPUT)
		quit(1)
		return
	var main: Image = _compose(panda, MAIN_SIZE, float(MAIN_SIZE) * 0.42, radius, BACKGROUND)
	var foreground: Image = _compose(panda, ADAPTIVE_SIZE, ADAPTIVE_SAFE_RADIUS, radius, Color.TRANSPARENT)
	var background: Image = Image.create(ADAPTIVE_SIZE, ADAPTIVE_SIZE, false, Image.FORMAT_RGBA8)
	background.fill(BACKGROUND)
	var success: bool = _save(main, "app_icon.png")
	success = _save(main, "icon.png", "res://fdroid") and success
	success = _save(foreground, "adaptive_foreground.png") and success
	success = _save(background, "adaptive_background.png") and success
	print("Launcher and F-Droid artwork: original panda preserved, adaptive foreground inside the centered 66dp safe circle.")
	quit(0 if success else 1)

# --- Private ---

func _compose(panda: Image, size: int, safe_radius: float, source_radius: float, color: Color) -> Image:
	var factor: float = safe_radius / source_radius
	var scaled: Image = panda.duplicate() as Image
	scaled.resize(maxi(1, roundi(float(panda.get_width()) * factor)),
		maxi(1, roundi(float(panda.get_height()) * factor)), Image.INTERPOLATE_LANCZOS)
	var result: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	result.fill(color)
	var position: Vector2i = Vector2i((Vector2.ONE * float(size) - Vector2(scaled.get_size())) * 0.5)
	result.blend_rect(scaled, Rect2i(Vector2i.ZERO, scaled.get_size()), position)
	return result


func _save(image: Image, filename: String, directory: String = OUTPUT) -> bool:
	var path: String = directory.path_join(filename)
	var saved: Error = image.save_png(path)
	if saved != OK:
		printerr("Cannot save launcher artwork: " + path)
	return saved == OK
