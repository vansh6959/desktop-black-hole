// Desktop Black Hole: bends the live Windows desktop around a physically traced black hole.
// It draws on top of the screen. The only windows it touches are ones the user drops into the hole (see meal.h).
#define NOMINMAX
#include <windows.h>
#include <windowsx.h>
#include <d3d11_1.h>
#include <dxgi1_6.h>
#include <dcomp.h>
#include <wrl/client.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <stdexcept>
#include <string>
#include <vector>
#include <functional>
#include <string>
#include <fstream>
#include <set>
#include <mutex>
#include <atomic>
#include <thread>

#include "VSMain.h"
#include "PSTrace.h"
#include "PSDisk.h"
#include "PSDown.h"
#include "PSUp.h"
#include "PSComposite.h"
#include "PSCopy.h"
#include "VSSprite.h"
#include "PSSprite.h"
#include "VSShard.h"
#include "PSShard.h"
#include "PSDive.h"
#include "PSDiveShow.h"
#include "PSMirror.h"
#include "PSBulk.h"
#include "VSCity.h"
#include "VSCityShade.h"
#include "PSCity.h"
#include "PSCityLight.h"
#include "PSCityJoin.h"
#include "PSCityBlur.h"
#include "PSCosWorld.h"
#include "PSCosGiant.h"
#include "PSCosGalaxy.h"
#include "PSCosDeep.h"
#include "PSCosWeb.h"
#include "PSCosStar.h"
#include "PSCosEnd.h"
#include "PSCosNow.h"
#include "PSRide0.h"
#include "PSRide1.h"
#include "PSRide2.h"
#include "PSRide3.h"
#include "PSRide4.h"
#include "PSRide5.h"
#include "PSRide6.h"
#include "PSRide7.h"
#include "PSRide8.h"
#include "PSRide9.h"
#include "PSRideBlur.h"
#include "PSBirth.h"
#include "PSVoid.h"
#include "PSDust.h"
#include "VSDust.h"
#include "PSBend.h"

using Microsoft::WRL::ComPtr;

#include "sound.h"

static void Check(HRESULT hr, const char* what)
{
    if (FAILED(hr)) {
        char m[200];
        snprintf(m, sizeof m, "%s failed (0x%08lX)", what, (unsigned long)hr);
        throw std::runtime_error(m);
    }
}

static double Now()
{
    static LARGE_INTEGER f = [] { LARGE_INTEGER x; QueryPerformanceFrequency(&x); return x; }();
    LARGE_INTEGER t; QueryPerformanceCounter(&t);
    return double(t.QuadPart) / double(f.QuadPart);
}

struct Constants {
    float center[2]; float pxPerRs; float time;
    float screen[2]; float elevation; float roll;
    float srcTexel[2]; float exposure; float palette;
    float past[4];
    float feed, dread, pulse, shock;
    float hq, spin, isco, pad;
};

// Innermost stable orbit in rs, for gas circling the way the hole spins (Bardeen, Press and Teukolsky 1972).
static float LastOrbit(double a)
{
    double x = 2 * a, z1 = 1 + std::cbrt(1 - x * x) * (std::cbrt(1 + x) + std::cbrt(1 - x)), z2 = std::sqrt(3 * x * x + z1 * z1);
    return float(0.5 * (3 + z2 - std::sqrt((3 - z1) * (3 + z1 + 2 * z2))));
}

// Must match SpriteCB in shaders.hlsl
struct Sprite {
    float rect[4]; float hole[2]; float shift[2]; float screen[2]; float time; float rs; float maxR; float pad[3];
};
constexpr UINT kGrid = 128 * 96;

// Must match DoomCB and ShardIn in shaders.hlsl
struct DoomConstants {
    float screen[2]; float hole[2]; float rs, fall, heal, maxR; float stars, dot, pad0, clock; float hq; float pad[3];
};
// Must match BirthCB in shaders.hlsl
struct BirthConstants {
    float screen[2] = {}, hole[2] = {}, time = 0, hq = 0, cloud = 0, cloudR = 1, star = 0, temp = 5000, puff = 0, light = 0, blast = -1, dissolve = 0, back = 0, ember = 0;
};
// Must match DiveCB in shaders.hlsl
struct DiveConstants {
    float U[4], E1[4], E2[4], E3[4], at[4]; float screen[2], tan, pitch; float px, nest = -9, flash = 0, fade = 0; float hq = 0, test = 0, glow = 0.38f, dark = 0;
    float cam[4] = {}, rot[4] = {}, tess[4] = {}, mem[4] = {}, mir[4] = {}, mir2[4] = {}, rects[8][4] = {}, rgt[4] = {}, upp[4] = {}, fwd[4] = {}, hyp[96][4] = {}, hypOn[4] = {}, jit[4] = {}, mir3[4] = {}, force[4] = {}, rock[4] = {}, rock2[4] = {}, slit[4] = {}, five[4] = {}, ball[6][4] = {}, open[4] = {}, cos[4] = {}, cos2[4] = {}, sun[4] = {}, holes[6][4] = {};
};
enum CosScene { COS_WORLD, COS_GIANT, COS_GALAXY, COS_DEEP, COS_WEB, COS_STAR, COS_END, COS_NOW, COS_SCENES };
struct CosView { DiveConstants c; float weight = 0; int scene = -1; };
#include "city.h"
struct RideView; static int RideAt(double t, const DiveConstants& base, RideView out[2]); struct RideFrame { DiveConstants c[2]; int world[2], n; }; static RideFrame RidePlan(double t, const DiveConstants& base); static bool RideHome(double t, DiveConstants& c);      // ride.h
static std::vector<UINT> WebVolume(int n);
struct ShardVertex { float home[2]; float center[2]; float onset; float rnd; UINT group; };

struct Target {
    ComPtr<ID3D11Texture2D> tex;
    ComPtr<ID3D11RenderTargetView> rtv;
    ComPtr<ID3D11ShaderResourceView> srv;
    int size = 0;
};

constexpr int kBloomLevels = 7;
constexpr UINT kDust = 14000;
constexpr int kPastSlices = 45;       // must match shaders.hlsl
constexpr double kPastHz = 15.0;
constexpr int kMoments = 40;            // the last minute, for the tesseract; must match MEM in shaders.hlsl
constexpr double kMomentStep = 1.5;

struct Renderer {
    ComPtr<ID3D11Device> dev;
    ComPtr<ID3D11DeviceContext> ctx;
    ComPtr<ID3D11VertexShader> vs;
    ComPtr<ID3D11VertexShader> vsSprite, vsShard, vsDust;
    ComPtr<ID3D11PixelShader> psBend, psDust, psDive, psDiveShow, psMirror, psBulk, psCos[8], psRide[10], psRideBlur, psBirth, psShard, psVoid, psSprite, psTrace, psDisk, psDown, psUp, psComposite, psCopy;
    ComPtr<ID3D11Buffer> cb;
    ComPtr<ID3D11SamplerState> samplers[3];
    ComPtr<ID3D11BlendState> blendAdd, blendOver, blendShutter;
    ComPtr<ID3D11RasterizerState> raster;
    ComPtr<ID3D11Texture2D> noiseTex, desktop;
    ComPtr<ID3D11ShaderResourceView> noise, desktopSrv;
    // Light paths and gas at full sharpness, plus a lighter set used only while the hole is being tilted or spun up.
    struct Rays { Target bend, hits[3], lambda, disk; float elevation = 1e9f, spin = -1; } sharp, draft;
    float lastElevation = 1e9f, lastSpin = -1;
    Target bloom[kBloomLevels];
    bool hq = false;
    float spin = 0.45f;          // 0.45 rs = 90% of the fastest a hole can spin
    ComPtr<ID3D11Texture2D> past;
    ComPtr<ID3D11ShaderResourceView> pastSrv, pastSliceSrv[kPastSlices];
    ComPtr<ID3D11RenderTargetView> pastRtv[kPastSlices];
    ComPtr<ID3D11Texture2D> clean, spriteTex;          // clean = the real desktop, before the falling window is drawn in
    ComPtr<ID3D11ShaderResourceView> spriteSrv;
    ComPtr<ID3D11RenderTargetView> desktopRtv;
    ComPtr<ID3D11Buffer> spriteCb;
    ComPtr<ID3D11ShaderResourceView> cleanSrv, idSrv, volume, web; CityGpu city;
    ComPtr<ID3D11Texture2D> idTex;
    ComPtr<ID3D11Buffer> shardVb, diveCb, doomCb, birthCb;
    ComPtr<ID3D11InputLayout> shardLayout;
    UINT shardCount = 0;
    Target birthLow[2];
    bool dirty = false;
    int pastW = 0, pastH = 0, pastHead = -1, pastCount = 0;
    double pastTime = 0; float pastAge = 0;
    int memW = 960, memH = 540; ComPtr<ID3D11Texture2D> mem; ComPtr<ID3D11ShaderResourceView> memSrv, memSlice[kMoments]; ComPtr<ID3D11RenderTargetView> memRtv[kMoments];
    int memHead = -1, memCount = 0; double memTime = 0; bool memFrozen = false;
    int N = 2048, width = 0, height = 0;

    Target MakeTarget(int size, DXGI_FORMAT f, int height = 0, bool mips = false)
    {
        Target t; t.size = size;
        CD3D11_TEXTURE2D_DESC d(f, size, height ? height : size, 1, mips ? 0 : 1, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE,
            D3D11_USAGE_DEFAULT, 0, 1, 0, mips ? D3D11_RESOURCE_MISC_GENERATE_MIPS : 0);
        Check(dev->CreateTexture2D(&d, nullptr, &t.tex), "CreateTexture2D");
        Check(dev->CreateRenderTargetView(t.tex.Get(), nullptr, &t.rtv), "CreateRenderTargetView");
        Check(dev->CreateShaderResourceView(t.tex.Get(), nullptr, &t.srv), "CreateShaderResourceView");
        return t;
    }

