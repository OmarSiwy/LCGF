#version 300 es

precision highp float;
precision highp int;

struct Globals {
    vec2 viewport;
    float scale;
    float pad;
};
struct Instance {
    vec4 rect;
    vec4 clip;
    uvec4 params;
    vec4 uv;
    vec4 fill;
    vec4 border_color;
    vec4 radii;
    float border;
    float opacity;
    vec4 xform_abcd;
    vec2 xform_t;
    vec4 clip_radii;
};
struct Frag {
    vec4 position;
    vec2 local;
    vec2 uv;
    vec2 pixel;
    vec2 half_;
    vec4 radii;
    vec4 fill;
    vec4 border_color;
    vec4 clip;
    uvec4 params;
    vec4 uv_rect;
    float border;
    float opacity;
    vec4 clip_radii;
    vec4 to_rect;
    vec2 to_rect_off;
};
const uint k_shadow = 3u;
const uint k_linear = 1u;
const uint k_radial = 2u;
const uint k_nine = 4u;
const uint k_dashed = 5u;
const uint k_dotted = 6u;
const uint k_ramp = 7u;

layout(std140) uniform Globals_block_0Fragment { Globals _group_0_binding_0_fs; };

uniform highp sampler2D _group_1_binding_0_fs;

smooth in vec2 _vs2fs_location0;
smooth in vec2 _vs2fs_location1;
smooth in vec2 _vs2fs_location2;
flat in vec2 _vs2fs_location3;
flat in vec4 _vs2fs_location4;
flat in vec4 _vs2fs_location5;
flat in vec4 _vs2fs_location6;
flat in vec4 _vs2fs_location7;
flat in uvec4 _vs2fs_location8;
flat in vec4 _vs2fs_location9;
flat in float _vs2fs_location10;
flat in float _vs2fs_location11;
flat in vec4 _vs2fs_location12;
flat in vec4 _vs2fs_location13;
flat in vec2 _vs2fs_location14;
layout(location = 0) out vec4 _fs2p_location0;

float corner_radius(vec2 p, vec2 half_, vec4 radii) {
    float right = ((p.y > 0.0) ? radii.z : radii.y);
    float left = ((p.y > 0.0) ? radii.w : radii.x);
    return min(((p.x > 0.0) ? right : left), min(half_.x, half_.y));
}

float rounded_box(vec2 p_1, vec2 half_1, float r) {
    vec2 q = ((abs(p_1) - half_1) + vec2(r));
    return ((length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0)) - r);
}

vec2 rect_pos(Frag in_1) {
    return (((in_1.to_rect.xy * in_1.position.x) + (in_1.to_rect.zw * in_1.position.y)) + in_1.to_rect_off);
}

float floor_div(float num, float den) {
    float q_1 = floor((num / den));
    return ((q_1 + ((((q_1 + 1.0) * den) <= num) ? 1.0 : 0.0)) - (((q_1 * den) > num) ? 1.0 : 0.0));
}

float texel_centre(float pos, float size, float uv0_, float uv1_, float n) {
    float s = max(size, 1e-6);
    float a = (uv0_ * n);
    float whole = floor(a);
    float _e15 = floor_div((((a - whole) * s) + (((uv1_ - uv0_) * n) * pos)), s);
    float k = (whole + _e15);
    return ((clamp(k, 0.0, (n - 1.0)) + 0.5) / n);
}

vec2 nearest_uv(Frag in_2) {
    vec2 _e1 = rect_pos(in_2);
    vec2 n_1 = vec2(uvec2(textureSize(_group_1_binding_0_fs, 0).xy));
    vec2 size_2 = (in_2.half_ * 2.0);
    float _e15 = texel_centre(_e1.x, size_2.x, in_2.uv_rect.x, in_2.uv_rect.z, n_1.x);
    float _e23 = texel_centre(_e1.y, size_2.y, in_2.uv_rect.y, in_2.uv_rect.w, n_1.y);
    return vec2(_e15, _e23);
}

vec4 gradient(Frag in_3) {
    bool local_7 = false;
    uint _e2 = in_3.params.y;
    vec4 to = (vec4(_e2 & 0xFFu, _e2 >> 8 & 0xFFu, _e2 >> 16 & 0xFFu, _e2 >> 24) / 255.0);
    float a_1 = uintBitsToFloat(in_3.params.z);
    vec2 dir = vec2(cos(a_1), sin(a_1));
    float reach = (abs((in_3.half_.x * dir.x)) + abs((in_3.half_.y * dir.y)));
    float t_lin = (((dot(in_3.local, dir) / max(reach, 1e-6)) * 0.5) + 0.5);
    vec2 centre = (((unpackHalf2x16(in_3.params.z) * 2.0) - vec2(1.0)) * in_3.half_);
    float t_rad = (length((in_3.local - centre)) / max(uintBitsToFloat(in_3.params.w), 1e-6));
    float t = clamp(((in_3.params.x == k_radial) ? t_rad : t_lin), 0.0, 1.0);
    if (!((in_3.params.x == k_linear))) {
        local_7 = (in_3.params.x == k_radial);
    } else {
        local_7 = true;
    }
    bool graded = local_7;
    return (graded ? mix(in_3.fill, to, t) : in_3.fill);
}

