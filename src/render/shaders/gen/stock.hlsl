struct Globals {
    float2 viewport;
    float scale;
    float pad;
};

struct Instance {
    float4 rect : LOC0;
    float4 clip_ : LOC1;
    uint4 params : LOC2;
    float4 uv : LOC3;
    float4 fill : LOC4;
    float4 border_color : LOC5;
    float4 radii : LOC6;
    float border : LOC7;
    float opacity : LOC8;
    float4 xform_abcd : LOC9;
    float2 xform_t : LOC10;
    float4 clip_radii : LOC11;
};

struct Frag {
    float4 position : SV_Position;
    float2 local : LOC0;
    float2 uv : LOC1;
    float2 pixel : LOC2;
    nointerpolation float2 half_ : LOC3;
    nointerpolation float4 radii : LOC4;
    nointerpolation float4 fill : LOC5;
    nointerpolation float4 border_color : LOC6;
    nointerpolation float4 clip_ : LOC7;
    nointerpolation uint4 params : LOC8;
    nointerpolation float4 uv_rect : LOC9;
    nointerpolation float border : LOC10;
    nointerpolation float opacity : LOC11;
    nointerpolation float4 clip_radii : LOC12;
    nointerpolation float4 to_rect : LOC13;
    nointerpolation float2 to_rect_off : LOC14;
};

static const uint k_shadow = 3u;
static const uint k_linear = 1u;
static const uint k_radial = 2u;
static const uint k_nine = 4u;
static const uint k_dashed = 5u;
static const uint k_dotted = 6u;
static const uint k_ramp = 7u;

cbuffer globals : register(b0) { Globals globals; }
Texture2D<float4> tex : register(t0, space1);
SamplerState nagaSamplerHeap[2048]: register(s0, space0);
SamplerComparisonState nagaComparisonSamplerHeap[2048]: register(s0, space1);
StructuredBuffer<uint> nagaGroup1SamplerIndexArray : register(t1, space255);
static const SamplerState samp = nagaSamplerHeap[nagaGroup1SamplerIndexArray[1]];

struct VertexOutput_vs {
    float2 local_11 : LOC0;
    float2 uv_1 : LOC1;
    float2 pixel : LOC2;
    nointerpolation float2 half_2 : LOC3;
    nointerpolation float4 radii_1 : LOC4;
    nointerpolation float4 fill : LOC5;
    nointerpolation float4 border_color : LOC6;
    nointerpolation float4 clip_ : LOC7;
    nointerpolation uint4 params : LOC8;
    nointerpolation float4 uv_rect : LOC9;
    nointerpolation float border : LOC10;
    nointerpolation float opacity : LOC11;
    nointerpolation float4 clip_radii : LOC12;
    nointerpolation float4 to_rect : LOC13;
    nointerpolation float2 to_rect_off : LOC14;
    float4 position : SV_Position;
};

struct FragmentInput_fs {
    float2 local_12 : LOC0;
    float2 uv_2 : LOC1;
    float2 pixel_1 : LOC2;
    nointerpolation float2 half_3 : LOC3;
    nointerpolation float4 radii_2 : LOC4;
    nointerpolation float4 fill_1 : LOC5;
    nointerpolation float4 border_color_1 : LOC6;
    nointerpolation float4 clip_1 : LOC7;
    nointerpolation uint4 params_1 : LOC8;
    nointerpolation float4 uv_rect_1 : LOC9;
    nointerpolation float border_1 : LOC10;
    nointerpolation float opacity_1 : LOC11;
    nointerpolation float4 clip_radii_1 : LOC12;
    nointerpolation float4 to_rect_1 : LOC13;
    nointerpolation float2 to_rect_off_1 : LOC14;
    float4 position_1 : SV_Position;
};

float corner_radius(float2 p, float2 half_, float4 radii)
{
    float right = ((p.y > 0.0) ? radii.z : radii.y);
    float left = ((p.y > 0.0) ? radii.w : radii.x);
    return min(((p.x > 0.0) ? right : left), min(half_.x, half_.y));
}

float rounded_box(float2 p_1, float2 half_1, float r)
{
    float2 q = ((abs(p_1) - half_1) + (r).xx);
    return ((length(max(q, (0.0).xx)) + min(max(q.x, q.y), 0.0)) - r);
}

