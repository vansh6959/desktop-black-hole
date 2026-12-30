// End of the World: the hole eats a live picture of the whole screen. After the dark it quietly comes back.
// Purely visual. No real window is moved, minimized or closed. Included by main.cpp after meal.h.
#pragma once

constexpr double kQuake = 1.0, kCollapse = 1.2, kSilence = 1.4, kReturn = 2.8;   // seconds

struct Doom {
    bool active = false, built = false;
    double t0 = 0;
    float base = 28, fallEnd = 0;
} doom;

static bool DoomRunning() { return doom.active; }

struct DoomMoment { DoomConstants c; float size; bool opaque, done; };

static float Smooth(double x) { float v = float(std::clamp(x, 0.0, 1.0)); return v * v * (3 - 2 * v); }

// Everything that happens at a given time since the start.
static DoomMoment DoomAt(double clock, float base, float fallEnd, float hx, float hy, int w, int h)
{
    DoomMoment m{};
    double fallStop = kQuake + fallEnd, dark = fallStop + kCollapse, back = dark + kSilence;
    DoomConstants& c = m.c;
    c.screen[0] = float(w); c.screen[1] = float(h); c.hole[0] = hx; c.hole[1] = hy;
    c.maxR = 0.5f * std::hypot(float(w), float(h));
    c.clock = float(clock); c.fall = float(clock - kQuake);

    float grown = base * (1 + 0.2f * Smooth(clock / kQuake) + 0.35f * Smooth((clock - kQuake) / fallEnd));
    float left = 1 - Smooth((clock - fallStop) / kCollapse);
    m.size = std::min(grown, 60.f) * left * left;
    c.stars = left;
    c.dot = clock > fallStop ? 1 - left : 0;
    if (clock > dark) c.dot *= 0.75f + 0.25f * float(std::sin((clock - dark) * 9));
    if (clock >= back) {
        double u = (clock - back) / kReturn;
        c.dot *= 1 - Smooth(u * 4); c.stars = 0.8f * Smooth(u * 2.5); m.size = 0;
        c.heal = float(std::clamp((u - 0.25) / 0.75, 0.0, 1.0));
    }
    c.rs = std::max(m.size, 0.01f);
    m.opaque = clock >= kQuake;
    m.done = clock >= back + kReturn;
    return m;
}

// Roar while the screen dies, nothing at all in the dark, then a slow swell as it returns.
static void SetDoomSound(SoundControl& s, double clock, float fallEnd, bool active)
{
    if (!active) { s.ruin = 0; s.hush = 0; return; }
    double fallStop = kQuake + fallEnd, back = fallStop + kCollapse + kSilence;
    s.ruin = clock < fallStop ? Smooth(clock / fallStop) : clock < back ? 1.f : 0.f;
    s.hush = clock < fallStop ? 0.f : clock < back ? Smooth((clock - fallStop) / (kCollapse * 0.9)) : 1 - Smooth((clock - back) / kReturn);
}

struct WindowList { std::vector<RECT> rects; int taskbar = -1; };

static BOOL CALLBACK CollectWindow(HWND w, LPARAM lp)
{
    auto& list = *reinterpret_cast<WindowList*>(lp);
    if (list.rects.size() >= 24) return FALSE;
    if (!IsWindowVisible(w) || IsIconic(w)) return TRUE;
    DWORD pid = 0; GetWindowThreadProcessId(w, &pid);
    if (pid == GetCurrentProcessId() || (GetWindowLongW(w, GWL_EXSTYLE) & WS_EX_TRANSPARENT)) return TRUE;
    DWORD cloaked = 0; DwmGetWindowAttribute(w, DWMWA_CLOAKED, &cloaked, sizeof cloaked);
    if (cloaked) return TRUE;
    wchar_t c[64] = {}; GetClassNameW(w, c, 64);
    if (!wcscmp(c, L"Progman") || !wcscmp(c, L"WorkerW")) return TRUE;      // the wallpaper is handled separately
    RECT f, v;
    if (FAILED(DwmGetWindowAttribute(w, DWMWA_EXTENDED_FRAME_BOUNDS, &f, sizeof f)) || !IntersectRect(&v, &f, &app.bounds)) return TRUE;
    if (v.right - v.left < 30 || v.bottom - v.top < 30) return TRUE;
    OffsetRect(&v, -app.bounds.left, -app.bounds.top);
    if (!wcscmp(c, L"Shell_TrayWnd")) list.taskbar = int(list.rects.size());
    list.rects.push_back(v);
    return TRUE;
}

