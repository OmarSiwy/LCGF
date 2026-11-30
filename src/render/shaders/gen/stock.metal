// language: metal1.0
#include <metal_stdlib>
#include <simd/simd.h>

using metal::uint;

struct Globals {
    metal::float2 viewport;
    float scale;
    float pad;
};
struct Instance {
    metal::float4 rect;
    metal::float4 clip;
    metal::uint4 params;
    metal::float4 uv;
    metal::float4 fill;
    metal::float4 border_color;
    metal::float4 radii;
    float border;
    float opacity;
    char _pad9[8];
    metal::float4 xform_abcd;
    metal::float2 xform_t;
    char _pad11[8];
    metal::float4 clip_radii;
};
struct Frag {
    metal::float4 position;
    metal::float2 local;
    metal::float2 uv;
    metal::float2 pixel;
    metal::float2 half_;
    metal::float4 radii;
    metal::float4 fill;
    metal::float4 border_color;
    metal::float4 clip;
    metal::uint4 params;
    metal::float4 uv_rect;
    float border;
    float opacity;
    char _pad13[8];
    metal::float4 clip_radii;
    metal::float4 to_rect;
    metal::float2 to_rect_off;
    char _pad16[8];
};
constant uint k_shadow = 3u;
constant uint k_linear = 1u;
constant uint k_radial = 2u;
constant uint k_nine = 4u;
constant uint k_dashed = 5u;
constant uint k_dotted = 6u;
constant uint k_ramp = 7u;

float corner_radius(
    metal::float2 p,
    metal::float2 half_,
    metal::float4 radii
) {
    float right = (p.y > 0.0) ? radii.z : radii.y;
    float left = (p.y > 0.0) ? radii.w : radii.x;
    return metal::min((p.x > 0.0) ? right : left, metal::min(half_.x, half_.y));
}

float rounded_box(
    metal::float2 p_1,
    metal::float2 half_1,
    float r
) {
    metal::float2 q = (metal::abs(p_1) - half_1) + metal::float2(r);
    return (metal::length(metal::max(q, metal::float2(0.0))) + metal::min(metal::max(q.x, q.y), 0.0)) - r;
}

metal::float2 rect_pos(
    Frag in_1
) {
    return ((in_1.to_rect.xy * in_1.position.x) + (in_1.to_rect.zw * in_1.position.y)) + in_1.to_rect_off;
}

float floor_div(
    float num,
    float den
) {
    float q_1 = metal::floor(num / den);
    return (q_1 + ((((q_1 + 1.0) * den) <= num) ? 1.0 : 0.0)) - (((q_1 * den) > num) ? 1.0 : 0.0);
}

float texel_centre(
    float pos,
    float size,
    float uv0_,
    float uv1_,
    float n
) {
    float s = metal::max(size, 0.000001);
    float a = uv0_ * n;
    float whole = metal::floor(a);
    float _e15 = floor_div(((a - whole) * s) + (((uv1_ - uv0_) * n) * pos), s);
    float k = whole + _e15;
    return (metal::clamp(k, 0.0, n - 1.0) + 0.5) / n;
}

metal::float2 nearest_uv(
    Frag in_2,
    metal::texture2d<float, metal::access::sample> tex
) {
    metal::float2 _e1 = rect_pos(in_2);
    metal::float2 n_1 = static_cast<metal::float2>(metal::uint2(tex.get_width(), tex.get_height()));
    metal::float2 size_3 = in_2.half_ * 2.0;
    float _e15 = texel_centre(_e1.x, size_3.x, in_2.uv_rect.x, in_2.uv_rect.z, n_1.x);
    float _e23 = texel_centre(_e1.y, size_3.y, in_2.uv_rect.y, in_2.uv_rect.w, n_1.y);
    return metal::float2(_e15, _e23);
}

