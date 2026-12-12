// SPDX-License-Identifier: GPL-3.0-or-later
// A glass panel (Glass and Aero): blurs and tints what is behind it, adds the sheen gradient, the 1 px
// light rim and highlights, and draws the soft drop shadow around it. ModernPanel draws one quad over the
// panel's rectangle grown by the shadow's reach and sets the uniforms.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 rect;  // the panel in this item's local pixels: x, y, width, height
uniform float radius = 20.0;
uniform float blur_px = 24.0;
uniform float saturation = 1.9;
uniform float brightness = 0.9;
uniform vec4 fill = vec4(0.06, 0.12, 0.18, 0.3);
uniform float sheen_angle = 140.0;  // CSS degrees: 180 runs top to bottom
uniform float sheen_mid = 0.45;
uniform vec4 sheen_a = vec4(1.0, 1.0, 1.0, 0.28);
uniform vec4 sheen_b = vec4(1.0, 1.0, 1.0, 0.06);
uniform vec4 sheen_c = vec4(1.0, 1.0, 1.0, 0.14);
uniform vec4 rim = vec4(1.0, 1.0, 1.0, 0.45);
uniform vec4 hi1 = vec4(1.0, 1.0, 1.0, 0.7);  // an inset highlight, 1 px thick, on the side opposite hi1_off
uniform vec2 hi1_off = vec2(1.0, 1.0);
uniform vec4 hi2 = vec4(0.0);
uniform vec2 hi2_off = vec2(-1.0, -1.0);
uniform vec4 glow = vec4(0.0);  // a tint rising from the bottom edge, glow_px deep
uniform float glow_px = 0.0;
uniform vec4 shadow = vec4(0.0, 0.08, 0.16, 0.35);
uniform vec2 shadow_off = vec2(0.0, 16.0);
uniform float shadow_blur = 40.0;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

// Signed distance (px) to a rounded box centred on the origin; negative inside.
float box(vec2 p, vec2 hs, float r) {
	vec2 q = abs(p) - hs + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 blurred(vec2 uv, vec2 pixel) {
	float lod = log2(max(blur_px * 0.5, 1.0));
	vec2 reach = pixel * blur_px * 0.5;
	vec3 acc = textureLod(screen_tex, uv, lod).rgb;
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 2.399963;  // the golden angle spreads the taps evenly
		float r = sqrt((float(i) + 0.5) / 12.0);
		acc += textureLod(screen_tex, uv + vec2(cos(a), sin(a)) * r * reach, lod).rgb;
	}
	return acc / 13.0;
}

void fragment() {
	vec2 hs = rect.zw * 0.5;
	vec2 p = local - (rect.xy + hs);
	float d = box(p, hs, radius);
	float inside = clamp(0.5 - d, 0.0, 1.0);
	float ds = box(p - shadow_off, hs, radius);
	float sa = shadow.a * (1.0 - smoothstep(-shadow_blur * 0.5, shadow_blur * 0.5, ds)) * (1.0 - inside);
	if (inside <= 0.0) {
		COLOR = vec4(shadow.rgb, sa);
	} else {
		vec3 bg = blurred(SCREEN_UV, SCREEN_PIXEL_SIZE);
		float luma = dot(bg, vec3(0.299, 0.587, 0.114));
		bg = mix(vec3(luma), bg, saturation) * brightness;
		vec3 col = mix(bg, fill.rgb, fill.a);

		vec2 dir = vec2(sin(radians(sheen_angle)), -cos(radians(sheen_angle)));
		float glen = abs(rect.z * dir.x) + abs(rect.w * dir.y);
		float t = clamp(0.5 + dot(p, dir) / max(glen, 1.0), 0.0, 1.0);
		vec4 sh = t < sheen_mid ? mix(sheen_a, sheen_b, t / max(sheen_mid, 0.0001))
				: mix(sheen_b, sheen_c, (t - sheen_mid) / max(1.0 - sheen_mid, 0.0001));
		col = mix(col, sh.rgb, sh.a);

		if (glow_px > 0.0) {
			col = mix(col, glow.rgb, glow.a * (1.0 - smoothstep(0.0, glow_px, hs.y - p.y)));
		}
		col = mix(col, hi1.rgb, hi1.a * clamp(box(p - hi1_off, hs, radius) + 0.5, 0.0, 1.0));
		col = mix(col, hi2.rgb, hi2.a * clamp(box(p - hi2_off, hs, radius) + 0.5, 0.0, 1.0));
		col = mix(col, rim.rgb, rim.a * smoothstep(-1.5, -0.5, d));

		float a = inside + sa;
		COLOR = vec4((col * inside + shadow.rgb * sa) / max(a, 0.0001), a);
	}
}
