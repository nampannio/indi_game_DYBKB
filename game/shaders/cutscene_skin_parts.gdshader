shader_type spatial;
render_mode cull_disabled;

// Зубы, когти, пасть и глаза скинвокера для кат-сцены «Крейн»: сползают вместе со шкурой
// (та же деформация, что в cutscene_skin.gdshader), глаза при этом гаснут.

uniform float slide = 0.0;
uniform float top = 2.75;
uniform float rough = 0.4;
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_power = 0.0;

void vertex() {
	float level = mix(top, 0.03, slide);
	float h = VERTEX.y;
	if (h > level) {
		float d = h - level;
		VERTEX.y = level + d * 0.1;
		VERTEX.xz *= 1.0 + d * 0.85;
	}
}

void fragment() {
	float alive = 1.0 - smoothstep(0.0, 0.12, slide);
	ALBEDO = COLOR.rgb * (glow_power > 0.0 ? 0.03 : 1.0);
	EMISSION = glow.rgb * glow_power * alive;
	ROUGHNESS = rough;
}
