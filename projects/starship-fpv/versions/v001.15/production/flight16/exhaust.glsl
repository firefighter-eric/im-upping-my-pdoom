// The flame is aligned with the projected centerline of each mesh. Broad plumes
// and cones are integrated in local coordinates before lens bloom, then dimmed
// as they pass behind the next exposure's hull or behind the dust.
struct Exhaust {
    vec3 flame;
    vec3 aura;
};
Exhaust plumeParts(vec3 light, vec3 halo) {
    Exhaust result;
    result.flame = light;
    result.aura = halo;
    return result;
}
Exhaust burn(vec2 q, float opacity, int type, float u, float jet, float beam) {
    vec3 flame = vec3(0.0), aura = vec3(0.0);
    float y = q.y, x = q.x;
    float t = y / max(jet, .1);
    float w = max(.065, beam);
    float phase = u * 90.;
    float flicker = .79 + .42 * noise(vec2(16.495, u * 57.783));
    vec2 pos = q - vec2(0.0, phase * .86);
    float e = turbulence(pos * .37 + vec2(17.38, u * 7.08)) - .5;
    float f2 = turbulence(pos * .77 + vec2(.526, 8.54)) - .5;
    if (type == 1) {
        float highFlight = sm(7.98, 10.4, u);
        float density = sm(-.7, .31, y) * sm(1.123, .66, t + e * .29);
        float b = w * (.414 + .178 * t + .317 * t * t);
        float xx = x + (1.223 * e + .81 * f2) * t * b + .041 * y * sm(6.0, 11.0, u);
        float r = abs(xx) / (max(.5, b));
        float body = sm(1.27, .76, r + e * (.44 + t) + .34 * f2) * density;
        float hot = sm(-.13, 1., 1. - r) * density * max(.2, 1. - .83 * t);
        float wisps = bell(r * .71 + e * .9) * sm(0.0, .5, t) * sm(1.36, .83, t + e * .42) *
                      max(0., .63 + e + .62 * f2);
        float cells = 1. + .12 * sin(y * 1.6 + e) * sm(.42, .09, t);
        vec3 rose = mix(vec3(.77, .381, .472), vec3(.375, .152, .148), sm(.35, 1.0, t));
        flame += opacity * rose * max(.15, .86 + e * .56 + f2 * .39) *
                 (body * .69 + hot * .49 * cells + .733 * wisps);
        float disc = length(vec2(x, y - .4));
        float light = (.059 + highFlight * 1.44) * bell(disc / (w * .49));
        float glow = (.022 + .174 * highFlight) * bell(disc / (w * 1.03)) + .009 * bell(disc / (w * 1.48));
        aura += opacity * flicker * vec3(1.0, .816, .467) * (light + glow);
        aura += opacity * vec3(.04, .015, .012) * bell(x / (b * 2.3)) * density;
    } else {
        float flash = type == 3 ? sm(2.21, 2.94, u) * sm(3.75, 3.13, u) : sm(6.64, 7.1, u) * sm(8.03, 7.3, u);
        if (type == 3 && u < 3.84) {
            // A halo of condensation, followed by the short multi-engine flash.
            float r = length(q - vec2(0.0, 2.44));
            float vapor = sm(.67, 1.91, u) * sm(3.07, 2.48, u);
            float halo = bell((r - 3.) / 2.0) * sm(-3., 1., y) * sm(5., 0., y);
            aura += vec3(.68, .81, 1.08) * opacity * vapor * flicker * (.39 * halo + .88 * bell(r / 1.3));
        }
        if (type == 2 && u > 6.30 && u < 8.1) {
            vec2 puff = q + vec2(mix(3., 11., sm(7.33, 8.03, u)), 1.0);
            float r = length(puff);
            float g = sm(6.55, 7.09, u) * sm(8.05, 7.89, u);
            flame += vec3(.65, .75, .93) * g * max(.14, 1.27 + e * 3.33) *
                     bell((r - mix(5., 10., sm(7.21, 8.04, u)) + f2 * 4.) / .83) * sm(-4.0, -1.0, y) *
                     sm(11.0, 4.0, y) * max(0., .48 + 4. * f2);
            flame +=
                vec3(.41, .57, .86) * bell(length(puff * vec2(2.0, 1.0)) / 6.) * g * max(.1, .34 + e + f2);
        }
        if (jet <= .01)
            return plumeParts(flame, aura);
        float flare =
            (type == 3 ? (sm(3.33, 4.06, u) * sm(5.4, 4.175, u) + .82 * sm(8.32, 8.91, u) * sm(9.39, 9.03, u))
                       : sm(7.39, 8.54, u) * sm(11.7, 10.55, u)) *
            opacity;
        float bend = (type == 3 ? 2.2 * sm(4.53, 4.02, u) : -1.24) * pow(unit(t), 2.);
        float xx = x + bend + e * w * .61 * t;
        float r = abs(xx) / max(.22, w * (.36 + .26 * flash + .12 * t + flash * t * .27));
        vec3 exhaust = type == 3 ? mix(vec3(.91, .59, .224), vec3(.97, .95, 1.12), sm(3.34, 3.86, u))
                                 : vec3(.72, .84, 1.0);
        float intensity = type == 3 ? .144 + .86 * sm(6.08, 4.47, u) + .19 * sm(6.18, 7.61, u) : .74;
        // Separated, wind-sheared tip on the initial multi-engine ignition.
        if (type == 3 && u > 3.17 && u < 4.66) {
            float flameout = sm(3.18, 3.55, u) * sm(4.39, 3.89, u);
            float tailX = x + bend + e * w * .48 * t + min(1., sm(2.9, 3.6, u)) * 1.66 * t * t;
            float fire = sm(.15, .84, t);
            float rim = bell(tailX / max(.18, w * (.32 + .48 * fire))) * sm(1.05, .8, t + e * .145);
            vec3 lance = mix(vec3(1.23, 1.21, 1.16), vec3(1.82, 1.53, .198), fire);
            flame += lance * flameout * sm(.0, .11, t) * rim * max(.49, 1. + f2 * .87);
            vec2 bill = vec2(tailX + f2 * 1.44, y - .812 * jet);
            flame += vec3(.91, .68, .158) * flameout * bell(length(bill) / (w * 1.04)) * flicker;
            r = abs(tailX) / max(.22, w * .51);
        }
        float cone = bell(r * (.97 + e * .38)) * sm(-.41, .62, y) * sm(1.27, .147, t + e * .18);
        flame += exhaust * cone * flicker * intensity * opacity * (1.31 - .77 * unit(t));
        vec3 ign = vec3(1.0, .68, .094);
        if (type == 2)
            ign = vec3(1., .71, .79);
        float temp = sm(2.29, 3.1, u) * sm(3.37, 3.22, u);
        vec2 fiery = vec2(xx, q.y - .49 * jet);
        float tail = bell(length(fiery / vec2((1.0 + flash * .25) * w, jet * .46)) + e * .65 + .53 * f2);
        float hot = sm(1.39, .76, r + e * .61 + f2 * .44) * sm(-.1, .11, t) * sm(1.07, .78, t + .26 * f2);
        float strength = type == 3 ? 1.33 + 1.12 * temp : .86;
        flame +=
            flash * flicker * strength * (tail * ign * .681 + hot * vec3(1.0, .93, .357) * sm(.14, .74, t));
        float core = bell(length(q) / (w * .91 + .8));
        aura +=
            exhaust * (.095 * bell(xx / (w * 1.36)) * sm(-1.0, 1.0, y) * sm(.9, .44, t) + .32 * core) * flare;
        aura += ign * (flash * flicker * .073) * bell(length(fiery) / max(w * 1.51, 2.));
    }
    return plumeParts(flame, aura);
}
