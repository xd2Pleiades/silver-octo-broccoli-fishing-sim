shader_type spatial;
// Unshaded: the light on the water is worked out here. Godot would add a second sky reflection on top.
render_mode unshaded, cull_disabled, shadows_disabled;

// Wave components copied from game.py WaveField (lines 603-639), evaluated here in metres.
// comp_dk[i] = (amp in sim units, k per sim unit, dir.x, dir.y); comp_wp[i] = (omega, phase, 0, 0).
// One sim unit = 0.02 m. Sim (x, y) is world (x, z).
uniform vec4 comp_dk[4];
uniform vec4 comp_wp[4];
uniform float time = 0.0;
uniform vec3 view_center = vec3(0.0);
uniform float fade_near = 400.0;
uniform float fade_far = 520.0;
uniform float horizon_fade0 = 650.0;
uniform float horizon_fade1 = 1250.0;

uniform float strength = 0.4;
uniform float wind = 0.2;
uniform float ripple_amp = 0.08;
uniform float h_max = 1.0;          // highest possible crest in metres
uniform float sun_energy = 1.0;     // 0 when cloud hides the sun
uniform vec4 deep_color : source_color = vec4(0.02, 0.16, 0.22, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.05, 0.42, 0.42, 1.0);
uniform vec4 sky_color : source_color = vec4(0.22, 0.45, 0.78, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.72, 0.82, 0.88, 1.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform float daylight = 1.0;

uniform sampler2D ripple_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D ripple_b : repeat_enable, filter_linear_mipmap;

// Hull mask: ship space is metres, bow +x, starboard +z. ship_half = (length, beam).
uniform mat4 ship_xform_inv;
uniform vec2 ship_half = vec2(33.0, 8.0);
uniform float hull_mask = 0.0;
// Cutaway trench: water removed from the centreline out to cut_w metres on starboard, cut_margin past each end.
uniform float cut_on = 0.0;
uniform float cut_w = 12.0;
uniform float cut_margin = 2.0;
uniform float ship_speed = 0.0;
uniform vec2 wind_dir = vec2(1.0, 0.0);

varying vec3 v_wpos;
varying vec2 v_grad;
varying float v_h;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz / 0.02;
	float h = 0.0;
	vec2 g = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		float amp = comp_dk[i].x;
		float k = comp_dk[i].y;
		vec2 dir = comp_dk[i].zw;
		float arg = k * dot(dir, p) - comp_wp[i].x * time + comp_wp[i].y;
		h += amp * sin(arg);
		g += amp * k * dir * cos(arg);
	}
	// Height in metres; g is the slope dh/dx, dh/dz (dimensionless). Amplitude fades out far away.
	float fade = 1.0 - smoothstep(fade_near, fade_far, distance(wp.xz, view_center.xz));
	h *= 0.02 * fade;
	g *= fade;
	VERTEX.y = h;
	NORMAL = normalize(vec3(-g.x, 1.0, -g.y));
	v_wpos = vec3(wp.x, h, wp.z);
	v_grad = g;
	v_h = h;
}

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	vec3 wp = v_wpos;

	// Hull outline in ship space: no water inside the hull.
	vec3 sp = (ship_xform_inv * vec4(wp, 1.0)).xyz;
	float L = ship_half.x;
	float B = ship_half.y;
	float u = (sp.x + 0.5 * L) / L;
	bool in_x = u >= 0.0 && u <= 1.0;
	float fac = 1.0;
	if (in_x) {
		if (u < 0.15) {
			fac = mix(0.82, 1.0, smoothstep(0.0, 0.15, u));
		} else if (u > 0.6) {
			fac = 1.0 - pow((u - 0.6) / 0.4, 1.8);
		}
	}
	bool on = hull_mask > 0.5;
	if (on && in_x && abs(sp.z) < 0.5 * B * fac) {
		discard;
	}
	if (cut_on > 0.5 && abs(sp.x) < 0.5 * L + cut_margin && sp.z > 0.0 && sp.z < cut_w) {
		discard;
	}

	// Three scrolling ripple layers with features of about 0.5, 2 and 8 m, fading with distance.
	float dcam = distance(wp.xz, CAMERA_POSITION_WORLD.xz);
	float f1 = 1.0 - smoothstep(15.0, 90.0, dcam);
	float f2 = 1.0 - smoothstep(80.0, 350.0, dcam);
	vec2 n1 = texture(ripple_a, rot2(wp.xz + vec2(time * 0.7, time * 0.5), 0.4) / 13.0).xy * 2.0 - 1.0;
	vec2 n2 = texture(ripple_b, rot2(wp.xz + vec2(-time * 0.9, time * 0.6), -0.9) / 37.0).xy * 2.0 - 1.0;
	vec2 n3 = texture(ripple_a, rot2(wp.xz + vec2(time * 1.1, -time * 1.4), 1.7) / 190.0 + vec2(0.37, 0.61)).xy * 2.0 - 1.0;
	vec2 rip = (n1 * 0.7 * f1 + n2 * f2 + n3 * 0.8) * ripple_amp;
	vec2 gt = v_grad + rip;

	vec3 N = normalize(vec3(-gt.x, 1.0, -gt.y));
	vec3 V = normalize(CAMERA_POSITION_WORLD - wp);
	float ndv = clamp(dot(N, V), 0.03, 1.0);
	float F = min(0.02 + 0.98 * pow(1.0 - ndv, 5.0), 0.62);
	vec3 R = reflect(-V, N);
	vec3 sky_refl = mix(horizon_color.rgb, sky_color.rgb, smoothstep(0.0, 0.45, abs(R.y)));

	// Light under this sky, 1 at clear noon.
	vec3 amb = mix(sky_color.rgb, horizon_color.rgb, 0.4) / 0.42;
	amb = mix(vec3(dot(amb, vec3(0.3, 0.6, 0.1))), amb, 0.45) + vec3(0.09, 0.10, 0.12);
	vec3 sd = normalize(sun_dir);
	float sunk = sun_energy * smoothstep(-0.02, 0.25, sd.y);

	float crest = v_h / max(h_max, 0.05);                 // -1 trough to 1 highest crest
	vec3 body = deep_color.rgb * amb * (0.75 + 0.25 * N.y + 0.35 * dot(N, sd) * sunk);
	body += shallow_color.rgb * amb * smoothstep(0.1, 0.9, crest) * (0.15 + 0.45 * strength) * (0.4 + 0.6 * sunk);

	// Whitecaps break on the crests, not on the slopes; streaks of old foam lie along the wind.
	vec2 wd = normalize(wind_dir);
	vec2 wperp = vec2(-wd.y, wd.x);
	float blow = clamp(wind * 0.7 + strength * 0.5, 0.0, 1.0);
	float big = texture(ripple_b, wp.xz / 90.0 + vec2(time * 0.01)).r;
	float fine = texture(ripple_a, wp.xz / 9.0 + vec2(time * 0.03, 0.0)).g * 0.6 + texture(ripple_b, wp.xz / 3.5).r * 0.4;
	float edge = mix(1.25, 0.28, blow);
	float cap = smoothstep(edge, edge + 0.35, crest + (big - 0.5) * 1.3) * step(0.25, wind + strength * 0.5);
	float foam = smoothstep(0.66 - 0.29 * cap, 0.8 - 0.25 * cap, fine) * (0.35 + 0.65 * cap) * step(0.01, cap);
	float streak = texture(ripple_a, vec2(dot(wp.xz, wd) / 160.0, dot(wp.xz, wperp) / 14.0)).g;
	foam = max(foam, smoothstep(0.62, 0.85, streak) * smoothstep(0.55, 0.95, wind) * 0.35 * (1.0 - smoothstep(150.0, 450.0, dcam)));

	// Wake in ship space: a V behind the stern and a churned strip, broken up by noise and fading behind.
	float wake = 0.0;
	float ws = clamp(ship_speed * 1.6, 0.0, 1.0);
	if (on && ship_speed > 0.01) {
		float s = -0.5 * L - sp.x;
		float az = abs(sp.z);
		float reach = 15.0 + 70.0 * ship_speed;
		if (s > 0.0 && s < reach) {
			float fw = 1.0 - smoothstep(0.0, reach, s);
			float armc = 0.6 + 0.2 * s;
			float armw = 0.5 + 0.06 * s;
			float arms = exp(-pow((az - armc) / armw, 2.0));
			float sw = 0.5 * B * (0.9 + 0.02 * s);
			float churn = 1.0 - smoothstep(0.5 * sw, 1.2 * sw, az);
			float wn = texture(ripple_a, sp.xz / 22.0).r * 0.6 + texture(ripple_b, sp.xz / 9.0).r * 0.4;
			float broken = smoothstep(0.35, 0.7, wn);
			wake = fw * max(0.9 * arms, 0.8 * churn) * broken * ws;
		}
	}
	if (on && in_x) {
		float hw = 0.5 * B * fac;
		float d = abs(abs(sp.z) - hw);
		float line = 1.0 - smoothstep(0.03, 0.14, d);
		wake = max(wake, line * ws);
	}
	foam = max(foam, wake);
	float fo = clamp(foam, 0.0, 1.0);

	vec3 foam_col = vec3(0.72, 0.76, 0.76) * (amb * 0.9 + sun_color.rgb * 0.35 * sunk) + vec3(0.012, 0.014, 0.018);

	// Sun glint: a broad sheen plus sparkles from the ripples.
	float sdot = max(dot(R, sd), 0.0);
	vec3 glint = sun_color.rgb * (pow(sdot, 260.0) * 5.0 + pow(sdot, 24.0) * 0.12) * sunk;
	vec3 col = mix(mix(body, sky_refl, F) + glint, foam_col, fo);

	// Far sea melts into the horizon colour, so the mesh edge does not show.
	float far = smoothstep(horizon_fade0, horizon_fade1, dcam);
	ALBEDO = mix(col, horizon_color.rgb, far);
}
