// test_webmap_config - WebMap's settings and IPC checked against the real swhook.dll of SW_MultiSync (CORE_ROOT).
//
// Usage: test_webmap_config <swhook.dll> <port 28400-28499> <legacy|drone_zero> <swhook.ini>
//   The DLL is copied into a case folder with plugins\webmap.dll (the product build of this repository); the folder
//   of swhook.ini is the case folder, so the host reads plugins\webmap.ini from there.
//   legacy:     W1-W4. swhook.ini holds the old root and [mod.webmap] addonTank lines, which must be ignored.
//   drone_zero: W5. plugins\webmap.ini holds addonDrone = 0 before the host loads.
// Each check prints "CHECK ok|FAIL <label>"; the last line is "RESULT: ok" or "RESULT: FAIL (n failures)".
// Exit: 0 = every check passes, 1 = a check fails, 2 = usage or I/O error (including a port outside 28400-28499).
// Built and run by tests\integration\run.bat.
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>
#include <fstream>
#include <iterator>
#include <algorithm>
#include "json.h"

namespace {
struct Plugin {
    std::string raw, id, file, state, reason, error;
};
int failures = 0;

bool check(bool pass, const char* label) {
    std::printf("CHECK %s %s\n", pass ? "ok" : "FAIL", label); if (!pass) ++failures; return pass;
}
bool send_all(SOCKET s, const char* p, size_t n) {
    while (n) { int r = send(s, p, (int)n, 0); if (r <= 0) return false; p += r; n -= (size_t)r; }
    return true;
}
std::string call(SOCKET s, const std::string& req) {
    std::string line = req + "\n"; if (!send_all(s, line.data(), line.size())) return {};
    std::string out; char b[4096];
    while (out.find('\n') == std::string::npos) {
        int n = recv(s, b, sizeof b, 0); if (n <= 0) return {};
        out.append(b, (size_t)n);
    }
    out.resize(out.find('\n')); if (!out.empty() && out.back() == '\r') out.pop_back(); return out;
}
bool ok(const std::string& r) { bool v = false; json::get_bool(r.c_str(), "ok", v); return v; }
double number(const char* obj, const char* key, double fallback = -1) {
    double v = fallback; if (obj) json::get_num(obj, key, v); return v;
}
std::vector<Plugin> plugins(const char* array) {
    std::vector<Plugin> out; if (!array) return out;
    json::for_each_elem(array, [&](const char* p) {
        Plugin q; q.raw = p;
        json::get_str(p, "id", q.id); json::get_str(p, "file", q.file);
        json::get_str(p, "state", q.state); json::get_str(p, "reasonCode", q.reason);
        json::get_str(p, "error", q.error); out.push_back(std::move(q));
    });
    return out;
}
const Plugin* by_id(const std::vector<Plugin>& p, const char* id) {
    for (const Plugin& q : p) if (q.id == id) return &q;
    return nullptr;
}
bool connect_ipc(int port, SOCKET& s) {
    s = INVALID_SOCKET;
    for (int i = 0; i < 150 && s == INVALID_SOCKET; ++i) {
        s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
        sockaddr_in a{}; a.sin_family = AF_INET; a.sin_port = htons((u_short)port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        if (connect(s, (sockaddr*)&a, sizeof a) == SOCKET_ERROR) { closesocket(s); s = INVALID_SOCKET; Sleep(100); }
    }
    if (s == INVALID_SOCKET) return false;
    DWORD timeout = 5000; setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (const char*)&timeout, sizeof timeout);
    return ok(call(s, "{\"cmd\":\"ping\"}"));
}
bool start_host(const char* path, int port, HMODULE& hook, SOCKET& s) {
    hook = LoadLibraryA(path);
    if (!hook) { std::printf("LoadLibrary failed: %lu\n", GetLastError()); return false; }
    if (!connect_ipc(port, s)) { std::puts("IPC connect failed"); return false; }
    return true;
}
bool wait_unmapped(const std::vector<std::string>& moduleNames) {
    bool gone = false;
    for (int i = 0; i < 150; ++i) {
        gone = GetModuleHandleA("swhook.dll") == nullptr;
        for (const std::string& name : moduleNames) if (GetModuleHandleA(name.c_str())) gone = false;
        if (gone) return true;
        Sleep(100);
    }
    return gone;
}
bool stop_host(SOCKET& s, const std::vector<std::string>& modules) {
    bool reply = ok(call(s, "{\"cmd\":\"unload\"}")); closesocket(s); s = INVALID_SOCKET;
    return reply && wait_unmapped(modules);
}
std::string read_bytes(const std::string& path) {
    std::ifstream f(path, std::ios::binary); return std::string((std::istreambuf_iterator<char>(f)), {});
}
bool write_bytes(const std::string& path, const std::string& bytes) {
    std::ofstream f(path, std::ios::binary | std::ios::trunc); f.write(bytes.data(), (std::streamsize)bytes.size()); return (bool)f;
}
std::string parent_path(std::string path) {
    size_t p = path.find_last_of("\\/"); return p == std::string::npos ? "." : path.substr(0, p);
}
bool get_config_value(const std::string& response, const char* key, double expected) {
    const char* cfg = json::find_value(response.c_str(), "config"); return number(cfg, key) == expected;
}
bool config_has_key(const std::string& response, const char* key) {
    const char* cfg = json::find_value(response.c_str(), "config");
    return cfg && json::find_value(cfg, key) != nullptr;
}
bool has_plugin_field(const std::string& response, const char* plugin, const char* name) {
    const char* fields = json::find_value(response.c_str(), "fields"); bool found = false;
    if (fields) json::for_each_elem(fields, [&](const char* field) {
        std::string owner, fieldName;
        if (json::get_str(field, "plugin", owner) && json::get_str(field, "name", fieldName) &&
            owner == plugin && fieldName == name) found = true;
    });
    return found;
}
std::string file_state(const Plugin* p) {
    if (!p) return {};
    const char* q = json::find_value(p->raw.c_str(), "configFile"); std::string state;
    if (q) json::get_str(q, "state", state);
    return state;
}
double data_number(const Plugin* p, const char* key) {
    if (!p) return -1;
    return number(json::find_value(p->raw.c_str(), "data"), key);
}

// W1-W4: the defaults, the settings list, the addon.poses command, and the status diagnostics (no webmap.ini).
void run_webmap_legacy(SOCKET s) {
    std::string r = call(s, "{\"cmd\":\"config.get\"}");
    check(ok(r) && get_config_value(r, "webmap.addonDrone", 1) && has_plugin_field(r, "webmap", "webmap.addonDrone"),
          "W1: webmap.addonDrone is 1 without webmap.ini or a swhook.ini key, and it is listed for webmap");

    const char* fields = json::find_value(r.c_str(), "fields");
    bool japaneseOnly = true; int pluginFields = 0;
    if (fields) json::for_each_elem(fields, [&](const char* f) {
        std::string id;
        if (json::get_str(f, "plugin", id) && id == "webmap") {
            ++pluginFields;
            if (!json::find_value(f, "label") || !json::find_value(f, "help") ||
                json::find_value(f, "label_en") || json::find_value(f, "help_en") || json::find_value(f, "labelJa"))
                japaneseOnly = false;
        }
    });
    check(pluginFields == 7 && japaneseOnly, "W2: webmap has seven settings, each with label and help and no label_en, help_en or labelJa");
    check(get_config_value(r, "webmap.addonTank", 0) && !config_has_key(r, "webmap.addonPoses"),
          "W2: legacy root and [mod.webmap] addonTank are ignored (addonTank 0) and there is no addonPoses");

    r = call(s, "{\"cmd\":\"addon.poses\",\"tc\":1,\"data\":[]}");
    check(ok(r) && number(r.c_str(), "records") == 0 && number(r.c_str(), "fed") == 0,
          "W3: addon.poses with tc and empty data replies ok, records 0, fed 0");
    r = call(s, "{\"cmd\":\"addon.poses\",\"data\":[]}");
    {   // a failing plug-in command carries the plug-in's reason once, not a second generic "error"
        size_t errors = 0;
        for (size_t at = r.find("\"error\""); at != std::string::npos; at = r.find("\"error\"", at + 1)) ++errors;
        std::string reason; json::get_str(r.c_str(), "error", reason);
        check(!ok(r) && errors == 1 && reason.find("tc") != std::string::npos,
              "W3: addon.poses without tc is not ok and has one error key whose reason names tc");
    }

    r = call(s, "{\"cmd\":\"status\"}");
    auto p = plugins(json::find_value(r.c_str(), "plugins"));
    const Plugin* webmap = by_id(p, "webmap");
    const char* data = webmap ? json::find_value(webmap->raw.c_str(), "data") : nullptr;
    const bool hasAge = data_number(webmap, "receiveAgeMs") >= 0 && data_number(webmap, "sentEntries") == 0;
    const bool noUnsentAge = data && json::find_value(data, "lastSentAgeMs") == nullptr;
    check(webmap && hasAge && noUnsentAge && file_state(webmap) == "missing",
          "W4: status data has receiveAgeMs and sentEntries 0, no lastSentAgeMs, and configFile state missing");

    int rowCount = 0; bool japaneseRows = true;
    const char* rows = webmap ? json::find_value(webmap->raw.c_str(), "rows") : nullptr;
    if (rows) json::for_each_elem(rows, [&](const char* row) {
        ++rowCount;
        std::string label, value; json::get_str(row, "label", label); json::get_str(row, "value", value);
        static const char* labels[] = { "受信", "時刻合わせ", "信頼状態", "照合", "中継元", "車両の種類" };
        bool found = false;
        for (const char* expected : labels) if (label == expected) found = true;
        if (!found || value.empty()) japaneseRows = false;
    });
    check(rowCount == 6 && japaneseRows, "W4: status has six diagnostic rows with the Japanese labels and non-empty values");
}

// W5: an explicit addonDrone = 0 in plugins\webmap.ini is read as 0 and saved as 1 by config.set; the defaults put it back.
void run_webmap_drone_zero(SOCKET s, const std::string& webmapIni) {
    std::string r = call(s, "{\"cmd\":\"config.get\"}");
    check(ok(r) && get_config_value(r, "webmap.addonDrone", 0) && get_config_value(r, "webmap.addonMissile", 1),
          "W5: an explicit addonDrone = 0 in webmap.ini is read as 0, and addonMissile stays 1");
    r = call(s, "{\"cmd\":\"config.set\",\"key\":\"webmap.addonDrone\",\"value\":1}");
    check(ok(r) && read_bytes(webmapIni).find("addonDrone") != std::string::npos &&
          get_config_value(call(s, "{\"cmd\":\"config.get\"}"), "webmap.addonDrone", 1),
          "W5: config.set addonDrone = 1 is accepted, saved to webmap.ini, and reads back as 1");
    call(s, "{\"cmd\":\"config.set\",\"plugin\":\"webmap\",\"defaults\":true}");
    r = call(s, "{\"cmd\":\"config.get\"}");
    check(ok(r) && get_config_value(r, "webmap.addonDrone", 1) && get_config_value(r, "webmap.addonMissile", 1),
          "W5: the plug-in defaults put addonDrone and addonMissile back to 1");
}
}

