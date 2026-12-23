shader_type sky;

uniform vec4 zenith_color : source_color = vec4(0.22, 0.45, 0.78, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.72, 0.82, 0.88, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float cloud = 0.3;
uniform float rain = 0.0;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float daylight = 1.0;
uniform vec2 drift = vec2(0.0);
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 e = EYEDIR;
	float el = e.y;
	float h = clamp(el, 0.0, 1.0);
	vec3 col = mix(horizon_color.rgb, zenith_color.rgb, pow(h, 0.55));

	// Grey, flat sky in rain.
	vec3 grey_sky = vec3(0.45, 0.48, 0.5) * (0.35 + 0.65 * daylight);
	col = mix(col, grey_sky, clamp(0.85 * rain + 0.1 * storm, 0.0, 1.0));

	// Sun disc and glow, only above the horizon.
	vec3 sd = normalize(sun_dir);
	float sdot = max(dot(e, sd), 0.0);
	float disc = smoothstep(0.9993, 0.9998, sdot);
	float glow = pow(sdot, 12.0) * 0.35 + pow(sdot, 120.0) * 0.5;
	float sun_vis = smoothstep(-0.02, 0.05, sd.y) * (1.0 - 0.9 * rain);
	col += sun_color.rgb * (disc * 6.0 + glow) * sun_vis;

	// Clouds: three octaves of drifting noise make large soft cumulus. Coverage follows cloud.
	// Storm cloud is dark. Lightning lights the cloud, not the whole dome.
	float dens = 0.0;
	if (el > 0.0) {
		vec2 uv = e.xz / (el + 0.12) * 0.6 + drift;
		float n = texture(cloud_noise, uv).r * 0.5
			+ texture(cloud_noise, uv * 2.03 + vec2(0.31, 0.17)).r * 0.3
			+ texture(cloud_noise, uv * 4.1 + vec2(0.7, 0.2)).r * 0.2;
		float thresh = 0.66 - 0.42 * cloud;
		dens = smoothstep(thresh - 0.12, thresh + 0.18, n);
		vec3 cloud_col = mix(vec3(0.03, 0.035, 0.05), vec3(0.95, 0.96, 0.98), daylight);
		float dark = clamp(0.9 * rain + 0.5 * storm, 0.0, 1.0);
		cloud_col = mix(cloud_col, vec3(0.1, 0.105, 0.12) * (0.25 + 0.75 * daylight), dark);
		col = mix(col, cloud_col, dens * smoothstep(0.0, 0.2, el) * 0.95);
		col += vec3(0.7, 0.8, 1.0) * flash * dens * 0.7 * smoothstep(0.0, 0.2, el);
	}

	// Full overcast: heavy, uneven cloud with no gaps.
	float over = smoothstep(0.7, 1.0, cloud);
	if (over > 0.0) {
		vec2 ov = e.xz / (max(el, 0.0) + 0.18) * 0.35 + drift * 0.8;
		float on = texture(cloud_noise, ov).r * 0.65 + texture(cloud_noise, ov * 2.7 + vec2(0.4)).r * 0.35;
		vec3 oc = horizon_color.rgb * mix(1.0, mix(0.45, 1.1, smoothstep(0.25, 0.75, on)), smoothstep(0.0, 0.25, el));
		oc += vec3(0.5, 0.6, 0.8) * flash * smoothstep(0.35, 0.7, on) * smoothstep(0.0, 0.2, el);
		col = mix(col, oc, over);
	}

	// Stars at night, hidden by cloud.
	float night = clamp(1.0 - daylight * 4.0, 0.0, 1.0);
	if (el > 0.0) {
		vec3 cell = floor(e * 420.0);
		float s = hash3(cell);
		float star = step(0.9975, s) * (0.4 + 0.6 * hash3(cell + vec3(7.0)));
		col += vec3(star) * night * (1.0 - 0.9 * cloud) * (1.0 - dens) * smoothstep(0.0, 0.2, el);
	}

	COLOR = col;
}