vec4 ramp(Frag in_4) {
    float a_2 = uintBitsToFloat(in_4.params.z);
    vec2 dir_1 = vec2(cos(a_2), sin(a_2));
    float reach_1 = (abs((in_4.half_.x * dir_1.x)) + abs((in_4.half_.y * dir_1.y)));
    float t_lin_1 = (((dot(in_4.local, dir_1) / max(reach_1, 1e-6)) * 0.5) + 0.5);
    vec2 centre_1 = (((unpackHalf2x16(in_4.params.z) * 2.0) - vec2(1.0)) * in_4.half_);
    float t_rad_1 = (length((in_4.local - centre_1)) / max(uintBitsToFloat(in_4.params.w), 1e-6));
    float t_1 = clamp(((in_4.params.y == 1u) ? t_rad_1 : t_lin_1), 0.0, 1.0);
    vec2 n_2 = vec2(uvec2(textureSize(_group_1_binding_0_fs, 0).xy));
    float x = (((in_4.uv_rect.x + ((in_4.uv_rect.z - in_4.uv_rect.x) * t_1)) * n_2.x) - 0.5);
    float i0_ = clamp(floor(x), 0.0, (n_2.x - 1.0));
    float i1_ = min((i0_ + 1.0), (n_2.x - 1.0));
    int row = int(clamp(floor((((in_4.uv_rect.y + in_4.uv_rect.w) * 0.5) * n_2.y)), 0.0, (n_2.y - 1.0)));
    vec4 lo_1 = texelFetch(_group_1_binding_0_fs, ivec2(int(i0_), row), 0);
    vec4 hi_1 = texelFetch(_group_1_binding_0_fs, ivec2(int(i1_), row), 0);
    return (in_4.fill * (lo_1 + ((hi_1 - lo_1) * clamp((x - i0_), 0.0, 1.0))));
}

float shadow_coverage(float d, float sigma) {
    float x_1 = (d / (max(sigma, 0.001) * 1.4142135));
    float x2_ = (x_1 * x_1);
    float e = (sign(x_1) * sqrt((1.0 - exp(((-(x2_) * (1.2732395 + (0.147 * x2_))) / (1.0 + (0.147 * x2_)))))));
    return (0.5 - (0.5 * e));
}

float nine_axis(float pos_1, float size_1, float lo, float hi, float src_lo, float src_hi) {
    float start = ((pos_1 / max(lo, 1e-6)) * src_lo);
    float end = (1.0 - (((size_1 - pos_1) / max(hi, 1e-6)) * src_hi));
    float mid = (src_lo + (((pos_1 - lo) / max(((size_1 - lo) - hi), 1e-6)) * ((1.0 - src_lo) - src_hi)));
    return ((pos_1 < lo) ? start : ((pos_1 > (size_1 - hi)) ? end : mid));
}

vec2 nine_uv(Frag in_5) {
    uint _e2 = in_5.params.y;
    vec4 dst = ((vec4(_e2 & 0xFFu, _e2 >> 8 & 0xFFu, _e2 >> 16 & 0xFFu, _e2 >> 24) / 255.0) * 255.0);
    vec4 src = vec4(unpackUnorm2x16(in_5.params.z), unpackUnorm2x16(in_5.params.w));
    vec2 pos_2 = (in_5.local + in_5.half_);
    vec2 size_3 = (in_5.half_ * 2.0);
    float _e25 = nine_axis(pos_2.x, size_3.x, dst.x, dst.z, src.x, src.z);
    float _e32 = nine_axis(pos_2.y, size_3.y, dst.y, dst.w, src.y, src.w);
    vec2 f = vec2(_e25, _e32);
    return mix(in_5.uv_rect.xy, in_5.uv_rect.zw, f);
}

float border_pattern(Frag in_6) {
    vec2 _e1 = rect_pos(in_6);
    vec2 edge = (in_6.half_ - abs((_e1 - in_6.half_)));
    bool along_y = (edge.x < edge.y);
    float s_1 = (along_y ? _e1.y : _e1.x);
    float across = min(edge.x, edge.y);
    float dash = ((in_6.params.x == k_dotted) ? in_6.border : uintBitsToFloat(in_6.params.y));
    float period = max((dash + uintBitsToFloat(in_6.params.z)), 0.001);
    float _e31 = floor_div(s_1, period);
    float at = (s_1 - (_e31 * period));
    float _e40 = _group_0_binding_0_fs.scale;
    float dashed = clamp(((min(at, (dash - at)) + 0.5) * _e40), 0.0, 1.0);
    float r_1 = (in_6.border * 0.5);
    float _e55 = _group_0_binding_0_fs.scale;
    float dotted = clamp((0.5 - ((length(vec2((at - r_1), (across - r_1))) - r_1) * _e55)), 0.0, 1.0);
    return ((in_6.params.x == k_dotted) ? dotted : ((in_6.params.x == k_dashed) ? dashed : 1.0));
}

