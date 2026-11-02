shader_type sky;
// سكاي بوكس كرتوني على ستايل Spider-Verse (مايلز موراليس):
// - تدرّج ألوان بشرائح، والانتقال بين الشرائح بنقط halftone (Ben-Day dots) زي الكوميكس المطبوع
// - شمس مسطحة بخط حبر وهالة من النقط
// - غيوم كرتونية مرسومة من دوائر بقاع مسطح، خط حبر نضيف وظل بنقط
// - الخطوط بتهتز (boil) والنقط ثابتة على الشاشة
// شغال على Mobile و Compatibility و Forward+.

// ----- ألوان السما والأرض -----
uniform vec3 top_color : source_color = vec3(0.16, 0.10, 0.40);
uniform vec3 mid_color : source_color = vec3(0.36, 0.28, 0.80);
uniform vec3 low_color : source_color = vec3(0.95, 0.35, 0.60);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.74, 0.35);
uniform vec3 ground_near_color : source_color = vec3(0.22, 0.50, 0.62);
uniform vec3 ground_haze_color : source_color = vec3(0.95, 0.62, 0.55);
uniform float bands : hint_range(2.0, 14.0) = 7.0;
uniform float ground_bands : hint_range(2.0, 14.0) = 5.0;
uniform float gradient_power : hint_range(0.3, 1.5) = 0.6;

// ----- Halftone -----
uniform float halftone_amount : hint_range(0.0, 1.0) = 1.0;   // 0 = شرائح بدون نقط
uniform float dots_per_height = 80.0;                          // عدد النقط على ارتفاع الشاشة (أكبر = نقط أصغر)
uniform float dot_start : hint_range(0.0, 0.95) = 0.5;         // من أي نقطة في الشريحة تبدأ النقط

// ----- الحبر -----
uniform vec3 line_color : source_color = vec3(0.05, 0.05, 0.08);
uniform float horizon_line_width : hint_range(0.001, 0.05) = 0.004;
uniform float boil_fps = 8.0;
uniform float grain_amount : hint_range(0.0, 0.1) = 0.02;

// ----- الشمس -----
uniform vec3 sun_dir = vec3(0.4, 0.3, -0.8);
uniform vec3 sun_color : source_color = vec3(1.0, 0.85, 0.30);
uniform vec3 halo_color : source_color = vec3(1.0, 0.55, 0.45);
uniform float sun_size : hint_range(0.0, 0.5) = 0.07;
uniform float sun_outline : hint_range(0.0, 0.05) = 0.008;
uniform float sun_halo : hint_range(0.0, 0.4) = 0.12;

// ----- الغيوم -----
uniform vec3 cloud_color : source_color = vec3(1.0, 0.88, 0.90);
uniform vec3 cloud_shade_color : source_color = vec3(0.72, 0.45, 0.78);
uniform float cloud_count = 9.0;                               // لازم رقم صحيح (عدد خانات الغيوم حوالين الدايرة)
uniform float cloud_rows = 1.3;
uniform float cloud_base_el = 0.10;                            // ارتفاع أول صف غيوم فوق الأفق (راديان)
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.6;        // نسبة الخانات اللي فيها غيمة
uniform float cloud_size : hint_range(0.3, 1.5) = 1.0;
uniform float cloud_wind = 0.01;
uniform float cloud_outline : hint_range(0.0, 0.05) = 0.012;
uniform float cloud_wobble : hint_range(0.0, 0.05) = 0.012;
uniform float cloud_shade_h : hint_range(0.0, 0.3) = 0.07;
uniform float cloud_shade_dots : hint_range(0.0, 1.0) = 1.0;   // 1 = ظل بنقط، 0 = ظل مصمت
uniform float edge_soft = 0.003;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// نقط halftone على شبكة مائلة 45 درجة. cov = نسبة التغطية 0..1
float halftone(vec2 p, float cov) {
	vec2 r = vec2(p.x + p.y, p.x - p.y) * 0.70710678;
	vec2 f = fract(r) - 0.5;
	float rad = sqrt(clamp(cov, 0.0, 1.0)) * 0.82;
	float dotm = 1.0 - smoothstep(rad - 0.05, rad + 0.05, length(f));
	return dotm * smoothstep(0.0, 0.05, cov);
}

vec3 sky_ramp(float x) {
	vec3 c = mix(horizon_color, low_color, smoothstep(0.0, 0.28, x));
	c = mix(c, mid_color, smoothstep(0.22, 0.6, x));
	return mix(c, top_color, smoothstep(0.55, 1.0, x));
}

vec3 ground_ramp(float x) {
	return mix(ground_haze_color, ground_near_color, smoothstep(0.0, 0.6, x));
}

// تدرج ناعم (للإضاءة المحيطة والانعكاسات)
vec3 smooth_color(vec3 dir) {
	if (dir.y >= 0.0) {
		return sky_ramp(pow(clamp(dir.y, 0.0, 1.0), gradient_power));
	}
	return ground_ramp(pow(clamp(-dir.y, 0.0, 1.0), 0.5));
}