metal::int3 glyph_axis(
    int px,
    int edge,
    int rate,
    int c0_,
    int size_1
) {
    int p_2 = as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(px) * as_type<uint>(64))) + as_type<uint>(32))) - as_type<uint>(edge));
    int s_1 = as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(p_2) * as_type<uint>(rate)) >> 9u) - as_type<uint>(128));
    int i = s_1 >> 8u;
    return metal::int3(as_type<int>(as_type<uint>(c0_) + as_type<uint>(metal::clamp(i, 0, as_type<int>(as_type<uint>(size_1) - as_type<uint>(1))))), as_type<int>(as_type<uint>(c0_) + as_type<uint>(metal::clamp(as_type<int>(as_type<uint>(i) + as_type<uint>(1)), 0, as_type<int>(as_type<uint>(size_1) - as_type<uint>(1))))), s_1 & 255);
}

metal::int2 naga_f2i32(metal::float2 value) {
    return static_cast<metal::int2>(metal::clamp(value, -2147483600.0, 2147483500.0));
}

metal::int4 naga_f2i32(metal::float4 value) {
    return static_cast<metal::int4>(metal::clamp(value, -2147483600.0, 2147483500.0));
}

metal::float4 glyph_texel(
    Frag in_3,
    metal::texture2d<float, metal::access::sample> tex
) {
    metal::float2 n_2 = static_cast<metal::float2>(metal::uint2(tex.get_width(), tex.get_height()));
    metal::int2 at = naga_f2i32(metal::rint(in_3.uv_rect.xy * n_2));
    metal::int2 size_4 = naga_f2i32(metal::rint((in_3.uv_rect.zw - in_3.uv_rect.xy) * n_2));
    metal::int2 px_1 = naga_f2i32(metal::floor(in_3.position.xy));
    metal::int2 rate_1 = metal::int2(static_cast<int>(in_3.params.y & 65535u), static_cast<int>(in_3.params.y >> 16u));
    metal::int2 edge_1 = metal::int2(as_type<int>(as_type<uint>(static_cast<int>(in_3.params.z)) - as_type<uint>(1048576)), as_type<int>(as_type<uint>(static_cast<int>(in_3.params.w)) - as_type<uint>(1048576)));
    metal::int3 _e48 = glyph_axis(px_1.x, edge_1.x, rate_1.x, at.x, size_4.x);
    metal::int3 _e54 = glyph_axis(px_1.y, edge_1.y, rate_1.y, at.y, size_4.y);
    metal::float4 _e60 = tex.read(metal::uint2(metal::int2(_e48.x, _e54.x)), 0);
    metal::int4 t00_ = naga_f2i32(metal::rint(_e60 * 255.0));
    metal::float4 _e70 = tex.read(metal::uint2(metal::int2(_e48.y, _e54.x)), 0);
    metal::int4 t10_ = naga_f2i32(metal::rint(_e70 * 255.0));
    metal::float4 _e80 = tex.read(metal::uint2(metal::int2(_e48.x, _e54.y)), 0);
    metal::int4 t01_ = naga_f2i32(metal::rint(_e80 * 255.0));
    metal::float4 _e90 = tex.read(metal::uint2(metal::int2(_e48.y, _e54.y)), 0);
    metal::int4 t11_ = naga_f2i32(metal::rint(_e90 * 255.0));
    metal::int4 sum = as_type<metal::int4>(as_type<metal::uint4>(as_type<metal::int4>(as_type<metal::uint4>(as_type<metal::int4>(as_type<metal::uint4>(as_type<metal::int4>(as_type<metal::uint4>(t00_) * as_type<uint>(as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(256) - as_type<uint>(_e48.z))) * as_type<uint>(as_type<int>(as_type<uint>(256) - as_type<uint>(_e54.z))))))) + as_type<metal::uint4>(as_type<metal::int4>(as_type<metal::uint4>(t10_) * as_type<uint>(as_type<int>(as_type<uint>(_e48.z) * as_type<uint>(as_type<int>(as_type<uint>(256) - as_type<uint>(_e54.z))))))))) + as_type<metal::uint4>(as_type<metal::int4>(as_type<metal::uint4>(t01_) * as_type<uint>(as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(256) - as_type<uint>(_e48.z))) * as_type<uint>(_e54.z))))))) + as_type<metal::uint4>(as_type<metal::int4>(as_type<metal::uint4>(t11_) * as_type<uint>(as_type<int>(as_type<uint>(_e48.z) * as_type<uint>(_e54.z))))));
    return static_cast<metal::float4>(sum >> metal::uint4(16u)) / metal::float4(255.0);
}