// Cuts the screen along window borders, then into irregular chunks. Rects are topmost first.
// Returns the time at which the last chunk is gone.
static float BuildShards(Renderer& r, const WindowList& list)
{
    const int W = r.width, H = r.height, CELL = 24, SITE = 150;
    const int n = int(list.rects.size());
    std::vector<BYTE> id(size_t(W) * H, BYTE(n));                       // n = wallpaper and icons
    for (int g = n - 1; g >= 0; g--)
        for (int y = std::max<int>(0, list.rects[g].top); y < std::min<int>(H, list.rects[g].bottom); y++)
            std::fill(id.begin() + size_t(y) * W + std::max<int>(0, list.rects[g].left), id.begin() + size_t(y) * W + std::min<int>(W, list.rects[g].right), BYTE(g));

    auto hash = [](int a, int b, int c) {
        unsigned h = unsigned(a) * 374761393u + unsigned(b) * 668265263u + unsigned(c) * 2147483647u + 0x9E3779B9u;
        h = (h ^ (h >> 13)) * 1274126177u; h ^= h >> 16;
        return float(h & 0xFFFFFF) / 16777216.f;
    };
    const int nx = (W + CELL - 1) / CELL, ny = (H + CELL - 1) / CELL;
    auto corner = [&](int x, int y, float* o) {
        o[0] = x <= 0 ? 0 : x >= nx ? float(W) : (x + 0.7f * (hash(x, y, 901) - 0.5f)) * CELL;
        o[1] = y <= 0 ? 0 : y >= ny ? float(H) : (y + 0.7f * (hash(x, y, 902) - 0.5f)) * CELL;
    };
    const float hx = W * 0.5f, hy = H * 0.5f, maxR = std::hypot(hx, hy);

    std::vector<ShardVertex> v;
    float end = 0; int order = 0;
    // Windows from the top down, then the taskbar, then the wallpaper.
    std::vector<int> sequence;
    for (int g = 0; g < n; g++) if (g != list.taskbar) sequence.push_back(g);
    if (list.taskbar >= 0) sequence.push_back(list.taskbar);
    sequence.push_back(n);
    const float gap = std::min(0.8f, 3.2f / std::max(1, n));

    for (int g : sequence) {
        size_t first = v.size();
        float start = 0.7f + order * gap + (g == n ? 0.3f : 0.f), spread = 1.1f + 2.2f * std::min(1.f, 1.5f * std::count(id.begin(), id.end(), BYTE(g)) / float(id.size()));   // bigger things last longer
        for (int cy = 0; cy < ny; cy++) for (int cx = 0; cx < nx; cx++) {
            bool any = false;
            for (int y = std::max(0, cy * CELL - 8); y < std::min(H, (cy + 1) * CELL + 9) && !any; y += 4)
                for (int x = std::max(0, cx * CELL - 8); x < std::min(W, (cx + 1) * CELL + 9); x += 4)
                    if (id[size_t(y) * W + x] == g) { any = true; break; }
            if (!any) continue;
            float mx = (cx + 0.5f) * CELL, my = (cy + 0.5f) * CELL, best = 1e9f, sx = mx, sy = my, rnd = 0;
            int gx = int(mx) / SITE, gy = int(my) / SITE;
            for (int j = gy - 1; j <= gy + 1; j++) for (int i = gx - 1; i <= gx + 1; i++) {
                float px = (i + hash(i, j, g * 3 + 1)) * SITE, py = (j + hash(i, j, g * 3 + 2)) * SITE, d = std::hypot(px - mx, py - my);
                if (d < best) { best = d; sx = px; sy = py; rnd = hash(i, j, g * 3 + 3); }
            }
            float dist = std::min(1.f, std::hypot(sx - hx, sy - hy) / maxR);
            float onset = start + spread * dist + 0.6f * rnd;
            end = std::max(end, onset + 1.65f);
            float p[4][2];
            corner(cx, cy, p[0]); corner(cx + 1, cy, p[1]); corner(cx, cy + 1, p[2]); corner(cx + 1, cy + 1, p[3]);
            for (int k : { 0, 1, 2, 2, 1, 3 }) {
                ShardVertex s{ { p[k][0], p[k][1] }, { sx, sy }, onset, rnd, UINT(g) };
                v.push_back(s);
            }
        }
        if (v.size() > first) order++;                                   // fully covered windows take no time
    }
    r.SetShards(v, id);
    return end;
}

static void DiveEnded(); static void BirthEnded();
static void DoomStop()
{
    if (!doom.active) return;
    DiveEnded(); BirthEnded();
    doom.active = false;
    sound.ruin = 0; sound.hush = 0;
    UnregisterHotKey(app.overlay, 4);
    app.r.ReleaseShards();
    app.r.dirty = true;
}

static void DoomStart()
{
    if (doom.active || app.closing) return;
    MealAbort();                                                         // gives back a window that is inside
    app.dragging = false; if (GetCapture() == app.grab) ReleaseCapture();
    doom = Doom(); doom.active = true; doom.t0 = Now();
    doom.base = std::clamp(app.size, 24.f, 44.f);
    RegisterHotKey(app.overlay, 4, MOD_NOREPEAT, VK_ESCAPE);             // only taken while this runs
}

// Returns true while the whole screen is being drawn by us.
static bool DoomFrame(double t, DoomMoment& m)
{
    if (!doom.active || !app.haveDesktop) return false;
    double clock = t - doom.t0;
    if (clock >= kQuake && !doom.built) {
        WindowList list; EnumWindows(CollectWindow, reinterpret_cast<LPARAM>(&list));
        doom.fallEnd = BuildShards(app.r, list); doom.built = true;
    }
    float cx = app.r.width * 0.5f, cy = app.r.height * 0.5f;
    app.tx = cx; app.ty = cy;
    if (clock >= kQuake) { app.x = cx; app.y = cy; }
    m = DoomAt(clock, doom.base, doom.built ? doom.fallEnd : 8.f, app.x, app.y, app.r.width, app.r.height);
    SetDoomSound(sound, clock, doom.built ? doom.fallEnd : 8.f, !m.done);
    if (m.done) { DoomStop(); app.size = 0.2f; return false; }
    app.size += (m.size - app.size) * (clock < kQuake ? 0.15f : 1.f); app.sizeSpeed = 0;
    app.flare = std::max(app.flare, 0.5f * Smooth(clock / (kQuake + 3)));
    return m.opaque;
}