// تدرج بشرائح + نقط halftone في آخر كل شريحة
vec3 banded_color(vec3 dir, vec2 sp) {
	bool is_ground = dir.y < 0.0;
	float t = is_ground ? pow(clamp(-dir.y, 0.0, 1.0), 0.5) : pow(clamp(dir.y, 0.0, 1.0), gradient_power);
	float nb = is_ground ? ground_bands : bands;
	float x = t * nb;
	float k = floor(x);
	float fb = x - k;
	float c0x = (k + 0.5) / nb;
	float c1x = min(k + 1.5, nb - 0.5) / nb;
	vec3 a = is_ground ? ground_ramp(c0x) : sky_ramp(c0x);
	vec3 b = is_ground ? ground_ramp(c1x) : sky_ramp(c1x);
	float cov = smoothstep(dot_start, 1.0, fb) * halftone_amount;
	return mix(a, b, halftone(sp, cov));
}

// مسافة موقّعة لغيمة كرتونية: 4 دوائر + قاع مسطح. (سالب = جوه الغيمة)
float cloud_sdf(vec2 f, float cx, float row) {
	float best = 10.0;
	for (int i = -1; i <= 1; i++) {
		float dx = float(i);
		float nx = cx + dx;
		nx = nx - cloud_count * floor(nx / cloud_count);
		float h1 = hash21(vec2(nx, row));
		if (h1 <= cloud_cover) {
			float h2 = hash21(vec2(nx + 11.0, row + 5.0));
			float h3 = hash21(vec2(nx + 23.0, row + 9.0));
			float s = cloud_size * mix(0.75, 1.15, h3);
			vec2 c = vec2(0.5 + (h2 - 0.5) * 0.35, 0.30 + 0.12 * h3);
			vec2 q = (f - vec2(dx, 0.0) - c) / s;
			float d1 = length(q - vec2(-0.20, 0.00)) - 0.17;
			float d2 = length(q - vec2(0.00, 0.07)) - 0.22;
			float d3 = length(q - vec2(0.21, 0.00)) - 0.16;
			float d4 = length(q - vec2(0.38, -0.03)) - 0.11;
			float d = min(min(d1, d2), min(d3, d4));
			d = max(d, -0.07 - q.y);
			best = min(best, d * s);
		}
	}
	return best;
}

void sky() {
	vec3 dir = EYEDIR;
	vec3 col = smooth_color(dir);

	// ملحوظة: Godot ما بيسمح بـ return جوه sky()، عشان كده كله جوه if
	if (!AT_CUBEMAP_PASS) {
		float tick = floor(TIME * boil_fps);

		// شبكة النقط ثابتة على الشاشة (زي طبعة الكوميكس)
		vec2 vp = FRAGCOORD.xy / max(SCREEN_UV, vec2(0.0001));
		vec2 sp = SCREEN_UV * vec2(vp.x / max(vp.y, 1.0), 1.0) * dots_per_height;

		col = banded_color(dir, sp);

		// خط الأفق
		float wob = sin(atan(dir.x, dir.z) * 22.0 + tick * 1.7) * 0.0012;
		float hl = 1.0 - smoothstep(horizon_line_width * 0.5, horizon_line_width, abs(dir.y + wob));
		col = mix(col, line_color, hl);

		// الشمس: هالة بنقط، حلقة حبر، قرص
		float above = step(0.0, dir.y);
		float ang = acos(clamp(dot(dir, normalize(sun_dir)), -1.0, 1.0));
		float halo_cov = (1.0 - smoothstep(sun_size, sun_size + sun_halo, ang)) * above;
		col = mix(col, halo_color, halftone(sp, halo_cov));
		col = mix(col, line_color, step(ang, sun_size + sun_outline) * above);
		col = mix(col, sun_color, step(ang, sun_size) * above);

		// الغيوم
		float el = asin(clamp(dir.y, -1.0, 1.0));
		vec2 g = vec2(atan(dir.x, dir.z) / 6.28318530718 * cloud_count + TIME * cloud_wind, (el - cloud_base_el) * cloud_rows);
		float row = floor(g.y);
		if (el > 0.0 && row >= 0.0 && row < 2.0) {
			float cid = floor(g.x);
			vec2 f = fract(g);

			float sdf = cloud_sdf(f, cid, row);
			sdf += (vnoise(g * 7.0 + vec2(tick * 1.7, tick * 2.3)) - 0.5) * cloud_wobble;

			float ink = 1.0 - smoothstep(cloud_outline, cloud_outline + edge_soft, sdf);
			float body = 1.0 - smoothstep(0.0, edge_soft, sdf);

			float sdf2 = cloud_sdf(f - vec2(0.0, cloud_shade_h), cid, row);
			float shade = body * smoothstep(0.0, 0.01, sdf2);
			float dots = halftone(sp * 1.15, 0.6);
			vec3 fill = mix(cloud_color, cloud_shade_color, shade * mix(1.0, dots, cloud_shade_dots));

			col = mix(col, line_color, ink);
			col = mix(col, fill, body);
		}

		col += (hash21(FRAGCOORD.xy * 0.731 + tick) - 0.5) * grain_amount;
	}

	COLOR = col;
}