shader_type spatial;
// حبر كرتوني: غلاف أسود حوالين الموديل (inverted hull) مع اهتزاز خفيف "مرسوم باليد".
// جديد: pressure = ضغط القلم. السُمك يتغير على طول الخط (رفيع وسميك) زي الرسم باليد. 0 = سُمك ثابت.
// بيشتغل كـ next_pass أو material_overlay. شغال على Mobile و Compatibility و Forward+.
render_mode unshaded, cull_front;

uniform vec4 line_color : source_color = vec4(0.05, 0.05, 0.08, 1.0);
uniform float thickness = 0.03;            // سُمك الخط بالمتر
uniform float wobble = 0.15;               // اهتزاز الخط (0 = خط ثابت ومستقيم)
uniform float pressure : hint_range(0.0, 1.0) = 0.0;   // تغيّر سُمك الخط (ضغط القلم)
uniform float boil_fps = 8.0;              // سرعة تغيّر الاهتزاز (زي الرسم اليدوي)
uniform float distance_scale : hint_range(0.0, 1.0) = 0.5;  // الخط يسمك مع البعد عشان يفضل ظاهر
uniform float smooth_amount : hint_range(0.0, 1.0) = 0.5;   // يعالج الشروخ في الزوايا الحادة (موديلات low-poly)
uniform float fade_min = 0.0;              // تبخير الغلاف القريب من الكاميرا (للدخان). 0 = مقفول
uniform float fade_max = 0.0;

void vertex() {
	float s = max(length(MODEL_MATRIX[0].xyz), 0.0001);
	vec3 radial = VERTEX / max(length(VERTEX), 0.0001);
	vec3 dir = normalize(mix(NORMAL, radial, smooth_amount));

	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float th = thickness * mix(1.0, clamp(dist * 0.15, 0.6, 3.0), distance_scale);

	float t = floor(TIME * boil_fps);

	// ضغط القلم: مناطق سميكة ومناطق رفيعة على نفس المجسم، وتتغير مع كل فريم رسم
	float pr = sin(dot(VERTEX, vec3(6.1, 4.3, 7.7)) + t * 0.9) * 0.5 + 0.5;
	th *= mix(1.0, 0.35 + pr * 1.4, pressure);

	vec3 n = vec3(
		sin(dot(VERTEX, vec3(17.3, 31.7, 11.1)) + t * 1.3),
		sin(dot(VERTEX, vec3(23.1, 7.9, 41.3)) + t * 2.1),
		sin(dot(VERTEX, vec3(5.7, 19.3, 29.9)) + t * 0.7));

	// قسمة على السكيل عشان السُمك يفضل بالمتر الحقيقي حتى لو الموديل مكبّر
	VERTEX += (dir * th + n * wobble * th) / s;
}

void fragment() {
	if (fade_max > fade_min) {
		float f = smoothstep(fade_min, fade_max, length(VERTEX));
		float d = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		if (f < d) {
			discard;
		}
	}
	ALBEDO = line_color.rgb;
}
