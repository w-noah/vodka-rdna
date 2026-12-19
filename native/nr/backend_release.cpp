// DLSSNR-AMD's D3D12 backend with one more call: letting go of everything it holds, which upstream does only for
// another device or after a while on its Vulkan bridge. Its own function for that is local to the file, so this
// compiles the file itself, in place of upstream's object.
#include "nr_d3d12_passthrough_backend.cpp"

namespace nr::pe::d3d12_passthrough {

// True when nothing is held any more. What lists still running use is kept until they are done (sweep).
bool vodka_release() {
    std::lock_guard<std::recursive_mutex> owner(g_owner_lock);
    g_feature_fallback.clear();   // a feature refused for good starts again
    if (g.device) drop_device();
    sweep();
    return g_old_generations.empty();
}

}  // namespace nr::pe::d3d12_passthrough
