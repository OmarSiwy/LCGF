#version 100
// quad.wgsl's fragment stage with the stock material by hand in GLSL ES 1.00 for the GL ES 2
// path (src/render/gles/es2.zig). Same formulas as src/render/shaders/gen/stock.frag for fill,
// rounded corners, border, texture (nearest texel centre), clip and opacity.
// ponytail: no `params` features (gradients, ramps, shadow, nine-slice, dashed and dotted borders):
// they read u32 bit patterns GLSL ES 1.00 cannot; add them by decoding params to floats in
// es2.zig `prepare` when an ES 2 device needs them. The one exception is a blended glyph
// (`glyph_texel`, quad.wgsl's integer blend), whose four numbers es2.zig `withGlyphParams` decodes.
precision highp float;

uniform vec4 u_globals; // viewport.xy, scale, pad
uniform sampler2D u_texture;
uniform vec2 u_texture_size;

varying vec4 v_local_half;
varying vec4 v_pixel_border_opacity;
varying vec4 v_radii;
varying vec4 v_fill;
varying vec4 v_border_color;
varying vec4 v_clip;
varying vec4 v_uv_rect;
varying vec4 v_clip_radii;
varying vec4 v_to_rect;
varying vec2 v_to_rect_off;
varying vec4 v_glyph; // left edge, top edge, texels per pixel on x, on y; rate 0: not a blended glyph

float corner_radius(vec2 p, vec2 half_, vec4 radii) {
    float right = ((p.y > 0.0) ? radii.z : radii.y);
    float left = ((p.y > 0.0) ? radii.w : radii.x);
    return min(((p.x > 0.0) ? right : left), min(half_.x, half_.y));
}

float rounded_box(vec2 p, vec2 half_, float r) {
    vec2 q = ((abs(p) - half_) + vec2(r));
    return ((length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0)) - r);
}

float floor_div(float num, float den) {
    float q = floor((num / den));
    return ((q + ((((q + 1.0) * den) <= num) ? 1.0 : 0.0)) - (((q * den) > num) ? 1.0 : 0.0));
}

float texel_centre(float pos, float size, float uv0, float uv1, float n) {
    float s = max(size, 1e-6);
    float a = (uv0 * n);
    float whole = floor(a);
    float k = whole + floor_div((((a - whole) * s) + (((uv1 - uv0) * n) * pos)), s);
    return ((clamp(k, 0.0, (n - 1.0)) + 0.5) / n);
}

// quad.wgsl `glyph_axis` in floats, exact because every value is a whole number below 2^24 and
// every division is by a power of two: P = 64 X + 32 - edge (|P| < 2^16); the texel position
// in 2^-17 is P * rate, 31 bits, which a float cannot hold, so P = 256 ph + pl is split and
// floor(P * rate / 512) = floor(ph * rate / 2) + floor((256 * (ph * rate mod 2) + pl * rate) / 512),
// each part under 2^23. Returns the two taps (atlas texels, inside the cell c0, size) and the weight.
vec3 glyph_axis(float px, float edge, float rate, float c0, float size) {
    float p = px * 64.0 + 32.0 - edge;
    float ph = floor(p * (1.0 / 256.0));
    float pl = p - ph * 256.0;
    float a = ph * rate;
    float ak = floor(a * 0.5);
    float s = ak + floor(((a - ak * 2.0) * 256.0 + pl * rate) * (1.0 / 512.0)) - 128.0;
    float i = floor(s * (1.0 / 256.0));
    return vec3(c0 + clamp(i, 0.0, size - 1.0), c0 + clamp(i + 1.0, 0.0, size - 1.0), s - i * 256.0);
}

// One tap: the texel (x, y) of the atlas, as 8-bit integers.
vec4 glyph_tap(float x, float y) {
    return floor(texture2D(u_texture, (vec2(x, y) + 0.5) / u_texture_size) * 255.0 + 0.5);
}

