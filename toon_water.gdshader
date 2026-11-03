shader_type spatial;
// ماء على ستايل Spider-Verse / كوميكس:
// - ألوان بشرائح (عميق / متوسط / فاتح) والانتقال بينها بنقط halftone مثبتة على سطح الماء نفسه
// - خطوط حبر كنتورية متقطعة (مثل ضربات القلم) تتحرك مع التيار، مع خطوط طباعة بعرض ثابت بالبكسل
// - بقع رغوة بيضاء بحدود حبر
// - مسار لمعان الشمس على شكل شرطات
// - دوائر الرذاذ (ripples) لما العربية تقع
// - ضباب بعيد بلون الأفق، فالبحر يذوب في السما بدون حد ظاهر
// opaque بدون قراءة الشاشة، فيكتب في الـ depth وينفع مع ink_edges. شغال على Mobile و Compatibility و Forward+.

render_mode unshaded, cull_disabled;

uniform float u_time = 0.0;                                    // يجي من water_zone.gd

uniform vec3 deep_color : source_color = vec3(0.10, 0.17, 0.42);
uniform vec3 mid_color : source_color = vec3(0.16, 0.45, 0.68);
uniform vec3 light_color : source_color = vec3(0.45, 0.80, 0.86);
uniform vec3 foam_color : source_color = vec3(0.97, 0.97, 1.0);
uniform vec3 ink_color : source_color = vec3(0.05, 0.04, 0.11);
uniform vec3 haze_color : source_color = vec3(0.72, 0.56, 0.62);
uniform vec3 sun_color : source_color = vec3(1.0, 0.82, 0.35);
uniform vec3 sun_dir = vec3(0.4, 0.3, -0.8);                   // اتجاه الشمس (من water_zone.gd)
uniform float sun_path_width : hint_range(0.001, 0.2) = 0.03;

uniform float wave_height = 0.3;                                // ارتفاع الموج بالمتر (صغير أحسن عشان خطوط ink_edges)
uniform float pattern_scale : hint_range(0.02, 1.0) = 0.09;     // أكبر = تفاصيل أصغر
uniform float flow_speed = 0.25;
uniform float bands : hint_range(2.0, 6.0) = 3.0;
uniform float dots_per_meter = 1.3;
uniform float line_density : hint_range(1.0, 16.0) = 4.0;       // عدد خطوط الحبر
uniform float line_px : hint_range(0.5, 4.0) = 1.7;             // سُمك الخط بالبكسل
uniform float foam_level : hint_range(0.5, 0.95) = 0.74;        // أقل = رغوة أكثر
uniform float haze_start = 40.0;
uniform float haze_end = 520.0;
uniform vec3 sky_reflect : source_color = vec3(0.78, 0.45, 0.70);   // انعكاس السما (وردي بنفسجي)
uniform float reflect_amount : hint_range(0.0, 1.0) = 0.55;
uniform float boil_fps = 8.0;

// آخر 4 رذاذات: x,z = المكان، y = (غير مستخدم)... الترتيب: (x, z, وقت البداية, القوة)
uniform vec4 ripple0 = vec4(0.0, 0.0, -1000.0, 0.0);
uniform vec4 ripple1 = vec4(0.0, 0.0, -1000.0, 0.0);
uniform vec4 ripple2 = vec4(0.0, 0.0, -1000.0, 0.0);
uniform vec4 ripple3 = vec4(0.0, 0.0, -1000.0, 0.0);

varying vec3 v_world;
varying float v_dist;
varying float v_px;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dcam = length(w.xz - CAMERA_POSITION_WORLD.xz);
	float fade = 1.0 - smoothstep(80.0, 260.0, dcam);
	float h = sin(w.x * 0.11 + u_time * 0.9) * 0.5
			+ sin(w.z * 0.083 - u_time * 0.7 + w.x * 0.05) * 0.35
			+ sin((w.x + w.z) * 0.19 + u_time * 1.3) * 0.15;
	VERTEX.y += h * wave_height * fade;
	v_world = w;
	v_dist = max(length(w - CAMERA_POSITION_WORLD), 0.01);
	v_px = v_dist * 2.0 / (PROJECTION_MATRIX[1][1] * max(VIEWPORT_SIZE.y, 1.0));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + 17.1;
		a *= 0.5;
	}
	return s / 0.875;
}

// نقط halftone على شبكة 45 درجة
float halftone(vec2 p, float cov) {
	vec2 r = vec2(p.x + p.y, p.x - p.y) * 0.70710678;
	vec2 f = fract(r) - 0.5;
	float rad = sqrt(clamp(cov, 0.0, 1.0)) * 0.82;
	float dotm = 1.0 - smoothstep(rad - 0.05, rad + 0.05, length(f));
	return dotm * smoothstep(0.0, 0.05, cov);
}

vec3 ramp(float v) {
	return mix(mix(deep_color, mid_color, clamp(v * 2.0, 0.0, 1.0)), light_color, clamp(v * 2.0 - 1.0, 0.0, 1.0));
}

