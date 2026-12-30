// Swallowing windows. Included by main.cpp after the App struct.
//
// Safety rules:
//  - While inside the hole, the real window is only minimized, so it is never lost even if this program dies.
//  - Nothing closes without the user pressing "Close it". Every other outcome gives the window back.
//  - Closing is a normal WM_CLOSE, exactly like the X button, so apps can still ask to save. Nothing is ever killed.
#pragma once
#include <commctrl.h>
#include <dwmapi.h>
#include <atomic>
#include <thread>

#pragma comment(linker, "\"/manifestdependency:type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'\"")

constexpr UINT WM_ANSWER = WM_APP + 2;
constexpr double kFallTime = 1.9;     // must match T_FAR in shaders.hlsl

enum class MealState { None, Snap, Hold, Fall, Ask, Closing, Spit, Settle };

struct Meal {
    MealState state = MealState::None;
    HWND hwnd = nullptr;
    DWORD pid = 0;
    std::wstring title;
    RECT home{}, dropped{};            // window rectangle before and after the drag
    bool worm = false, second = false; // through the wormhole / entered at the second mouth
    float dirX = 1, dirY = 0;          // flight direction, kept when leaving the other mouth
    double t0 = 0, minimizedAt = 0, glide = 0;
    float shiftX = 0, shiftY = 0;      // how far a thrown window still has to fly
    std::atomic<int> id{ 0 };          // changes whenever a pending question becomes void
    Sprite sprite{};

    // the drag being watched
    HWND dragged = nullptr;
    RECT dragRect{};
    struct { double t; POINT p; } trail[32]{};
    int trailCount = 0;
} meal;

static std::atomic<HWND> promptWindow{ nullptr };
static bool animationsOff = false;

// Windows' own minimize animation would spoil the illusion, so pause it for a moment.
static void PauseMinimizeAnimation(bool pause)
{
    ANIMATIONINFO ai{ sizeof ai };
    if (pause && !animationsOff) {
        SystemParametersInfoW(SPI_GETANIMATION, sizeof ai, &ai, 0);
        if (!ai.iMinAnimate) return;
        ai.iMinAnimate = 0; animationsOff = true;
        SystemParametersInfoW(SPI_SETANIMATION, sizeof ai, &ai, 0);
    } else if (!pause && animationsOff) {
        ai.iMinAnimate = 1; animationsOff = false;
        SystemParametersInfoW(SPI_SETANIMATION, sizeof ai, &ai, 0);
    }
}

static bool DoomRunning();             // defined in doom.h

static bool MealAlive()
{
    DWORD pid = 0;
    return IsWindow(meal.hwnd) && GetWindowThreadProcessId(meal.hwnd, &pid) && pid == meal.pid;
}

static void MealDone()
{
    PauseMinimizeAnimation(false);
    meal.state = MealState::None; meal.hwnd = nullptr;
    app.r.spriteTex.Reset(); app.r.spriteSrv.Reset();
    app.r.dirty = true;
}

static void RestoreRealWindow()
{
    if (!MealAlive()) return;
    WINDOWPLACEMENT wp{ sizeof wp };
    if (GetWindowPlacement(meal.hwnd, &wp)) {
        MONITORINFO mi{ sizeof mi }; GetMonitorInfoW(app.monitor, &mi);
        wp.rcNormalPosition = meal.home;            // back to where it was before the drag
        OffsetRect(&wp.rcNormalPosition, mi.rcMonitor.left - mi.rcWork.left, mi.rcMonitor.top - mi.rcWork.top);
        wp.showCmd = SW_RESTORE; wp.flags = WPF_ASYNCWINDOWPLACEMENT;
        SetWindowPlacement(meal.hwnd, &wp);
    }
    ShowWindowAsync(meal.hwnd, SW_RESTORE);
}

// Used when the hole closes or the program quits: give the window back right away.
static void MealAbort()
{
    meal.dragged = nullptr;
    if (meal.state == MealState::None) return;
    meal.id++;                                       // ignore a late answer
    if (HWND p = promptWindow) PostMessageW(p, TDM_CLICK_BUTTON, 101, 0);
    if (meal.state != MealState::Snap && meal.state != MealState::Settle) RestoreRealWindow();
    MealDone();
}

static bool Edible(HWND w)
{
    if (!IsWindow(w) || GetAncestor(w, GA_ROOT) != w || !IsWindowVisible(w) || IsIconic(w) || IsZoomed(w) || IsHungAppWindow(w)) return false;
    DWORD pid = 0; GetWindowThreadProcessId(w, &pid);
    if (!pid || pid == GetCurrentProcessId()) return false;
    wchar_t c[64] = {}; GetClassNameW(w, c, 64);
    for (auto* shell : { L"Progman", L"WorkerW", L"Shell_TrayWnd", L"Shell_SecondaryTrayWnd" }) if (!wcscmp(c, shell)) return false;
    return true;
}

