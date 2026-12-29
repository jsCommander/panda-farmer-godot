shader_type canvas_item;

void vertex() {
	// Godot aligns +Y with velocity; our artwork faces -Y.
	UV = vec2(1.0) - UV;
}
