// The glow around bright places: u_job.x 0 = keep what is bright, 1 = blur along u_step, 2 = add it to the picture
precision highp float;
varying vec2 v_uv;
uniform sampler2D u_soft;
uniform vec4 u_job;             // what to do, how strong, time, how dark the corners are
uniform vec2 u_step;
void main()
{
    vec3 c = texture2D(gm_BaseTexture, v_uv).rgb;
    if (u_job.x < 0.5) {
        float m = max(c.r, max(c.g, c.b));
        float low = min(c.r, min(c.g, c.b));
        c *= smoothstep(0.62, 1.0, m) * (0.45 + 0.55 * (m - low));
    }
    else if (u_job.x < 1.5) {
        c *= 0.16;
        for (int i = 1; i < 7; i++) {
            float k = float(i);
            float w = 0.155 * exp(-k * k / 14.0);
            c += (texture2D(gm_BaseTexture, v_uv + u_step * k).rgb + texture2D(gm_BaseTexture, v_uv - u_step * k).rgb) * w;
        }
    }
    else {
        vec3 g = texture2D(u_soft, v_uv).rgb;
        c = 1.0 - (1.0 - c) * (1.0 - g * u_job.y);
        c = mix(c, c * c * (3.0 - 2.0 * c), 0.55);
        vec2 e = v_uv - 0.5;
        c *= 1.0 - u_job.w * dot(e, e);
        c += (fract(sin(dot(v_uv * 917.0 + fract(u_job.z), vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
    }
    gl_FragColor = vec4(c, 1.0);
}
