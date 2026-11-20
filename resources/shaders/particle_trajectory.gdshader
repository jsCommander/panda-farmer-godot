shader_type particles;
render_mode disable_force, disable_velocity;

// Values match Constants.ParticlePattern. All per-particle motion stays on the GPU.
const int IMPACT = 0;
const int DASH = 1;
const int BOLT = 2;
const int PROJECTILE = 3;
const int SCATTER = 4;
const int SPRITE = 5;
const int RISE = 6;
const int RING = 7;
const int FLOW = 8;
const int LEAVES = 9;
const int DIRECTIONAL = 10;
const int RADIAL = 11;

uniform int pattern = 5;
uniform int particle_count = 1;
uniform vec2 texture_size = vec2(256.0);
uniform vec2 origin = vec2(0.0);
uniform vec2 target = vec2(0.0);
uniform vec2 dimensions = vec2(60.0);
uniform vec2 size_growth = vec2(0.0);
uniform vec2 pulse_growth = vec2(0.0);
uniform vec2 drift = vec2(0.0);
uniform vec2 radius = vec2(70.0);
uniform vec2 radius_growth = vec2(0.0);
uniform vec2 radius_pulse = vec2(0.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float opacity = 1.0;
uniform float effect_scale = 1.0;
uniform float angle_offset = 0.0;
uniform float spin = 0.0;
uniform float start_fraction = 0.0;
uniform float travel_rate = 1.0;
uniform float phase_lag = 0.0;
uniform float arc_height = 0.0;
uniform float arc_spread = 0.0;
uniform float trail_spacing = 0.0;
uniform float index_offset = 0.0;
uniform float index_step = 1.0;
uniform bool phase_loop = false;
uniform bool phase_fade = false;
uniform vec2 emission_extents = vec2(65.0, 45.0);
uniform float emission_radius = 45.0;
uniform float direction_angle = -1.570796327;
uniform float spread_angle = 0.314159265;
uniform vec2 speed_range = vec2(110.0, 180.0);
uniform vec2 angular_range = vec2(-0.785398163, 0.785398163);
uniform vec2 scale_range = vec2(0.12, 0.22);
uniform vec2 acceleration = vec2(0.0, -60.0);

float random_value(float seed) {
	return fract(sin(seed * 12.9898) * 43758.5453);
}

void start() {
	CUSTOM = vec4(0.0);
}

void process() {
	CUSTOM.x += DELTA;
	float progress = clamp(CUSTOM.x / LIFETIME, 0.0, 1.0);
	float phase = clamp((progress - start_fraction) / max(0.001, 1.0 - start_fraction), 0.0, 1.0);
	float index = float(INDEX);
	float count = float(particle_count);
	float alpha = sin(progress * PI);
	float angle = angle_offset + spin * progress;
	vec2 point = origin;
	vec2 size = dimensions + size_growth * progress + pulse_growth * alpha;
	vec2 delta = target - origin;
	float distance = length(delta);
	vec2 direction = distance > 0.0 ? delta / distance : vec2(1.0, 0.0);
	float heading = atan(direction.y, direction.x);

	if (pattern == IMPACT) {
		if (INDEX == uint(0)) {
			size = vec2(85.0 + progress * 35.0) * effect_scale;
			alpha = max(0.0, 1.0 - progress * 1.8);
			angle = -0.15;
		} else {
			angle = (index - 1.0) * TAU / 8.0 + 0.2;
			point += vec2(cos(angle), sin(angle)) * (15.0 + progress * 95.0) * effect_scale;
			size = vec2(38.0 - progress * 20.0) * effect_scale;
			alpha = 1.0 - progress;
		}
	} else if (pattern == DASH) {
		point = mix(origin, target, min(1.0, progress + index * 0.08));
		point += vec2(-direction.y, direction.x) * (index - 1.5) * 22.0;
		size = vec2(min(190.0, distance * 0.4), 28.0);
		alpha = (1.0 - progress) * 0.8;
		angle = heading;
	} else if (pattern == BOLT) {
		point = mix(origin, target, (index + 0.5) / count);
		point.x += sin(index * 8.0 + floor(progress * 18.0)) * 16.0;
		angle += heading;
	} else if (pattern == PROJECTILE) {
		float travel = min(1.0, progress / 0.45);
		point = mix(origin, target, travel) - vec2(0.0, sin(travel * PI) * arc_height);
		point -= direction * (index + 1.0) * trail_spacing;
		if (trail_spacing > 0.0) {
			alpha *= 1.0 - index / count;
		}
		angle += heading;
	} else if (pattern == SCATTER) {
		angle += index * TAU / count + 0.2;
		point += vec2(cos(angle - angle_offset), sin(angle - angle_offset)) * (15.0 + phase * radius);
		size = dimensions * (1.0 - phase * 0.5);
		alpha = sin(phase * PI);
	} else if (pattern == SPRITE) {
		point += drift * progress;
	} else if (pattern == RISE) {
		float offset_index = index * index_step + index_offset;
		float rise = mod(progress + offset_index / 8.0, 1.0);
		point += vec2(sin(offset_index * 2.4) * 85.0, 60.0 - rise * 190.0);
		alpha *= sin(rise * PI);
		angle = sin(rise * TAU) * 0.3;
	} else if (pattern == RING) {
		angle = index * TAU / count + spin * progress;
		point += vec2(cos(angle), sin(angle)) * (radius + radius_growth * progress + radius_pulse * alpha);
		angle += angle_offset;
	} else if (pattern == FLOW) {
		float travel = progress * travel_rate - index * phase_lag;
		travel = phase_loop ? mod(travel, 1.0) : clamp(travel, 0.0, 1.0);
		point = mix(origin, target, travel);
		point.y += sin(travel * PI) * (arc_spread * (index - (count - 1.0) * 0.5) - arc_height);
		angle = angle_offset + spin * travel;
		if (phase_fade) {
			alpha *= sin(travel * PI);
		}
	} else if (pattern == LEAVES) {
		float rise = mod(progress * 1.3 + index / count, 1.0);
		point += vec2(sin(rise * TAU + index) * 65.0, 150.0 - rise * 330.0);
		alpha *= sin(rise * PI);
		angle = rise * TAU + index;
	} else if (pattern == DIRECTIONAL || pattern == RADIAL) {
		float seed = float(RANDOM_SEED % uint(65536)) + index * 17.0;
		if (pattern == RADIAL) {
			float emission_angle = random_value(seed + 1.0) * TAU;
			point += vec2(cos(emission_angle), sin(emission_angle)) * emission_radius;
		} else {
			point += (vec2(random_value(seed + 1.0), random_value(seed + 2.0)) * 2.0 - 1.0) * emission_extents;
		}
		float velocity_angle = direction_angle + (random_value(seed + 3.0) * 2.0 - 1.0) * spread_angle;
		vec2 velocity = vec2(cos(velocity_angle), sin(velocity_angle)) * mix(speed_range.x, speed_range.y, random_value(seed + 4.0));
		point += velocity * CUSTOM.x + acceleration * CUSTOM.x * CUSTOM.x * 0.5;
		angle = mix(angular_range.x, angular_range.y, random_value(seed + 5.0)) * CUSTOM.x;
		size = texture_size * mix(scale_range.x, scale_range.y, random_value(seed + 6.0));
		alpha = progress < 0.2 ? progress / 0.2 : (1.0 - progress) / 0.8;
	}

	vec2 scale = max(size, vec2(0.0)) / max(texture_size, vec2(1.0));
	TRANSFORM = mat4(1.0);
	TRANSFORM[0].xy = vec2(cos(angle), sin(angle)) * scale.x;
	TRANSFORM[1].xy = vec2(-sin(angle), cos(angle)) * scale.y;
	TRANSFORM[3].xy = point;
	COLOR = vec4(tint.rgb, tint.a * opacity * alpha);
	if (progress < start_fraction) {
		COLOR.a = 0.0;
	}
	if (CUSTOM.x >= LIFETIME) {
		ACTIVE = false;
	}
}