// quad.wgsl `glyph_texel`: the 2 x 2 taps weighted by 8-bit weights, each product and the sum
// at most 255 * 65536 < 2^24, so exact; floor of the sum over 2^16.
vec4 glyph_texel() {
    vec2 at = floor(v_uv_rect.xy * u_texture_size + 0.5);
    vec2 size = floor((v_uv_rect.zw - v_uv_rect.xy) * u_texture_size + 0.5);
    vec3 x = glyph_axis(floor(gl_FragCoord.x), v_glyph.x, v_glyph.z, at.x, size.x);
    vec3 y = glyph_axis(floor(gl_FragCoord.y), v_glyph.y, v_glyph.w, at.y, size.y);
    vec4 sum = glyph_tap(x.x, y.x) * ((256.0 - x.z) * (256.0 - y.z)) + glyph_tap(x.y, y.x) * (x.z * (256.0 - y.z))
        + glyph_tap(x.x, y.y) * ((256.0 - x.z) * y.z) + glyph_tap(x.y, y.y) * (x.z * y.z);
    return floor(sum * (1.0 / 65536.0)) / 255.0;
}

void main() {
    vec2 local = v_local_half.xy;
    vec2 half_ = v_local_half.zw;
    vec2 pixel = v_pixel_border_opacity.xy;
    float border = v_pixel_border_opacity.z;
    float opacity = v_pixel_border_opacity.w;
    float scale = u_globals.z;
    vec2 rect_pos = ((v_to_rect.xy * gl_FragCoord.x) + (v_to_rect.zw * gl_FragCoord.y)) + v_to_rect_off;
    // As quad.wgsl: an untransformed quad measures its distance field from the pixel centre's exact offset in the rect.
    bool upright = abs(v_to_rect.y) + abs(v_to_rect.z) == 0.0 && abs(v_to_rect.x * scale - 1.0) < 1e-4 && abs(v_to_rect.w * scale - 1.0) < 1e-4;
    if (upright) local = rect_pos - half_;
    float d = rounded_box(local, half_, corner_radius(local, half_, v_radii)) * scale;
    float shape = clamp((0.5 - d), 0.0, 1.0);
    float inner = clamp((0.5 - (d + (border * scale))), 0.0, 1.0);
    float has_border = step(0.001, border);
    float on_border = 1.0 - mix(1.0, inner, has_border);
    vec2 size = half_ * 2.0;
    vec2 uv = vec2(texel_centre(rect_pos.x, size.x, v_uv_rect.x, v_uv_rect.z, u_texture_size.x),
                   texel_centre(rect_pos.y, size.y, v_uv_rect.y, v_uv_rect.w, u_texture_size.y));
    vec4 texel = texture2D(u_texture, uv);
    if (v_glyph.z > 0.0) {
        texel = glyph_texel();
    }
    vec4 color = mix(v_fill * texel, v_border_color, on_border);
    vec2 inside = (step(v_clip.xy, pixel) * step(pixel, v_clip.zw));
    // As quad.wgsl: the rounded clip's field only for a quad whose clip has radii.
    float rounded = 1.0;
    if (any(greaterThan(v_clip_radii, vec4(0.0)))) {
        vec2 clip_centre = ((v_clip.xy + v_clip.zw) * 0.5);
        vec2 clip_half = ((v_clip.zw - v_clip.xy) * 0.5);
        vec2 to_clip = (pixel - clip_centre);
        float clip_d = rounded_box(to_clip, clip_half, corner_radius(to_clip, clip_half, v_clip_radii)) * scale;
        rounded = clamp((0.5 - clip_d), 0.0, 1.0);
    }
    // As quad.wgsl: an untransformed quad keeps only pixels whose centre is in the rect [0, size).
    vec2 member = upright ? step(vec2(0.0), rect_pos) * (vec2(1.0) - step(size, rect_pos)) : vec2(1.0);
    float alpha = ((((shape * member.x * member.y * inside.x) * inside.y) * rounded) * opacity);
    gl_FragColor = (vec4((color.xyz * color.w), color.w) * alpha);
}