    void MakeNoise()
    {
        // Tileable fractal value noise.
        const int S = 2048;
        std::vector<float> f(S * S, 0.f);
        srand(7);
        float amp = 0.5f;
        for (int cells = 6; cells <= 768; cells *= 2, amp *= 0.6f) {
            std::vector<float> g(cells * cells);
            for (auto& v : g) v = rand() / float(RAND_MAX);
            for (int y = 0; y < S; y++) {
                float fy = y * cells / float(S); int y0 = int(fy); fy -= y0; fy = fy * fy * (3 - 2 * fy);
                const float* a = &g[(y0 % cells) * cells];
                const float* b = &g[((y0 + 1) % cells) * cells];
                for (int x = 0; x < S; x++) {
                    float fx = x * cells / float(S); int x0 = int(fx); fx -= x0; fx = fx * fx * (3 - 2 * fx);
                    int x1 = (x0 + 1) % cells; x0 %= cells;
                    float t = a[x0] + (a[x1] - a[x0]) * fx, u = b[x0] + (b[x1] - b[x0]) * fx;
                    f[y * S + x] += amp * (t + (u - t) * fy);
                }
            }
        }
        auto mm = std::minmax_element(f.begin(), f.end());
        float lo = *mm.first, hi = *mm.second;
        std::vector<BYTE> px(S * S);
        for (size_t i = 0; i < f.size(); i++) px[i] = BYTE(255.f * (f[i] - lo) / (hi - lo));

        CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_R8_UNORM, S, S, 1, 0, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE,
            D3D11_USAGE_DEFAULT, 0, 1, 0, D3D11_RESOURCE_MISC_GENERATE_MIPS);
        Check(dev->CreateTexture2D(&d, nullptr, &noiseTex), "noise texture");
        ctx->UpdateSubresource(noiseTex.Get(), 0, nullptr, px.data(), S, 0);
        Check(dev->CreateShaderResourceView(noiseTex.Get(), nullptr, &noise), "noise view");
        ctx->GenerateMips(noise.Get());
    }

    // Tileable 3D noise for the plasma.
    void MakeVolume()
    {
        const int S = 128;
        std::vector<float> f(size_t(S) * S * S, 0.f);
        srand(11);
        float amp = 0.5f;
        for (int cells = 4; cells <= 64; cells *= 2, amp *= 0.55f) {
            std::vector<float> g(size_t(cells) * cells * cells);
            for (auto& v : g) v = rand() / float(RAND_MAX);
            struct Step { int a, b; float t; } st[S];
            for (int i = 0; i < S; i++) { float p = i * cells / float(S); int a = int(p); p -= a; st[i] = { a, (a + 1) % cells, p * p * (3 - 2 * p) }; }
            size_t o = 0;
            for (int z = 0; z < S; z++) for (int y = 0; y < S; y++) {
                const float* r00 = &g[(size_t(st[z].a) * cells + st[y].a) * cells]; const float* r01 = &g[(size_t(st[z].a) * cells + st[y].b) * cells];
                const float* r10 = &g[(size_t(st[z].b) * cells + st[y].a) * cells]; const float* r11 = &g[(size_t(st[z].b) * cells + st[y].b) * cells];
                float ty = st[y].t, tz = st[z].t, w00 = (1 - ty) * (1 - tz), w01 = ty * (1 - tz), w10 = (1 - ty) * tz, w11 = ty * tz;
                for (int x = 0; x < S; x++, o++) {
                    int a = st[x].a, b = st[x].b; float t = st[x].t;
                    f[o] += amp * ((1 - t) * (r00[a] * w00 + r01[a] * w01 + r10[a] * w10 + r11[a] * w11) + t * (r00[b] * w00 + r01[b] * w01 + r10[b] * w10 + r11[b] * w11));
                }
            }
        }
        auto mm = std::minmax_element(f.begin(), f.end());
        float lo = *mm.first, scale = 255.f / (*mm.second - lo);
        std::vector<BYTE> px(f.size());
        for (size_t i = 0; i < f.size(); i++) px[i] = BYTE((f[i] - lo) * scale);
        CD3D11_TEXTURE3D_DESC d(DXGI_FORMAT_R8_UNORM, S, S, S, 1, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_IMMUTABLE);
        D3D11_SUBRESOURCE_DATA init{ px.data(), UINT(S), UINT(S * S) };
        ComPtr<ID3D11Texture3D> tex;
        Check(dev->CreateTexture3D(&d, &init, &tex), "plasma noise");
        Check(dev->CreateShaderResourceView(tex.Get(), nullptr, &volume), "plasma noise view");
    }

    void Init(IDXGIAdapter* adapter, int w, int h, bool strong)
    {
        hq = strong; if (!hq) N = std::min(N, 1024);
        width = w; height = h;
        D3D_FEATURE_LEVEL fl = D3D_FEATURE_LEVEL_11_0;
        Check(D3D11CreateDevice(adapter, adapter ? D3D_DRIVER_TYPE_UNKNOWN : D3D_DRIVER_TYPE_HARDWARE, nullptr,
            D3D11_CREATE_DEVICE_BGRA_SUPPORT, &fl, 1, D3D11_SDK_VERSION, &dev, nullptr, &ctx), "D3D11CreateDevice");

        Check(dev->CreateVertexShader(g_VSMain, sizeof g_VSMain, nullptr, &vs), "VS");
        Check(dev->CreatePixelShader(g_PSTrace, sizeof g_PSTrace, nullptr, &psTrace), "PSTrace");
        Check(dev->CreatePixelShader(g_PSDisk, sizeof g_PSDisk, nullptr, &psDisk), "PSDisk");
        Check(dev->CreatePixelShader(g_PSDown, sizeof g_PSDown, nullptr, &psDown), "PSDown");
        Check(dev->CreatePixelShader(g_PSUp, sizeof g_PSUp, nullptr, &psUp), "PSUp");
        Check(dev->CreatePixelShader(g_PSComposite, sizeof g_PSComposite, nullptr, &psComposite), "PSComposite");
        Check(dev->CreatePixelShader(g_PSCopy, sizeof g_PSCopy, nullptr, &psCopy), "PSCopy");
        Check(dev->CreateVertexShader(g_VSSprite, sizeof g_VSSprite, nullptr, &vsSprite), "VSSprite");
        Check(dev->CreatePixelShader(g_PSSprite, sizeof g_PSSprite, nullptr, &psSprite), "PSSprite");
        CD3D11_BUFFER_DESC sb(sizeof(Sprite), D3D11_BIND_CONSTANT_BUFFER);
        Check(dev->CreateBuffer(&sb, nullptr, &spriteCb), "sprite buffer");
        Check(dev->CreateVertexShader(g_VSShard, sizeof g_VSShard, nullptr, &vsShard), "VSShard");
        Check(dev->CreatePixelShader(g_PSShard, sizeof g_PSShard, nullptr, &psShard), "PSShard");
        Check(dev->CreatePixelShader(g_PSDive, sizeof g_PSDive, nullptr, &psDive), "PSDive");
        Check(dev->CreatePixelShader(g_PSDiveShow, sizeof g_PSDiveShow, nullptr, &psDiveShow), "PSDiveShow");
        Check(dev->CreatePixelShader(g_PSMirror, sizeof g_PSMirror, nullptr, &psMirror), "PSMirror");
        Check(dev->CreateVertexShader(g_VSCity, sizeof g_VSCity, nullptr, &city.vs), "VSCity"); Check(dev->CreateVertexShader(g_VSCityShade, sizeof g_VSCityShade, nullptr, &city.vsShade), "VSCityShade");
        Check(dev->CreatePixelShader(g_PSCity, sizeof g_PSCity, nullptr, &city.ps), "PSCity"); Check(dev->CreatePixelShader(g_PSCityLight, sizeof g_PSCityLight, nullptr, &city.light), "PSCityLight"); Check(dev->CreatePixelShader(g_PSCityJoin, sizeof g_PSCityJoin, nullptr, &city.join), "PSCityJoin");
        Check(dev->CreatePixelShader(g_PSCity, sizeof g_PSCity, nullptr, &city.ps), "PSCity"); Check(dev->CreatePixelShader(g_PSCityLight, sizeof g_PSCityLight, nullptr, &city.light), "PSCityLight"); Check(dev->CreatePixelShader(g_PSCityBlur, sizeof g_PSCityBlur, nullptr, &city.blur), "PSCityBlur");
        Check(dev->CreatePixelShader(g_PSBulk, sizeof g_PSBulk, nullptr, &psBulk), "PSBulk");
        Check(dev->CreatePixelShader(g_PSCosWorld, sizeof g_PSCosWorld, nullptr, &psCos[0]), "PSCosWorld");
        Check(dev->CreatePixelShader(g_PSCosGiant, sizeof g_PSCosGiant, nullptr, &psCos[1]), "PSCosGiant");
        Check(dev->CreatePixelShader(g_PSCosGalaxy, sizeof g_PSCosGalaxy, nullptr, &psCos[2]), "PSCosGalaxy");
        Check(dev->CreatePixelShader(g_PSCosDeep, sizeof g_PSCosDeep, nullptr, &psCos[3]), "PSCosDeep");
        Check(dev->CreatePixelShader(g_PSCosWeb, sizeof g_PSCosWeb, nullptr, &psCos[4]), "PSCosWeb");
        Check(dev->CreatePixelShader(g_PSCosStar, sizeof g_PSCosStar, nullptr, &psCos[5]), "PSCosStar");
        Check(dev->CreatePixelShader(g_PSCosEnd, sizeof g_PSCosEnd, nullptr, &psCos[6]), "PSCosEnd");
        Check(dev->CreatePixelShader(g_PSCosNow, sizeof g_PSCosNow, nullptr, &psCos[7]), "PSCosNow");
        Check(dev->CreatePixelShader(g_PSRide0, sizeof g_PSRide0, nullptr, &psRide[0]), "PSRide0");
        Check(dev->CreatePixelShader(g_PSRide1, sizeof g_PSRide1, nullptr, &psRide[1]), "PSRide1");
        Check(dev->CreatePixelShader(g_PSRide2, sizeof g_PSRide2, nullptr, &psRide[2]), "PSRide2");
        Check(dev->CreatePixelShader(g_PSRide3, sizeof g_PSRide3, nullptr, &psRide[3]), "PSRide3");
        Check(dev->CreatePixelShader(g_PSRide4, sizeof g_PSRide4, nullptr, &psRide[4]), "PSRide4");
        Check(dev->CreatePixelShader(g_PSRide5, sizeof g_PSRide5, nullptr, &psRide[5]), "PSRide5");
        Check(dev->CreatePixelShader(g_PSRide6, sizeof g_PSRide6, nullptr, &psRide[6]), "PSRide6");
        Check(dev->CreatePixelShader(g_PSRide7, sizeof g_PSRide7, nullptr, &psRide[7]), "PSRide7");
        Check(dev->CreatePixelShader(g_PSRide8, sizeof g_PSRide8, nullptr, &psRide[8]), "PSRide8");
        Check(dev->CreatePixelShader(g_PSRide9, sizeof g_PSRide9, nullptr, &psRide[9]), "PSRide9");
        Check(dev->CreatePixelShader(g_PSRideBlur, sizeof g_PSRideBlur, nullptr, &psRideBlur), "PSRideBlur");
        Check(dev->CreatePixelShader(g_PSBirth, sizeof g_PSBirth, nullptr, &psBirth), "PSBirth");
        CD3D11_BUFFER_DESC bb(sizeof(BirthConstants), D3D11_BIND_CONSTANT_BUFFER);
        Check(dev->CreateBuffer(&bb, nullptr, &birthCb), "birth buffer");
        CD3D11_BUFFER_DESC vb(sizeof(DiveConstants), D3D11_BIND_CONSTANT_BUFFER);
        Check(dev->CreateBuffer(&vb, nullptr, &diveCb), "dive buffer");
        Check(dev->CreatePixelShader(g_PSVoid, sizeof g_PSVoid, nullptr, &psVoid), "PSVoid");
        Check(dev->CreatePixelShader(g_PSBend, sizeof g_PSBend, nullptr, &psBend), "PSBend");
        Check(dev->CreateVertexShader(g_VSDust, sizeof g_VSDust, nullptr, &vsDust), "VSDust");
        Check(dev->CreatePixelShader(g_PSDust, sizeof g_PSDust, nullptr, &psDust), "PSDust");
        MakeVolume();
        CD3D11_BUFFER_DESC db(sizeof(DoomConstants), D3D11_BIND_CONSTANT_BUFFER);
        Check(dev->CreateBuffer(&db, nullptr, &doomCb), "doom buffer");
        const D3D11_INPUT_ELEMENT_DESC el[] = {
            { "HOME", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "CENTER", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 8, D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "ONSET", 0, DXGI_FORMAT_R32_FLOAT, 0, 16, D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "RND", 0, DXGI_FORMAT_R32_FLOAT, 0, 20, D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "GROUP", 0, DXGI_FORMAT_R32_UINT, 0, 24, D3D11_INPUT_PER_VERTEX_DATA, 0 },
        };
        Check(dev->CreateInputLayout(el, UINT(std::size(el)), g_VSShard, sizeof g_VSShard, &shardLayout), "shard layout");

        CD3D11_BUFFER_DESC bd(sizeof(Constants), D3D11_BIND_CONSTANT_BUFFER);
        Check(dev->CreateBuffer(&bd, nullptr, &cb), "constant buffer");

        D3D11_TEXTURE_ADDRESS_MODE modes[3] = { D3D11_TEXTURE_ADDRESS_CLAMP, D3D11_TEXTURE_ADDRESS_MIRROR, D3D11_TEXTURE_ADDRESS_WRAP };
        for (int i = 0; i < 3; i++) {
            CD3D11_SAMPLER_DESC sd{ CD3D11_DEFAULT() };
            sd.AddressU = sd.AddressV = sd.AddressW = modes[i];
            if (i >= 1) { sd.Filter = D3D11_FILTER_ANISOTROPIC; sd.MaxAnisotropy = i == 2 ? 4 : hq ? 8 : 4; }
            Check(dev->CreateSamplerState(&sd, &samplers[i]), "sampler");
        }

        CD3D11_BLEND_DESC bl{ CD3D11_DEFAULT() };
        auto& rt = bl.RenderTarget[0];
        rt.BlendEnable = TRUE;
        rt.SrcBlend = rt.SrcBlendAlpha = D3D11_BLEND_ONE;
        rt.DestBlend = rt.DestBlendAlpha = D3D11_BLEND_ONE;
        Check(dev->CreateBlendState(&bl, &blendAdd), "blend");
        rt.DestBlend = rt.DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
        Check(dev->CreateBlendState(&bl, &blendOver), "blend");
        CD3D11_BLEND_DESC sh{ CD3D11_DEFAULT() }; sh.RenderTarget[0] = { TRUE, D3D11_BLEND_BLEND_FACTOR, D3D11_BLEND_INV_BLEND_FACTOR, D3D11_BLEND_OP_ADD, D3D11_BLEND_ONE, D3D11_BLEND_ZERO, D3D11_BLEND_OP_ADD, 15 };
        Check(dev->CreateBlendState(&sh, &blendShutter), "blend");

        CD3D11_RASTERIZER_DESC rd{ CD3D11_DEFAULT() };
        rd.CullMode = D3D11_CULL_NONE;
        Check(dev->CreateRasterizerState(&rd, &raster), "rasterizer");

        for (Rays* q : { &sharp, &draft }) {
            const int n = q == &sharp ? N : hq ? N / 2 : N / 3;
            q->bend = MakeTarget(n, DXGI_FORMAT_R16G16B16A16_FLOAT);
            for (auto& h : q->hits) h = MakeTarget(n, DXGI_FORMAT_R32G32B32A32_FLOAT);
            q->lambda = MakeTarget(n, DXGI_FORMAT_R32G32B32A32_FLOAT);
            q->disk = MakeTarget(n, DXGI_FORMAT_R16G16B16A16_FLOAT, 0, true);
            q->elevation = 1e9f;
        }
        for (int i = 0; i < kBloomLevels; i++) bloom[i] = MakeTarget(N >> (i + 1), DXGI_FORMAT_R11G11B10_FLOAT);

        CD3D11_TEXTURE2D_DESC dd(DXGI_FORMAT_B8G8R8A8_TYPELESS, w, h, 1, 0, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE,
            D3D11_USAGE_DEFAULT, 0, 1, 0, D3D11_RESOURCE_MISC_GENERATE_MIPS);
        Check(dev->CreateTexture2D(&dd, nullptr, &desktop), "desktop texture");
        CD3D11_SHADER_RESOURCE_VIEW_DESC sv(D3D11_SRV_DIMENSION_TEXTURE2D, DXGI_FORMAT_B8G8R8A8_UNORM_SRGB);
        Check(dev->CreateShaderResourceView(desktop.Get(), &sv, &desktopSrv), "desktop view");
        CD3D11_RENDER_TARGET_VIEW_DESC dv(D3D11_RTV_DIMENSION_TEXTURE2D, DXGI_FORMAT_B8G8R8A8_UNORM);
        Check(dev->CreateRenderTargetView(desktop.Get(), &dv, &desktopRtv), "desktop target");
        CD3D11_TEXTURE2D_DESC cd(DXGI_FORMAT_B8G8R8A8_TYPELESS, w, h, 1, 1, D3D11_BIND_SHADER_RESOURCE);
        Check(dev->CreateTexture2D(&cd, nullptr, &clean), "clean desktop");
        CD3D11_SHADER_RESOURCE_VIEW_DESC cv(D3D11_SRV_DIMENSION_TEXTURE2D, DXGI_FORMAT_B8G8R8A8_UNORM);
        Check(dev->CreateShaderResourceView(clean.Get(), &cv, &cleanSrv), "clean view");
        MakeNoise();
        lastElevation = 1e9f;
    }

    void SetDesktop(ID3D11Texture2D* src)
    {
        ctx->CopyResource(clean.Get(), src);
        dirty = true;
    }

    // Rebuilds the image that gets bent: the real desktop plus the falling window, if any.
    void ComposeDesktop(const Sprite* s, std::initializer_list<Constants> dust = {})
    {
        if (!dirty && !s && !dust.size()) return;
        ctx->CopySubresourceRegion(desktop.Get(), 0, 0, 0, 0, clean.Get(), 0, nullptr);
        if (s) DrawSprite(desktopRtv.Get(), *s);
        for (const Constants& c : dust) DrawDust(c, (hq ? kDust : kDust / 5) / UINT(dust.size()));
        ctx->OMSetRenderTargets(0, nullptr, nullptr);
        ctx->GenerateMips(desktopSrv.Get());
        dirty = s || dust.size();                          // one clean rebuild after the sprite goes away
    }

    // ---- The fall
    Target rideT[2]; int rideW = 0;
    Target diveView; int diveW = 0, diveH = 0; double diveTime = 0; int diveCount = 0;


    void ReleaseDive() { rideT[0] = rideT[1] = Target(); rideW = 0; diveView = Target(); diveW = 0; diveTime = 0; city.Release(); }

    void DrawDive(ID3D11RenderTargetView* out, DiveConstants d, Constants c)
    {
        const bool full = d.test > 0 || (hq && (d.tess[0] < 0 || (d.tess[0] > 1.5f)));       // full size once it is dark and only your screen is left; everything that moves at three quarters
         const int w = full ? width : hq ? width * 3 / 4 : width / 3, h = full ? height : hq ? height * 3 / 4 : height / 3;
        if (diveW != w) { diveView = MakeTarget(w, DXGI_FORMAT_R16G16B16A16_FLOAT, h, true); diveW = w; diveH = h; diveTime = 0; }
        d.mem[0] = float(memCount); d.mem[1] = float(std::max(memHead, 0));
        // A film shutter: each frame joins the last few, seen from a slightly different spot in every pixel and on the lens.
        const double step = c.time - diveTime; const bool fresh = diveTime <= 0 || step < 0 || step > 0.25 || d.test > 0;
        const float part = fresh ? 1.f : float(std::clamp(1 - std::exp(-step / 0.0055), 0.12, 1.0)), factor[4] = { part, part, part, part };
        diveTime = c.time; diveCount++;
        auto halton = [](int i, int b) { float f = 1, r = 0; for (; i; i /= b) { f /= b; r += f * (i % b); } return r; };
        if (d.test <= 0) { d.jit[0] = halton(diveCount % 16 + 1, 2) - 0.5f; d.jit[1] = halton(diveCount % 16 + 1, 3) - 0.5f; } d.jit[3] = float(diveCount % 64);
        d.hq = c.hq = hq ? 1.f : 0.f; d.screen[0] = float(w); d.screen[1] = float(h);
        c.spin = spin; c.isco = LastOrbit(spin); c.screen[0] = float(width); c.screen[1] = float(height);
        c.past[1] = std::max(1e-4f, pastAge); c.past[2] = float(std::max(pastHead, 0)); c.past[3] = float(pastCount);
        BindCommon();
        ctx->UpdateSubresource(cb.Get(), 0, nullptr, &c, 0, 0);
        ctx->UpdateSubresource(diveCb.Get(), 0, nullptr, &d, 0, 0);
        ctx->PSSetConstantBuffers(4, 1, diveCb.GetAddressOf());
        ctx->PSSetShaderResources(8, 1, volume.GetAddressOf());
        ctx->PSSetShaderResources(9, 1, memSrv.GetAddressOf());
        if (!web && d.tess[0] > 0) {                                             // made once, when the first journey gets this far
            const int n = 128; std::vector<UINT> px = WebVolume(n); CD3D11_TEXTURE3D_DESC td(DXGI_FORMAT_R8G8B8A8_UNORM, n, n, n, 0, D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET, D3D11_USAGE_DEFAULT, 0, D3D11_RESOURCE_MISC_GENERATE_MIPS); ComPtr<ID3D11Texture3D> tex;
            Check(dev->CreateTexture3D(&td, nullptr, &tex), "web of galaxies"); ctx->UpdateSubresource(tex.Get(), 0, nullptr, px.data(), n * 4, n * n * 4); Check(dev->CreateShaderResourceView(tex.Get(), nullptr, &web), "web view"); ctx->GenerateMips(web.Get());
        }
        ctx->PSSetShaderResources(11, 1, web.GetAddressOf());
        ID3D11ShaderResourceView* town = nullptr;
        if (d.tess[0] < 0) {                                                     // New York, behind the breaking glass
            if (!city.Ready(dev.Get(), ctx.Get(), g_VSCity, sizeof g_VSCity)) { d.mir[2] = 0; ctx->UpdateSubresource(diveCb.Get(), 0, nullptr, &d, 0, 0); }
            else {
                const int cw = int(w * 0.86f), ch = int(h * 0.86f); const CD3D11_VIEWPORT vp(0.f, 0.f, float(cw), float(ch)); city.Draw(dev.Get(), ctx.Get(), d, c.time, cw, ch); BindCommon();
                ID3D11ShaderResourceView* more[4] = { city.buildV.Get(), city.ground.Get(), city.shade.Get(), city.words.Get() }; ctx->PSSetShaderResources(16, 4, more); ctx->PSSetSamplers(3, 1, city.cmp.GetAddressOf());
                const int o = city.now & 1; Pass(city.light.Get(), { city.litR.Get() }, vp, { desktopSrv.Get(), city.gv[0].Get(), city.gv[1].Get(), noise.Get(), city.gv[2].Get(), city.gv[3].Get(), city.sumV[1 - o].Get() }, nullptr);
                Pass(city.join.Get(), { city.sum[o].Get() }, vp, { city.litV.Get(), city.gv[0].Get(), nullptr, nullptr, city.gv[2].Get(), nullptr, city.sumV[1 - o].Get() }, nullptr); Pass(city.blur.Get(), { city.litR.Get() }, vp, { city.sumV[o].Get(), nullptr, nullptr, nullptr, city.gv[2].Get() }, nullptr); town = city.litV.Get();
                ID3D11ShaderResourceView* none[4] = {}; ctx->PSSetShaderResources(16, 4, none);
            }
        }
        const RideFrame ride = d.tess[0] > 1.5f ? RidePlan(d.cos[0], d) : RideFrame{}; DiveConstants land = d; const bool home = d.tess[0] > 1.5f && RideHome(d.cos[0], land);
        if (ride.n) {
            // The world around you, then the next one inside its opening, then the smear of a real shutter over both.
            if (rideW != w) { for (Target& t : rideT) t = MakeTarget(w, DXGI_FORMAT_R16G16B16A16_FLOAT, h, false); rideW = w; }
            const CD3D11_VIEWPORT vp(0.f, 0.f, float(w), float(h)); int k = 0;
            for (; k < ride.n; k++) { ctx->UpdateSubresource(diveCb.Get(), 0, nullptr, &ride.c[k], 0, 0); Pass(psRide[ride.world[k]].Get(), { rideT[k].rtv.Get() }, vp, { desktopSrv.Get(), k ? rideT[0].srv.Get() : nullptr, nullptr, noise.Get() }, nullptr); }
            ctx->UpdateSubresource(diveCb.Get(), 0, nullptr, &ride.c[0], 0, 0); Pass(psRideBlur.Get(), { diveView.rtv.Get() }, vp, { desktopSrv.Get(), rideT[k - 1].srv.Get(), nullptr, noise.Get() }, blendShutter.Get(), factor);
        }
        else if (home) { ctx->UpdateSubresource(diveCb.Get(), 0, nullptr, &land, 0, 0); Pass(psCos[7].Get(), { diveView.rtv.Get() }, CD3D11_VIEWPORT(0.f, 0.f, float(w), float(h)), { desktopSrv.Get(), nullptr, nullptr, noise.Get() }, nullptr); }
        else if (d.tess[0] < 0) Pass(psMirror.Get(), { diveView.rtv.Get() }, CD3D11_VIEWPORT(0.f, 0.f, float(w), float(h)), { desktopSrv.Get(), town }, nullptr);
        else Pass(d.tess[0] > 0 ? psBulk.Get() : psDive.Get(), { diveView.rtv.Get() }, CD3D11_VIEWPORT(0.f, 0.f, float(w), float(h)), { desktopSrv.Get(), nullptr, nullptr, noise.Get(), nullptr, nullptr, pastSrv.Get() }, blendShutter.Get(), factor);
        if (ride.n || home) ctx->UpdateSubresource(diveCb.Get(), 0, nullptr, &d, 0, 0);
        ctx->OMSetRenderTargets(0, nullptr, nullptr);
        ctx->GenerateMips(diveView.srv.Get());
        Pass(psDiveShow.Get(), { out }, CD3D11_VIEWPORT(0.f, 0.f, float(width), float(height)), { diveView.srv.Get() }, blendOver.Get());
    }

    void SetShards(const std::vector<ShardVertex>& v, const std::vector<BYTE>& id)
    {
        CD3D11_BUFFER_DESC bd(UINT(v.size() * sizeof(ShardVertex)), D3D11_BIND_VERTEX_BUFFER, D3D11_USAGE_IMMUTABLE);
        D3D11_SUBRESOURCE_DATA vi{ v.data(), 0, 0 }, ii{ id.data(), UINT(width), 0 };
        Check(dev->CreateBuffer(&bd, &vi, shardVb.ReleaseAndGetAddressOf()), "shards");
        shardCount = UINT(v.size());
        CD3D11_TEXTURE2D_DESC td(DXGI_FORMAT_R8_UINT, width, height, 1, 1, D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_IMMUTABLE);
        Check(dev->CreateTexture2D(&td, &ii, idTex.ReleaseAndGetAddressOf()), "window map");
        Check(dev->CreateShaderResourceView(idTex.Get(), nullptr, idSrv.ReleaseAndGetAddressOf()), "window map");
    }
    void ReleaseShards() { shardVb.Reset(); idTex.Reset(); idSrv.Reset(); shardCount = 0; }

    // Draws the cloud, the star and its end as the new background, so the hole drawn next bends all of it.
    void DrawBirth(ID3D11RenderTargetView* out, BirthConstants d)
    {
        d.hq = hq ? 1.f : 0.f;
        // The weaker chip draws the gas at a half or a third of the size, and everything without gas in full.
        const bool coarse = !hq && (d.cloud > 0.001f || (d.blast > 0 && d.blast < 6.2f));
        Target* low = nullptr;
        if (coarse) {
            const int by = d.blast > 0 ? 3 : 2;
            low = &birthLow[by - 2];
            if (!low->tex) *low = MakeTarget(width / by, DXGI_FORMAT_R8G8B8A8_UNORM, height / by);
            d.screen[0] = float(width / by); d.screen[1] = float(height / by); d.hole[0] /= by; d.hole[1] /= by;
        }
        BindCommon();
        ctx->UpdateSubresource(birthCb.Get(), 0, nullptr, &d, 0, 0);
        ctx->PSSetConstantBuffers(3, 1, birthCb.GetAddressOf());
        ctx->PSSetShaderResources(8, 1, volume.GetAddressOf());
        CD3D11_VIEWPORT vp(0.f, 0.f, float(width), float(height));
        if (coarse) {
            Pass(psBirth.Get(), { low->rtv.Get() }, CD3D11_VIEWPORT(0.f, 0.f, d.screen[0], d.screen[1]), { cleanSrv.Get(), nullptr, nullptr, noise.Get() }, nullptr);
            Pass(psCopy.Get(), { desktopRtv.Get() }, vp, { low->srv.Get() }, nullptr);
        } else Pass(psBirth.Get(), { desktopRtv.Get() }, vp, { cleanSrv.Get(), nullptr, nullptr, noise.Get() }, nullptr);
        ctx->OMSetRenderTargets(0, nullptr, nullptr);
        ctx->GenerateMips(desktopSrv.Get());
        ComPtr<ID3D11Resource> dst; out->GetResource(&dst);
        ctx->CopySubresourceRegion(dst.Get(), 0, 0, 0, 0, desktop.Get(), 0, nullptr);
        dirty = true;
    }

    // Draws the dying screen, and copies it to `out` as an opaque picture.
    void DrawDoom(ID3D11RenderTargetView* out, DoomConstants d)
    {
        d.hq = hq ? 1.f : 0.f;
        CD3D11_VIEWPORT vp(0.f, 0.f, float(width), float(height));
        BindCommon();
        ctx->UpdateSubresource(doomCb.Get(), 0, nullptr, &d, 0, 0);
        ctx->VSSetConstantBuffers(2, 1, doomCb.GetAddressOf());
        ctx->PSSetConstantBuffers(2, 1, doomCb.GetAddressOf());
        Pass(psVoid.Get(), { desktopRtv.Get() }, vp, { cleanSrv.Get() }, nullptr);
        if (shardCount && d.heal <= 0) {
            UINT stride = sizeof(ShardVertex), offset = 0;
            ID3D11ShaderResourceView* src = cleanSrv.Get();
            ctx->PSSetShaderResources(0, 1, &src);
            ctx->PSSetShaderResources(7, 1, idSrv.GetAddressOf());
            ctx->IASetInputLayout(shardLayout.Get());
            ctx->IASetVertexBuffers(0, 1, shardVb.GetAddressOf(), &stride, &offset);
            ctx->VSSetShader(vsShard.Get(), nullptr, 0);
            ctx->PSSetShader(psShard.Get(), nullptr, 0);
            ctx->OMSetBlendState(blendOver.Get(), nullptr, ~0u);
            ctx->Draw(shardCount, 0);
            BindCommon();
        }
        ctx->OMSetRenderTargets(0, nullptr, nullptr);
        ctx->GenerateMips(desktopSrv.Get());
        ComPtr<ID3D11Resource> dst; out->GetResource(&dst);
        ctx->CopySubresourceRegion(dst.Get(), 0, 0, 0, 0, desktop.Get(), 0, nullptr);
        dirty = true;
    }

    void DrawDust(Constants c, UINT count)
    {
        c.screen[0] = float(width); c.screen[1] = float(height);
        BindCommon();
        ID3D11ShaderResourceView* none[8] = {};
        ctx->PSSetShaderResources(0, 8, none);
        ctx->UpdateSubresource(cb.Get(), 0, nullptr, &c, 0, 0);
        ctx->VSSetConstantBuffers(0, 1, cb.GetAddressOf());
        ctx->VSSetSamplers(0, 1, samplers[0].GetAddressOf());
        ctx->VSSetShaderResources(0, 1, cleanSrv.GetAddressOf());
        ctx->VSSetShader(vsDust.Get(), nullptr, 0);
        ctx->PSSetShader(psDust.Get(), nullptr, 0);
        ctx->OMSetRenderTargets(1, desktopRtv.GetAddressOf(), nullptr);
        ctx->OMSetBlendState(blendOver.Get(), nullptr, ~0u);
        CD3D11_VIEWPORT vp(0.f, 0.f, float(width), float(height));
        ctx->RSSetViewports(1, &vp);
        ctx->Draw(count * 6, 0);
        ctx->VSSetShaderResources(0, 1, none);
    }

    void MakeSprite(const RECT& r)
    {
        UINT w = r.right - r.left, h = r.bottom - r.top;
        CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_B8G8R8A8_UNORM, w, h, 1, 0, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE,
            D3D11_USAGE_DEFAULT, 0, 1, 0, D3D11_RESOURCE_MISC_GENERATE_MIPS);
        Check(dev->CreateTexture2D(&d, nullptr, spriteTex.ReleaseAndGetAddressOf()), "window picture");
        Check(dev->CreateShaderResourceView(spriteTex.Get(), nullptr, spriteSrv.ReleaseAndGetAddressOf()), "window picture");
        D3D11_BOX box{ UINT(r.left), UINT(r.top), 0, UINT(r.right), UINT(r.bottom), 1 };
        ctx->CopySubresourceRegion(spriteTex.Get(), 0, 0, 0, 0, clean.Get(), 0, &box);
        ctx->GenerateMips(spriteSrv.Get());
    }

    void DrawSprite(ID3D11RenderTargetView* out, const Sprite& s)
    {
        if (!spriteSrv) return;
        BindCommon();
        ID3D11ShaderResourceView* none[8] = {};
        ctx->PSSetShaderResources(0, 8, none);
        ctx->UpdateSubresource(spriteCb.Get(), 0, nullptr, &s, 0, 0);
        ctx->VSSetShader(vsSprite.Get(), nullptr, 0);
        ctx->PSSetShader(psSprite.Get(), nullptr, 0);
        ctx->VSSetConstantBuffers(1, 1, spriteCb.GetAddressOf());
        ctx->PSSetConstantBuffers(1, 1, spriteCb.GetAddressOf());
        ctx->OMSetRenderTargets(1, &out, nullptr);
        ctx->OMSetBlendState(blendOver.Get(), nullptr, ~0u);
        CD3D11_VIEWPORT vp(0.f, 0.f, float(width), float(height));
        ctx->RSSetViewports(1, &vp);
        ctx->PSSetShaderResources(0, 1, spriteSrv.GetAddressOf());
        ctx->Draw(kGrid * 6, 0);
    }

    // The past lives only in graphics memory, and only while the hole is open.
    void MakePast()
    {
        MakeMemory();
        pastW = hq ? width : width * 3 / 4; pastH = hq ? height : height * 3 / 4; pastHead = -1; pastCount = 0;
        const DXGI_FORMAT f = DXGI_FORMAT_B8G8R8A8_UNORM_SRGB;
        const UINT mips = 8;
        CD3D11_TEXTURE2D_DESC d(f, pastW, pastH, kPastSlices, mips, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE,
            D3D11_USAGE_DEFAULT, 0, 1, 0, D3D11_RESOURCE_MISC_GENERATE_MIPS);
        Check(dev->CreateTexture2D(&d, nullptr, past.ReleaseAndGetAddressOf()), "history texture");
        Check(dev->CreateShaderResourceView(past.Get(), nullptr, pastSrv.ReleaseAndGetAddressOf()), "history view");
        for (UINT i = 0; i < kPastSlices; i++) {
            CD3D11_SHADER_RESOURCE_VIEW_DESC sv(D3D11_SRV_DIMENSION_TEXTURE2DARRAY, f, 0, mips, i, 1);
            CD3D11_RENDER_TARGET_VIEW_DESC rv(D3D11_RTV_DIMENSION_TEXTURE2DARRAY, f, 0, i, 1);
            Check(dev->CreateShaderResourceView(past.Get(), &sv, pastSliceSrv[i].ReleaseAndGetAddressOf()), "history slice");
            Check(dev->CreateRenderTargetView(past.Get(), &rv, pastRtv[i].ReleaseAndGetAddressOf()), "history slice");
        }
    }

    void MakeMemory()
    {
        CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_B8G8R8A8_UNORM_SRGB, memW = hq ? 1440 : 960, memH = hq ? 810 : 540, kMoments, 9, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE, D3D11_USAGE_DEFAULT, 0, 1, 0, D3D11_RESOURCE_MISC_GENERATE_MIPS);
        Check(dev->CreateTexture2D(&d, nullptr, mem.ReleaseAndGetAddressOf()), "memory texture");
        Check(dev->CreateShaderResourceView(mem.Get(), nullptr, memSrv.ReleaseAndGetAddressOf()), "memory view");
        for (UINT i = 0; i < kMoments; i++) {
            CD3D11_SHADER_RESOURCE_VIEW_DESC sv(D3D11_SRV_DIMENSION_TEXTURE2DARRAY, d.Format, 0, 9, i, 1);
            CD3D11_RENDER_TARGET_VIEW_DESC rv(D3D11_RTV_DIMENSION_TEXTURE2DARRAY, d.Format, 0, i, 1);
            Check(dev->CreateShaderResourceView(mem.Get(), &sv, memSlice[i].ReleaseAndGetAddressOf()), "memory slice");
            Check(dev->CreateRenderTargetView(mem.Get(), &rv, memRtv[i].ReleaseAndGetAddressOf()), "memory slice");
        }
        memHead = -1; memCount = 0;
    }
    // One small picture every second and a half. It stays on the graphics card and is gone when the hole closes.
    void RecordMemory(double now)
    {
        if (!mem || memFrozen || (memCount && now < memTime + kMomentStep)) return;
        memTime = now; memHead = (memHead + 1) % kMoments; memCount = std::min(memCount + 1, kMoments);
        BindCommon();
        ID3D11ShaderResourceView* none = nullptr; ctx->PSSetShaderResources(9, 1, &none);
        Pass(psCopy.Get(), { memRtv[memHead].Get() }, CD3D11_VIEWPORT(0.f, 0.f, float(memW), float(memH)), { desktopSrv.Get() }, nullptr);
        ctx->OMSetRenderTargets(0, nullptr, nullptr);
        ctx->GenerateMips(memSlice[memHead].Get());
    }
    void ReleasePast()
    {
        for (int i = 0; i < kMoments; i++) { memSlice[i].Reset(); memRtv[i].Reset(); }
        memSrv.Reset(); mem.Reset(); memHead = -1; memCount = 0; memFrozen = false;
        if (!ctx) return;
        ctx->ClearState();
        for (int i = 0; i < kPastSlices; i++) { pastSliceSrv[i].Reset(); pastRtv[i].Reset(); }
        pastSrv.Reset(); past.Reset(); pastHead = -1; pastCount = 0;
        ctx->Flush();
    }

    void BindCommon()
    {
        ctx->IASetInputLayout(nullptr);
        ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        ctx->VSSetShader(vs.Get(), nullptr, 0);
        ctx->PSSetConstantBuffers(0, 1, cb.GetAddressOf());
        ID3D11SamplerState* ss[3] = { samplers[0].Get(), samplers[1].Get(), samplers[2].Get() };
        ctx->PSSetSamplers(0, 3, ss);
        ctx->RSSetState(raster.Get());
    }

    // Stores the current desktop as the newest slice, at a steady rate.
    void RecordPast(double now)
    {
        const double step = 1.0 / kPastHz;
        pastAge = pastCount ? float(now - pastTime) : 0.f;
        if (!past || (pastCount && now < pastTime + step)) return;
        pastAge = 0;
        pastTime = pastCount && now < pastTime + 2 * step ? pastTime + step : now;
        pastHead = (pastHead + 1) % kPastSlices;
        pastCount = std::min(pastCount + 1, kPastSlices);
        BindCommon();
        Pass(psCopy.Get(), { pastRtv[pastHead].Get() }, CD3D11_VIEWPORT(0.f, 0.f, float(pastW), float(pastH)), { desktopSrv.Get() }, nullptr);
        ctx->OMSetRenderTargets(0, nullptr, nullptr);
        ctx->GenerateMips(pastSliceSrv[pastHead].Get());
    }

    void Pass(ID3D11PixelShader* ps, std::initializer_list<ID3D11RenderTargetView*> rtvs, D3D11_VIEWPORT vp,
        std::initializer_list<ID3D11ShaderResourceView*> srvs, ID3D11BlendState* blend, const float* factor = nullptr)
    {
        ID3D11ShaderResourceView* none[8] = {};
        ctx->PSSetShaderResources(0, 8, none);
        ctx->OMSetRenderTargets(UINT(rtvs.size()), rtvs.begin(), nullptr);
        ctx->OMSetBlendState(blend, factor, ~0u);
        ctx->RSSetViewports(1, &vp);
        if (srvs.size()) ctx->PSSetShaderResources(0, UINT(srvs.size()), srvs.begin());
        ctx->PSSetShader(ps, nullptr, 0);
        ctx->Draw(3, 0);
    }

    void Render(ID3D11RenderTargetView* out, Constants c, double now, float delay)
    {
        c.past[0] = delay; c.past[1] = std::max(1e-4f, float(now - pastTime));
        c.past[2] = float(std::max(pastHead, 0)); c.past[3] = float(pastCount);
        c.hq = hq ? 1.f : 0.f;
        c.spin = spin; c.isco = LastOrbit(spin);
        c.screen[0] = float(width); c.screen[1] = float(height);
        auto upload = [&] { ctx->UpdateSubresource(cb.Get(), 0, nullptr, &c, 0, 0); };
        auto full = [](const Target& t) { return CD3D11_VIEWPORT(0.f, 0.f, float(t.size), float(t.size)); };

        BindCommon();
        upload();

        const bool moving = lastElevation != 1e9f && (c.elevation != lastElevation || spin != lastSpin);
        lastElevation = c.elevation; lastSpin = spin;
        Rays& ray = moving ? draft : sharp;
        Target& disk = ray.disk;
        if (c.elevation != ray.elevation || spin != ray.spin) {
            Pass(psBend.Get(), { ray.bend.rtv.Get() }, full(ray.bend), {}, nullptr);
            Pass(psTrace.Get(), { ray.hits[0].rtv.Get(), ray.hits[1].rtv.Get(), ray.hits[2].rtv.Get(), ray.lambda.rtv.Get() }, full(disk), {}, nullptr);
            ray.elevation = c.elevation; ray.spin = spin;
        }
        Pass(psDisk.Get(), { disk.rtv.Get() }, full(disk), { ray.hits[0].srv.Get(), ray.hits[1].srv.Get(), ray.hits[2].srv.Get(), noise.Get(), ray.lambda.srv.Get() }, nullptr);
        ctx->OMSetRenderTargets(0, nullptr, nullptr);
        ctx->GenerateMips(disk.srv.Get());

        for (int i = 0; i < kBloomLevels; i++) {
            const Target& src = i ? bloom[i - 1] : disk;
            c.srcTexel[0] = c.srcTexel[1] = 1.f / src.size; upload();
            Pass(psDown.Get(), { bloom[i].rtv.Get() }, full(bloom[i]), { src.srv.Get() }, nullptr);
        }
        for (int i = kBloomLevels - 1; i > 0; i--) {
            c.srcTexel[0] = c.srcTexel[1] = 1.f / bloom[i].size; upload();
            Pass(psUp.Get(), { bloom[i - 1].rtv.Get() }, full(bloom[i - 1]), { bloom[i].srv.Get() }, blendAdd.Get());
        }

        Pass(psComposite.Get(), { out }, CD3D11_VIEWPORT(0.f, 0.f, float(width), float(height)),
            { ray.bend.srv.Get(), disk.srv.Get(), bloom[0].srv.Get(), desktopSrv.Get(), nullptr, noise.Get(), pastSrv.Get() }, blendOver.Get());
    }
};