metal::float4 gradient(
    Frag in_4
) {
    bool local_8 = {};
    metal::float4 to = metal::unpack_unorm4x8_to_float(in_4.params.y);
    float a_1 = as_type<float>(in_4.params.z);
    metal::float2 dir = metal::float2(metal::cos(a_1), metal::sin(a_1));
    float reach = metal::abs(in_4.half_.x * dir.x) + metal::abs(in_4.half_.y * dir.y);
    float t_lin = ((metal::dot(in_4.local, dir) / metal::max(reach, 0.000001)) * 0.5) + 0.5;
    metal::float2 centre = ((float2(as_type<half2>(in_4.params.z)) * 2.0) - metal::float2(1.0)) * in_4.half_;
    float t_rad = metal::length(in_4.local - centre) / metal::max(as_type<float>(in_4.params.w), 0.000001);
    float t = metal::clamp((in_4.params.x == k_radial) ? t_rad : t_lin, 0.0, 1.0);
    if (!((in_4.params.x == k_linear))) {
        local_8 = in_4.params.x == k_radial;
    } else {
        local_8 = true;
    }
    bool graded = local_8;
    return graded ? metal::mix(in_4.fill, to, t) : in_4.fill;
}

int naga_f2i32(float value) {
    return static_cast<int>(metal::clamp(value, -2147483600.0, 2147483500.0));
}

metal::float4 ramp(
    Frag in_5,
    metal::texture2d<float, metal::access::sample> tex
) {
    float a_2 = as_type<float>(in_5.params.z);
    metal::float2 dir_1 = metal::float2(metal::cos(a_2), metal::sin(a_2));
    float reach_1 = metal::abs(in_5.half_.x * dir_1.x) + metal::abs(in_5.half_.y * dir_1.y);
    float t_lin_1 = ((metal::dot(in_5.local, dir_1) / metal::max(reach_1, 0.000001)) * 0.5) + 0.5;
    metal::float2 centre_1 = ((float2(as_type<half2>(in_5.params.z)) * 2.0) - metal::float2(1.0)) * in_5.half_;
    float t_rad_1 = metal::length(in_5.local - centre_1) / metal::max(as_type<float>(in_5.params.w), 0.000001);
    float t_1 = metal::clamp((in_5.params.y == 1u) ? t_rad_1 : t_lin_1, 0.0, 1.0);
    metal::float2 n_3 = static_cast<metal::float2>(metal::uint2(tex.get_width(), tex.get_height()));
    float x = ((in_5.uv_rect.x + ((in_5.uv_rect.z - in_5.uv_rect.x) * t_1)) * n_3.x) - 0.5;
    float i0_ = metal::clamp(metal::floor(x), 0.0, n_3.x - 1.0);
    float i1_ = metal::min(i0_ + 1.0, n_3.x - 1.0);
    int row = naga_f2i32(metal::clamp(metal::floor(((in_5.uv_rect.y + in_5.uv_rect.w) * 0.5) * n_3.y), 0.0, n_3.y - 1.0));
    metal::float4 lo_1 = tex.read(metal::uint2(metal::int2(naga_f2i32(i0_), row)), 0);
    metal::float4 hi_1 = tex.read(metal::uint2(metal::int2(naga_f2i32(i1_), row)), 0);
    return in_5.fill * (lo_1 + ((hi_1 - lo_1) * metal::clamp(x - i0_, 0.0, 1.0)));
}