float2 rect_pos(Frag in_1)
{
    return (((in_1.to_rect.xy * in_1.position.x) + (in_1.to_rect.zw * in_1.position.y)) + in_1.to_rect_off);
}

float floor_div(float num, float den)
{
    float q_1 = floor((num / den));
    return ((q_1 + ((((q_1 + 1.0) * den) <= num) ? 1.0 : 0.0)) - (((q_1 * den) > num) ? 1.0 : 0.0));
}

float texel_centre(float pos, float size, float uv0_, float uv1_, float n)
{
    float s = max(size, 1e-6);
    float a = (uv0_ * n);
    float whole = floor(a);
    const float _e15 = floor_div((((a - whole) * s) + (((uv1_ - uv0_) * n) * pos)), s);
    float k = (whole + _e15);
    return ((clamp(k, 0.0, (n - 1.0)) + 0.5) / n);
}

uint2 NagaDimensions2D(Texture2D<float4> tex)
{
    uint4 ret;
    tex.GetDimensions(0, ret.x, ret.y, ret.z);
    return ret.xy;
}

float2 nearest_uv(Frag in_2)
{
    const float2 _e1 = rect_pos(in_2);
    float2 n_1 = float2(NagaDimensions2D(tex));
    float2 size_3 = (in_2.half_ * 2.0);
    const float _e15 = texel_centre(_e1.x, size_3.x, in_2.uv_rect.x, in_2.uv_rect.z, n_1.x);
    const float _e23 = texel_centre(_e1.y, size_3.y, in_2.uv_rect.y, in_2.uv_rect.w, n_1.y);
    return float2(_e15, _e23);
}

int3 glyph_axis(int px, int edge, int rate, int c0_, int size_1)
{
    int p_2 = asint(asuint(asint(asuint(asint(asuint(px) * asuint(int(64)))) + asuint(int(32)))) - asuint(edge));
    int s_1 = asint(asuint((asint(asuint(p_2) * asuint(rate)) >> 9u)) - asuint(int(128)));
    int i = (s_1 >> 8u);
    return int3(asint(asuint(c0_) + asuint(clamp(i, int(0), asint(asuint(size_1) - asuint(int(1)))))), asint(asuint(c0_) + asuint(clamp(asint(asuint(i) + asuint(int(1))), int(0), asint(asuint(size_1) - asuint(int(1)))))), (s_1 & int(255)));
}

int2 naga_f2i32(float2 value) {
    return int2(clamp(value, -2147483600.0, 2147483500.0));
}

int4 naga_f2i32(float4 value) {
    return int4(clamp(value, -2147483600.0, 2147483500.0));
}

float4 glyph_texel(Frag in_3)
{
    float2 n_2 = float2(NagaDimensions2D(tex));
    int2 at = naga_f2i32(round((in_3.uv_rect.xy * n_2)));
    int2 size_4 = naga_f2i32(round(((in_3.uv_rect.zw - in_3.uv_rect.xy) * n_2)));
    int2 px_1 = naga_f2i32(floor(in_3.position.xy));
    int2 rate_1 = int2(int((in_3.params.y & 65535u)), int((in_3.params.y >> 16u)));
    int2 edge_1 = int2(asint(asuint(int(in_3.params.z)) - asuint(int(1048576))), asint(asuint(int(in_3.params.w)) - asuint(int(1048576))));
    const int3 _e48 = glyph_axis(px_1.x, edge_1.x, rate_1.x, at.x, size_4.x);
    const int3 _e54 = glyph_axis(px_1.y, edge_1.y, rate_1.y, at.y, size_4.y);
    float4 _e60 = tex.Load(int3(int2(_e48.x, _e54.x), int(0)));
    int4 t00_ = naga_f2i32(round((_e60 * 255.0)));
    float4 _e70 = tex.Load(int3(int2(_e48.y, _e54.x), int(0)));
    int4 t10_ = naga_f2i32(round((_e70 * 255.0)));
    float4 _e80 = tex.Load(int3(int2(_e48.x, _e54.y), int(0)));
    int4 t01_ = naga_f2i32(round((_e80 * 255.0)));
    float4 _e90 = tex.Load(int3(int2(_e48.y, _e54.y), int(0)));
    int4 t11_ = naga_f2i32(round((_e90 * 255.0)));
    int4 sum = asint(asuint(asint(asuint(asint(asuint(asint(asuint(t00_) * asuint(asint(asuint(asint(asuint(int(256)) - asuint(_e48.z))) * asuint(asint(asuint(int(256)) - asuint(_e54.z))))))) + asuint(asint(asuint(t10_) * asuint(asint(asuint(_e48.z) * asuint(asint(asuint(int(256)) - asuint(_e54.z))))))))) + asuint(asint(asuint(t01_) * asuint(asint(asuint(asint(asuint(int(256)) - asuint(_e48.z))) * asuint(_e54.z))))))) + asuint(asint(asuint(t11_) * asuint(asint(asuint(_e48.z) * asuint(_e54.z))))));
    return (float4((sum >> (16u).xxxx)) / (255.0).xxxx);
}

