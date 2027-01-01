#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 resolution;
uniform float time;
uniform float kind;
uniform vec3 base;
uniform vec3 dye;
uniform vec3 light;
uniform float intensity;
out vec4 fragColor;

float ridge(float x) {
  return 1.0 / (1.0 + x*x);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / resolution;
  vec2 p = (uv - 0.5) * resolution / min(resolution.x,resolution.y);
  float t = time * 0.115;
  vec2 q = p * ((kind > 1.5 && kind < 2.5) ? 9.6 : 4.0);
  // Successive cross-axis displacements give the folds a changing curvature.
  q += 0.93 * sin(q.yx * 1.15 + vec2(t, 1.2 - t));
  q += 0.55 * cos(q.yx * 1.83 + vec2(2.3 - t, t * .7));
  q += 0.22 * sin(q.yx * 3.17 + vec2(t * .65, 2.0 + t));
  q += .13 * sin(q.yx * 2.2 + vec2(.84 * t, -.65 * t));
  float field = sin(q.x + t * .36) + .73 * cos(q.y + q.x * .43 - t * .58);
  float crease = ridge(8.0 * field);
  float satin = ridge(2.4 * (field - .26));
  float x = p.x + .54 * p.y;
  float a = 0.0;
  float b = 0.0;
  if (kind < .5) {
    a = .55 + .36 * cos(field + p.y);
    b = .052 * satin;
  } else if (kind < 1.5) {
    float edge = x + .12 * field + .22 * sin(t);
    a = .44 * ridge(4.2 * edge);
    b = .58 * ridge(16.0 * edge) + .21 * crease;
  } else if (kind < 2.5) {
    // Pearl: cool self-shadow, a tight seam and an offset white reflection.
    float shadow = .095 * cos(q.x - q.y) + .075 * sin(q.y + t);
    vec3 pearl = mix(base, vec3(.932,.928,.955),.64) - shadow * .42
        - .136 * crease - .067 * ridge(3.2 * (field + .23))
        + .074 * satin + .028 * sin(p.x * 3.1 - p.y + t);
    fragColor = vec4(mix(base,clamp(pearl, .65, .995),min(1.0,intensity*2.78)),1.0);
    return;
  } else if (kind < 3.5) {
    float wave = x + .21 * cos(p.y * 4.0 + t) + .09 * field;
    a = ridge(3.5 * (wave - .28));
    b = ridge(5.0 * (wave + .15));
  } else if (kind < 4.5) {
    float flame = x + .16 * field - .14 * sin(6.0 * p.y + t);
    a = ridge(3.1 * flame);
    b = .88 * ridge(12.0 * flame);
  } else if (kind < 5.5) {
    a = .61 + .35 * sin(q.y + t);
    b = .65 * satin + .22 * crease;
  } else if (kind < 6.5) {
    a = .49 + .42 * sin(q.x + q.y);
    b = .83 * ridge(2.7 * field);
  } else if (kind < 7.5) {
    float pool = length(p - .3 * vec2(cos(t),sin(t))) + .14 * field;
    float drop = length(p + .41 * vec2(cos(.81*t), sin(1.3*t))) * 1.5;
    float blend = max(.32-abs(pool-drop),0.0);
    pool = min(pool,drop) - blend*blend/1.28;
    a = 1.0 - smoothstep(.22,.69,pool);
    b = 1.0 - smoothstep(.06,.38,pool);
  } else if (kind < 8.5) {
    a = .52 + .35 * cos(q.y);
    b = .28 + .32 * crease + .24 * sin(q.x);
  } else {
    float curtain = p.y + .19 * sin(5.0 * p.x + t) + .09 * field;
    a = ridge(4.0 * (curtain + .28));
    b = ridge(6.0 * curtain);
  }
  b = clamp(b * (.93 + .07 * sin(.74*t + q.x)) + .07 * ridge(5.0*(field-.34)),0.0,1.0);
  vec3 pigment = mix(mix(base, dye, a), light, b);
  fragColor = vec4(mix(base, pigment, intensity), 1.0);
}
