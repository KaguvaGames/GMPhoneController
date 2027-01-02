// The light of the demo's 3D pages: a lamp, the moon or the sun with shadows, eight small lights, screens, water and the sky
precision highp float;
varying vec3 v_pos;
varying vec3 v_ray;
varying vec3 v_normal;
varying vec4 v_color;
varying vec2 v_extra;
varying vec3 v_sun;
varying vec2 v_uv;
uniform sampler2D u_map;            // the shadows
uniform vec4 u_job;                 // 1 a model, 2 depth for the shadows, 3 a shining floor, 4 the sea, 5 light only, 6 a screen or a drawing, 7 night sky with northern lights, 8 deep water; time; how smooth a model is; the size of a shadow point
uniform vec4 u_tint;                // the colour it wears, how much it glows
uniform vec4 u_lamp[8];             // where, how far it reaches
uniform vec4 u_lamp_color[8];
uniform vec4 u_back;                // the colour far away, and how thick the air is
uniform vec4 u_sun;                 // where the moon is, how strong
uniform vec4 u_sun_color;
uniform vec4 u_low;                 // light from below
uniform vec4 u_high;                // light from above
uniform vec4 u_north;               // how strong the northern lights are
uniform vec4 u_grain;               // how strong the small squares of the ground are

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float depth(vec2 u) { vec4 c = texture2D(u_map, u); return dot(c.rgb, vec3(1.0, 1.0 / 255.0, 1.0 / 65025.0)); }
float shadow() {
    vec2 u = vec2(v_sun.x, -v_sun.y) * 0.5 + 0.5;
    float z = v_sun.z + 0.5 - 0.0014;
    float sum = 0.0;
    for (int i = 0; i < 9; i++) {
        float k = float(i);
        float y = floor(k / 3.0);
        vec2 e = vec2(k - y * 3.0, y) - 1.0;
        sum += step(z, depth(u + e * u_job.w * 1.2));
    }
    sum /= 9.0;
    vec2 a = abs(v_sun.xy);
    return mix(sum, 1.0, smoothstep(0.90, 0.99, max(a.x, a.y)));
}
vec3 sky(vec3 d) {
    float y = d.y;
    vec3 c = mix(u_back.rgb, u_high.rgb * 0.30, smoothstep(-0.05, 0.45, y));
    if (u_north.x > 0.0) {
        // curtains of light
        float a = d.x / max(-d.z, 0.25);
        float fold = noise(vec2(a * 1.6 + u_job.y * 0.10, u_job.y * 0.05)) * 0.9 + noise(vec2(a * 5.0 - u_job.y * 0.16, 3.0)) * 0.25;
        float h = y - 0.08 - 0.20 * fold;
        float ray = 0.6 + 0.4 * noise(vec2(a * 26.0 + fold * 8.0, u_job.y * 0.5));
        float band = smoothstep(0.0, 0.035, h) * exp(-max(h, 0.0) * 7.0) * ray;
        c += u_north.x * band * mix(vec3(0.10, 1.0, 0.55), vec3(0.65, 0.20, 1.0), clamp(h * 3.4, 0.0, 1.0));
    }
    float s = max(dot(d, u_sun.xyz), 0.0);
    return c + u_sun_color.rgb * 0.16 * pow(s, 10.0);
}
vec3 light(vec3 p, vec3 n, vec3 col, float open, float smooth_, float shade) {
    vec3 to = normalize(v_ray);
    vec3 sum = mix(u_low.rgb, u_high.rgb, n.y * 0.5 + 0.5) * open + u_sun_color.rgb * max(dot(n, u_sun.xyz), 0.0) * shade * u_sun.w;
    vec3 gloss = u_sun_color.rgb * pow(max(dot(n, normalize(u_sun.xyz - to)), 0.0), 90.0) * shade * 2.5;
    for (int i = 0; i < 8; i++) {
        vec3 l = u_lamp[i].xyz - p;
        float far = length(l);
        l /= max(far, 0.001);
        float f = max(1.0 - far / max(u_lamp[i].w, 0.001), 0.0);
        f *= f;
        sum += u_lamp_color[i].rgb * f * (max(dot(n, l), 0.0) * 1.6 + 0.25) * (0.4 + 0.6 * open);
        gloss += u_lamp_color[i].rgb * f * pow(max(dot(n, normalize(l - to)), 0.0), 60.0) * 2.0;
    }
    float edge = pow(1.0 - max(dot(n, -to), 0.0), 3.0);
    vec3 r = sky(reflect(to, n));
    return col * sum + smooth_ * (gloss * 0.8 + r * (0.10 + 0.75 * edge)) + edge * u_high.rgb * 0.25 * open * (1.0 - smooth_);
}
void main()
{
    vec3 col = mix(v_color.rgb * u_tint.rgb, v_color.rgb, v_color.a);
    col *= col;
    vec3 n = normalize(v_normal);
    vec3 g3 = floor((v_pos - n * 0.02) * 6.0);
    col *= 1.0 + u_grain.x * (hash(g3.xz + g3.y * 7.31) - 0.5);
    vec3 c = vec3(0.0);
    float a = 1.0;
    float far = length(v_ray);
    if (u_job.x < 1.5) {
        c = light(v_pos, n, col, v_extra.x, u_job.z, shadow()) + col * (v_extra.y + u_tint.a) * 1.9;
        c = mix(u_back.rgb, c, exp(-far * far * u_back.a));
    }
    else if (u_job.x < 2.5) {
        float z = clamp(v_sun.z + 0.5, 0.0, 0.9999);
        vec3 e = fract(z * vec3(1.0, 255.0, 65025.0));
        gl_FragColor = vec4(e - vec3(e.yz, 0.0) * vec3(1.0 / 255.0, 1.0 / 255.0, 0.0), 1.0);
        return;
    }
    else if (u_job.x < 3.5) {
        c = light(v_pos, vec3(0.0, 1.0, 0.0), u_tint.rgb * u_tint.rgb, 1.0, 0.35, shadow());
        float k = exp(-far * far * u_back.a * 5.0);
        c = mix(u_back.rgb, c, k);
        float e = 1.0 - max(-normalize(v_ray).y, 0.0);
        a = mix(1.0, mix(0.80, 0.34, e * e), k);
    }
    else if (u_job.x < 4.5) {
        float t = u_job.y;
        vec2 p = v_pos.xz;
        float h = noise(p * 0.8 + vec2(t * 0.5, t * 0.2)) + 0.5 * noise(p * 2.1 - vec2(t * 0.6, 0.0));
        float h2 = noise(p * 0.8 + vec2(t * 0.5 + 0.1, t * 0.2)) + 0.5 * noise(p * 2.1 - vec2(t * 0.6 - 0.25, 0.0));
        float h3 = noise(p * 0.8 + vec2(t * 0.5, t * 0.2 + 0.1)) + 0.5 * noise(p * 2.1 - vec2(t * 0.6, -0.25));
        vec3 m = normalize(vec3(h - h2, 0.60, h - h3));
        vec3 d = normalize(v_ray);
        vec3 r = reflect(d, m);
        r.y = abs(r.y);
        float e = 0.05 + 0.95 * pow(1.0 - max(dot(m, -d), 0.0), 4.0);
        c = mix(u_tint.rgb * u_tint.rgb, sky(r), e);
        for (int i = 0; i < 8; i++) {
            vec3 l = u_lamp[i].xyz - v_pos;
            float k = length(l);
            float w = max(1.0 - k / max(u_lamp[i].w, 0.001), 0.0);
            c += u_lamp_color[i].rgb * w * w * (0.10 + pow(max(dot(r, l / max(k, 0.001)), 0.0), 20.0));
        }
        c = mix(u_back.rgb, c, exp(-far * far * u_back.a));
    }
    else if (u_job.x < 5.5) {
        gl_FragColor = vec4(v_color.rgb * u_tint.rgb * u_tint.a, 1.0);
        return;
    }
    else if (u_job.x < 6.5) {
        vec4 s = texture2D(gm_BaseTexture, v_uv);
        vec3 o = s.rgb / max(s.a, 0.01);
        gl_FragColor = vec4(mix(o, o * o * (1.5 - 0.5 * o), 0.4) * u_tint.rgb * u_tint.a, s.a);
        return;
    }
    else if (u_job.x > 7.5) {
        // water seen from inside, with light that falls from above
        float t = u_job.y;
        vec2 p = v_uv;
        c = mix(vec3(0.005, 0.045, 0.14), vec3(0.03, 0.42, 0.62), pow(1.0 - p.y, 1.4));
        float a = (p.x - 0.35) / (p.y + 0.55);
        float ray = noise(vec2(a * 9.0 + t * 0.12, t * 0.10)) * noise(vec2(a * 22.0 - t * 0.17, t * 0.15));
        c += vec3(0.30, 0.85, 0.90) * ray * (1.0 - p.y) * 0.9;
    }
    else {
        vec3 d = normalize(v_ray);
        c = sky(d);
        // stars, and the moon
        vec2 g = vec2(atan(d.x, -d.z), d.y) * 46.0;
        vec2 i = floor(g);
        float h = hash(i);
        float s = length(fract(g) - 0.5 - 0.3 * vec2(hash(i + 7.0) - 0.5, hash(i + 3.0) - 0.5));
        c += step(0.80, h) * smoothstep(0.10 * h, 0.0, s) * (0.6 + 0.4 * sin(u_job.y * 2.0 + h * 90.0)) * smoothstep(0.0, 0.25, d.y) * vec3(0.9, 0.95, 1.1) * 1.2;
        float m = dot(d, u_sun.xyz);
        float disc = smoothstep(0.9930, 0.9936, m);
        float spots = noise((d.xy - u_sun.xy) * 60.0) * 0.5 + noise((d.xy - u_sun.xy) * 130.0) * 0.3;
        c = mix(c, vec3(1.15, 1.05, 0.92) * (1.05 - 0.42 * smoothstep(0.35, 0.65, spots)), disc);
    }
    c = c / (1.0 + max(max(c.r, c.g), c.b) * 0.30);
    gl_FragColor = vec4(pow(max(c, 0.0), vec3(0.48)), a);
}
