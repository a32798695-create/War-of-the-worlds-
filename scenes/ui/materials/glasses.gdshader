shader_type canvas_item;
render_mode unshaded;
// The picture in a pair of field glasses: two round views that nearly merge,
// darker towards the rim, with the faint colour fringe of old lenses.

// 0 held low .. 1 settled against the eyes.
uniform float settled = 0.0;
// Darkness while the glasses pass in front of the face.
uniform float passing = 0.0;
uniform float aspect = 1.78;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float radius = mix(0.34, 0.60, settled);
	float apart = mix(0.16, 0.27, settled);
	float d = length(vec2(abs(p.x) - apart, p.y));
	float edge = smoothstep(radius - 0.050, radius + 0.014, d);
	float falloff = pow(clamp(d / radius, 0.0, 1.0), 5.0) * 0.42;
	float fringe = exp(-pow((d - radius + 0.046) / 0.018, 2.0));
	vec3 rim = mix(vec3(0.10, 0.045, 0.02), vec3(0.02, 0.07, 0.17), smoothstep(-0.02, 0.02, d - radius + 0.046));
	COLOR = vec4(rim * fringe * (1.0 - edge) + vec3(0.003, 0.004, 0.005), max(max(edge, falloff), passing));
}
