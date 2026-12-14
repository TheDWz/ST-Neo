// Shadow-only pass drawn over the unshaded world materials: multiplies what is already on screen by
// shadow_level where the sun's shadow map says a surface is in shadow, and by 1 elsewhere.
// The original keeps its baked lighting and only darkens by shadow maps; there is no N·L term.
shader_type spatial;
render_mode blend_mul, depth_draw_never, specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D alpha_tex : hint_default_white;
uniform bool use_alpha = false;
uniform float shadow_level = 0.25;
// The Mobile renderer writes colour at half scale (headroom in its 10-bit buffer), which halves a multiply
// pass; world.gd sets 2 there so a lit surface still multiplies by 1.
uniform float out_scale = 1.0;

varying float ground;

void fragment() {
	ALBEDO = vec3(out_scale);
	// Shadows fall on near-flat ground (terrain, lawns, walkways, curb tops), not on walls or ramps: the original's
	// buildings show none on themselves, and shadow-mapped walls came out hatched and banded.
	ground = smoothstep(0.985, 0.995, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	if (use_alpha && texture(alpha_tex, UV).a < 0.5) {
		discard;
	}
}

void light() {
	// Only the sun lights this pass; ATTENUATION is 1 when lit or when shadows are off.
	DIFFUSE_LIGHT += vec3(mix(shadow_level, 1.0, mix(1.0, ATTENUATION, ground)));
}
