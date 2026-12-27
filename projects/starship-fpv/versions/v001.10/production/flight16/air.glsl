// Overlap the last few seconds with the first field for a seamless return.
vec4 fog(vec2 p, float frame, vec4 current, vec4 initial) {
    float fade = sm(764.0, 886.0, frame);
    vec4 smoke = mix(current, initial, fade);
    float thin = sm(538.0, 678.0, p.y) * sm(823.0, 673.0, p.y) * sm(36.0, 233.0, p.x) * sm(424.0, 283.0, p.x);
    smoke *= 1. - .267 * thin;
    float time = mix(frame / 750., 0., fade);
    float dust = sm(666.0, 875.0, p.y) * (1. - .42 * sm(172.0, 298.0, p.x) * sm(467.0, 323.0, p.x));
    vec3 haze = mix(vec3(.24, .257, .261), vec3(.229, .133, .068), sm(785.0, 908.0, p.y));
    float spill = sm(535., 809., p.y) * sm(872.0, 754.0, p.y) * .095;
    vec3 light = mix(vec3(.287, .222, .152), vec3(.45, .29, .157), sm(.2, .92, time));
    vec3 veiled = mix(smoke.rgb, light * smoke.a, spill * 1.93);
    smoke.rgb = veiled * (1. - .13 * sm(598.0, 745.0, p.y) * sm(844.0, 771.0, p.y) * sm(.82, .18, time));
    float weight = (1.0 - smoke.a) * dust;
    return smoke + vec4(haze * weight, weight);
}
float towerCoverage(vec2 p) { return 1.0 - sm(892.0, 927.0, p.y) * (.61 + .21 * noise(p * .14)); }
// The sight line grazes the low bank at the base of the tower.
vec4 beach(vec2 p, vec4 plate) {
    float height = 928.0 - .029 * p.x + 2.0 * noise(p.xx * .06);
    float piece = turbulence(vec2(p.x * .125, p.y * .64));
    float cover = sm(-1.4, 1.2, p.y - height + 2. * piece);
    vec3 land = vec3(.143, .099, .049) * (.63 + piece * .95);
    vec3 earth = toLinear(plate.xyz) * vec3(1.445, 1.377, 1.335) + vec3(.003, .001, .001);
    float road = sm(939.0, 960.0, p.y);
    float ridge = sm(939.0, 945.0, p.y + .027 * p.x) * sm(959.0, 950.0, p.y + .027 * p.x);
    earth *= 1. + (piece - .5) * road * 1.69 - .42 * ridge;
    earth += vec3(.237, .162, .103) * sm(.72, .93, noise(p * 1.08)) * road;
    float weight = plate.w * sm(878.0, 881.0, p.y);
    return vec4(mix(cover * land, earth, weight), weight + cover * (1.0 - weight));
}