float shadow_coverage(
    float d,
    float sigma
) {
    float x_1 = d / (metal::max(sigma, 0.001) * 1.4142135);
    float x2_ = x_1 * x_1;
    float e = metal::sign(x_1) * metal::sqrt(1.0 - metal::exp((-(x2_) * (1.2732395 + (0.147 * x2_))) / (1.0 + (0.147 * x2_))));
    return 0.5 - (0.5 * e);
}

float nine_axis(
    float pos_1,
    float size_2,
    float lo,
    float hi,
    float src_lo,
    float src_hi
) {
    float start = (pos_1 / metal::max(lo, 0.000001)) * src_lo;
    float end = 1.0 - (((size_2 - pos_1) / metal::max(hi, 0.000001)) * src_hi);
    float mid = src_lo + (((pos_1 - lo) / metal::max((size_2 - lo) - hi, 0.000001)) * ((1.0 - src_lo) - src_hi));
    return (pos_1 < lo) ? start : ((pos_1 > (size_2 - hi)) ? end : mid);
}

metal::float2 nine_uv(
    Frag in_6
) {
    metal::float4 dst = metal::unpack_unorm4x8_to_float(in_6.params.y) * 255.0;
    metal::float4 src = metal::float4(metal::unpack_unorm2x16_to_float(in_6.params.z), metal::unpack_unorm2x16_to_float(in_6.params.w));
    metal::float2 pos_2 = in_6.local + in_6.half_;
    metal::float2 size_5 = in_6.half_ * 2.0;
    float _e25 = nine_axis(pos_2.x, size_5.x, dst.x, dst.z, src.x, src.z);
    float _e32 = nine_axis(pos_2.y, size_5.y, dst.y, dst.w, src.y, src.w);
    metal::float2 f = metal::float2(_e25, _e32);
    return metal::mix(in_6.uv_rect.xy, in_6.uv_rect.zw, f);
}

float border_pattern(
    Frag in_7,
    constant Globals& globals
) {
    metal::float2 _e1 = rect_pos(in_7);
    metal::float2 edge_2 = in_7.half_ - metal::abs(_e1 - in_7.half_);
    bool along_y = edge_2.x < edge_2.y;
    float s_2 = along_y ? _e1.y : _e1.x;
    float across = metal::min(edge_2.x, edge_2.y);
    float dash = (in_7.params.x == k_dotted) ? in_7.border : as_type<float>(in_7.params.y);
    float period = metal::max(dash + as_type<float>(in_7.params.z), 0.001);
    float _e31 = floor_div(s_2, period);
    float at_1 = s_2 - (_e31 * period);
    float _e40 = globals.scale;
    float dashed = metal::clamp((metal::min(at_1, dash - at_1) + 0.5) * _e40, 0.0, 1.0);
    float r_1 = in_7.border * 0.5;
    float _e55 = globals.scale;
    float dotted = metal::clamp(0.5 - ((metal::length(metal::float2(at_1 - r_1, across - r_1)) - r_1) * _e55), 0.0, 1.0);
    return (in_7.params.x == k_dotted) ? dotted : ((in_7.params.x == k_dashed) ? dashed : 1.0);
}

metal::float4 material(
    Frag in_8,
    metal::texture2d<float, metal::access::sample> tex,
    metal::sampler samp
) {
    metal::float2 uv = {};
    metal::float4 color = {};
    bool local_9 = {};
    metal::float4 texel = {};
    bool local_10 = {};
    if (in_8.params.x == k_nine) {
        metal::float2 _e6 = nine_uv(in_8);
        uv = _e6;
    } else {
        metal::float2 _e7 = nearest_uv(in_8, tex);
        uv = _e7;
    }
    color = in_8.fill;
    if (!((in_8.params.x == k_linear))) {
        local_9 = in_8.params.x == k_radial;
    } else {
        local_9 = true;
    }
    bool _e22 = local_9;
    if (_e22) {
        metal::float4 _e23 = gradient(in_8);
        color = _e23;
    }
    metal::float2 _e26 = uv;
    metal::float4 _e27 = tex.sample(samp, _e26);
    texel = _e27;
    if (in_8.params.x == 0u) {
        local_10 = in_8.params.y != 0u;
    } else {
        local_10 = false;
    }
    bool _e40 = local_10;
    if (_e40) {
        metal::float4 _e41 = glyph_texel(in_8, tex);
        texel = _e41;
    }
    metal::float4 _e42 = color;
    metal::float4 _e43 = texel;
    metal::float4 sampled = _e42 * _e43;
    if (in_8.params.x == k_ramp) {
        metal::float4 _e49 = ramp(in_8, tex);
        return _e49;
    }
    return sampled;
}

