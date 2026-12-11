// The buildings round the office (OfficeCity). UV is metres along the wall and up from the ground,
// UV2.x the kind of surface: 0 plain, 1 house walls (a window per bay on each floor), 2 a plaza's front
// (shop windows, a sign board, office windows above), 3 a plaza's sides and back (office windows).
// UV2.y the plaza's style (its sign colour). In the high camera, whatever is between the camera and
// you (focus) is cut away, so the houses never hide you.
shader_type spatial;
render_mode cull_back;

uniform vec3 focus = vec3(0.0);
uniform float cut = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float rect(vec2 p, vec2 a, vec2 b) {
	return step(a.x, p.x) * step(p.x, b.x) * step(a.y, p.y) * step(p.y, b.y);
}

vec3 sign_colour(float s) {
	vec3 c[8] = vec3[8](vec3(0.05, 0.4, 0.65), vec3(0.75, 0.12, 0.1), vec3(0.42, 0.16, 0.5), vec3(0.08, 0.5, 0.3),
		vec3(0.9, 0.55, 0.1), vec3(0.1, 0.1, 0.12), vec3(0.85, 0.75, 0.2), vec3(0.15, 0.3, 0.6));
	return c[int(mod(s, 8.0))];
}

void fragment() {
	if (cut > 0.5) {
		vec3 cam = CAMERA_POSITION_WORLD;
		vec3 seg = focus - cam;
		float t = clamp(dot(wpos - cam, seg) / dot(seg, seg), 0.0, 1.0);
		float d = length(wpos - (cam + seg * t));
		if (d < 3.2 && t < 0.97 && wpos.y > focus.y + 0.4) discard;
	}
	vec3 col = COLOR.rgb;
	float rough = 0.9;
	float metal = 0.0;
	vec3 glow = vec3(0.0);
	float kind = UV2.x;
	vec2 p = UV;
	bool vertical = abs(NORMAL.y) < 0.5;
	vec3 glass = vec3(0.12, 0.16, 0.2);
	if (vertical && kind > 0.5 && kind < 1.5) {
		// houses: 3.3 m a floor, a window 1.4 m wide every 3.4 m, with a frame and a sill
		float fl = mod(p.y, 3.3);
		float bx = mod(p.x, 3.4);
		float win = rect(vec2(bx, fl), vec2(1.0, 0.95), vec2(2.4, 2.35));
		float frame = rect(vec2(bx, fl), vec2(0.92, 0.87), vec2(2.48, 2.43)) - win;
		float sill = rect(vec2(bx, fl), vec2(0.85, 0.8), vec2(2.55, 0.9));
		col = mix(col, vec3(0.25, 0.22, 0.2), max(frame, 0.0));
		col = mix(col, col * 0.8, sill);
		col = mix(col, glass, win); rough = mix(rough, 0.15, win); metal = mix(metal, 0.3, win);
	} else if (vertical && kind > 1.5) {
		bool front = kind < 2.5;
		if (front && p.y < 3.4) {
			// shop fronts: glass between thin steel posts, lit inside
			float post = step(mod(p.x, 4.0), 0.15);
			col = mix(glass + vec3(0.1, 0.09, 0.06), vec3(0.6, 0.6, 0.62), post);
			glow = vec3(0.25, 0.22, 0.15) * (1.0 - post) * step(0.3, p.y);
			rough = 0.15; metal = 0.3;
		} else if (front && p.y < 4.4) {
			col = sign_colour(UV2.y + floor(p.x / 9.0));
			glow = col * 0.35;
			rough = 0.4;
		} else if (p.y >= 4.4) {
			// offices upstairs: a band of glass on each floor, mullions every 1.5 m
			float fl = mod(p.y - 4.4, 3.4);
			float band = rect(vec2(0.0, fl), vec2(0.0, 0.85), vec2(1.0, 2.7));
			float mull = step(mod(p.x, 1.5), 0.08);
			col = mix(col, mix(glass, vec3(0.35), mull), band);
			rough = mix(rough, 0.12, band * (1.0 - mull)); metal = mix(metal, 0.35, band);
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = glow;
}