// ---------------------------------------------------------------- app state

struct App {
    HWND overlay = nullptr, grab = nullptr;
    HMONITOR monitor = nullptr;
    RECT bounds{};
    Renderer r;
    ComPtr<IDXGIOutput1> output;
    ComPtr<IDXGIOutputDuplication> dup;
    ComPtr<IDXGISwapChain2> swap;
    ComPtr<ID3D11RenderTargetView> back;
    ComPtr<IDCompositionDevice> dcomp;
    ComPtr<IDCompositionTarget> dtarget;
    ComPtr<IDCompositionVisual> visual;
    HANDLE frameReady = nullptr;

    bool visible = false, closing = false, dragging = false, quit = false, rebuild = false;
    bool haveDesktop = false;
    float x = 0, y = 0, tx = 0, ty = 0;            // position and drag target, monitor pixels
    float size = 0, sizeSpeed = 0, targetSize = 34;               // pixels per rs
    float elevation = 0.30f, targetElevation = 0.30f;
    float spin = 0.45f, targetSpin = 0.45f;       // in rs, 0 to 0.495
    float delay = 1, targetDelay = 1;              // 1 = light arrives as late as it really would, 0 = no delay
    POINT dragOffset{};
    int grabRadius = 0;
    float feed = 0, dread = 0, shock = -1;         // jets, darkness, shock wave radius
    int palette = 1;                               // 0 Gargantua (calm), 1 blood, 2 quasar, 3 ash (raging)
    ComPtr<ID3D11Device> capDev;                   // the chip that drives the screen, when another one draws
    ComPtr<ID3D11DeviceContext> capCtx;
    ComPtr<ID3D11Texture2D> staging[3];
    unsigned stagingIn = 0, stagingOut = 0;
    bool noCard = false, playBattery = false;
    std::wstring gpuName;
    float flare = 0;                               // brief flash after a meal
    double opened = 0, last = 0, retryAt = 0, firstImage = 0;
    unsigned captured = 0;
    ComPtr<ID3D11Texture2D> testImage;
} app;