static void TrackDrag()
{
    if (!meal.dragged) return;
    auto& s = meal.trail[meal.trailCount++ % 32];
    s.t = Now(); GetCursorPos(&s.p);
}

static void EndDrag(HWND w)
{
    if (w != meal.dragged) return;
    meal.dragged = nullptr;
    if (meal.state != MealState::None || DoomRunning() || app.worm != app.wormWanted || !app.visible || app.closing || !app.haveDesktop || !Edible(w)) return;

    RECT now; GetWindowRect(w, &now);
    const RECT& was = meal.dragRect;
    if (std::abs((now.right - now.left) - (was.right - was.left)) > 2 || std::abs((now.bottom - now.top) - (was.bottom - was.top)) > 2) return; // resized or snapped
    if (now.left == was.left && now.top == was.top) return;   // not moved, or cancelled with Esc

    POINT p; GetCursorPos(&p);
    const float px = float(p.x - app.bounds.left), py = float(p.y - app.bounds.top);
    double t = Now();
    int n = std::min(meal.trailCount, 32); double oldest = t; POINT from = p;
    for (int i = 0; i < n; i++) if (meal.trail[i].t > t - 0.09 && meal.trail[i].t < oldest) { oldest = meal.trail[i].t; from = meal.trail[i].p; }
    float vx = 0, vy = 0;
    if (t - oldest >= 0.02) { vx = float((p.x - from.x) / (t - oldest)); vy = float((p.y - from.y) / (t - oldest)); }
    const float v = std::hypot(vx, vy), reach = app.size * (app.worm ? kThroat * 1.05f : 7.5f);

    // Which hole was it dropped on, or thrown at?
    double glide = 0; float dx = 0, dy = 0; int hit = -1; float nearest = 1e9f;
    for (int k = 0; k < (app.worm ? 2 : 1); k++) {
        float ex = (k ? app.x2 : app.x) - px, ey = (k ? app.y2 : app.y) - py, dist = std::hypot(ex, ey);
        double g = 0;
        if (dist > reach) {
            if (v < 900) continue;
            float along = (ex * vx + ey * vy) / v, miss = std::fabs(ex * vy - ey * vx) / v;
            if (along <= 0 || miss > reach * 1.4f || along > v * 0.7f) continue;
            g = std::clamp(double(dist / v), 0.12, 0.5);
        }
        if (dist < nearest) { nearest = dist; hit = k; glide = g; dx = ex; dy = ey; }
    }
    if (hit < 0) return;
    meal.worm = app.worm; meal.second = hit == 1;
    meal.dirX = meal.second ? app.x - app.x2 : app.x2 - app.x; meal.dirY = meal.second ? app.y - app.y2 : app.y2 - app.y;
    if (v > 300) { meal.dirX = vx; meal.dirY = vy; }
    float len = std::max(1.f, std::hypot(meal.dirX, meal.dirY)); meal.dirX /= len; meal.dirY /= len;
    meal.shiftX = glide > 0 ? dx : 0; meal.shiftY = glide > 0 ? dy : 0;
    meal.glide = glide;
    meal.hwnd = w; GetWindowThreadProcessId(w, &meal.pid);
    wchar_t title[256] = {}; GetWindowTextW(w, title, 256); meal.title = title;
    meal.home = was; meal.dropped = now;
    meal.t0 = t; meal.id++; meal.state = MealState::Snap;
}

static void CALLBACK OnMoveSize(HWINEVENTHOOK, DWORD event, HWND w, LONG object, LONG, DWORD, DWORD)
{
    if (!w || object != OBJID_WINDOW) return;
    if (event == EVENT_SYSTEM_MOVESIZESTART) {
        if (!app.visible || !Edible(w)) return;
        meal.dragged = w; meal.trailCount = 0; GetWindowRect(w, &meal.dragRect);
    } else EndDrag(w);
}

struct PromptInfo { RECT hole; int id; };

