shader_type spatial;
// بوست-بروسيس على الشاشة كلها (بيتحط على الكاميرا بواسطة ink_edges.gd):
// 1) خطوط حبر مرسومة باليد على كل حواف العالم (الطريق، الرصيف، المباني، العربية...)
//    من العمق فقط، فشغال على Mobile و Compatibility و Forward+.
//    الخط بيتسمّك ويرق، يتقطع شوية (حبر ناشف)، وجنبه خط تاني خفيف مزاح (سكتش بالرصاص).
// 2) تدريج ألوان للعالم (ماعدا السما): تغميق + تشبّع + ظلال بنفسجية، عشان ما يبقى منوّر زيادة.
// 3) انزياح ألوان خفيف (طباعة Spider-Verse) + حبيبات ورق + فينيت.

render_mode unshaded, depth_test_disabled, cull_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform bool compat_depth = false;                 // يتظبط من السكربت (Compatibility عمقه مختلف)

// ----- الحبر -----
uniform vec3 ink_color : source_color = vec3(0.06, 0.04, 0.11);
uniform float ink_opacity : hint_range(0.0, 1.0) = 0.95;
uniform float line_px : hint_range(0.5, 4.0) = 1.3;          // سُمك الخط (بكسل على شاشة 1080)
uniform float edge_threshold : hint_range(0.002, 0.3) = 0.06; // أقل = خطوط أكثر (تحس بالتفاصيل الصغيرة)
uniform float wobble_px : hint_range(0.0, 5.0) = 1.6;        // تموّج الخط
uniform float gaps : hint_range(0.0, 1.0) = 0.25;            // تقطيع الحبر الناشف
uniform float sketch_amount : hint_range(0.0, 1.0) = 0.35;   // الخط الثاني الخفيف المزاح
uniform float boil_fps = 8.0;

// ----- تدريج الألوان -----
uniform float exposure : hint_range(0.3, 1.5) = 0.85;
uniform float saturation : hint_range(0.5, 1.8) = 1.15;
uniform float gamma_contrast : hint_range(0.7, 1.6) = 1.12;  // أكبر = ألوان أغمق وأغنى
uniform vec3 shadow_tint : source_color = vec3(0.55, 0.45, 0.95);
uniform float shadow_tint_amount : hint_range(0.0, 1.0) = 0.45;
uniform float shadow_range : hint_range(0.05, 1.0) = 0.35;

// ----- رغوة الشاطئ (بتظهر لما water_zone.gd موجود) -----
uniform float water_level = -100000.0;
uniform float shore_height : hint_range(0.0, 1.5) = 0.35;
uniform vec3 foam_color : source_color = vec3(0.97, 0.97, 1.0);

// ----- طباعة -----
uniform float misregister_px : hint_range(0.0, 4.0) = 1.0;
uniform float grain : hint_range(0.0, 0.2) = 0.03;
uniform float vignette : hint_range(0.0, 1.0) = 0.25;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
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

// x = 1/عمق (0 للسما)، y = 1 لو سما
vec2 tap(vec2 uv) {
	float d = texture(depth_tex, uv).x;
	bool sky = compat_depth ? (d > 0.99999) : (d < 0.000001);
	vec3 ndc = vec3(uv * 2.0 - 1.0, compat_depth ? d * 2.0 - 1.0 : d);
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float lin = -v.z / v.w;
	float iz = 1.0 / max(lin, 0.0001);
	return vec2(sky ? 0.0 : iz, sky ? 1.0 : 0.0);
}

vec3 view_pos(vec2 uv) {
	float d = texture(depth_tex, uv).x;
	vec3 ndc = vec3(uv * 2.0 - 1.0, compat_depth ? d * 2.0 - 1.0 : d);
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	return v.xyz / v.w;
}