static SoundControl sound;
static SoundPlayer player;

constexpr int HK_TOGGLE = 1, HK_QUIT = 2, HK_DOOM = 3, HK_STOP = 4, HK_MUTE = 6, HK_DIVE = 77, HK_NEST = 78, HK_MIRROR = 79, HK_BIRTH = 80;
constexpr UINT WM_TOGGLE = WM_APP + 1;
constexpr DWORD kExcludeFromCapture = 0x11;        // WDA_EXCLUDEFROMCAPTURE

static void FindOutput(HMONITOR mon, ComPtr<IDXGIAdapter1>& adapter, ComPtr<IDXGIOutput1>& output)
{
    ComPtr<IDXGIFactory1> f;
    Check(CreateDXGIFactory1(IID_PPV_ARGS(&f)), "CreateDXGIFactory1");
    ComPtr<IDXGIAdapter1> a;
    for (UINT i = 0; f->EnumAdapters1(i, &a) == S_OK; i++) {
        ComPtr<IDXGIOutput> o;
        for (UINT j = 0; a->EnumOutputs(j, &o) == S_OK; j++) {
            DXGI_OUTPUT_DESC d; o->GetDesc(&d);
            if (d.Monitor == mon) { adapter = a; Check(o.As(&output), "IDXGIOutput1"); return; }
        }
    }
    throw std::runtime_error("No graphics adapter drives this monitor");
}