vec4 material(Frag in_7) {
    vec2 uv = vec2(0.0);
    vec4 color = vec4(0.0);
    bool local_8 = false;
    if ((in_7.params.x == k_nine)) {
        vec2 _e6 = nine_uv(in_7);
        uv = _e6;
    } else {
        vec2 _e7 = nearest_uv(in_7);
        uv = _e7;
    }
    color = in_7.fill;
    if (!((in_7.params.x == k_linear))) {
        local_8 = (in_7.params.x == k_radial);
    } else {
        local_8 = true;
    }
    bool _e22 = local_8;
    if (_e22) {
        vec4 _e23 = gradient(in_7);
        color = _e23;
    }
    vec4 _e24 = color;
    vec2 _e27 = uv;
    vec4 _e28 = texture(_group_1_binding_0_fs, vec2(_e27));
    vec4 sampled = (_e24 * _e28);
    if ((in_7.params.x == k_ramp)) {
        vec4 _e34 = ramp(in_7);
        return _e34;
    }
    return sampled;
}

void main() {
    Frag in_ = Frag(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7, _vs2fs_location8, _vs2fs_location9, _vs2fs_location10, _vs2fs_location11, _vs2fs_location12, _vs2fs_location13, _vs2fs_location14);
    float pattern = 1.0;
    bool local_3 = false;
    float cover = 0.0;
    float rounded = 1.0;
    bool local_4 = false;
    bool local_5 = false;
    bool local_6 = false;
    float _e4 = corner_radius(in_.local, in_.half_, in_.radii);
    float _e7 = rounded_box(in_.local, in_.half_, _e4);
    float _e10 = _group_0_binding_0_fs.scale;
    float d_1 = (_e7 * _e10);
    float shape = clamp((0.5 - d_1), 0.0, 1.0);
    float _e20 = _group_0_binding_0_fs.scale;
    float inner = clamp((0.5 - (d_1 + (in_.border * _e20))), 0.0, 1.0);
    float has_border = step(0.001, in_.border);
    bool is_shadow = (in_.params.x == k_shadow);
    if (!((in_.params.x == k_dashed))) {
        local_3 = (in_.params.x == k_dotted);
    } else {
        local_3 = true;
    }
    bool _e49 = local_3;
    if (_e49) {
        float _e50 = border_pattern(in_);
        pattern = _e50;
    }
    float _e55 = pattern;
    float on_border = ((1.0 - mix(1.0, inner, has_border)) * _e55);
    vec4 _e57 = material(in_);
    vec4 color_1 = (is_shadow ? in_.fill : mix(_e57, in_.border_color, on_border));
    cover = shape;
    if (is_shadow) {
        float _e65 = _group_0_binding_0_fs.scale;
        float _e70 = shadow_coverage((d_1 / _e65), uintBitsToFloat(in_.params.y));
        cover = _e70;
    }
    vec2 inside = (step(in_.clip.xy, in_.pixel) * step(in_.pixel, in_.clip.zw));
    if (any(greaterThan(in_.clip_radii, vec4(0.0)))) {
        vec2 clip_centre = ((in_.clip.xy + in_.clip.zw) * 0.5);
        vec2 clip_half = ((in_.clip.zw - in_.clip.xy) * 0.5);
        vec2 to_clip = (in_.pixel - clip_centre);
        float _e104 = corner_radius(to_clip, clip_half, in_.clip_radii);
        float _e105 = rounded_box(to_clip, clip_half, _e104);
        float _e108 = _group_0_binding_0_fs.scale;
        float clip_d = (_e105 * _e108);
        rounded = clamp((0.5 - clip_d), 0.0, 1.0);
    }
    vec2 size_4 = (in_.half_ * 2.0);
    vec2 _e118 = rect_pos(in_);
    if (((abs(in_.to_rect.y) + abs(in_.to_rect.z)) == 0.0)) {
        float _e134 = _group_0_binding_0_fs.scale;
        local_4 = (abs(((in_.to_rect.x * _e134) - 1.0)) < 0.0001);
    } else {
        local_4 = false;
    }
    bool _e142 = local_4;
    if (_e142) {
        float _e149 = _group_0_binding_0_fs.scale;
        local_5 = (abs(((in_.to_rect.w * _e149) - 1.0)) < 0.0001);
    } else {
        local_5 = false;
    }
    bool upright = local_5;
    if (upright) {
        local_6 = !(is_shadow);
    } else {
        local_6 = false;
    }
    bool _e172 = local_6;
    vec2 member = (_e172 ? (step(vec2(0.0), _e118) * (vec2(1.0) - step(size_4, _e118))) : vec2(1.0));
    float _e174 = cover;
    float _e183 = rounded;
    float alpha = ((((((_e174 * member.x) * member.y) * inside.x) * inside.y) * _e183) * in_.opacity);
    _fs2p_location0 = (vec4((color_1.xyz * color_1.w), color_1.w) * alpha);
    return;
}

