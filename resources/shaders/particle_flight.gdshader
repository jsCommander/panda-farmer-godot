shader_type particles;
render_mode disable_force, disable_velocity;

uniform bool lightning = false;
uniform int particle_count = 7;
uniform vec2 origin = vec2(0.0);
uniform vec2 target = vec2(0.0);
uniform vec2 dimensions = vec2(108.0);
uniform vec2 trail_dimensions = vec2(45.0);
uniform float trail_spacing = 18.0;
uniform float flight_time = 0.2475;
uniform float artwork_forward = 0.0;
uniform float path_spacing = 60.0;
uniform vec2 source_offset = vec2(-65.0, 0.0);
uniform float source_y = 270.0;

void start() {
	CUSTOM = vec4(0.0);
	COLOR.a = 0.0;
}

vec2 lightning_point(vec2 from, vec2 to, vec2 normal, float index, float count, float phase) {
	float along = clamp(index / count, 0.0, 1.0);
	float offset = sin(index * 8.0 + phase) * sin(along * PI) * 16.0;
	return mix(from, to, along) + normal * offset;
}

void process() {
	CUSTOM.x += DELTA;
	float progress = clamp(CUSTOM.x / LIFETIME, 0.0, 1.0);
	float index = float(INDEX);
	float count = float(particle_count);
	vec2 start = lightning ? vec2(target.x + abs(source_offset.x) * sign(origin.x - target.x), source_y) : origin;
	vec2 delta = target - start;
	float distance = length(delta);
	vec2 direction = distance > 0.0 ? delta / distance : vec2(1.0, 0.0);
	vec2 point;
	vec2 size = dimensions;
	float arrival = max(flight_time, 0.001);
	float alpha = smoothstep(0.0, 0.035, CUSTOM.x)
		* (1.0 - smoothstep(arrival, min(LIFETIME, arrival + 0.13), CUSTOM.x));
	if (lightning) {
		count = min(count, max(2.0, ceil(distance / max(path_spacing, 1.0))));
		vec2 normal = vec2(-direction.y, direction.x);
		float phase = floor(progress * 18.0);
		vec2 segment_start = lightning_point(start, target, normal, index, count, phase);
		vec2 segment_end = lightning_point(start, target, normal, index + 1.0, count, phase);
		point = (segment_start + segment_end) * 0.5;
		if (length(segment_end - segment_start) > 0.0) {
			direction = normalize(segment_end - segment_start);
		}
		alpha *= step(index / count, CUSTOM.x / arrival);
		if (index >= count) {
			ACTIVE = false;
		}
	} else {
		float traveled = min(1.0, CUSTOM.x / arrival) * distance;
		float lag = index * trail_spacing;
		point = start + direction * max(0.0, traveled - lag);
		if (INDEX > uint(0)) {
			size = trail_dimensions;
		}
		alpha *= (1.0 - index / count) * step(lag, traveled);
	}
	float angle = atan(direction.y, direction.x) - artwork_forward;
	vec2 scale = size / vec2(256.0);
	TRANSFORM = mat4(1.0);
	TRANSFORM[0].xy = vec2(cos(angle), sin(angle)) * scale.x;
	TRANSFORM[1].xy = vec2(-sin(angle), cos(angle)) * scale.y;
	TRANSFORM[3].xy = point;
	COLOR = vec4(1.0, 1.0, 1.0, alpha);
	if (CUSTOM.x >= LIFETIME) {
		ACTIVE = false;
	}
}