float4 gradient(Frag in_4)
{
    bool local_8 = (bool)0;

    uint _e2 = in_4.params.y;
    float4 to = (float4(_e2 & 0xFF, _e2 >> 8 & 0xFF, _e2 >> 16 & 0xFF, _e2 >> 24) / 255.0);
    float a_1 = asfloat(in_4.params.z);
    float2 dir = float2(cos(a_1), sin(a_1));
    float reach = (abs((in_4.half_.x * dir.x)) + abs((in_4.half_.y * dir.y)));
    float t_lin = (((dot(in_4.local, dir) / max(reach, 1e-6)) * 0.5) + 0.5);
    uint _e31 = in_4.params.z;
    float2 centre = (((float2(f16tof32(_e31), f16tof32((_e31) >> 16)) * 2.0) - (1.0).xx) * in_4.half_);
    float t_rad = (length((in_4.local - centre)) / max(asfloat(in_4.params.w), 1e-6));
    float t = clamp(((in_4.params.x == k_radial) ? t_rad : t_lin), 0.0, 1.0);
    if (!((in_4.params.x == k_linear))) {
        local_8 = (in_4.params.x == k_radial);
    } else {
        local_8 = true;
    }
    bool graded = local_8;
    return (graded ? lerp(in_4.fill, to, t) : in_4.fill);
}

int naga_f2i32(float value) {
    return int(clamp(value, -2147483600.0, 2147483500.0));
}

float4 ramp(Frag in_5)
{
    float a_2 = asfloat(in_5.params.z);
    float2 dir_1 = float2(cos(a_2), sin(a_2));
    float reach_1 = (abs((in_5.half_.x * dir_1.x)) + abs((in_5.half_.y * dir_1.y)));
    float t_lin_1 = (((dot(in_5.local, dir_1) / max(reach_1, 1e-6)) * 0.5) + 0.5);
    uint _e28 = in_5.params.z;
    float2 centre_1 = (((float2(f16tof32(_e28), f16tof32((_e28) >> 16)) * 2.0) - (1.0).xx) * in_5.half_);
    float t_rad_1 = (length((in_5.local - centre_1)) / max(asfloat(in_5.params.w), 1e-6));
    float t_1 = clamp(((in_5.params.y == 1u) ? t_rad_1 : t_lin_1), 0.0, 1.0);
    float2 n_3 = float2(NagaDimensions2D(tex));
    float x = (((in_5.uv_rect.x + ((in_5.uv_rect.z - in_5.uv_rect.x) * t_1)) * n_3.x) - 0.5);
    float i0_ = clamp(floor(x), 0.0, (n_3.x - 1.0));
    float i1_ = min((i0_ + 1.0), (n_3.x - 1.0));
    int row = naga_f2i32(clamp(floor((((in_5.uv_rect.y + in_5.uv_rect.w) * 0.5) * n_3.y)), 0.0, (n_3.y - 1.0)));
    float4 lo_1 = tex.Load(int3(int2(naga_f2i32(i0_), row), int(0)));
    float4 hi_1 = tex.Load(int3(int2(naga_f2i32(i1_), row), int(0)));
    return (in_5.fill * (lo_1 + ((hi_1 - lo_1) * clamp((x - i0_), 0.0, 1.0))));
}

