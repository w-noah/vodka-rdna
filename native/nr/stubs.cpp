// What the backend's objects name of DLSSNR-AMD's in-game menu, which is not linked: the caller has its own. Nor is
// MinHook, which its watch of a Vulkan game's calls would use: nothing in this process is hooked.
#include "nr_pe_control.hpp"
#include "nr_pe_menu.hpp"

namespace nr::pe::control {
void report(const Status&) {}
void layer_reuse_failed(int, const char*) {}
}
namespace nr::pe::menu {
void install() {}
}

// MH_STATUS, where 0 alone is success
extern "C" {
int MH_CreateHook(void*, void*, void**) { return 1; }
int MH_EnableHook(void*) { return 1; }
int MH_DisableHook(void*) { return 1; }
int MH_RemoveHook(void*) { return 1; }
}