struct vsInput {
    metal::float4 rect [[attribute(0)]];
    metal::float4 clip [[attribute(1)]];
    metal::uint4 params [[attribute(2)]];
    metal::float4 uv_1 [[attribute(3)]];
    metal::float4 fill [[attribute(4)]];
    metal::float4 border_color [[attribute(5)]];
    metal::float4 radii_1 [[attribute(6)]];
    float border [[attribute(7)]];
    float opacity [[attribute(8)]];
    metal::float4 xform_abcd [[attribute(9)]];
    metal::float2 xform_t [[attribute(10)]];
    metal::float4 clip_radii [[attribute(11)]];
};
struct vsOutput {
    metal::float4 position [[position]];
    metal::float2 local [[user(loc0), center_perspective]];
    metal::float2 uv [[user(loc1), center_perspective]];
    metal::float2 pixel [[user(loc2), center_perspective]];
    metal::float2 half_ [[user(loc3), flat]];
    metal::float4 radii [[user(loc4), flat]];
    metal::float4 fill [[user(loc5), flat]];
    metal::float4 border_color [[user(loc6), flat]];
    metal::float4 clip [[user(loc7), flat]];
    metal::uint4 params [[user(loc8), flat]];
    metal::float4 uv_rect [[user(loc9), flat]];
    float border [[user(loc10), flat]];
    float opacity [[user(loc11), flat]];
    metal::float4 clip_radii [[user(loc12), flat]];
    metal::float4 to_rect [[user(loc13), flat]];
    metal::float2 to_rect_off [[user(loc14), flat]];
};
vertex vsOutput vs(
  vsInput varyings [[stage_in]]
, uint vi [[vertex_id]]
, constant Globals& globals [[user(fake0)]]
) {
    const Instance inst = { varyings.rect, varyings.clip, varyings.params, varyings.uv_1, varyings.fill, varyings.border_color, varyings.radii_1, varyings.border, varyings.opacity, {}, varyings.xform_abcd, varyings.xform_t, {}, varyings.clip_radii };
    bool local = {};
    bool local_1 = {};
    bool local_2 = {};
    Frag out = {};
    metal::float2 corner = metal::float2(static_cast<float>(vi & 1u), static_cast<float>(vi >> 1u));
    float grow = (inst.params.x == k_shadow) ? (3.0 * as_type<float>(inst.params.y)) : 0.0;
    metal::float4 a0_ = inst.xform_abcd;
    if (inst.xform_abcd.x == 1.0) {
        local = inst.xform_abcd.y == 0.0;
    } else {
        local = false;
    }
    bool _e30 = local;
    if (_e30) {
        local_1 = inst.xform_abcd.z == 0.0;
    } else {
        local_1 = false;
    }
    bool _e37 = local_1;
    if (_e37) {
        local_2 = inst.xform_abcd.w == 1.0;
    } else {
        local_2 = false;
    }
    bool upright = local_2;
    float _e47 = globals.scale;
    float slack = upright ? (1.0 / (64.0 * _e47)) : 0.0;
    metal::float2 p_3 = metal::mix((inst.rect.xy - metal::float2(grow)) - metal::float2(slack), (inst.rect.zw + metal::float2(grow)) + metal::float2(slack), corner);
    metal::float2 screen = ((inst.xform_abcd.xy * p_3.x) + (inst.xform_abcd.zw * p_3.y)) + inst.xform_t;
    metal::float2 _e82 = globals.viewport;
    out.position = metal::float4(((screen / _e82) * metal::float2(2.0, -2.0)) + metal::float2(-1.0, 1.0), 0.0, 1.0);
    out.local = p_3 - ((inst.rect.xy + inst.rect.zw) * 0.5);
    out.uv = metal::mix(inst.uv.xy, inst.uv.zw, (p_3 - inst.rect.xy) / metal::max(inst.rect.zw - inst.rect.xy, metal::float2(0.000001)));
    out.pixel = screen;
    out.half_ = (inst.rect.zw - inst.rect.xy) * 0.5;
    out.radii = inst.radii;
    out.border = inst.border;
    out.opacity = inst.opacity;
    out.clip_radii = inst.clip_radii;
    out.fill = inst.fill;
    out.border_color = inst.border_color;
    out.clip = inst.clip;
    out.params = inst.params;
    out.uv_rect = inst.uv;
    metal::float4 a_3 = inst.xform_abcd;
    float _e159 = globals.scale;
    float k_1 = 1.0 / (((inst.xform_abcd.x * inst.xform_abcd.w) - (inst.xform_abcd.y * inst.xform_abcd.z)) * _e159);
    out.to_rect = metal::float4(inst.xform_abcd.w * k_1, -(inst.xform_abcd.y) * k_1, -(inst.xform_abcd.z) * k_1, inst.xform_abcd.x * k_1);
    metal::float4 _e177 = out.to_rect;
    float _e183 = globals.scale;
    metal::float4 _e187 = out.to_rect;
    float _e193 = globals.scale;
    out.to_rect_off = -(((_e177.xy * (inst.xform_t.x * _e183)) + (_e187.zw * (inst.xform_t.y * _e193)))) - inst.rect.xy;
    Frag _e201 = out;
    const auto _tmp = _e201;
    return vsOutput { _tmp.position, _tmp.local, _tmp.uv, _tmp.pixel, _tmp.half_, _tmp.radii, _tmp.fill, _tmp.border_color, _tmp.clip, _tmp.params, _tmp.uv_rect, _tmp.border, _tmp.opacity, _tmp.clip_radii, _tmp.to_rect, _tmp.to_rect_off };
}