float shadow_coverage(float d, float sigma)
{
    float x_1 = (d / (max(sigma, 0.001) * 1.4142135));
    float x2_ = (x_1 * x_1);
    float e = (sign(x_1) * sqrt((1.0 - exp(((-(x2_) * (1.2732395 + (0.147 * x2_))) / (1.0 + (0.147 * x2_)))))));
    return (0.5 - (0.5 * e));
}

float nine_axis(float pos_1, float size_2, float lo, float hi, float src_lo, float src_hi)
{
    float start = ((pos_1 / max(lo, 1e-6)) * src_lo);
    float end = (1.0 - (((size_2 - pos_1) / max(hi, 1e-6)) * src_hi));
    float mid = (src_lo + (((pos_1 - lo) / max(((size_2 - lo) - hi), 1e-6)) * ((1.0 - src_lo) - src_hi)));
    return ((pos_1 < lo) ? start : ((pos_1 > (size_2 - hi)) ? end : mid));
}

float2 nine_uv(Frag in_6)
{
    uint _e2 = in_6.params.y;
    float4 dst_ = ((float4(_e2 & 0xFF, _e2 >> 8 & 0xFF, _e2 >> 16 & 0xFF, _e2 >> 24) / 255.0) * 255.0);
    uint _e7 = in_6.params.z;
    uint _e10 = in_6.params.w;
    float4 src = float4((float2(_e7 & 0xFFFF, _e7 >> 16) / 65535.0), (float2(_e10 & 0xFFFF, _e10 >> 16) / 65535.0));
    float2 pos_2 = (in_6.local + in_6.half_);
    float2 size_5 = (in_6.half_ * 2.0);
    const float _e25 = nine_axis(pos_2.x, size_5.x, dst_.x, dst_.z, src.x, src.z);
    const float _e32 = nine_axis(pos_2.y, size_5.y, dst_.y, dst_.w, src.y, src.w);
    float2 f = float2(_e25, _e32);
    return lerp(in_6.uv_rect.xy, in_6.uv_rect.zw, f);
}

float border_pattern(Frag in_7)
{
    const float2 _e1 = rect_pos(in_7);
    float2 edge_2 = (in_7.half_ - abs((_e1 - in_7.half_)));
    bool along_y = (edge_2.x < edge_2.y);
    float s_2 = (along_y ? _e1.y : _e1.x);
    float across = min(edge_2.x, edge_2.y);
    float dash = ((in_7.params.x == k_dotted) ? in_7.border : asfloat(in_7.params.y));
    float period = max((dash + asfloat(in_7.params.z)), 0.001);
    const float _e31 = floor_div(s_2, period);
    float at_1 = (s_2 - (_e31 * period));
    float _e40 = globals.scale;
    float dashed = clamp(((min(at_1, (dash - at_1)) + 0.5) * _e40), 0.0, 1.0);
    float r_1 = (in_7.border * 0.5);
    float _e55 = globals.scale;
    float dotted = clamp((0.5 - ((length(float2((at_1 - r_1), (across - r_1))) - r_1) * _e55)), 0.0, 1.0);
    return ((in_7.params.x == k_dotted) ? dotted : ((in_7.params.x == k_dashed) ? dashed : 1.0));
}

float4 material(Frag in_8)
{
    float2 uv = (float2)0;
    float4 color = (float4)0;
    bool local_9 = (bool)0;
    float4 texel = (float4)0;
    bool local_10 = (bool)0;

    if ((in_8.params.x == k_nine)) {
        const float2 _e6 = nine_uv(in_8);
        uv = _e6;
    } else {
        const float2 _e7 = nearest_uv(in_8);
        uv = _e7;
    }
    color = in_8.fill;
    if (!((in_8.params.x == k_linear))) {
        local_9 = (in_8.params.x == k_radial);
    } else {
        local_9 = true;
    }
    bool _e22 = local_9;
    if (_e22) {
        const float4 _e23 = gradient(in_8);
        color = _e23;
    }
    float2 _e26 = uv;
    float4 _e27 = tex.Sample(samp, _e26);
    texel = _e27;
    if ((in_8.params.x == 0u)) {
        local_10 = (in_8.params.y != 0u);
    } else {
        local_10 = false;
    }
    bool _e40 = local_10;
    if (_e40) {
        const float4 _e41 = glyph_texel(in_8);
        texel = _e41;
    }
    float4 _e42 = color;
    float4 _e43 = texel;
    float4 sampled = (_e42 * _e43);
    if ((in_8.params.x == k_ramp)) {
        const float4 _e49 = ramp(in_8);
        return _e49;
    }
    return sampled;
}

