// Your folders and files, for the tesseract and the Mirror Dimension. Strictly read-only: names, icons and thumbnails,
// drawn into small pictures that live in graphics memory while the hole is open. Nothing is opened, changed, saved or sent.
#pragma once
#include <shlobj.h>
#include <shobjidl.h>
#include <filesystem>
#include <memory>

constexpr int kThings = 160, kTile = 384;

struct ThingList {                                    // shared with the loader thread, which may outlive a closed hole
    std::mutex lock; std::vector<std::vector<DWORD>> tiles; std::atomic<bool> stop{ false }, done{ false };
};

static std::vector<std::wstring> FindThings(const std::shared_ptr<ThingList>& to)
{
    namespace fs = std::filesystem;
    std::vector<fs::path> roots;
    wchar_t test[MAX_PATH] = {};
    if (GetEnvironmentVariableW(L"BH_THINGS", test, MAX_PATH)) roots.push_back(test);      // a made-up folder, for test pictures
    else {
        for (const KNOWNFOLDERID* id : { &FOLDERID_Desktop, &FOLDERID_Downloads, &FOLDERID_Documents, &FOLDERID_Pictures, &FOLDERID_Videos, &FOLDERID_Music, &FOLDERID_PublicDesktop, &FOLDERID_Profile }) {
            PWSTR p = nullptr; if (SUCCEEDED(SHGetKnownFolderPath(*id, KF_FLAG_DONT_VERIFY, nullptr, &p))) roots.push_back(p); CoTaskMemFree(p);
        }
        wchar_t drives[256] = {}; GetLogicalDriveStringsW(255, drives);
        for (wchar_t* d = drives; *d; d += wcslen(d) + 1) if (GetDriveTypeW(d) == DRIVE_FIXED) roots.push_back(d);
    }
    auto list = [&](const fs::path& where, size_t most) {
        std::vector<std::wstring> folders, files; WIN32_FIND_DATAW f; HANDLE h = FindFirstFileW((where / L"*").c_str(), &f);
        if (h == INVALID_HANDLE_VALUE) return folders;
        do {
            if ((f.dwFileAttributes & (FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM)) || f.cFileName[0] == L'.' || f.cFileName[0] == L'$') continue;
            (f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY ? folders : files).push_back((where / f.cFileName).wstring());
        } while (!to->stop && FindNextFileW(h, &f) && folders.size() + files.size() < 2000);
        FindClose(h);
        std::vector<std::wstring> mix;                                       // folders and files in turn
        for (size_t i = 0; mix.size() < most && (i < folders.size() || i < files.size()); i++) { if (i < folders.size()) mix.push_back(folders[i]); if (i < files.size()) mix.push_back(files[i]); }
        return mix;
    };
    std::vector<std::vector<std::wstring>> from;
    for (auto& r : roots) { from.push_back(list(r, 60)); from.back().insert(from.back().begin(), r.wstring()); }
    for (size_t r = 0, n = from.size(); r < n; r++) for (size_t i = 1; i < from[r].size() && i < 9 && from.size() < 48; i++)       // one level deeper
        if (GetFileAttributesW(from[r][i].c_str()) & FILE_ATTRIBUTE_DIRECTORY) from.push_back(list(from[r][i], 8));
    std::vector<std::wstring> all; std::set<std::wstring> seen;
    for (size_t i = 0; i < 61 && all.size() < kThings; i++) for (auto& s : from) if (i < s.size() && all.size() < kThings && seen.insert(s[i]).second) all.push_back(s[i]);
    return all;
}