static bool OnBattery() { SYSTEM_POWER_STATUS ps{}; return app.playBattery || (GetSystemPowerStatus(&ps) && ps.ACLineStatus == 0); }

// The strongest dedicated graphics card, plugged in or not. Built-in chips share the PC's memory, and never count. Null = there is none.
static ComPtr<IDXGIAdapter1> StrongAdapter()
{
    ComPtr<IDXGIFactory6> f; if (app.noCard || FAILED(CreateDXGIFactory1(IID_PPV_ARGS(&f)))) return nullptr;
    for (UINT i = 0;; i++) {
        ComPtr<IDXGIAdapter1> a; if (FAILED(f->EnumAdapterByGpuPreference(i, DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE, IID_PPV_ARGS(&a)))) return nullptr;
        DXGI_ADAPTER_DESC1 d; a->GetDesc1(&d); if ((d.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) || d.DedicatedVideoMemory < (3ull << 30)) continue;
        ComPtr<ID3D11Device> dev; D3D_FEATURE_LEVEL fl = D3D_FEATURE_LEVEL_11_0; if (FAILED(D3D11CreateDevice(a.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr, 0, &fl, 1, D3D11_SDK_VERSION, &dev, nullptr, nullptr))) continue;
        D3D11_FEATURE_DATA_D3D11_OPTIONS2 o{}; if (SUCCEEDED(dev->CheckFeatureSupport(D3D11_FEATURE_D3D11_OPTIONS2, &o, sizeof o)) && o.UnifiedMemoryArchitecture) continue;
        return a;
    }
}

