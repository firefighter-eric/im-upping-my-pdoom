// Material response is scene-linear. The last component is coverage.
vec4 lighting(vec3 normal, vec4 material, vec3 albedo, vec3 local, float phase) {
    vec3 n = normalize(normal);
    n *= n.z < 0.0 ? -1. : 1.;
    vec3 l = normalize(vec3(-.83, .48, .70));
    vec3 view = vec3(0.0, 0.0, 1.0), h = normalize(l + view), r = reflect(-view, n);
    int kind = int(round(material.w));
    bool tower = kind == 0, ship = kind == 2 || (kind == 1 && local.z > 72.30);
    bool returning = kind == 3;
    vec3 paint = max(albedo, vec3(.004));
    float metal = material.x, rough = max(.245, material.y);
    float ndl = unit(dot(n, l)), vh = unit(dot(view, h)), nh = unit(dot(n, h));
    float a2 = sq(sq(rough));
    float D = a2 / max(.000001, PI16 * sq(nh * nh * (a2 - 1.) + 1.));
    float k = sq(1. + rough) * .125;
    float vis = .25 / ((n.z * (1. - k) + k) * (ndl * (1. - k) + k));
    vec3 f0 = mix(vec3(.04), paint, metal);
    vec3 F = mix(f0, vec3(1.0), pow(1. - vh, 5.));
    vec3 lit = (paint * (1. - metal) / PI16 + F * D * vis) * ndl * vec3(3.96, 3.62, 3.35);
    vec3 sky = mix(vec3(.42, .28, .19), vec3(.126, .27, .52), sm(-.45, .2, r.y));
    sky += vec3(.95, .94, .92) * bell((r.y - .08) * 3.35);
    sky += vec3(1.53, 1.25, .87) * sm(.46, .85, r.x);
    vec3 ambient =
        .25 * paint * (1. - metal) * (.92 + n.y * .35) + sky * mix(f0, vec3(1.0), pow(1. - n.z, 5.)) * .76;
    vec3 rgb = lit + ambient;
    if (tower) {
        float edge = sm(2., -5., local.x);
        float limb = 1. - sm(20.0, 24.0, local.y);
        float strip = bell((local.x + 6.46) * 1.2);
        float exposure = .084 + .219 * edge + .217 * strip;
        exposure *= mix(1., .089, limb);
        rgb *= vec3(.834, .699, .541) * (.11 + 1.13 * sm(.1, .76, ndl)) * exposure;
        rgb *= 1. - .76 * sm(82.0, 87.0, local.z) * sm(92.0, 87.0, local.z);
    }
    if (ship)
        rgb *= vec3(.258, .369, .557) * (.32 + 6.1 * pow(abs(n.x), 6.));
    if (returning)
        rgb *= mix(vec3(.973, .742, .448), vec3(.24, .29, .43), sm(5.5, 3.65, phase));
    if (kind == 1 && !ship)
        rgb = rgb * .818 + .118;
    float air = tower ? .004 : .021 + .13 * sm(3.0, 10.0, phase) * (1. - (returning ? 1.0 : 0.0));
    vec3 tint = vec3(.031, .094, .26);
    rgb = mix(min(rgb, vec3(2.45)), tint, air);
    float opacity = material.z;
    return vec4(rgb * opacity, opacity);
}
