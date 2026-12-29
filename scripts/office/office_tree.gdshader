// Tree crowns round the office (OfficeCity): they sway in the wind (each tree on its own beat, the top
// more than the bottom) and the leaves break up into light and dark clumps instead of a smooth ball.
// Cut away like the buildings when one stands between the high camera and you.
shader_type spatial;
render_mode cull_back;

uniform vec3 focus = vec3(0.0);
uniform float cut = 0.0;
uniform float wind = 0.12;

varying vec3 wpos;
varying vec3 lpos;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = hash(floor(origin)) * 6.283;
	float up = clamp(VERTEX.y * 0.5 + 0.5, 0.0, 1.0);          // 0 at the bottom of the crown, 1 at the top
	float sway = sin(TIME * 1.3 + phase) * 0.6 + sin(TIME * 2.9 + phase * 1.7) * 0.25;
	VERTEX.x += sway * wind * up;
	VERTEX.z += cos(TIME * 1.1 + phase) * wind * 0.5 * up;
	// the leaves: a lumpy outline instead of a perfect sphere
	VERTEX += NORMAL * (noise(VERTEX * 2.2 + origin) - 0.5) * 0.35;
	lpos = VERTEX + origin * 0.37;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (cut > 0.5) {
		vec3 cam = CAMERA_POSITION_WORLD;
		vec3 seg = focus - cam;
		float t = clamp(dot(wpos - cam, seg) / dot(seg, seg), 0.0, 1.0);
		float d = length(wpos - (cam + seg * t));
		if (d < 3.2 && t < 0.97 && wpos.y > focus.y + 0.4) discard;
	}
	float clumps = noise(lpos * 3.0) * 0.6 + noise(lpos * 9.0) * 0.4;
	vec3 col = COLOR.rgb * mix(0.55, 1.25, clumps);
	col = mix(col, col * vec3(1.1, 1.08, 0.75), smoothstep(0.65, 0.9, clumps));    // sunlit leaf tips a little yellower
	ALBEDO = col;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	BACKLIGHT = col * 0.35;          // light through the leaves
}