static void InitGraphics()
{
    app.dup.Reset(); app.back.Reset(); app.visual.Reset(); app.dtarget.Reset(); app.dcomp.Reset(); app.swap.Reset();
    if (app.frameReady) { CloseHandle(app.frameReady); app.frameReady = nullptr; }
    app.output.Reset();
    int quality = app.r.N;
    app.r = Renderer(); app.r.N = quality;
    app.haveDesktop = false;

    POINT origin{ 0, 0 };
    app.monitor = MonitorFromPoint(origin, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO mi{ sizeof mi }; GetMonitorInfoW(app.monitor, &mi);
    app.bounds = mi.rcMonitor;
    int w = mi.rcMonitor.right - mi.rcMonitor.left, h = mi.rcMonitor.bottom - mi.rcMonitor.top;

    ComPtr<IDXGIAdapter1> adapter;
    FindOutput(app.monitor, adapter, app.output);
    app.capDev.Reset(); app.capCtx.Reset(); app.stagingIn = app.stagingOut = 0;
    for (auto& s : app.staging) s.Reset();
    if (auto strong = StrongAdapter()) {
        DXGI_ADAPTER_DESC1 a, b; adapter->GetDesc1(&a); strong->GetDesc1(&b);
        app.gpuName = b.Description;
        if (memcmp(&a.AdapterLuid, &b.AdapterLuid, sizeof(LUID))) {
            // The screen can only be captured by the chip that drives it, so frames are handed over through memory.
            D3D_FEATURE_LEVEL fl = D3D_FEATURE_LEVEL_11_0;
            Check(D3D11CreateDevice(adapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT, &fl, 1, D3D11_SDK_VERSION, &app.capDev, nullptr, &app.capCtx), "capture device");
            CD3D11_TEXTURE2D_DESC sd(DXGI_FORMAT_B8G8R8A8_UNORM, w, h, 1, 1, 0, D3D11_USAGE_STAGING, D3D11_CPU_ACCESS_READ);
            for (auto& s : app.staging) Check(app.capDev->CreateTexture2D(&sd, nullptr, &s), "hand-over texture");
        }
        adapter = strong;
        app.r.Init(adapter.Get(), w, h, true);
    } else throw std::runtime_error("The dedicated graphics card is gone. Turn it back on, then start again.");

    SetWindowPos(app.overlay, HWND_TOPMOST, app.bounds.left, app.bounds.top, w, h, SWP_NOACTIVATE);

    ComPtr<IDXGIFactory2> f;
    Check(adapter->GetParent(IID_PPV_ARGS(&f)), "IDXGIFactory2");
    DXGI_SWAP_CHAIN_DESC1 sd{};
    sd.Width = w; sd.Height = h; sd.Format = DXGI_FORMAT_B8G8R8A8_UNORM; sd.SampleDesc.Count = 1;
    sd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT; sd.BufferCount = 2;
    sd.SwapEffect = DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL; sd.AlphaMode = DXGI_ALPHA_MODE_PREMULTIPLIED;
    sd.Flags = DXGI_SWAP_CHAIN_FLAG_FRAME_LATENCY_WAITABLE_OBJECT;
    ComPtr<IDXGISwapChain1> s1;
    Check(f->CreateSwapChainForComposition(app.r.dev.Get(), &sd, nullptr, &s1), "CreateSwapChainForComposition");
    Check(s1.As(&app.swap), "IDXGISwapChain2");
    app.swap->SetMaximumFrameLatency(1);
    app.frameReady = app.swap->GetFrameLatencyWaitableObject();
    ComPtr<ID3D11Texture2D> bb;
    Check(app.swap->GetBuffer(0, IID_PPV_ARGS(&bb)), "GetBuffer");
    Check(app.r.dev->CreateRenderTargetView(bb.Get(), nullptr, &app.back), "back buffer view");

    ComPtr<IDXGIDevice> dx; Check(app.r.dev.As(&dx), "IDXGIDevice");
    Check(DCompositionCreateDevice(dx.Get(), IID_PPV_ARGS(&app.dcomp)), "DCompositionCreateDevice");
    Check(app.dcomp->CreateTargetForHwnd(app.overlay, TRUE, &app.dtarget), "CreateTargetForHwnd");
    Check(app.dcomp->CreateVisual(&app.visual), "CreateVisual");
    app.visual->SetContent(app.swap.Get());
    app.dtarget->SetRoot(app.visual.Get());
    Check(app.dcomp->Commit(), "DComp commit");
}

static void GotImage()
{
    if (!app.haveDesktop) app.firstImage = Now() - app.opened;
    app.haveDesktop = true; app.captured++;
}

// Moves finished screen images from the capturing chip to the drawing one.
static void HandOver()
{
    while (app.stagingOut != app.stagingIn) {
        ID3D11Texture2D* s = app.staging[app.stagingOut % 3].Get();
        D3D11_MAPPED_SUBRESOURCE m;
        HRESULT hr = app.capCtx->Map(s, 0, D3D11_MAP_READ, D3D11_MAP_FLAG_DO_NOT_WAIT, &m);
        if (hr == DXGI_ERROR_WAS_STILL_DRAWING) return;
        if (SUCCEEDED(hr)) {
            if (app.stagingIn - app.stagingOut == 1) {      // skip images that are already outdated
                app.r.ctx->UpdateSubresource(app.r.clean.Get(), 0, nullptr, m.pData, m.RowPitch, 0);
                app.r.dirty = true; GotImage();
            }
            app.capCtx->Unmap(s, 0);
        }
        app.stagingOut++;
    }
}

// Copies the newest desktop image if there is one. Never blocks for long.
static void Capture()
{
    if (app.capDev) HandOver();
    if (!app.dup) {
        if (Now() < app.retryAt) return;
        HRESULT hr = app.output->DuplicateOutput(app.capDev ? app.capDev.Get() : app.r.dev.Get(), &app.dup);
        if (FAILED(hr)) {                          // e.g. a UAC prompt or the lock screen is showing
            app.dup.Reset(); app.retryAt = Now() + 0.25;
            if (hr == DXGI_ERROR_UNSUPPORTED) Check(hr, "Screen capture (DuplicateOutput)");
            return;
        }
    }
    if (app.capDev && app.stagingIn - app.stagingOut >= 3) return;
    DXGI_OUTDUPL_FRAME_INFO info{};
    ComPtr<IDXGIResource> res;
    HRESULT hr = app.dup->AcquireNextFrame(app.haveDesktop || app.stagingIn != app.stagingOut ? 0 : 100, &info, &res);
    if (hr == DXGI_ERROR_WAIT_TIMEOUT) return;
    if (FAILED(hr)) { app.dup.Reset(); return; }
    // LastPresentTime 0 means only the mouse moved; right after starting, that image is still blank.
    if (info.LastPresentTime.QuadPart != 0) {
        ComPtr<ID3D11Texture2D> t;
        if (SUCCEEDED(res.As(&t))) {
            if (app.capDev) {
                app.capCtx->CopyResource(app.staging[app.stagingIn++ % 3].Get(), t.Get());
                app.capCtx->Flush();
            } else { app.r.SetDesktop(t.Get()); GotImage(); }
        }
    }
    app.dup->ReleaseFrame();
}

#include "meal.h"
static int benchDive = 0; static bool benchBirth = false;
#include "doom.h"
#include "dive.h"
#include "birth.h"

static void PlaceGrabWindow()
{
    if (doom.active) {
        // Cover the screen, so nobody clicks on real windows they cannot see.
        if (app.grabRadius != -1) { app.grabRadius = -1; SetWindowRgn(app.grab, nullptr, FALSE); }
        SetWindowPos(app.grab, HWND_TOPMOST, app.bounds.left, app.bounds.top, app.r.width, app.r.height, SWP_NOACTIVATE | SWP_SHOWWINDOW);
        return;
    }
    // An almost invisible disc that follows the hole and catches the mouse.
    int rad = std::max(12, int(app.size * 4.0f)), &current = app.grabRadius;
    if (std::abs(rad - current) > 2) {
        current = rad;
        SetWindowRgn(app.grab, CreateEllipticRgn(0, 0, rad * 2, rad * 2), FALSE);
    }
    SetWindowPos(app.grab, HWND_TOPMOST, app.bounds.left + int(app.x) - current, app.bounds.top + int(app.y) - current,
        current * 2, current * 2, SWP_NOACTIVATE | SWP_SHOWWINDOW | (promptWindow ? SWP_NOZORDER : 0)); // never cover the question
}

static void Hide()
{
    DoomStop();
    MealAbort();
    app.visible = app.closing = app.dragging = false;
    if (GetCapture() == app.grab) ReleaseCapture();
    ShowWindow(app.grab, SW_HIDE);
    ShowWindow(app.overlay, SW_HIDE);
    app.dup.Reset();                               // zero cost while hidden
    app.stagingOut = app.stagingIn;
    sound.running = false; sound.presence = sound.feed = sound.ruin = sound.hush = sound.organ = sound.space = 0;
    app.haveDesktop = false;
    app.r.ReleasePast();
}

static void Open()
{
    app.r.MakePast();
    POINT p; GetCursorPos(&p);
    int w = app.r.width, h = app.r.height;
    app.x = app.tx = std::clamp(float(p.x - app.bounds.left), w * 0.15f, w * 0.85f);
    app.y = app.ty = std::clamp(float(p.y - app.bounds.top), h * 0.2f, h * 0.8f);
    app.size = 0.2f; app.sizeSpeed = 0; app.feed = app.dread = 0; app.shock = -1; app.closing = false; app.visible = true;
    app.opened = app.last = Now();
    sound.running = true; player.Wake();
    float clear[4] = {};
    app.r.ctx->ClearRenderTargetView(app.back.Get(), clear);
    app.swap->Present(0, 0);
    ShowWindow(app.overlay, SW_SHOWNOACTIVATE);
}

static void Toggle()
{
    if (doom.active) DoomStop(); else if (!app.visible) Open(); else app.closing = !app.closing;
}

static void Frame()
{
    double t = Now();
    float dt = std::min(float(t - app.last), 0.05f);
    app.last = t;

    if (!app.haveDesktop && !app.closing) app.size = 0.2f;   // wait for the first image
    if (!doom.active) {
    float goal = app.closing ? 0.f : app.targetSize;
    // Born as one dead pixel. Half a second of nothing, then space tears open and overshoots.
    bool unborn = !app.closing && t - app.opened < 0.55;
    if (unborn) app.sizeSpeed = 0;
    else if (app.closing) { app.size -= app.size * (1 - std::exp(-dt * 7.f)); app.sizeSpeed = 0; }
    else {
        if (app.size < 0.6f && goal > 1 && app.shock < 0) { app.shock = 0.5f; sound.tear++; }
        bool weighty = app.palette == 0;
        app.sizeSpeed += ((goal - app.size) * (weighty ? 24.f : 46.f) - app.sizeSpeed * (weighty ? 9.4f : 8.5f)) * dt;
        app.size = std::max(0.2f, app.size + app.sizeSpeed * dt);
    }
    }
    if (app.closing && app.size < 0.25f) { Hide(); return; }
    float follow = 1 - std::exp(-dt * 14.f);
    app.x += (app.tx - app.x) * follow;
    app.y += (app.ty - app.y) * follow;
    if (std::fabs(app.targetSpin - app.spin) > 0.0005f) app.spin += (app.targetSpin - app.spin) * (1 - std::exp(-dt * 6.f));
    app.r.spin = app.spin;
    if (std::fabs(app.targetElevation - app.elevation) > 0.0005f)
        app.elevation += (app.targetElevation - app.elevation) * (1 - std::exp(-dt * 8.f));

    // While something falls in, keep the inner region close to the present so the fall is visible.
    if (app.shock >= 0) { app.shock += dt * 13; if (app.shock > 17) app.shock = -1; }
    bool violent = doom.active || (meal.state >= MealState::Fall && meal.state <= MealState::Closing);
    app.feed += ((violent ? 1.f : 0.10f) - app.feed) * (1 - std::exp(-dt * (violent ? 1.6f : 0.55f)));
    app.dread += ((app.closing ? 0.f : birth.on ? app.size / app.targetSize : violent ? 1.35f : 1.f) - app.dread) * (1 - std::exp(-dt * (app.closing ? 5.f : 1.3f)));
    // Heartbeat: two soft thuds, faster while feeding.
    static double heart = 0; heart += dt * (0.72 + 0.75 * app.feed);
    double beat = heart - std::floor(heart);
    static double lastBeat = 0;
    if (lastBeat < 0.06 && beat >= 0.06) sound.beat++;          // the thud lands just before the visible swell
    if (lastBeat < 0.28 && beat >= 0.28) sound.softBeat++;
    lastBeat = beat;
    sound.organ = sound.space = 0;
    sound.presence = app.closing ? 0.f : std::clamp(app.size / 36.f, 0.f, 1.25f);
    sound.feed = std::max(0.f, (app.feed - 0.1f) / 0.9f);
    sound.pan = std::clamp((app.x / app.r.width - 0.5f) * 1.6f, -1.f, 1.f);
    float pulse = float(std::exp(-std::pow((beat - 0.10) / 0.055, 2)) + 0.6 * std::exp(-std::pow((beat - 0.32) / 0.065, 2)));
    float seconds = float(std::fmod(t - app.opened, 3600.0));
    bool eating = meal.state >= MealState::Hold && meal.state <= MealState::Fall || meal.state >= MealState::Spit;
    app.flare *= std::exp(-dt * 2.2f);
    app.delay += ((doom.active ? 0.f : eating ? std::min(app.targetDelay, 0.25f) : app.targetDelay) - app.delay) * (1 - std::exp(-dt * (eating ? 9.f : 3.f)));

    Capture();
    const Sprite* sprite = MealFrame(t);
    DoomMoment moment{};
    bool ending = !diving.on && !birth.on && DoomFrame(t, moment);
    BirthMoment bm; bool born = BirthFrame(t, bm);                // born = the birth is the background
    DiveMoment dm{}; bool fallen = DiveFrame(t, dm);              // fallen = nothing else is visible
    float clear[4] = {};
    app.r.ctx->ClearRenderTargetView(app.back.Get(), clear);
    if (born) app.r.DrawBirth(app.back.Get(), bm.c);
    else if (ending) app.r.DrawDoom(app.back.Get(), moment.c);
    else if (fallen) app.r.ComposeDesktop(nullptr);
    else if (app.haveDesktop) {
        Constants d{}; d.time = seconds; d.palette = float(app.palette);
        d.center[0] = app.x; d.center[1] = app.y; d.pxPerRs = app.size;
        if (app.size < 2) app.r.ComposeDesktop(sprite);
        else if (app.palette == 0) app.r.ComposeDesktop(sprite);
        else app.r.ComposeDesktop(sprite, { d });
    }
    if (app.haveDesktop) { app.r.RecordPast(t); app.r.RecordMemory(t); }
    if (app.haveDesktop && app.size > 0.15f) {
        if (sprite) app.r.DrawSprite(app.back.Get(), *sprite);   // the part outside the warped region
    }
    if (fallen) {}
    else if (app.haveDesktop && app.size > 0.15f) {
        Constants c{};
        c.center[0] = app.x; c.center[1] = app.y; c.pxPerRs = app.size * (1 + (app.palette ? 0.014f : 0.003f) * pulse);
        c.feed = app.palette ? 1.f : app.feed; c.dread = app.dread; c.pulse = pulse; c.shock = app.shock; c.palette = float(app.palette);
        c.time = seconds;
        c.elevation = app.elevation; c.roll = app.palette ? -0.30f + 0.16f * std::sin(seconds * 0.23f) + 0.03f * std::sin(seconds * 0.71f) : -0.10f + 0.035f * std::sin(seconds * 0.11f); c.exposure = 0.5f * (1 + app.flare);
        app.r.Render(app.back.Get(), c, t, app.delay);
    }
    if (dm.c.fade > 0) {
        Constants c{}; c.time = seconds; c.palette = float(app.palette); c.elevation = kDiveLean;
        app.r.DrawDive(app.back.Get(), dm.c, c);
    }
    PlaceGrabWindow();
}

static LRESULT CALLBACK GrabProc(HWND w, UINT m, WPARAM wp, LPARAM lp)
{
    if (doom.active && ((m >= WM_MOUSEFIRST && m <= WM_MOUSELAST) || m == WM_SETCURSOR)) {
        if (m == WM_SETCURSOR) SetCursor(nullptr);
        if (m == WM_LBUTTONUP || m == WM_RBUTTONUP) DoomStop();
        return TRUE;
    }
    switch (m) {
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_SETCURSOR: SetCursor(LoadCursorW(nullptr, IDC_SIZEALL)); return TRUE;
    case WM_LBUTTONDOWN: {
        POINT p; GetCursorPos(&p);
        app.dragOffset = { p.x - LONG(app.tx), p.y - LONG(app.ty) };
        app.dragging = true; SetCapture(w); return 0;
    }
    case WM_MOUSEMOVE:
        if (app.dragging) {
            POINT p; GetCursorPos(&p);
            app.tx = std::clamp(float(p.x - app.dragOffset.x), 0.f, float(app.r.width));
            app.ty = std::clamp(float(p.y - app.dragOffset.y), 0.f, float(app.r.height));
        }
        return 0;
    case WM_LBUTTONUP: app.dragging = false; ReleaseCapture(); return 0;
    case WM_CAPTURECHANGED: app.dragging = false; return 0;
    case WM_MBUTTONUP: app.targetDelay = app.targetDelay > 0 ? 0.f : 1.f; return 0;
    case WM_RBUTTONUP: app.closing = true; return 0;
    case WM_MOUSEWHEEL: {
        float n = GET_WHEEL_DELTA_WPARAM(wp) / float(WHEEL_DELTA);
        if ((GET_KEYSTATE_WPARAM(wp) & (MK_CONTROL | MK_SHIFT)) == (MK_CONTROL | MK_SHIFT)) app.targetSpin = std::clamp(app.targetSpin + n * 0.045f, 0.f, 0.495f);
        else if (GET_KEYSTATE_WPARAM(wp) & MK_CONTROL) { app.palette = (app.palette + (n > 0 ? 1 : 3)) % 4; app.targetElevation = app.palette ? 0.30f : 0.075f; }
        else if (GET_KEYSTATE_WPARAM(wp) & MK_SHIFT) app.targetElevation = std::clamp(app.targetElevation + n * 0.06f, 0.03f, 1.5f);
        else app.targetSize = std::clamp(app.targetSize * std::pow(1.12f, n), 10.f, 80.f);
        return 0;
    }
    }
    return DefWindowProcW(w, m, wp, lp);
}

static LRESULT CALLBACK OverlayProc(HWND w, UINT m, WPARAM wp, LPARAM lp)
{
    switch (m) {
    case WM_HOTKEY:
        if (wp == HK_QUIT) app.quit = true;
        else if (wp == HK_STOP) DoomStop();
        else if (wp == HK_DOOM) { if (!app.visible) Open(); DoomStart(); }
        else if (wp == HK_DIVE) { if (!app.visible) Open(); DiveStart(1); }
        else if (wp == HK_NEST) { if (!app.visible) Open(); DiveStart(0); }
        else if (wp == HK_BIRTH) { if (!app.visible) Open(); BirthStart(); }
        else if (wp == HK_MIRROR) { if (!app.visible) Open(); DiveStart(2); }
        else if (wp == HK_MUTE) sound.muted = !sound.muted;
        else Toggle();
        return 0;
    case WM_ANSWER: OnAnswer(wp != 0, int(lp)); return 0;
    case WM_TOGGLE: Toggle(); return 0;
    case WM_DISPLAYCHANGE: app.rebuild = true; return 0;
    case WM_CLOSE: app.quit = true; return 0;
    }
    return DefWindowProcW(w, m, wp, lp);
}

static void CreateWindows(HINSTANCE inst)
{
    WNDCLASSW c{};
    c.hInstance = inst;
    c.lpfnWndProc = OverlayProc; c.lpszClassName = L"DesktopBlackHole"; RegisterClassW(&c);
    c.lpfnWndProc = GrabProc; c.lpszClassName = L"DesktopBlackHoleGrab";
    c.hbrBackground = HBRUSH(GetStockObject(BLACK_BRUSH)); RegisterClassW(&c);

    const DWORD common = WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_LAYERED;
    app.overlay = CreateWindowExW(common | WS_EX_TRANSPARENT | WS_EX_NOREDIRECTIONBITMAP, L"DesktopBlackHole", L"Desktop Black Hole",
        WS_POPUP, 0, 0, 1, 1, nullptr, nullptr, inst, nullptr);
    app.grab = CreateWindowExW(common, L"DesktopBlackHoleGrab", L"", WS_POPUP, 0, 0, 1, 1, nullptr, nullptr, inst, nullptr);
    if (!app.overlay || !app.grab) throw std::runtime_error("Could not create windows");
    SetLayeredWindowAttributes(app.overlay, 0, 255, LWA_ALPHA);
    SetLayeredWindowAttributes(app.grab, 0, 1, LWA_ALPHA);
    // Without this the hole would capture itself and feed back.
    if (!SetWindowDisplayAffinity(app.overlay, kExcludeFromCapture)) throw std::runtime_error("Windows 10 version 2004 or newer is required");
    SetWindowDisplayAffinity(app.grab, kExcludeFromCapture);
}

// ---------------------------------------------------------------- testing helpers

static void SaveBmp(Renderer& r, ID3D11Texture2D* tex, const char* path)
{
    D3D11_TEXTURE2D_DESC d; tex->GetDesc(&d);
    d.Usage = D3D11_USAGE_STAGING; d.BindFlags = 0; d.MiscFlags = 0; d.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    ComPtr<ID3D11Texture2D> st; Check(r.dev->CreateTexture2D(&d, nullptr, &st), "staging");
    r.ctx->CopyResource(st.Get(), tex);
    D3D11_MAPPED_SUBRESOURCE m; Check(r.ctx->Map(st.Get(), 0, D3D11_MAP_READ, 0, &m), "Map");
    BITMAPFILEHEADER fh{}; BITMAPINFOHEADER ih{ sizeof ih };
    ih.biWidth = d.Width; ih.biHeight = -LONG(d.Height); ih.biPlanes = 1; ih.biBitCount = 32;
    fh.bfType = 0x4D42; fh.bfOffBits = sizeof fh + sizeof ih; fh.bfSize = fh.bfOffBits + d.Width * d.Height * 4;
    FILE* f = nullptr; fopen_s(&f, path, "wb");
    if (!f) throw std::runtime_error("Cannot write image");
    fwrite(&fh, sizeof fh, 1, f); fwrite(&ih, sizeof ih, 1, f);
    for (UINT y = 0; y < d.Height; y++) fwrite((BYTE*)m.pData + y * m.RowPitch, 4, d.Width, f);
    fclose(f); r.ctx->Unmap(st.Get(), 0);
}

// Renders over a made-up desktop, so test images never contain the real screen.
static void Shot(const char* path, float pxPerRs, float elevation, float time, float delay, float fall, float world, float feed, int palette,
    std::function<void(Renderer&, ID3D11RenderTargetView*)> extra = nullptr, const char* extraPath = nullptr)
{
    const int W = 1920, H = 1080;
    std::vector<DWORD> px(W * H);
    // The dark window slides right at 260 px/s and ends at x = 900.
    auto draw = [&](int left) {
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
        DWORD c = 0x20304A + ((y * 50 / H) << 16);
        bool win1 = x > 200 && x < 1050 && y > 130 && y < 800, win2 = x > left && x < left + 800 && y > 330 && y < 960;
        if (win2) c = y < 366 ? 0x3A3F4B : (((x - left + 9000) / 9 * 7 + y / 20 * 13) % 11 < 6 && y % 20 < 9 && x > left + 30 && x < left + 600 ? 0x7FC8A0 : 0x1B1D23);
        else if (win1) c = y < 166 ? 0x2F6FDE : ((x / 8 * 5 + y / 22 * 17) % 13 < 9 && y % 22 < 9 && x > 240 && x < 980 ? 0x303030 : 0xF4F4F4);
        if (y > 1032) c = (x % 60 < 34 && y > 1040 && y < 1072 && x > 600 && x < 1300) ? 0x4FA3FF : 0x15181E;
        px[y * W + x] = c | 0xFF000000;
    }
    };
    // A calmer stand-in for a real desktop: dusk wallpaper, two dark windows. Set BH_SCENE=night.
    auto night = [&](int left) {
        for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) {
            float v = y / float(H), ridge = 0.70f + 0.05f * std::sin(x * 0.0041f) + 0.03f * std::sin(x * 0.0113f + 1) + 0.012f * std::sin(x * 0.031f);
            float cr = 18 + 120 * v * v, cg = 28 + 78 * v * v, cb = 52 + 62 * v;
            if (v > ridge) { float f = std::min(1.f, (v - ridge) * 4); cr = 30 - 14 * f; cg = 34 - 14 * f; cb = 48 - 20 * f; }
            auto window = [&](int a, int b, int c, int d, int base, int seed) {
                if (x < a || x >= c || y < b || y >= d) return;
                cr = cg = float(base); cb = base + 5.f;
                if (y < b + 34) { cr += 12; cg += 12; cb += 13; return; }
                int row = (y - b - 50) / 24, col = (x - a - 40) / 9, in = ((row * 7 + seed) % 5) * 4, len = 18 + (row * 37 + seed * 11) % 44;
                if (y > b + 50 && (y - b - 50) % 24 < 9 && x > a + 40 && col >= in && col < std::min(in + len, (c - a - 80) / 9) && (col * 13 + row * 5) % 7 && row % 6 != 5) {
                    int t = (row + col / 9) % 4; cr = t == 1 ? 120.f : t == 2 ? 190.f : 165.f; cg = t == 1 ? 160.f : t == 2 ? 150.f : 170.f; cb = t == 1 ? 200.f : t == 2 ? 110.f : 178.f; }
            };
            window(200, 130, 1050, 800, 30, 1); window(left, 330, left + 800, 960, 22, 3);
            if (y > 1032) { cr = 24; cg = 26; cb = 32; if (x % 60 < 30 && x > 690 && x < 1230 && y > 1042 && y < 1072) { cr = 90; cg = 120; cb = 160; } }
            px[y * W + x] = 0xFF000000 | DWORD(cr) << 16 | DWORD(cg) << 8 | DWORD(cb);
        }
    };
    char scene[16] = {}; size_t got = 0; getenv_s(&got, scene, "BH_SCENE");
    const bool dusk = !strcmp(scene, "night");
    auto paint = [&](int left) { if (dusk) night(left); else draw(left); };
    paint(900);
    ComPtr<IDXGIAdapter1> strong = StrongAdapter();
    Renderer r; r.Init(strong.Get(), W, H, strong != nullptr);
    char sp[16] = {}; size_t gotSpin = 0; getenv_s(&gotSpin, sp, "BH_SPIN"); if (gotSpin) r.spin = float(atof(sp));
    CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_B8G8R8A8_UNORM, W, H, 1, 1, D3D11_BIND_RENDER_TARGET);
    D3D11_SUBRESOURCE_DATA init{ px.data(), W * 4, 0 };
    ComPtr<ID3D11Texture2D> out; Check(r.dev->CreateTexture2D(&d, &init, &out), "shot target");
    ComPtr<ID3D11RenderTargetView> rtv; Check(r.dev->CreateRenderTargetView(out.Get(), nullptr, &rtv), "shot view");
    r.MakePast();
    for (int k = 0; k <= kPastSlices; k++) {
        paint(900 - int(260 * (kPastSlices - k) / kPastHz));
        r.ctx->UpdateSubresource(out.Get(), 0, nullptr, px.data(), W * 4, 0);
        r.SetDesktop(out.Get());
        r.ComposeDesktop(nullptr);
        r.RecordPast(100 + k / kPastHz + 1e-6); r.RecordMemory(100 + k * kMomentStep);
    }
    Sprite s{};
    if (fall >= 0) {                                   // the dark window, dropped with its title bar on the hole
        r.MakeSprite({ 900, 330, 1700, 960 });
        paint(5000);
        r.ctx->UpdateSubresource(out.Get(), 0, nullptr, px.data(), W * 4, 0);
        r.SetDesktop(out.Get());
        float v[13] = { 900, 330, 1700, 960, 960, 540, -350, 190, W, H, fall, pxPerRs, 770 };
        memcpy(&s, v, sizeof v);
        r.ComposeDesktop(&s);
        r.DrawSprite(rtv.Get(), s);
    }
    Constants look{}; look.center[0] = 960; look.center[1] = 540; look.pxPerRs = pxPerRs; look.time = time; look.palette = float(palette);
    if (pxPerRs > 1 && fall < 0) { if (palette) r.ComposeDesktop(nullptr, { look }); else r.ComposeDesktop(nullptr); }
    if (world >= 0) {                                  // a moment from the End of the World
        WindowList list; list.rects = { { 900, 330, 1700, 960 }, { 200, 130, 1050, 800 }, { 0, 1033, W, H } }; list.taskbar = 2;
        float end = BuildShards(r, list);
        if (world >= 100) world += float(-100 + kQuake + end + kCollapse + kSilence);   // 100 + seconds after the silence
        DoomMoment m = DoomAt(world, pxPerRs, end, 960, 540, W, H);
        r.DrawDoom(rtv.Get(), m.c);
        pxPerRs = m.size; delay = 0;
    }
    Constants c{}; c.feed = feed; c.dread = 1; c.shock = -1; c.palette = float(palette); c.center[0] = 960; c.center[1] = 540; c.pxPerRs = pxPerRs; c.time = time;
    c.elevation = elevation; c.roll = palette ? -0.30f : -0.10f; c.exposure = 0.5f;
    if (pxPerRs > 0.15f) r.Render(rtv.Get(), c, 100 + kPastSlices / kPastHz + 1e-3, delay);
    if (extra) { extra(r, rtv.Get()); path = extraPath; }
    SaveBmp(r, out.Get(), path);
}

