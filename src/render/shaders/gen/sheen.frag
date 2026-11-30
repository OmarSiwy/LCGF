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

ivec3 glyph_axis(int px, int edge, int rate, int c0_, int size_1) {
    int p_2 = (((px * 64) + 32) - edge);
    int s_1 = (((p_2 * rate) >> 9u) - 128);
    int i = (s_1 >> 8u);
    return ivec3((c0_ + min(max(i, 0), (size_1 - 1))), (c0_ + min(max((i + 1), 0), (size_1 - 1))), (s_1 & 255));
}

vec4 gradient(Frag in_4) {
    bool local_8 = false;
    uint _e2 = in_4.params.y;
    vec4 to = (vec4(_e2 & 0xFFu, _e2 >> 8 & 0xFFu, _e2 >> 16 & 0xFFu, _e2 >> 24) / 255.0);
    float a_1 = uintBitsToFloat(in_4.params.z);
    vec2 dir = vec2(cos(a_1), sin(a_1));
    float reach = (abs((in_4.half_.x * dir.x)) + abs((in_4.half_.y * dir.y)));
    float t_lin = (((dot(in_4.local, dir) / max(reach, 1e-6)) * 0.5) + 0.5);
    vec2 centre = (((unpackHalf2x16(in_4.params.z) * 2.0) - vec2(1.0)) * in_4.half_);
    float t_rad = (length((in_4.local - centre)) / max(uintBitsToFloat(in_4.params.w), 1e-6));
    float t = clamp(((in_4.params.x == k_radial) ? t_rad : t_lin), 0.0, 1.0);
    if (!((in_4.params.x == k_linear))) {
        local_8 = (in_4.params.x == k_radial);
    } else {
        local_8 = true;
    }
    bool graded = local_8;
    return (graded ? mix(in_4.fill, to, t) : in_4.fill);
}

float shadow_coverage(float d, float sigma) {
    float x = (d / (max(sigma, 0.001) * 1.4142135));
    float x2_ = (x * x);
    float e = (sign(x) * sqrt((1.0 - exp(((-(x2_) * (1.2732395 + (0.147 * x2_))) / (1.0 + (0.147 * x2_)))))));
    return (0.5 - (0.5 * e));
}

float nine_axis(float pos_1, float size_2, float lo, float hi, float src_lo, float src_hi) {
    float start = ((pos_1 / max(lo, 1e-6)) * src_lo);
    float end = (1.0 - (((size_2 - pos_1) / max(hi, 1e-6)) * src_hi));
    float mid = (src_lo + (((pos_1 - lo) / max(((size_2 - lo) - hi), 1e-6)) * ((1.0 - src_lo) - src_hi)));
    return ((pos_1 < lo) ? start : ((pos_1 > (size_2 - hi)) ? end : mid));
}

vec2 nine_uv(Frag in_6) {
    uint _e2 = in_6.params.y;
    vec4 dst = ((vec4(_e2 & 0xFFu, _e2 >> 8 & 0xFFu, _e2 >> 16 & 0xFFu, _e2 >> 24) / 255.0) * 255.0);
    vec4 src = vec4(unpackUnorm2x16(in_6.params.z), unpackUnorm2x16(in_6.params.w));
    vec2 pos_2 = (in_6.local + in_6.half_);
    vec2 size_3 = (in_6.half_ * 2.0);
    float _e25 = nine_axis(pos_2.x, size_3.x, dst.x, dst.z, src.x, src.z);
    float _e32 = nine_axis(pos_2.y, size_3.y, dst.y, dst.w, src.y, src.w);
    vec2 f = vec2(_e25, _e32);
    return mix(in_6.uv_rect.xy, in_6.uv_rect.zw, f);
}

float border_pattern(Frag in_7) {
    vec2 _e1 = rect_pos(in_7);
    vec2 edge_1 = (in_7.half_ - abs((_e1 - in_7.half_)));
    bool along_y = (edge_1.x < edge_1.y);
    float s_2 = (along_y ? _e1.y : _e1.x);
    float across = min(edge_1.x, edge_1.y);
    float dash = ((in_7.params.x == k_dotted) ? in_7.border : uintBitsToFloat(in_7.params.y));
    float period = max((dash + uintBitsToFloat(in_7.params.z)), 0.001);
    float _e31 = floor_div(s_2, period);
    float at = (s_2 - (_e31 * period));
    float _e40 = _group_0_binding_0_fs.scale;
    float dashed = clamp(((min(at, (dash - at)) + 0.5) * _e40), 0.0, 1.0);
    float r_1 = (in_7.border * 0.5);
    float _e55 = _group_0_binding_0_fs.scale;
    float dotted = clamp((0.5 - ((length(vec2((at - r_1), (across - r_1))) - r_1) * _e55)), 0.0, 1.0);
    return ((in_7.params.x == k_dotted) ? dotted : ((in_7.params.x == k_dashed) ? dashed : 1.0));
}

