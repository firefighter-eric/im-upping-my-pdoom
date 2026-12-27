// Compiled as both GLSL ES 3.00 (WebGL) and MSL (offline). Positive Z is up.
#define PI16 3.14159265
float unit(float x) { return clamp(x, 0.0, 1.0); }
vec2 spin(vec2 p, float a) {
    float s = sin(a), c = cos(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}
vec3 viewBasis(vec3 p, float az, float el, float ang, float squeeze) {
    vec2 plan = spin(p.xy, -az);
    vec2 section = spin(vec2(plan.y, p.z), el);
    return vec3(spin(vec2(plan.x * squeeze, section.y), -ang), -section.x);
}
float sq(float x) { return x * x; }
float bell(float x) { return exp(-x * x); }
float sm(float a, float b, float x) {
    float t = unit((x - a) / (b - a));
    return t * t * (3. - 2. * t);
}
float hash12(vec2 p) {
    vec3 p3 = fract(p.xyx * vec3(.1031, .1030, .0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3. - 2. * f);
    return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
               mix(hash12(i + vec2(0.0, 1.0)), hash12(i + 1.), f.x), f.y);
}
float turbulence(vec2 p) {
    float v = .533 * noise(p);
    p = spin(p * 2.07, .64) + 11.;
    v += .274 * noise(p);
    p = spin(p * 2.07, .64) - 7.;
    v += .139 * noise(p);
    return v + .054 * noise(p * 2.07);
}

vec3 over(vec4 top, vec3 under) { return top.xyz + (1.0 - top.w) * under; }
vec3 toLinear(vec3 srgb) { return pow(max(srgb, vec3(0.0)), vec3(2.2)); }
vec3 skyline(vec2 p) {
    float y = p.y / 960.0;
    vec3 blue = mix(vec3(.117, .241, .494), vec3(.133, .276, .572), sm(0.0, .3, y));
    blue = mix(blue, vec3(.186, .323, .56), sm(.28, .68, y));
    blue = mix(blue, vec3(.544, .624, .73), sm(.53, 1.0, y));
    float vig = 1.0 - .122 * pow(length((p - vec2(267.0, 407.0)) / 620.), 2.5);
    return toLinear(blue * vig);
}