// كشف حواف: الفرق الثاني لمقلوب العمق. الأسطح المستوية = صفر بالضبط،
// فبيطلع خط بس عند الحواف الخارجية والطيّات (طريق/رصيف، أجزاء العربية).
float edge(vec2 uv, float r_px) {
	// نثبّت نقاط القراءة على بكسلات صحيحة ومتماثلة. لو انزاحت بكسور بكسل
	// (بسبب الاهتزاز) تطلع حواف وهمية على الطريق على شكل شبكة.
	vec2 ts = vec2(textureSize(depth_tex, 0));
	vec2 cp = floor(uv * ts) + 0.5;
	float ri = max(1.0, floor(r_px * ts.y / VIEWPORT_SIZE.y + 0.5));
	vec2 c = tap(cp / ts);
	vec2 l = tap((cp + vec2(-ri, 0.0)) / ts);
	vec2 r = tap((cp + vec2(ri, 0.0)) / ts);
	vec2 u = tap((cp + vec2(0.0, -ri)) / ts);
	vec2 d = tap((cp + vec2(0.0, ri)) / ts);
	if (c.y + l.y + r.y + u.y + d.y > 0.5) {
		return 0.0;   // جنب السما: خط الأفق من شيدر السما نفسه
	}
	float h = abs(l.x + r.x - 2.0 * c.x);
	float v = abs(u.x + d.x - 2.0 * c.x);
	float m = max(max(c.x, l.x), max(max(r.x, u.x), d.x));
	return max(h, v) / max(m, 0.00001);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = uv * VIEWPORT_SIZE;
	float sc = VIEWPORT_SIZE.y / 1080.0;
	float t = floor(TIME * boil_fps);

	// لون الشاشة مع انزياح القنوات
	vec2 mo = vec2(misregister_px * sc, 0.0) / VIEWPORT_SIZE;
	vec3 col;
	col.r = texture(screen_tex, uv + mo).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - mo).b;

	// تدريج ألوان للعالم فقط (السما ليها لوحتها الخاصة)
	if (tap(uv).y < 0.5) {
		col *= exposure;
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(lum), col, saturation);
		col = pow(max(col, vec3(0.0)), vec3(gamma_contrast));
		float sh = 1.0 - smoothstep(0.0, shadow_range, lum);
		col = mix(col, col * shadow_tint * 1.7, sh * shadow_tint_amount);
	}

	// رغوة الشاطئ: أي جدار أو عمود يلامس الماء ياخذ شريط أبيض بخط حبر على حافته.
	// نعرف الجدار من ميل السطح (من العمق) ومن ارتفاعه في العالم، فما نحتاج أي مجسم إضافي.
	float shore_line = 0.0;
	if (water_level > -90000.0 && tap(uv).y < 0.5) {
		vec2 ts = vec2(textureSize(depth_tex, 0));
		vec2 cp = floor(uv * ts) + 0.5;
		vec3 pc = view_pos(cp / ts);
		vec3 pr = view_pos((cp + vec2(1.0, 0.0)) / ts);
		vec3 pd = view_pos((cp + vec2(0.0, 1.0)) / ts);
		vec3 nw = mat3(INV_VIEW_MATRIX) * normalize(cross(pr - pc, pd - pc));
		float wy = (INV_VIEW_MATRIX * vec4(pc, 1.0)).y;
		float wyr = (INV_VIEW_MATRIX * vec4(pr, 1.0)).y;
		float wyd = (INV_VIEW_MATRIX * vec4(pd, 1.0)).y;
		float dy = max(max(abs(wyr - wy), abs(wyd - wy)), 0.0001);
		float top = water_level + shore_height * (0.75 + 0.5 * vnoise(px / 40.0 + t * 0.5));
		float wall = 1.0 - smoothstep(0.35, 0.7, abs(nw.y));
		float below_top = (1.0 - smoothstep(top - dy, top + dy, wy)) * step(water_level - 0.6, wy);
		col = mix(col, foam_color, below_top * wall);
		shore_line = (1.0 - smoothstep(line_px * 0.5, line_px * 0.5 + 1.0, abs(wy - top) / dy)) * wall
				* step(water_level - 0.6, wy);
	}

	// حبيبات + فينيت
	col += (hash21(px + t * 17.0) - 0.5) * grain;
	col *= 1.0 - vignette * smoothstep(0.35, 0.85, length(uv - 0.5));

	// خطوط الحبر
	vec2 jit = vec2(
			sin(px.y * 0.045 + t * 1.7) + 0.5 * sin(px.y * 0.11 + t * 2.9),
			sin(px.x * 0.05 + t * 2.3) + 0.5 * sin(px.x * 0.13 + t * 1.1)) * wobble_px * sc / VIEWPORT_SIZE;
	float r = line_px * sc * (0.75 + 0.6 * vnoise(px / 60.0 + t * 0.37));

	float e1 = edge(uv + jit, r);
	float line = smoothstep(edge_threshold, edge_threshold * 2.0, e1);

	if (sketch_amount > 0.001) {
		vec2 jit2 = -1.5 * jit + vec2(2.5, -2.0) * sc / VIEWPORT_SIZE;
		float e2 = edge(uv + jit2, r * 0.8);
		line = max(line, smoothstep(edge_threshold, edge_threshold * 2.0, e2) * sketch_amount);
	}

	// حبر ناشف: تقطيع عشوائي
	float m = vnoise(px / 10.0 + t * 3.1);
	line *= 1.0 - gaps * (1.0 - smoothstep(0.25, 0.55, m));

	line = max(line, shore_line);
	col = mix(col, ink_color, line * ink_opacity);
	ALBEDO = col;
}