// One moment of the fall, `at` seconds after it began. In test mode: white wherever light from outside arrives, at distance r.
static void DiveShot(const char* path, double at, float testR, float spin, int palette)
{
    Shot("", 0, 0.3f, 3, 0, -1, -1, 0, palette, [&](Renderer& r, ID3D11RenderTargetView* out) {
        r.spin = spin; app.spin = spin; diving.path.clear();
        diving.mode = testR < 0 ? int(-testR) : 0;                    // -1 = tesseract, -2 = mirror
        if (diving.mode) { diving.rects = { { 900, 330, 1700, 960 }, { 200, 130, 1050, 800 }, { 0, 1033, 1920, 1080 } }; r.ComposeDesktop(nullptr); }
        if (diving.mode == 2) { r.city.Begin(); while (!r.city.ready && !r.city.mesh->done) Sleep(10); }
        auto when = [&](double s) { return diving.mode == 1 ? RideWarp(s) : s; }; DiveMoment m = DiveAt(when(at), r.width, r.height);
        if (testR > 0) { m.c = DiveConstants(); Observer(testR, m.c); m.c.tan = 1.2f; m.c.pitch = 0; m.c.px = 40; m.c.fade = 1; m.c.test = 1; }
        Constants c{}; c.time = float(at) + 5; c.palette = float(palette); c.elevation = kDiveLean;
        if (testR <= 0) for (int k = diving.mode == 2 ? 48 : 12; k > 0; k--) {     // the shutter needs a few frames
            Constants e = c; e.time = c.time - k / 144.f; r.ctx->OMSetRenderTargets(0, nullptr, nullptr); r.DrawDive(out, DiveAt(when(at - k / 144.0), r.width, r.height).c, e); }
        if (GetEnvironmentVariableW(L"BH_COST", nullptr, 0)) {            // how long one picture takes, along the whole journey
            FILE* f = nullptr; fopen_s(&f, (std::string(path) + ".txt").c_str(), "w"); ComPtr<ID3D11Query> q; D3D11_QUERY_DESC qd{ D3D11_QUERY_EVENT, 0 }; r.dev->CreateQuery(&qd, &q);
            auto wait = [&] { r.ctx->End(q.Get()); BOOL ok = 0; while (r.ctx->GetData(q.Get(), &ok, sizeof ok, 0) != S_OK) {} };
            for (double t = 2; f && t < (diving.mode == 2 ? kMirror : 76.0); t += 1.5) { DiveConstants d = DiveAt(when(t), r.width, r.height).c; double s = 0; for (int k = 0; k < 14; k++) { if (k == 4) { wait(); s = Now(); } Constants e = c; e.time = float(t + k / 144.0); r.ctx->OMSetRenderTargets(0, nullptr, nullptr); r.DrawDive(out, d, e); } wait(); fprintf(f, "%.0f:%.1f ", t, (Now() - s) * 100); }
            if (f) fclose(f);
        }
        r.DrawDive(out, m.c, c);
    }, path);
}

static void BirthShot(const char* path, double at)
{
    Shot("", 0, 0.3f, 3, 0, -1, -1, 0, 1, [&](Renderer& r, ID3D11RenderTargetView* out) {
        BirthMoment m = BirthAt(at, r.width * 0.5f, r.height * 0.5f, r.width, r.height);
        r.DrawBirth(out, m.c);
        Constants c{}; c.feed = 1; c.dread = m.grown; c.shock = -1; c.palette = 1; c.center[0] = r.width * 0.5f; c.center[1] = r.height * 0.5f;
        c.pxPerRs = 34 * m.grown; c.time = float(at); c.elevation = 0.30f; c.roll = -0.30f; c.exposure = 0.5f;
        if (c.pxPerRs > 0.15f) r.Render(out, c, 200, 0);
    }, path);
}

// Writes what the graphics card worked out for light passing the hole: sideways bend, lateness (in rs), and whether it arrives, for every line of sight.
static void WritePhysics(const char* path, float spin, float elevation)
{
    ComPtr<IDXGIAdapter1> strong = StrongAdapter();
    Renderer r; r.Init(strong.Get(), 640, 360, strong != nullptr); r.spin = spin;
    CD3D11_TEXTURE2D_DESC o(DXGI_FORMAT_B8G8R8A8_UNORM, 640, 360, 1, 1, D3D11_BIND_RENDER_TARGET);
    ComPtr<ID3D11Texture2D> out; Check(r.dev->CreateTexture2D(&o, nullptr, &out), "target");
    ComPtr<ID3D11RenderTargetView> rtv; Check(r.dev->CreateRenderTargetView(out.Get(), nullptr, &rtv), "view");
    Constants c{}; c.pxPerRs = 10; c.elevation = elevation; c.shock = -1; r.Render(rtv.Get(), c, 1, 0);
    CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_R16G16B16A16_FLOAT, r.N, r.N, 1, 1, 0, D3D11_USAGE_STAGING, D3D11_CPU_ACCESS_READ);
    ComPtr<ID3D11Texture2D> st; Check(r.dev->CreateTexture2D(&d, nullptr, &st), "staging");
    r.ctx->CopyResource(st.Get(), r.sharp.bend.tex.Get());
    D3D11_MAPPED_SUBRESOURCE m; Check(r.ctx->Map(st.Get(), 0, D3D11_MAP_READ, 0, &m), "Map");
    std::ofstream f(path, std::ios::binary);
    for (int y = 0; y < r.N; y++) f.write((char*)m.pData + size_t(y) * m.RowPitch, r.N * 8);
    r.ctx->Unmap(st.Get(), 0);
}

// Average brightness (0-255) of the captured desktop in a small square. Tells whether the hole captured itself.
static double PatchBrightness(Renderer& r, int cx, int cy)
{
    const int S = 64;
    CD3D11_TEXTURE2D_DESC d(DXGI_FORMAT_B8G8R8A8_TYPELESS, S, S, 1, 1, 0, D3D11_USAGE_STAGING, D3D11_CPU_ACCESS_READ);
    ComPtr<ID3D11Texture2D> st; Check(r.dev->CreateTexture2D(&d, nullptr, &st), "staging");
    D3D11_BOX box{ UINT(cx - S / 2), UINT(cy - S / 2), 0, UINT(cx + S / 2), UINT(cy + S / 2), 1 };
    r.ctx->CopySubresourceRegion(st.Get(), 0, 0, 0, 0, r.desktop.Get(), 0, &box);
    D3D11_MAPPED_SUBRESOURCE m; Check(r.ctx->Map(st.Get(), 0, D3D11_MAP_READ, 0, &m), "Map");
    double sum = 0;
    for (int y = 0; y < S; y++) for (int x = 0; x < S * 4; x++) if (x % 4 != 3) sum += ((BYTE*)m.pData)[y * m.RowPitch + x];
    r.ctx->Unmap(st.Get(), 0);
    return sum / (S * S * 3);
}

// Plays a whole End of the World, or a whole creation, into a file, for checking the sound without speakers.
static void WriteWav(const char* path, bool creation, int dive = -1)
{
    LoadRecordings();
    if (!foley.ready) foley.Build(); SoundControl c; Synth s; std::vector<float> all; const float fall = 6.2f; double heart = 0;
    const int block = 480; float buf[block * 2];
    bool torn = false;
    for (int n = 0; n < (dive >= 0 ? 12500 : 2400); n++) {                       // 24 seconds; the world starts ending at 4 s
        double t = n * 0.01, clock = t - 4;
        DoomMoment m = DoomAt(std::max(0.0, clock), 36, fall, 960, 540, 1920, 1080);
        c.presence = t < 0.55 ? 0.f : clock > 0 ? m.size / 36.f : 1.f;
        if (t > 0.55 && !torn && !creation && dive < 0) { torn = true; c.tear++; }
        c.feed = clock > 0 ? 1.f : 0.f;
        if (dive < 0) SetDoomSound(c, clock, fall, clock > 0 && !m.done);
        static Birth story;
        if (creation) { BirthMoment bm = BirthAt(t, 960, 540, 1920, 1080); if (bm.done) break; if (n == 0) c.tear = 0; BirthSound(c, t, story, bm); }
        if (dive >= 0) { diving.mode = dive; c.tear = n ? c.tear.load() : 0; const double v = dive == 1 ? RideWarp(t) : t; DiveMoment dm = DiveAt(v, 1920, 1080); if (dm.done) break; DiveSound(c, v, dm); }
        double h = heart; heart += 0.01 * (0.8 + 0.7 * c.feed);
        if (std::floor(h - 0.06) != std::floor(heart - 0.06)) c.beat++;
        if (std::floor(h - 0.28) != std::floor(heart - 0.28)) c.softBeat++;
        s.Render(buf, block, c); all.insert(all.end(), buf, buf + block * 2);
    }
    FILE* f = nullptr; fopen_s(&f, path, "wb"); if (!f) throw std::runtime_error("Cannot write sound");
    DWORD bytes = DWORD(all.size() * 4), riff = bytes + 36, sixteen = 16, rate = 48000, bps = 48000 * 8; WORD fmt = 3, ch = 2, al = 8, bits = 32;
    fwrite("RIFF", 4, 1, f); fwrite(&riff, 4, 1, f); fwrite("WAVEfmt ", 8, 1, f); fwrite(&sixteen, 4, 1, f); fwrite(&fmt, 2, 1, f); fwrite(&ch, 2, 1, f);
    fwrite(&rate, 4, 1, f); fwrite(&bps, 4, 1, f); fwrite(&al, 2, 1, f); fwrite(&bits, 2, 1, f); fwrite("data", 4, 1, f); fwrite(&bytes, 4, 1, f);
    fwrite(all.data(), 4, all.size(), f); fclose(f);
}

