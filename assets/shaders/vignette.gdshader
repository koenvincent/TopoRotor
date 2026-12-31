shader_type canvas_item;
// Cinematic edge darkening plus an optional coloured flash (red for a miss,
// gold for a hit). Purely visual; the rect ignores mouse and touch input.
uniform float strength = 0.55;
uniform vec4 flash_color : source_color = vec4(1.0, 0.1, 0.1, 0.0);
// Beeld: mooi. Faint sun shafts from the top left that drift slowly: a cheap
// stand-in for volumetric light. 0 turns them off (eenvoudig, Rustige beelden).
uniform float rays = 0.0;

void fragment() {
	vec2 p = UV - 0.5;
	p.x *= 1.25;
	float d = length(p);
	float vig = smoothstep(0.38, 0.85, d) * strength;
	float edge_flash = smoothstep(0.15, 0.75, d) * flash_color.a;
	vec3 col = mix(vec3(0.0, 0.03, 0.05), flash_color.rgb, edge_flash / max(vig + edge_flash, 0.0001));
	float alpha = clamp(vig + edge_flash, 0.0, 0.92);
	if (rays > 0.0) {
		vec2 q = UV - vec2(-0.15, -0.25);
		float angle = atan(q.y, q.x);
		float shafts = sin(angle * 23.0 + TIME * 0.07) * 0.5 + 0.5;
		shafts *= sin(angle * 9.0 - TIME * 0.045 + 1.3) * 0.5 + 0.5;
		float fade = (1.0 - smoothstep(0.15, 1.15, length(q))) * smoothstep(0.0, 0.25, length(q));
		float light = shafts * fade * rays;
		vec3 warm = vec3(1.0, 0.93, 0.75);
		col = mix(warm, col, alpha / max(alpha + light, 0.0001));
		alpha = clamp(alpha + light, 0.0, 0.92);
	}
	COLOR = vec4(col, alpha);
}