static HRESULT CALLBACK PromptProc(HWND w, UINT msg, WPARAM, LPARAM, LONG_PTR data)
{
    if (msg == TDN_CREATED) {
        promptWindow = w;
        SetWindowDisplayAffinity(w, kExcludeFromCapture);   // keep the question itself unbent
        const PromptInfo& info = *reinterpret_cast<const PromptInfo*>(data);
        if (info.id != meal.id) { PostMessageW(w, TDM_CLICK_BUTTON, 101, 0); return S_OK; }   // already void
        const RECT& hole = info.hole;
        RECT r; GetWindowRect(w, &r);
        MONITORINFO mi{ sizeof mi }; GetMonitorInfoW(MonitorFromRect(&hole, MONITOR_DEFAULTTONEAREST), &mi);
        int cx = r.right - r.left, cy = r.bottom - r.top;
        int x = std::clamp<int>((hole.left + hole.right - cx) / 2, mi.rcWork.left, std::max<int>(mi.rcWork.left, mi.rcWork.right - cx));
        int y = hole.bottom + cy <= mi.rcWork.bottom ? hole.bottom : std::max<int>(mi.rcWork.top, hole.top - cy);
        SetWindowPos(w, HWND_TOPMOST, x, y, 0, 0, SWP_NOSIZE);
        SetForegroundWindow(w);
    } else if (msg == TDN_DESTROYED) promptWindow = nullptr;
    return S_OK;
}

static void AskUser()
{
    int id = meal.id; HWND overlay = app.overlay;
    std::wstring name = meal.title.empty() ? L"this window" : L"\u201C" + meal.title + L"\u201D";
    int rad = int(app.size * 5);
    RECT hole{ app.bounds.left + int(app.x) - rad, app.bounds.top + int(app.y) - rad, app.bounds.left + int(app.x) + rad, app.bounds.top + int(app.y) + rad };
    std::thread([=] {
        SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        std::wstring head = L"Close " + name + L" for real?";
        const TASKDIALOG_BUTTON buttons[] = { { 100, L"Close it" }, { 101, L"Spit it back" } };
        TASKDIALOGCONFIG c{ sizeof c };
        c.dwFlags = TDF_ALLOW_DIALOG_CANCELLATION | TDF_SIZE_TO_CONTENT;
        c.pszWindowTitle = L"The black hole swallowed a window";
        c.pszMainInstruction = head.c_str();
        c.pszContent = L"It is still running. If it has unsaved work, it can still ask you to save.";
        c.cButtons = 2; c.pButtons = buttons; c.nDefaultButton = 101;
        const PromptInfo info{ hole, id };
        c.pfCallback = PromptProc; c.lpCallbackData = reinterpret_cast<LONG_PTR>(&info);
        int pressed = 0;
        HRESULT hr = TaskDialogIndirect(&c, &pressed, nullptr, nullptr);
        PostMessageW(overlay, WM_ANSWER, SUCCEEDED(hr) && pressed == 100, id);
    }).detach();
}

static void OnAnswer(bool close, int id)
{
    if (id != meal.id || meal.state != MealState::Ask) return;
    meal.t0 = Now();
    if (close && MealAlive()) { PostMessageW(meal.hwnd, WM_CLOSE, 0, 0); meal.state = MealState::Closing; }
    else meal.state = MealState::Spit;
}

// Copies the window's pixels out of the captured desktop.
static bool TakeSnapshot()
{
    RECT f;
    if (FAILED(DwmGetWindowAttribute(meal.hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, &f, sizeof f))) f = meal.dropped;
    MONITORINFO mi{ sizeof mi }; GetMonitorInfoW(app.monitor, &mi);
    RECT v; if (!IntersectRect(&v, &f, &mi.rcWork)) return false;
    OffsetRect(&v, -app.bounds.left, -app.bounds.top);
    if (v.right - v.left < 40 || v.bottom - v.top < 30) return false;
    app.r.MakeSprite(v);
    Sprite& s = meal.sprite; s = {};
    s.rect[0] = float(v.left); s.rect[1] = float(v.top); s.rect[2] = float(v.right); s.rect[3] = float(v.bottom);
    return true;
}

// Where a window lands after the wormhole: just past the other mouth, still heading the same way.
static RECT LandingPlace()
{
    float ex = meal.second ? app.x : app.x2, ey = meal.second ? app.y : app.y2;
    int w = meal.dropped.right - meal.dropped.left, h = meal.dropped.bottom - meal.dropped.top;
    float push = app.size * kThroat * 0.8f + 0.5f * (std::fabs(meal.dirX) * w + std::fabs(meal.dirY) * h);
    MONITORINFO mi{ sizeof mi }; GetMonitorInfoW(app.monitor, &mi);
    const RECT& a = mi.rcWork;
    int x = int(app.bounds.left + ex + meal.dirX * push - w / 2), y = int(app.bounds.top + ey + meal.dirY * push - h / 2);
    x = std::max<int>(a.left, std::min<int>(x, a.right - w)); y = std::max<int>(a.top, std::min<int>(y, a.bottom - h));
    return { x, y, x + w, y + h };
}