// دوائر الرذاذ: x = رغوة، y = حدود الحبر
vec2 ripple(vec2 p, vec4 r) {
	float age = u_time - r.z;
	if (age < 0.0 || age > 2.8) {
		return vec2(0.0);
	}
	float d = distance(p, r.xy);
	float radius = 1.0 + age * (6.0 + 2.0 * r.w);
	float w = (0.35 + 0.25 * age) * (1.0 - age / 2.8);
	float dd = abs(d - radius);
	float band = step(dd, w);
	float edge = 1.0 - smoothstep(0.0, 0.07 * (1.0 + age), abs(dd - w));
	float dd2 = abs(d - radius * 0.62);
	float w2 = w * 0.6;
	float band2 = step(dd2, w2) * step(0.25, age);
	float edge2 = (1.0 - smoothstep(0.0, 0.06 * (1.0 + age), abs(dd2 - w2))) * step(0.25, age);
	return vec2(max(band, band2), max(edge, edge2));
}

void fragment() {
	vec2 p = v_world.xz;
	float t = u_time;
	float bt = floor(t * boil_fps);
	vec2 jit = vec2(hash21(vec2(bt, 1.7)), hash21(vec2(bt, 9.1))) * 0.6;

	float far_k = smoothstep(25.0, 220.0, v_dist);

	// حقل الارتفاع (طبقتين بتيارات مختلفة)
	vec2 q = p * pattern_scale;
	float h1 = fbm(q + vec2(t * flow_speed, t * flow_speed * 0.45) + jit);
	float h2 = fbm(q * 1.9 - vec2(t * flow_speed * 0.7, -t * flow_speed * 0.6) + jit.yx + 31.0);
	float h = clamp((h1 * 0.65 + h2 * 0.35 - 0.5) * 1.9 + 0.5, 0.0, 1.0);
	h = mix(h, 0.5, far_k * 0.85);

	// شرائح لونية، وبين كل شريحتين نقط
	float hb = h * bands;
	float lo = floor(hb);
	float fb = hb - lo;
	float nb = max(bands - 1.0, 1.0);
	vec3 c_lo = ramp(min(lo, nb) / nb);
	vec3 c_hi = ramp(min(lo + 1.0, nb) / nb);
	float cov = smoothstep(0.55, 1.0, fb);
	float dm = mix(halftone(p * dots_per_meter, cov), cov, smoothstep(0.3, 0.7, v_px * dots_per_meter));
	vec3 col = mix(c_lo, c_hi, dm);

	// انعكاس السما: كل ما النظر أقرب للأفق، الماء يميل للون السما
	float elev = clamp((CAMERA_POSITION_WORLD.y - v_world.y) / v_dist, 0.0, 1.0);
	col = mix(col, sky_reflect, pow(1.0 - elev, 6.0) * reflect_amount);

	// مسار لمعان الشمس (شرطات)
	vec2 dir = normalize(p - CAMERA_POSITION_WORLD.xz + vec2(1e-4));
	float az = dot(dir, normalize(sun_dir.xz + vec2(1e-5)));
	float path = smoothstep(1.0 - sun_path_width, 1.0 - sun_path_width * 0.3, az);
	col = mix(col, sun_color, path * step(0.58, h2));

	// رغوة بيضاء بحدود ثابتة العرض بالبكسل
	float fw = max(fwidth(h), 0.0001);
	float dpx = (h - foam_level) / fw;
	float crest = smoothstep(-0.7, 0.7, dpx) * (1.0 - far_k);
	float foam_line = (1.0 - smoothstep(line_px * 0.5, line_px * 0.5 + 1.0, abs(dpx))) * (1.0 - far_k);
	col = mix(col, foam_color, crest);

	// خطوط حبر كنتورية، كل مستوى له تقطيعات مختلفة (مثل ضربات القلم)
	float u = h * line_density;
	float fu = max(fwidth(u), 0.0001);
	float du = abs(fract(u + 0.5) - 0.5) / fu;
	float wn = line_px * (0.6 + 0.8 * vnoise(q * 3.0 + bt * 0.9));
	float contour = 1.0 - smoothstep(wn * 0.5, wn * 0.5 + 1.0, du);
	contour *= 1.0 - smoothstep(0.25, 0.5, fu);
	contour *= smoothstep(0.30, 0.45, vnoise(p * 0.35 + bt * 0.1 + floor(u + 0.5) * 5.3));
	contour *= 1.0 - far_k;

	// رذاذ العربية
	vec2 rp = max(max(ripple(p, ripple0), ripple(p, ripple1)), max(ripple(p, ripple2), ripple(p, ripple3)));
	col = mix(col, foam_color, rp.x);

	float ink = max(max(contour, foam_line), rp.y);
	col = mix(col, ink_color, ink * 0.9);

	// ضباب الأفق
	float haze = smoothstep(haze_start, haze_end, v_dist);
	col = mix(col, haze_color, haze);

	ALBEDO = col;
}