vec4 material(Frag in_8) {
    float strength = clamp(uintBitsToFloat(in_8.params.x), 0.0, 1.0);
    float t_1 = clamp((0.5 - (in_8.local.y / max((2.0 * in_8.half_.y), 1.0))), 0.0, 1.0);
    float edge_2 = ((in_8.local.y < (1.0 - in_8.half_.y)) ? 0.5 : 0.0);
    float lift = (strength * ((t_1 * t_1) + edge_2));
    vec3 rgb = mix(in_8.fill.xyz, vec3(in_8.fill.w), clamp(lift, 0.0, 1.0));
    return vec4(rgb, in_8.fill.w);
}

void main() {
    Frag in_ = Frag(gl_FragCoord, _vs2fs_location0, _vs2fs_location1, _vs2fs_location2, _vs2fs_location3, _vs2fs_location4, _vs2fs_location5, _vs2fs_location6, _vs2fs_location7, _vs2fs_location8, _vs2fs_location9, _vs2fs_location10, _vs2fs_location11, _vs2fs_location12, _vs2fs_location13, _vs2fs_location14);
    bool local_3 = false;
    bool local_4 = false;
    bool local_5 = false;
    float pattern = 1.0;
    bool local_6 = false;
    float cover = 0.0;
    float rounded = 1.0;
    bool local_7 = false;
    bool is_shadow = (in_.params.x == k_shadow);
    vec2 size_4 = (in_.half_ * 2.0);
    vec2 _e8 = rect_pos(in_);
    if (((abs(in_.to_rect.y) + abs(in_.to_rect.z)) == 0.0)) {
        float _e24 = _group_0_binding_0_fs.scale;
        local_3 = (abs(((in_.to_rect.x * _e24) - 1.0)) < 0.0001);
    } else {
        local_3 = false;
    }
    bool _e32 = local_3;
    if (_e32) {
        float _e39 = _group_0_binding_0_fs.scale;
        local_4 = (abs(((in_.to_rect.w * _e39) - 1.0)) < 0.0001);
    } else {
        local_4 = false;
    }
    bool upright = local_4;
    if (upright) {
        local_5 = !(is_shadow);
    } else {
        local_5 = false;
    }
    bool _e55 = local_5;
    vec2 local_9 = (_e55 ? (_e8 - in_.half_) : in_.local);
    float _e59 = corner_radius(local_9, in_.half_, in_.radii);
    float _e61 = rounded_box(local_9, in_.half_, _e59);
    float _e64 = _group_0_binding_0_fs.scale;
    float d_1 = (_e61 * _e64);
    float shape = clamp((0.5 - d_1), 0.0, 1.0);
    float _e74 = _group_0_binding_0_fs.scale;
    float inner = clamp((0.5 - (d_1 + (in_.border * _e74))), 0.0, 1.0);
    float has_border = step(0.001, in_.border);
    if (!((in_.params.x == k_dashed))) {
        local_6 = (in_.params.x == k_dotted);
    } else {
        local_6 = true;
    }
    bool _e99 = local_6;
    if (_e99) {
        float _e100 = border_pattern(in_);
        pattern = _e100;
    }
    float _e105 = pattern;
    float on_border = ((1.0 - mix(1.0, inner, has_border)) * _e105);
    vec4 _e107 = material(in_);
    vec4 color = (is_shadow ? in_.fill : mix(_e107, in_.border_color, on_border));
    cover = shape;
    if (is_shadow) {
        float _e115 = _group_0_binding_0_fs.scale;
        float _e120 = shadow_coverage((d_1 / _e115), uintBitsToFloat(in_.params.y));
        cover = _e120;
    }
    vec2 inside = (step(in_.clip.xy, in_.pixel) * step(in_.pixel, in_.clip.zw));
    if (any(greaterThan(in_.clip_radii, vec4(0.0)))) {
        vec2 clip_centre = ((in_.clip.xy + in_.clip.zw) * 0.5);
        vec2 clip_half = ((in_.clip.zw - in_.clip.xy) * 0.5);
        vec2 to_clip = (in_.pixel - clip_centre);
        float _e154 = corner_radius(to_clip, clip_half, in_.clip_radii);
        float _e155 = rounded_box(to_clip, clip_half, _e154);
        float _e158 = _group_0_binding_0_fs.scale;
        float clip_d = (_e155 * _e158);
        rounded = clamp((0.5 - clip_d), 0.0, 1.0);
    }
    if (upright) {
        local_7 = !(is_shadow);
    } else {
        local_7 = false;
    }
    bool _e179 = local_7;
    vec2 member = (_e179 ? (step(vec2(0.0), _e8) * (vec2(1.0) - step(size_4, _e8))) : vec2(1.0));
    float _e181 = cover;
    float _e190 = rounded;
    float alpha = ((((((_e181 * member.x) * member.y) * inside.x) * inside.y) * _e190) * in_.opacity);
    _fs2p_location0 = (vec4((color.xyz * color.w), color.w) * alpha);
    return;
}

