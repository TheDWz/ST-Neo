// SPDX-License-Identifier: GPL-3.0-or-later
// ShellTitle: the word's glyph coverage (alpha) and shading (rgb) styled like the main menu's buttons: a yellow to
// orange fill lit by the glyphs' own shading, a dark outline, a soft drop shadow and a forward slant.
shader_type canvas_item;

uniform vec4 top : source_color = vec4(1.0, 1.0, 0.6, 1.0);
uniform vec4 bottom : source_color = vec4(1.0, 0.66, 0.0, 1.0);
uniform vec4 outline : source_color = vec4(0.29, 0.1, 0.0, 1.0);
uniform float outline_px = 9.0;
uniform vec2 shadow_px = vec2(8.0, 10.0);
uniform float slant = 0.18;

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 uv = UV;
	uv.x += slant * (uv.y - 0.5) * px.x / px.y;  // lean the top forward
	vec4 glyph = texture(TEXTURE, uv);
	vec2 back = uv - shadow_px * px;
	// The outline and the shadow: the most glyph within outline_px of here, and of the shadow's offset.
	float edge = glyph.a;
	float shade = texture(TEXTURE, back).a;
	for (int i = 0; i < 16; i++) {
		float t = float(i) * TAU / 16.0;
		vec2 d = vec2(cos(t), sin(t)) * px * outline_px;
		edge = max(edge, max(texture(TEXTURE, uv + d).a, texture(TEXTURE, uv + d * 0.5).a));
		shade = max(shade, max(texture(TEXTURE, back + d).a, texture(TEXTURE, back + d * 0.5).a));
	}
	edge = clamp(edge * 1.5, 0.0, 1.0);
	shade = clamp(shade * 1.5, 0.0, 1.0) * 0.6;
	float lit = mix(0.55, 1.15, dot(glyph.rgb, vec3(0.3, 0.59, 0.11)));
	vec3 fill = mix(top.rgb, bottom.rgb, smoothstep(0.25, 0.75, uv.y)) * lit;
	vec4 col = vec4(0.0, 0.0, 0.0, shade);
	col = mix(col, vec4(outline.rgb, 1.0), edge);
	col = mix(col, vec4(min(fill, vec3(1.0)), 1.0), glyph.a);
	COLOR = col;
}