static double Pct(std::vector<double> v, double p)
{
    if (v.empty()) return 0;
    std::sort(v.begin(), v.end());
    return v[std::min(v.size() - 1, size_t(p * v.size()))];
}

// This only runs on a dedicated graphics card. False = there is none, or they want to plug in first.
static bool CardReady()
{
    ComPtr<IDXGIAdapter1> card = StrongAdapter(); if (card && !OnBattery()) return true;
    TASKDIALOGCONFIG c{ sizeof c }; c.dwFlags = TDF_ALLOW_DIALOG_CANCELLATION | TDF_SIZE_TO_CONTENT; c.pszWindowTitle = L"Desktop Black Hole"; std::wstring text; int pressed = 0;
    if (!card) {
        c.pszMainInstruction = L"This needs a dedicated graphics card"; c.pszMainIcon = TD_WARNING_ICON; c.dwCommonButtons = TDCBF_CLOSE_BUTTON;
        c.pszContent = L"The black hole traces light live, which is too much for a built-in graphics chip, so it won't start on one.\n\nMade for: NVIDIA RTX. Other dedicated cards with 4 GB of memory or more may work too.\n\nIf this PC has one, it may be switched off. Turn off Eco or iGPU mode in your laptop's control app, update the graphics driver, then try again.";
        TaskDialogIndirect(&c, nullptr, nullptr, nullptr); return false;
    }
    DXGI_ADAPTER_DESC1 d; card->GetDesc1(&d); text = std::wstring(L"It runs on your ") + d.Description + L". On battery that card is slower, and drains the battery fast.\n\nBest: plug in your charger, then start it again.";
    const TASKDIALOG_BUTTON buttons[] = { { 100, L"Start anyway" }, { 101, L"Quit" } };
    c.pszMainInstruction = L"You're on battery"; c.pszContent = text.c_str(); c.cButtons = 2; c.pButtons = buttons; c.nDefaultButton = 100;
    return FAILED(TaskDialogIndirect(&c, &pressed, nullptr, nullptr)) || pressed == 100;
}

static int Run(HINSTANCE inst, double bench, const std::string& report, bool benchDoom)
{
    if ((bench <= 0 || app.playBattery || app.noCard) && !CardReady()) return 0;
    CreateWindows(inst);
    if (bench <= 0) {
        if (!RegisterHotKey(app.overlay, HK_TOGGLE, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'B') ||
            !RegisterHotKey(app.overlay, HK_QUIT, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'Q') ||
            !RegisterHotKey(app.overlay, HK_DOOM, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'X'))
            throw std::runtime_error("Ctrl+Alt+B, Ctrl+Alt+X or Ctrl+Alt+Q is already used by another program");
    }
    if (bench <= 0) RegisterHotKey(app.overlay, HK_NEST, MOD_CONTROL | MOD_ALT | MOD_SHIFT | MOD_NOREPEAT, 'F');
    if (bench <= 0) RegisterHotKey(app.overlay, HK_BIRTH, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'C');
    if (bench <= 0) RegisterHotKey(app.overlay, HK_MIRROR, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'D');
    if (bench <= 0) RegisterHotKey(app.overlay, HK_DIVE, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'F');
    if (bench <= 0) RegisterHotKey(app.overlay, HK_MUTE, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, 'M');   // nice to have, so no error if taken
    std::thread(LoadRecordings).detach();
    player.Start(sound);
    InitGraphics();
    HWINEVENTHOOK hook = SetWinEventHook(EVENT_SYSTEM_MOVESIZESTART, EVENT_SYSTEM_MOVESIZEEND, nullptr, OnMoveSize, 0, 0,
        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
    Open();

    std::vector<double> frames;
    std::vector<double> before, during;
    const POINT probes[4] = { { 1344, 540 }, { 960, 756 }, { 576, 540 }, { 960, 324 } };   // points on the test circle at 1080p
    double start = Now(), prev = start;

    while (!app.quit) {
        MSG m;
        while (PeekMessageW(&m, nullptr, 0, 0, PM_REMOVE)) { TranslateMessage(&m); DispatchMessageW(&m); }
        if (app.quit) break;
        if (app.rebuild) {
            app.rebuild = false; bool was = app.visible;
            Hide(); InitGraphics(); if (was) Open();
        }
        if (!app.visible) { WaitMessage(); continue; }

        DWORD w = MsgWaitForMultipleObjects(1, &app.frameReady, FALSE, 200, QS_ALLINPUT);
        if (w == WAIT_OBJECT_0 + 1) continue;      // handle input first

        if (bench > 0) {                           // move in a circle, like a drag
            double s = Now() - start;
            if (benchDoom && s > 2 && !doom.built && !doom.active) DoomStart();
            if (benchBirth && s > 2 && !birth.played) BirthStart();
            if (benchDive && s > 2 && !diving.played) DiveStart(benchDive - 1);
            app.tx = app.r.width * (0.5f + 0.2f * float(std::cos(s))); app.ty = app.r.height * (0.5f + 0.2f * float(std::sin(s)));
        }
        Frame();
        if (!app.visible) continue;
        HRESULT hr = app.swap->Present(1, 0);
        if (hr == DXGI_ERROR_DEVICE_REMOVED || hr == DXGI_ERROR_DEVICE_RESET) app.rebuild = true;

        if (bench > 0) {
            double t = Now();
            if (t - start > 2) frames.push_back((t - prev) * 1000);
            prev = t;
            if (before.empty() && app.haveDesktop) for (POINT p : probes) before.push_back(PatchBrightness(app.r, p.x, p.y));
            if (t - start > 2 && during.size() < 4) {
                POINT p = probes[during.size()];
                if (std::hypot(app.x - p.x, app.y - p.y) < 25) during.push_back(PatchBrightness(app.r, p.x, p.y));
            }
            if (t - start > bench) break;
        }
    }
    if (bench > 0) {
        // Render cost without vsync: draw many frames, then wait for the GPU to finish them.
        Constants c{}; c.center[0] = app.x; c.center[1] = app.y; c.pxPerRs = app.targetSize; c.feed = 1; c.dread = 1; c.shock = -1; c.elevation = app.elevation; c.roll = -0.22f; c.exposure = 0.5f;
        CD3D11_TEXTURE2D_DESC td(DXGI_FORMAT_B8G8R8A8_UNORM, app.r.width, app.r.height, 1, 1, D3D11_BIND_SHADER_RESOURCE);
        Check(app.r.dev->CreateTexture2D(&td, nullptr, &app.testImage), "test image");
        Sprite fs{ { 200, 200, 1400, 900 }, { app.x, app.y }, {}, { float(app.r.width), float(app.r.height) }, 0, app.size, 900 };
        app.r.SetDesktop(app.testImage.Get()); app.r.MakeSprite({ 200, 200, 1400, 900 });
        auto cost = [&](bool retrace, bool falling = false) {
            PatchBrightness(app.r, 960, 540);
            double s = Now();
            for (int i = 0; i < 100; i++) { c.time = i * 0.01f; if (retrace) c.elevation += 0.001f; app.r.SetDesktop(app.testImage.Get()); fs.time = i * 0.019f; app.r.ComposeDesktop(falling ? &fs : nullptr, { c }); if (falling) app.r.DrawSprite(app.back.Get(), fs); app.r.RecordPast(s + i / 142.0); app.r.Render(app.back.Get(), c, s + i / 142.0, 2.1f); }
            PatchBrightness(app.r, 960, 540);
            return (Now() - s) * 10;
        };
        double normal = cost(false), tilting = cost(true), falling = cost(false, true);
        FILE* f = nullptr; fopen_s(&f, report.c_str(), "w");
        if (f) {
            double sum = 0; for (double v : frames) sum += v;
            if (benchDive) fprintf(f, "fall: played %s, finished %s\n", diving.played ? "yes" : "no", diving.on ? "no" : "yes");
            if (benchBirth) fprintf(f, "birth: played %s, finished %s, hole size %.1f of %.1f\n", birth.played ? "yes" : "no", birth.on ? "no" : "yes", app.size, app.targetSize);
            if (benchDoom) fprintf(f, "end of the world: played %s, finished %s, fall took %.1f s\n", doom.built ? "yes" : "no", doom.active ? "no" : "yes", doom.fallEnd);
            fprintf(f, "drawing on %ls\n", app.gpuName.c_str());
            fprintf(f, "screen %dx%d\nframes %zu\navg fps %.1f\nframe ms median %.2f p99 %.2f\nrender ms per frame %.2f, while tilting %.2f, while swallowing %.2f\ndesktop images captured %u, first after %.0f ms\n",
                app.r.width, app.r.height, frames.size(), sum > 0 ? 1000 * frames.size() / sum : 0, Pct(frames, .5), Pct(frames, .99), normal, tilting, falling, app.captured, app.firstImage * 1000);
        fprintf(f, "real recordings %.1f %.1f %.2f %.2f s\n", recordings.perseus.s.size() / recordings.perseus.rate, recordings.m87.s.size() / recordings.m87.rate, recordings.hanford.s.size() / recordings.hanford.rate, recordings.livingston.s.size() / recordings.livingston.rate);
            fprintf(f, "sound device opened %s, level reached %.3f\n", player.ok ? "yes" : "no", player.peak.load());
            for (size_t i = 0; i < during.size() && i < before.size(); i++)
                fprintf(f, "captured brightness at probe %zu: without hole %.1f, under hole %.1f\n", i, before[i], during[i]);
            fclose(f);
        }
    }
    Hide();
    if (hook) UnhookWinEvent(hook);
    return 0;
}

int WINAPI wWinMain(HINSTANCE inst, HINSTANCE, PWSTR, int)
{
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    std::string error;
    try {
        // --shot out.bmp [pxPerRs elevation time delay fall world feed palette]  |  --bench seconds report.txt [doom|dive|tess|mirror]  |  --quality N
        double bench = 0; std::string report; bool benchDoom = false;
        for (int i = 1; i < __argc; i++) {
            auto arg = [](int k) { char b[MAX_PATH] = {}; if (k < __argc) WideCharToMultiByte(CP_ACP, 0, __wargv[k], -1, b, MAX_PATH, nullptr, nullptr); return std::string(b); };
            std::string a = arg(i);
            if (a == "--shot") {
                float s = i + 2 < __argc ? float(atof(arg(i + 2).c_str())) : 28.f;
                float e = i + 3 < __argc ? float(atof(arg(i + 3).c_str())) : 0.15f;
                float t = i + 4 < __argc ? float(atof(arg(i + 4).c_str())) : 3.f;
                Shot(arg(i + 1).c_str(), s, e, t, i + 5 < __argc ? float(atof(arg(i + 5).c_str())) : 2.1f,
                    i + 6 < __argc ? float(atof(arg(i + 6).c_str())) : -1.f,
                    i + 7 < __argc ? float(atof(arg(i + 7).c_str())) : -1.f,
                    i + 8 < __argc ? float(atof(arg(i + 8).c_str())) : 0.1f, i + 9 < __argc ? atoi(arg(i + 9).c_str()) : 0);
                return 0;
            }
            if (a == "--wav") { WriteWav(arg(i + 1).c_str(), arg(i + 2) == "birth", arg(i + 2) == "tess" ? 1 : arg(i + 2) == "mirror" ? 2 : -1); return 0; }
            if (a == "--dive") { DiveShot(arg(i + 1).c_str(), atof(arg(i + 2).c_str()), float(atof(arg(i + 3).c_str())), float(atof(arg(i + 4).c_str())), 1); return 0; }
            if (a == "--birth") { BirthShot(arg(i + 1).c_str(), atof(arg(i + 2).c_str())); return 0; }
            if (a == "--physics") { WritePhysics(arg(i + 1).c_str(), float(atof(arg(i + 2).c_str())), float(atof(arg(i + 3).c_str()))); return 0; }
            if (a == "--nocard") app.noCard = true;                      // pretend, to test the message
            else if (a == "--battery") app.playBattery = true;             // pretend, to test the recommendation
            else if (a == "--bench") { bench = atof(arg(i + 1).c_str()); report = arg(i + 2); i += 2; if (arg(i + 1) == "dive") { benchDive = 1; i++; } else if (arg(i + 1) == "tess") { benchDive = 2; i++; } else if (arg(i + 1) == "mirror") { benchDive = 3; i++; } else if (arg(i + 1) == "birth") { benchBirth = true; i++; } else if (arg(i + 1) == "doom") { benchDoom = true; i++; } }
            else if (a == "--quality") { app.r.N = std::clamp(atoi(arg(i + 1).c_str()), 256, 2048); i++; }
        }
        HANDLE once = CreateMutexW(nullptr, TRUE, L"DesktopBlackHoleOnce");
        if (once && GetLastError() == ERROR_ALREADY_EXISTS) {
            if (HWND w = FindWindowW(L"DesktopBlackHole", nullptr)) PostMessageW(w, WM_TOGGLE, 0, 0);
            return 0;
        }
        return Run(inst, bench, report, benchDoom);
    } catch (const std::exception& e) { error = e.what(); }
    MealAbort();
    if (app.overlay) ShowWindow(app.overlay, SW_HIDE);
    if (app.grab) ShowWindow(app.grab, SW_HIDE);
    MessageBoxA(nullptr, error.c_str(), "Desktop Black Hole", MB_ICONERROR);
    return 1;
}
