shader_type spatial;
render_mode unshaded, cull_disabled;
// Sea, lakes and rivers. 'fine' (Beeld: mooi) adds rippled value noise, a sky
// reflection that grows towards grazing angles (fresnel) and a sun glint: the
// look of a planar reflection without rendering the scene twice.
// Without 'fine' it is the plain swell of before, for slower tablets.
uniform bool fine = true;
// Towards the sun of build_environment (rotation -52, -32, 0 degrees).
uniform vec3 sun_direction = vec3(-0.33, 0.79, 0.52);
varying vec3 world_position;

void vertex() {
 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
 return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
 vec2 i = floor(p);
 vec2 f = fract(p);
 vec2 u = f * f * (3.0 - 2.0 * f);
 return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float waves(vec2 p) {
 return value_noise(p * 0.35 + vec2(TIME * 0.12, TIME * 0.05)) * 0.6 + value_noise(p * 0.9 - vec2(TIME * 0.09, -TIME * 0.14)) * 0.4;
}

void fragment() {
 vec2 p = world_position.xz;
 float swell = sin(p.x * 0.065 + p.y * 0.043 + TIME * 0.35) * 0.5 + 0.5;
 vec3 deep = vec3(0.10, 0.37, 0.46);
 vec3 shallow = vec3(0.17, 0.48, 0.55);
 if (!fine) {
  float ripple = sin(p.x * 1.1 + p.y * 0.6 + sin(p.y * 0.2) + TIME * 0.7);
  float glint = smoothstep(0.92, 1.0, ripple * sin(p.y * 0.7 - TIME * 0.3)) * 0.028;
  ALBEDO = mix(deep, shallow, swell * 0.35) + glint;
 } else {
  // A normal from the slope of the noise, in world space.
  float e = 0.25;
  float h = waves(p);
  vec3 n = normalize(vec3(h - waves(p + vec2(e, 0.0)), 0.9, h - waves(p + vec2(0.0, e))));
  vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
  float fresnel = pow(1.0 - clamp(dot(n, view_world), 0.0, 1.0), 3.0);
  vec3 sky = mix(vec3(0.55, 0.74, 0.84), vec3(0.95, 0.9, 0.8), fresnel);
  vec3 sun_reflect = reflect(-normalize(sun_direction), n);
  float glint = pow(clamp(dot(sun_reflect, view_world), 0.0, 1.0), 28.0) * 0.4;
  vec3 base = mix(deep, shallow, swell * 0.3 + h * 0.25);
  ALBEDO = mix(base, sky, 0.08 + fresnel * 0.35) + glint * vec3(1.0, 0.95, 0.82);
 }
}