struct fsInput {
    metal::float2 local_11 [[user(loc0), center_perspective]];
    metal::float2 uv_1 [[user(loc1), center_perspective]];
    metal::float2 pixel [[user(loc2), center_perspective]];
    metal::float2 half_2 [[user(loc3), flat]];
    metal::float4 radii_1 [[user(loc4), flat]];
    metal::float4 fill [[user(loc5), flat]];
    metal::float4 border_color [[user(loc6), flat]];
    metal::float4 clip [[user(loc7), flat]];
    metal::uint4 params [[user(loc8), flat]];
    metal::float4 uv_rect [[user(loc9), flat]];
    float border [[user(loc10), flat]];
    float opacity [[user(loc11), flat]];
    metal::float4 clip_radii [[user(loc12), flat]];
    metal::float4 to_rect [[user(loc13), flat]];
    metal::float2 to_rect_off [[user(loc14), flat]];
};
struct fsOutput {
    metal::float4 member_1 [[color(0)]];
};
fragment fsOutput fs(
  fsInput varyings_1 [[stage_in]]
, metal::float4 position [[position]]
, constant Globals& globals [[user(fake0)]]
, metal::texture2d<float, metal::access::sample> tex [[user(fake0)]]
, metal::sampler samp [[user(fake0)]]
) {
    const Frag in = { position, varyings_1.local_11, varyings_1.uv_1, varyings_1.pixel, varyings_1.half_2, varyings_1.radii_1, varyings_1.fill, varyings_1.border_color, varyings_1.clip, varyings_1.params, varyings_1.uv_rect, varyings_1.border, varyings_1.opacity, {}, varyings_1.clip_radii, varyings_1.to_rect, varyings_1.to_rect_off };
    bool local_3 = {};
    bool local_4 = {};
    bool local_5 = {};
    float pattern = 1.0;
    bool local_6 = {};
    float cover = {};
    float rounded = 1.0;
    bool local_7 = {};
    bool is_shadow = in.params.x == k_shadow;
    metal::float2 size_6 = in.half_ * 2.0;
    metal::float2 _e8 = rect_pos(in);
    if ((metal::abs(in.to_rect.y) + metal::abs(in.to_rect.z)) == 0.0) {
        float _e24 = globals.scale;
        local_3 = metal::abs((in.to_rect.x * _e24) - 1.0) < 0.0001;
    } else {
        local_3 = false;
    }
    bool _e32 = local_3;
    if (_e32) {
        float _e39 = globals.scale;
        local_4 = metal::abs((in.to_rect.w * _e39) - 1.0) < 0.0001;
    } else {
        local_4 = false;
    }
    bool upright_1 = local_4;
    if (upright_1) {
        local_5 = !(is_shadow);
    } else {
        local_5 = false;
    }
    bool _e55 = local_5;
    metal::float2 local_11 = _e55 ? (_e8 - in.half_) : in.local;
    float _e59 = corner_radius(local_11, in.half_, in.radii);
    float _e61 = rounded_box(local_11, in.half_, _e59);
    float _e64 = globals.scale;
    float d_1 = _e61 * _e64;
    float shape = metal::clamp(0.5 - d_1, 0.0, 1.0);
    float _e74 = globals.scale;
    float inner = metal::clamp(0.5 - (d_1 + (in.border * _e74)), 0.0, 1.0);
    float has_border = metal::step(0.001, in.border);
    if (!((in.params.x == k_dashed))) {
        local_6 = in.params.x == k_dotted;
    } else {
        local_6 = true;
    }
    bool _e99 = local_6;
    if (_e99) {
        float _e100 = border_pattern(in, globals);
        pattern = _e100;
    }
    float _e105 = pattern;
    float on_border = (1.0 - metal::mix(1.0, inner, has_border)) * _e105;
    metal::float4 _e107 = material(in, tex, samp);
    metal::float4 color_1 = is_shadow ? in.fill : metal::mix(_e107, in.border_color, on_border);
    cover = shape;
    if (is_shadow) {
        float _e115 = globals.scale;
        float _e120 = shadow_coverage(d_1 / _e115, as_type<float>(in.params.y));
        cover = _e120;
    }
    metal::float2 inside = metal::step(in.clip.xy, in.pixel) * metal::step(in.pixel, in.clip.zw);
    if (metal::any(in.clip_radii > metal::float4(0.0))) {
        metal::float2 clip_centre = (in.clip.xy + in.clip.zw) * 0.5;
        metal::float2 clip_half = (in.clip.zw - in.clip.xy) * 0.5;
        metal::float2 to_clip = in.pixel - clip_centre;
        float _e154 = corner_radius(to_clip, clip_half, in.clip_radii);
        float _e155 = rounded_box(to_clip, clip_half, _e154);
        float _e158 = globals.scale;
        float clip_d = _e155 * _e158;
        rounded = metal::clamp(0.5 - clip_d, 0.0, 1.0);
    }
    if (upright_1) {
        local_7 = !(is_shadow);
    } else {
        local_7 = false;
    }
    bool _e179 = local_7;
    metal::float2 member_2 = _e179 ? (metal::step(metal::float2(0.0), _e8) * (metal::float2(1.0) - metal::step(size_6, _e8))) : metal::float2(1.0);
    float _e181 = cover;
    float _e190 = rounded;
    float alpha = (((((_e181 * member_2.x) * member_2.y) * inside.x) * inside.y) * _e190) * in.opacity;
    return fsOutput { metal::float4(color_1.xyz * color_1.w, color_1.w) * alpha };
}