// Advances the story by one frame. Returns the sprite to draw, or null.
static const Sprite* MealFrame(double t)
{
    TrackDrag();
    if (meal.state == MealState::None) return nullptr;
    if (!MealAlive()) {                              // closed for good
        if (meal.state == MealState::Closing) { app.flare = 1.4f; app.shock = 2; app.targetSize = std::min(app.targetSize * 1.06f, 80.f); }
        if (HWND p = promptWindow) PostMessageW(p, TDM_CLICK_BUTTON, 101, 0);
        MealDone(); return nullptr;
    }
    Sprite& s = meal.sprite;
    double e = t - meal.t0;
    // Through a wormhole the window comes out at the other mouth.
    bool atSecond = meal.worm && (meal.second != (meal.state >= MealState::Spit));
    s.clean = meal.worm ? 1.f : 0.f;
    s.hole[0] = atSecond ? app.x2 : app.x; s.hole[1] = atSecond ? app.y2 : app.y; s.rs = app.size;
    s.screen[0] = float(app.r.width); s.screen[1] = float(app.r.height);

    switch (meal.state) {
    case MealState::Snap:                            // let the capture catch up with the final position
        if (e < 0.05) return nullptr;
        if (!TakeSnapshot()) { MealDone(); return nullptr; }
        PauseMinimizeAnimation(true);
        ShowWindowAsync(meal.hwnd, SW_SHOWMINNOACTIVE);
        meal.minimizedAt = 0; meal.t0 = t; meal.state = MealState::Hold;
        return &s;
    case MealState::Hold:                            // the picture covers the window while it minimizes
        if (!meal.minimizedAt && IsIconic(meal.hwnd)) meal.minimizedAt = t;
        if (meal.minimizedAt && t - meal.minimizedAt > 0.05) { PauseMinimizeAnimation(false); meal.t0 = t; meal.state = MealState::Fall; }
        else if (!meal.minimizedAt && e > 0.8) {     // e.g. an administrator window: leave it alone
            MealDone(); return nullptr;
        }
        return &s;
    case MealState::Fall: {
        float g = meal.glide > 0 ? float(std::min(e / meal.glide, 1.0)) : 1.f;
        s.shift[0] = meal.shiftX * g; s.shift[1] = meal.shiftY * g;
        s.time = float(std::max(0.0, e - meal.glide) * (meal.worm ? 1.8 : 1.0));
        s.maxR = 1;
        for (int i = 0; i < 4; i++)
            s.maxR = std::max(s.maxR, std::hypot(s.rect[i & 1 ? 2 : 0] + s.shift[0] - s.hole[0], s.rect[i & 2 ? 3 : 1] + s.shift[1] - s.hole[1]));
        if (meal.worm && s.time > 0) {               // the wormhole charges up, so tell it when the window will be through
            app.wormPulse = t + (kFallTime - s.time) / 1.8; app.wormFrom = meal.second ? 1.f : 0.f;
            float len = std::max(0.01f, std::hypot(meal.dirX, meal.dirY));
            app.wormDir[0] = meal.dirX / len; app.wormDir[1] = meal.dirY / len;
        }
        if (s.time >= kFallTime && meal.worm) {      // straight out of the other side
            app.flare = 1.f; sound.whoosh++; meal.home = LandingPlace(); meal.t0 = t; meal.state = MealState::Spit; return nullptr;
        }
        if (s.time >= kFallTime) { app.flare = 1.f; sound.gulp++; meal.state = MealState::Ask; AskUser(); return nullptr; }
        return &s;
    }
    case MealState::Ask: return nullptr;
    case MealState::Closing:
        if (!IsWindowVisible(meal.hwnd)) { app.flare = 1.4f; MealDone(); return nullptr; }  // went to the tray
        if (e > 2.5) { meal.t0 = t; meal.state = MealState::Spit; }                         // probably asking to save
        return nullptr;
    case MealState::Spit: {
        s.shift[0] = float(meal.home.left - meal.dropped.left); s.shift[1] = float(meal.home.top - meal.dropped.top);
        s.maxR = 1;
        for (int i = 0; i < 4; i++)
            s.maxR = std::max(s.maxR, std::hypot(s.rect[i & 1 ? 2 : 0] + s.shift[0] - s.hole[0], s.rect[i & 2 ? 3 : 1] + s.shift[1] - s.hole[1]));
        s.time = float(kFallTime * std::max(0.0, 1 - e / 1.1));
        if (e >= 1.1) { PauseMinimizeAnimation(true); RestoreRealWindow(); meal.minimizedAt = 0; meal.t0 = t; meal.state = MealState::Settle; }
        return &s;
    }
    case MealState::Settle:                          // hold the picture until the real window is back underneath
        s.time = 0;
        if (!meal.minimizedAt && !IsIconic(meal.hwnd)) meal.minimizedAt = t;
        if ((meal.minimizedAt && t - meal.minimizedAt > 0.2) || e > 1.0) { MealDone(); return nullptr; }
        return &s;
    default: return nullptr;
    }
}
