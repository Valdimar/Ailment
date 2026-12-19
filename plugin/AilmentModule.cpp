// AilmentModule.cpp - the native side of Ailment: nui (plugin/nui/, an unchanged copy of
// nui 1.3.1) compiled into one 32-bit DLL, libs/_ailment.dll. Build with build.sh / build.bat.
#include <windows.h>

#include "host.hpp"

namespace {
nui::HostConfig const kConfig {"ailment", "0.3"};
}  // namespace

BOOL WINAPI DllMain(HINSTANCE, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_DETACH) nui::host_detach();
    return TRUE;
}

extern "C" __declspec(dllexport) int __cdecl luaopen__ailment(lua_State* L) {
    return nui::host_open(L, kConfig);
}