static std::vector<DWORD> DrawThing(const std::wstring& path)
{
    std::vector<DWORD> px(kTile * kTile);
    for (int y = 0; y < kTile; y++) for (int x = 0; x < kTile; x++) { int k = 30 - y * 14 / kTile; px[y * kTile + x] = 0xFF000000 | (k << 16) | ((k + 3) << 8) | (k + 9); }
    const int top = 16, room = 298, wide = kTile - 32;
    ComPtr<IShellItemImageFactory> item; HBITMAP bmp = nullptr;
    if (SUCCEEDED(SHCreateItemFromParsingName(path.c_str(), nullptr, IID_PPV_ARGS(&item)))) {
        DWORD a = GetFileAttributesW(path.c_str());                         // files that only exist in the cloud stay there
        bool away = a != INVALID_FILE_ATTRIBUTES && (a & (FILE_ATTRIBUTE_OFFLINE | FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS | FILE_ATTRIBUTE_RECALL_ON_OPEN));
        item->GetImage({ wide, room }, away ? SIIGBF_ICONONLY : SIIGBF_RESIZETOFIT, &bmp);
    }
    HDC dc = CreateCompatibleDC(nullptr);
    if (bmp) {
        BITMAP b{}; GetObjectW(bmp, sizeof b, &b); std::vector<DWORD> in(size_t(b.bmWidth) * b.bmHeight);
        BITMAPINFO bi{}; bi.bmiHeader = { sizeof(BITMAPINFOHEADER), b.bmWidth, -b.bmHeight, 1, 32, BI_RGB };
        GetDIBits(dc, bmp, 0, b.bmHeight, in.data(), &bi, DIB_RGB_COLORS); DeleteObject(bmp);
        bool clear = false; for (DWORD c : in) if (c >> 24) { clear = true; break; }
        int ox = (kTile - b.bmWidth) / 2, oy = top + (room - b.bmHeight) / 2;
        for (int y = 0; y < b.bmHeight; y++) for (int x = 0; x < b.bmWidth; x++) {
            int tx = x + ox, ty = y + oy; if (tx < 0 || ty < 0 || tx >= kTile || ty >= kTile) continue;
            DWORD c = in[size_t(y) * b.bmWidth + x], &o = px[size_t(ty) * kTile + tx]; int al = clear ? c >> 24 : 255;
            auto mix = [&](int s) { return DWORD(std::min(255, int((c >> s) & 255) + int((o >> s) & 255) * (255 - al) / 255)) << s; };
            o = 0xFF000000 | mix(16) | mix(8) | mix(0);
        }
    }
    // the name underneath
    std::wstring name = std::filesystem::path(path).filename().wstring(); if (name.empty()) name = path;
    if (name.size() > 4 && (!_wcsicmp(name.c_str() + name.size() - 4, L".lnk") || !_wcsicmp(name.c_str() + name.size() - 4, L".url"))) name.resize(name.size() - 4);
    BITMAPINFO bi{}; bi.bmiHeader = { sizeof(BITMAPINFOHEADER), kTile, -kTile, 1, 32, BI_RGB }; void* bits = nullptr;
    HBITMAP page = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (page) {
        HGDIOBJ was = SelectObject(dc, page); memcpy(bits, px.data(), px.size() * 4);
        HFONT font = CreateFontW(-34, 0, 0, 0, FW_SEMIBOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, ANTIALIASED_QUALITY, 0, L"Segoe UI"); HGDIOBJ old = SelectObject(dc, font);
        SetBkMode(dc, TRANSPARENT); SetTextColor(dc, RGB(236, 232, 222)); RECT r{ 16, 320, kTile - 16, kTile - 12 };
        DrawTextW(dc, name.c_str(), -1, &r, DT_CENTER | DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS | DT_NOPREFIX); GdiFlush();
        memcpy(px.data(), bits, px.size() * 4); for (DWORD& c : px) c |= 0xFF000000;
        SelectObject(dc, old); DeleteObject(font); SelectObject(dc, was); DeleteObject(page);
    }
    DeleteDC(dc);
    return px;
}

static void LoadThings(std::shared_ptr<ThingList> to)
{
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_LOWEST);
    HRESULT com = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    try {
        for (const std::wstring& p : FindThings(to)) { if (to->stop) break; auto t = DrawThing(p); std::lock_guard<std::mutex> g(to->lock); to->tiles.push_back(std::move(t)); }
    } catch (const std::exception&) {}                                       // whatever was found so far is enough
    if (SUCCEEDED(com)) CoUninitialize();
    to->done = true;
}