VertexOutput_vs vs(uint vi : SV_VertexID, Instance inst)
{
    bool local = (bool)0;
    bool local_1 = (bool)0;
    bool local_2 = (bool)0;
    Frag out_ = (Frag)0;

    float2 corner = float2(float((vi & 1u)), float((vi >> 1u)));
    float grow = ((inst.params.x == k_shadow) ? (3.0 * asfloat(inst.params.y)) : 0.0);
    float4 a0_ = inst.xform_abcd;
    if ((a0_.x == 1.0)) {
        local = (a0_.y == 0.0);
    } else {
        local = false;
    }
    bool _e30 = local;
    if (_e30) {
        local_1 = (a0_.z == 0.0);
    } else {
        local_1 = false;
    }
    bool _e37 = local_1;
    if (_e37) {
        local_2 = (a0_.w == 1.0);
    } else {
        local_2 = false;
    }
    bool upright = local_2;
    float _e47 = globals.scale;
    float slack = (upright ? (1.0 / (64.0 * _e47)) : 0.0);
    float2 p_3 = lerp(((inst.rect.xy - (grow).xx) - (slack).xx), ((inst.rect.zw + (grow).xx) + (slack).xx), corner);
    float2 screen = (((inst.xform_abcd.xy * p_3.x) + (inst.xform_abcd.zw * p_3.y)) + inst.xform_t);
    float2 _e82 = globals.viewport;
    out_.position = float4((((screen / _e82) * float2(2.0, -2.0)) + float2(-1.0, 1.0)), 0.0, 1.0);
    out_.local = (p_3 - ((inst.rect.xy + inst.rect.zw) * 0.5));
    out_.uv = lerp(inst.uv.xy, inst.uv.zw, ((p_3 - inst.rect.xy) / max((inst.rect.zw - inst.rect.xy), (1e-6).xx)));
    out_.pixel = screen;
    out_.half_ = ((inst.rect.zw - inst.rect.xy) * 0.5);
    out_.radii = inst.radii;
    out_.border = inst.border;
    out_.opacity = inst.opacity;
    out_.clip_radii = inst.clip_radii;
    out_.fill = inst.fill;
    out_.border_color = inst.border_color;
    out_.clip_ = inst.clip_;
    out_.params = inst.params;
    out_.uv_rect = inst.uv;
    float4 a_3 = inst.xform_abcd;
    float _e159 = globals.scale;
    float k_1 = (1.0 / (((a_3.x * a_3.w) - (a_3.y * a_3.z)) * _e159));
    out_.to_rect = float4((a_3.w * k_1), (-(a_3.y) * k_1), (-(a_3.z) * k_1), (a_3.x * k_1));
    float4 _e177 = out_.to_rect;
    float _e183 = globals.scale;
    float4 _e187 = out_.to_rect;
    float _e193 = globals.scale;
    out_.to_rect_off = (-(((_e177.xy * (inst.xform_t.x * _e183)) + (_e187.zw * (inst.xform_t.y * _e193)))) - inst.rect.xy);
    Frag _e201 = out_;
    const Frag frag = _e201;
    const VertexOutput_vs frag_1 = { frag.local, frag.uv, frag.pixel, frag.half_, frag.radii, frag.fill, frag.border_color, frag.clip_, frag.params, frag.uv_rect, frag.border, frag.opacity, frag.clip_radii, frag.to_rect, frag.to_rect_off, frag.position };
    return frag_1;
}

