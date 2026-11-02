shader_type spatial;
// تظليل كوميكس لمجسمات اللعبة: ظل بخطوط hatching مرسومة على المجسم نفسه.
// - الخطوط ثابتة على الموديل (object space): لما العربية تتحرك أو تلف الخطوط تمشي معاها
// - تشتغل من كل الزوايا (إسقاط triplanar على أقوى محور للسطح)
// - الخطوط تتسمّك كل ما الظل يغمق، وفي الظل العميق تتحول لـ cross-hatch (خطين متقاطعين)
// - اهتزاز خفيف (boil) زي الرسم اليدوي
// الخط الأسود الخارجي لسه من ink_outline.gdshader.

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform bool use_vertex_color = false;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 1.0;

// ----- الإضاءة -----
uniform float lit_threshold : hint_range(0.05, 0.95) = 0.5;     // 0.5 = كل سطح مواجه للضوء يبقى نظيف، والخطوط بس على الجهة المعاكسة وفي الظلال المرمية
uniform float shadow_level : hint_range(0.0, 1.0) = 0.6;       // سطوع منطقة الظل (قبل الخطوط)
uniform float shade_offset : hint_range(-0.5, 0.5) = 0.0;

// ----- الخطوط -----
uniform vec3 ink_tint : source_color = vec3(0.30, 0.22, 0.55); // لون الخطوط (يضرب في لون المجسم)
uniform float ink_strength : hint_range(0.0, 1.0) = 0.7;
uniform float hatch_spacing = 0.12;                              // المسافة بين الخطوط بالمتر
uniform float hatch_max_width : hint_range(0.05, 0.9) = 0.45;   // أقصى سُمك للخط (نسبة من المسافة)
uniform float cross_start : hint_range(0.0, 1.0) = 0.7;        // من أي عمق ظل يبدأ الخط المتقاطع
uniform float wobble : hint_range(0.0, 0.3) = 0.08;
uniform float boil_fps = 8.0;

// ----- حافة الضوء -----
uniform vec3 rim_color : source_color = vec3(1.0, 0.85, 0.9);
uniform float rim_amount : hint_range(0.0, 1.0) = 0.3;
uniform float rim_width : hint_range(0.05, 0.6) = 0.22;

varying vec3 v_pos;     // موضع النقطة على الموديل بالمتر الحقيقي (مع السكيل)
varying vec3 v_nrm;     // نورمال بإحداثيات الموديل
varying float v_px;     // حجم البكسل بالمتر عند هذه النقطة (لنعومة الحواف)
varying float v_tick;

void vertex() {
	vec3 s = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_pos = VERTEX * s;
	v_nrm = NORMAL;
	float depth = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.01);
	v_px = depth * 2.0 / (PROJECTION_MATRIX[1][1] * max(VIEWPORT_SIZE.y, 1.0));
	v_tick = floor(TIME * boil_fps);
}

void fragment() {
	vec4 c = albedo;
	if (use_texture) {
		c *= texture(albedo_tex, UV * uv_scale.xy + uv_offset.xy);
	}
	if (use_vertex_color) {
		c *= COLOR;
	}
	ALBEDO = c.rgb;
	EMISSION = emission * emission_energy;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

// خط واحد: u = إحداثية الخط، cov = السُمك (0..1 من المسافة)، aa = نعومة الحافة
float hatch_line(float u, float cov, float aa) {
	float c = abs(fract(u + 0.5) - 0.5);          // 0 عند مركز الخط
	float hw = cov * 0.5;
	float ln = 1.0 - smoothstep(hw - aa, hw + aa, c);
	ln = mix(ln, cov, smoothstep(0.2, 0.5, aa));  // من بعيد: متوسط التغطية بدل ما يرتعش
	return ln * smoothstep(0.0, 0.04, cov);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float l = clamp(nl * 0.5 + 0.5 + shade_offset, 0.0, 1.0) * ATTENUATION;

	// طبقتين: مضيء / ظل
	float lit = smoothstep(lit_threshold - 0.02, lit_threshold + 0.02, l);
	float level = mix(shadow_level, 1.0, lit);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * level;

	// عمق الظل: 0 عند حد الضوء، 1 في أغمق مكان
	float d = clamp((lit_threshold - l) / max(lit_threshold, 0.001), 0.0, 1.0);

	// إسقاط على أقوى محور للسطح
	vec3 an = abs(v_nrm);
	vec2 q = v_pos.xy;
	if (an.x >= an.y && an.x >= an.z) {
		q = v_pos.zy;
	} else if (an.y >= an.z) {
		q = v_pos.xz;
	}

	float wb = sin(dot(v_pos, vec3(9.3, 13.7, 11.1)) + v_tick * 1.7) * wobble;
	float wb2 = sin(dot(v_pos, vec3(15.1, 8.3, 12.7)) + v_tick * 2.3) * wobble;
	float uA = (q.x + q.y) * 0.70710678 / hatch_spacing + wb;
	float uB = (q.x - q.y) * 0.70710678 / hatch_spacing + wb2;
	float aa = clamp(v_px / hatch_spacing, 0.01, 0.5);

	float covA = d * hatch_max_width;
	float covB = smoothstep(cross_start, 1.0, d) * hatch_max_width;
	float hatch = max(hatch_line(uA, covA, aa), hatch_line(uB, covB, aa));

	DIFFUSE_LIGHT *= mix(vec3(1.0), ink_tint, hatch * ink_strength);

	// حافة ضوء مصمتة (من ناحية الضوء)
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = (1.0 - smoothstep(rim_width - 0.03, rim_width + 0.03, ndv)) * step(0.0, nl) * ATTENUATION;
	DIFFUSE_LIGHT += rim_color * LIGHT_COLOR / PI * rim * rim_amount;
}