int main(int argc, char** argv) {
    if (argc != 5) {
        std::puts("usage: test_webmap_config <swhook.dll> <port 28400-28499> <legacy|drone_zero> <swhook.ini>");
        return 2;
    }
    const std::string hookPath = argv[1], mode = argv[3], iniPath = argv[4], root = parent_path(iniPath);
    const int port = std::atoi(argv[2]);
    if (port < 28400 || port > 28499) { std::printf("port %d is outside 28400-28499\n", port); return 2; }
    if (mode != "legacy" && mode != "drone_zero") { std::printf("unknown case: %s\n", mode.c_str()); return 2; }

    WSADATA wd{};
    if (WSAStartup(MAKEWORD(2, 2), &wd) != 0) { std::puts("WSAStartup failed"); return 2; }
    const std::string webmapIni = root + "\\plugins\\webmap.ini";
    if (mode == "drone_zero" && !write_bytes(webmapIni, "addonDrone = 0\r\n")) {
        std::puts("cannot write plugins\\webmap.ini"); WSACleanup(); return 2;
    }

    HMODULE hook = nullptr; SOCKET s = INVALID_SOCKET;
    if (!start_host(hookPath.c_str(), port, hook, s)) { WSACleanup(); return 2; }
    check(ok(call(s, "{\"cmd\":\"ping\"}")), "IPC ping responds");

    const std::string status = call(s, "{\"cmd\":\"status\"}");
    const std::vector<Plugin> p = plugins(json::find_value(status.c_str(), "plugins"));
    const Plugin* webmap = by_id(p, "webmap");
    check(webmap && webmap->state == "active", "webmap plug-in is active (plugins\\webmap.dll loaded by the core host)");
    std::vector<std::string> mapped;
    for (const Plugin& q : p) if (!q.file.empty()) mapped.push_back(q.file);

    if (mode == "legacy") run_webmap_legacy(s);
    else run_webmap_drone_zero(s, webmapIni);

    check(stop_host(s, mapped), "host and webmap.dll are unmapped after unload");
    WSACleanup();
    std::printf("RESULT: %s (%d failures)\n", failures ? "FAIL" : "ok", failures);
    return failures ? 1 : 0;
}