float4 fs(FragmentInput_fs fragmentinput_fs) : SV_Target0
{
    Frag in_ = { fragmentinput_fs.position_1, fragmentinput_fs.local_12, fragmentinput_fs.uv_2, fragmentinput_fs.pixel_1, fragmentinput_fs.half_3, fragmentinput_fs.radii_2, fragmentinput_fs.fill_1, fragmentinput_fs.border_color_1, fragmentinput_fs.clip_1, fragmentinput_fs.params_1, fragmentinput_fs.uv_rect_1, fragmentinput_fs.border_1, fragmentinput_fs.opacity_1, fragmentinput_fs.clip_radii_1, fragmentinput_fs.to_rect_1, fragmentinput_fs.to_rect_off_1 };
    bool local_3 = (bool)0;
    bool local_4 = (bool)0;
    bool local_5 = (bool)0;
    float pattern = 1.0;
    bool local_6 = (bool)0;
    float cover = (float)0;
    float rounded = 1.0;
    bool local_7 = (bool)0;

    bool is_shadow = (in_.params.x == k_shadow);
    float2 size_6 = (in_.half_ * 2.0);
    const float2 _e8 = rect_pos(in_);
    if (((abs(in_.to_rect.y) + abs(in_.to_rect.z)) == 0.0)) {
        float _e24 = globals.scale;
        local_3 = (abs(((in_.to_rect.x * _e24) - 1.0)) < 0.0001);
    } else {
        local_3 = false;
    }
    bool _e32 = local_3;
    if (_e32) {
        float _e39 = globals.scale;
        local_4 = (abs(((in_.to_rect.w * _e39) - 1.0)) < 0.0001);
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
    float2 local_13 = (_e55 ? (_e8 - in_.half_) : in_.local);
    const float _e59 = corner_radius(local_13, in_.half_, in_.radii);
    const float _e61 = rounded_box(local_13, in_.half_, _e59);
    float _e64 = globals.scale;
    float d_1 = (_e61 * _e64);
    float shape = clamp((0.5 - d_1), 0.0, 1.0);
    float _e74 = globals.scale;
    float inner = clamp((0.5 - (d_1 + (in_.border * _e74))), 0.0, 1.0);
    float has_border = step(0.001, in_.border);
    if (!((in_.params.x == k_dashed))) {
        local_6 = (in_.params.x == k_dotted);
    } else {
        local_6 = true;
    }
    bool _e99 = local_6;
    if (_e99) {
        const float _e100 = border_pattern(in_);
        pattern = _e100;
    }
    float _e105 = pattern;
    float on_border = ((1.0 - lerp(1.0, inner, has_border)) * _e105);
    const float4 _e107 = material(in_);
    float4 color_1 = (is_shadow ? in_.fill : lerp(_e107, in_.border_color, on_border));
    cover = shape;
    if (is_shadow) {
        float _e115 = globals.scale;
        const float _e120 = shadow_coverage((d_1 / _e115), asfloat(in_.params.y));
        cover = _e120;
    }
    float2 inside = (step(in_.clip_.xy, in_.pixel) * step(in_.pixel, in_.clip_.zw));
    if (any((in_.clip_radii > (0.0).xxxx))) {
        float2 clip_centre = ((in_.clip_.xy + in_.clip_.zw) * 0.5);
        float2 clip_half = ((in_.clip_.zw - in_.clip_.xy) * 0.5);
        float2 to_clip = (in_.pixel - clip_centre);
        const float _e154 = corner_radius(to_clip, clip_half, in_.clip_radii);
        const float _e155 = rounded_box(to_clip, clip_half, _e154);
        float _e158 = globals.scale;
        float clip_d = (_e155 * _e158);
        rounded = clamp((0.5 - clip_d), 0.0, 1.0);
    }
    if (upright_1) {
        local_7 = !(is_shadow);
    } else {
        local_7 = false;
    }
    bool _e179 = local_7;
    float2 member = (_e179 ? (step((0.0).xx, _e8) * ((1.0).xx - step(size_6, _e8))) : (1.0).xx);
    float _e181 = cover;
    float _e190 = rounded;
    float alpha = ((((((_e181 * member.x) * member.y) * inside.x) * inside.y) * _e190) * in_.opacity);
    return (float4((color_1.xyz * color_1.w), color_1.w) * alpha);
}
