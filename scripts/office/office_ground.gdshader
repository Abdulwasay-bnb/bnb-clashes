// The real ground round the office (OfficeCity._near_ground): one class a 2 m cell (cls, red channel:
// 1 grass, 2 under trees, 3 dirt or field, 4 paved or built, 5 red clay), its edges broken up with noise,
// each class with its own colour and grain, fading into the plain ground at the square's edge.
shader_type spatial;

uniform sampler2D cls : filter_nearest, repeat_disable;
uniform float cells = 420.0;
uniform vec3 edge : source_color = vec3(0.5, 0.5, 0.38);

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 jit = vec2(noise(wp.xz * 0.6), noise(wp.xz * 0.6 + 17.0)) - 0.5;
	int k = int(texture(cls, UV + jit * 1.3 / cells).r * 255.0 + 0.5);
	float v = noise(wp.xz * 0.3) * 0.6 + noise(wp.xz * 1.9) * 0.4;
	vec3 col;
	if (k == 1) col = mix(vec3(0.30, 0.41, 0.17), vec3(0.42, 0.50, 0.23), v);
	else if (k == 2) col = mix(vec3(0.22, 0.31, 0.14), vec3(0.31, 0.39, 0.19), v);
	else if (k == 3) col = mix(vec3(0.53, 0.44, 0.32), vec3(0.63, 0.54, 0.41), v) * (0.93 + 0.07 * sin(wp.x * 3.1 + wp.z * 0.4));
	else if (k == 5) col = mix(vec3(0.60, 0.31, 0.22), vec3(0.70, 0.40, 0.30), v);
	else col = mix(vec3(0.55, 0.53, 0.47), vec3(0.63, 0.61, 0.55), v);
	float e = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0;
	ALBEDO = mix(col, edge, smoothstep(0.88, 1.0, e));
	ROUGHNESS = 0.95;
}
