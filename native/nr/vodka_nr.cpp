// The C ABI of vodka_nr.h over DLSSNR-AMD's D3D12 backend (nr_d3d12_passthrough_backend.hpp): what its .asi does
// around an evaluate, without OptiScaler, NGX, hooks or a menu.
#include <windows.h>
#include <d3d12.h>

#include "picture_copy.h"
#include "vodka_nr.h"

#include "nr_d3d12_passthrough.hpp"
#include "nr_d3d12_passthrough_backend.hpp"
#include "nr_d3d12_passthrough_net.hpp"
#include "nr_dlssnr_model.hpp"
#include "nr_gpu_completion.hpp"
#include "nr_pe_bridge.hpp"
#include "nr_pe_config.hpp"
#include "nr_pe_log.hpp"
#include "nr_renodx.hpp"
#include "nr_vram_ledger.hpp"

#include <algorithm>
#include <cstring>
#include <exception>
#include <mutex>
#include <string>
#include <unordered_map>

namespace direct = nr::pe::d3d12_passthrough;

namespace nr::pe::d3d12_passthrough {
bool vodka_release();   // backend_release.cpp
}

namespace {

std::recursive_mutex g_lock;   // the caller records on several threads
ID3D12Device* g_device = nullptr;
nr::gpu::Ticket g_current;     // the record in progress
std::unordered_map<uint64_t, nr::gpu::Ticket> g_tickets;
uint64_t g_next_token = 1;
std::string g_why;

void copy_text(char* out, size_t size, const std::string& text) {
    const size_t n = std::min(size - 1, text.size());
    std::memcpy(out, text.data(), n);
    out[n] = 0;
}

// Every token up to this one is done with.
uint64_t done_up_to() {
    uint64_t done = g_next_token - 1;
    for (const auto& [token, ticket] : g_tickets) done = std::min(done, token - 1);
    return done;
}

struct Recording {
    Recording() { g_current = std::make_shared<nr::gpu::Recording>(); }
    ~Recording() { g_current.reset(); }
};

uint32_t record(const VnrFrame& in) {
    nr::renodx::Settings settings;
    settings.hook_point = 0;   // on the upscaler's output
    settings.resolution_scale = std::clamp(in.scale, 0.5f, 1.0f);
    settings.frame_reuse = in.reuse_frames > 0;
    settings.frame_reuse_mode = 2;   // unidirectional, unsplit: all of it in this list, and no frame shown late
    settings.frame_reuse_frames = std::clamp(in.reuse_frames, 1u, 3u);

    ID3D12Resource* picture = in.output;
    if (settings.frame_reuse && nr::vodka::needs_copy(in.output))
        picture = nr::vodka::copy_in(g_device, in.list, in.output, g_next_token, done_up_to());

    int waiting = 0;
    nr::dlssnr::D3d12BackendFrame f{};
    f.device = g_device;
    f.cmd = in.list;
    f.color = f.output = picture;
    f.color_state = f.output_state = int(D3D12_RESOURCE_STATE_COMMON);
    f.width = in.width;
    f.height = in.height;
    f.intensity = f.local_tone = f.local_structure = 1.0f;
    f.skin_structure = -1.0f;
    f.history_f16 = 1;
    f.style_grade = f.style_grade_accel = 1;
    f.motion = in.motion;
    f.motion_w = in.motion_w;
    f.motion_h = in.motion_h;
    f.motion_scale_x = in.motion_scale_x;
    f.motion_scale_y = in.motion_scale_y;
    f.depth = in.depth;
    f.depth_w = in.depth_w;
    f.depth_h = in.depth_h;
    f.depth_inverted = (in.flags & VNR_DEPTH_INVERTED) != 0;
    f.reset = (in.flags & VNR_RESET) != 0;
    f.feature = 1;
    f.history_strength = -1.0f;
    f.renodx_route = 1;
    f.renodx_settings = &settings;
    f.renodx_hdr_flag = (in.flags & VNR_HDR) != 0;
    f.renodx_after_upscale = 1;
    f.renodx_fast_motion = in.motion != nullptr;
    f.exposure = in.exposure;
    f.exposure_state = int(D3D12_RESOURCE_STATE_COMMON);
    f.pre_exposure = in.pre_exposure;
    f.exposure_scale = 1.0f;
    f.auto_exposure = (in.flags & VNR_AUTO_EXPOSURE) != 0;
    f.create_flags_known = 1;
    f.waiting = &waiting;
    // (taken, but the picture is as it was: a part could not be made, or frame reuse cannot run)
    if (direct::evaluate_backend(f)) {
        if (!direct::backend_produced()) return VNR_FAILED;
        if (picture != in.output) nr::vodka::copy_out(in.list, in.output);
        return VNR_RAN;
    }
    return waiting ? VNR_WAITING : VNR_FAILED;
}

}  // namespace

namespace nr::vodka {
nr::gpu::Ticket current_ticket() { return g_current; }
}

extern "C" {

uint32_t vnr_abi(void) { return VNR_ABI; }

uint32_t vnr_create(ID3D12Device* device) {
    std::lock_guard<std::recursive_mutex> guard(g_lock);
    if (!device) return 1;
    if (g_device) return g_device == device ? 0 : 2;
    try {
        HMODULE self = nullptr;
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                           reinterpret_cast<LPCWSTR>(&vnr_create), &self);
        nr::pe::set_module(self);   // dlssnr-amd\ is beside this DLL
        nr::pe::log("[vodka] vodka_nr.dll, ABI %u", VNR_ABI);
        nr::pe::configure_network(nr::pe::module_folder());
        direct::start();
        if (!direct::enabled()) {
            g_why = "turned off in dlssnr-amd.ini ([D3D12Passthrough] Enabled = 0)";
            return 3;
        }
        direct::set_net_planner(
            [](uint32_t w, uint32_t h, int model, bool optimized, nr::D3d12NetPlan* out, std::string* why) {
                return nr::plan_d3d12_network(nr::pe::module_folder(), w, h, optimized, out, why, model, direct::arch());
            },
            &nr::d3d12_net_controls, &nr::dlssnr::frame_network);
        device->AddRef();
        g_device = device;
        direct::on_device(device);   // its check of the card, on a thread of its own
        return 0;
    } catch (const std::exception& e) {
        g_why = e.what();
        return 4;
    }
}

uint32_t vnr_record(const VnrFrame* frame, uint64_t* token) {
    std::lock_guard<std::recursive_mutex> guard(g_lock);
    if (token) *token = 0;
    if (!g_device || !token || !frame || frame->size != sizeof(VnrFrame) || !frame->list || !frame->output ||
        !frame->depth || !frame->motion) {
        g_why = "a frame that is not whole";
        return VNR_FAILED;
    }
    uint32_t result = VNR_FAILED;
    Recording recording;
    try {
        result = record(*frame);
        g_why.clear();
        if (result == VNR_FAILED) g_why = direct::backend_net_status().reuse_note;
        if (result != VNR_RAN && g_why.empty()) g_why = direct::status().backend;
    } catch (const std::exception& e) {
        g_why = e.what();
    }
    // Whatever came of it: the backend books every frame it is given, one that waits too, and keeps what it retires
    // until all it booked are done.
    *token = g_next_token++;
    g_tickets.emplace(*token, g_current);
    return result;
}

void vnr_frame_done(uint64_t token) {
    std::lock_guard<std::recursive_mutex> guard(g_lock);
    const auto it = g_tickets.find(token);
    if (it == g_tickets.end()) return;
    it->second->submitted([] { return true; });
    it->second->seal();
    g_tickets.erase(it);
    nr::vodka::sweep_copies(done_up_to());
}

uint32_t vnr_release(void) {
    std::lock_guard<std::recursive_mutex> guard(g_lock);
    g_why.clear();
    try {
        nr::vodka::drop_copy();
        const bool copies = nr::vodka::sweep_copies(done_up_to());
        return direct::vodka_release() && copies ? 0 : 1;
    } catch (const std::exception& e) {
        g_why = e.what();
        return 1;   // what it still holds is not known: asked again
    }
}

void vnr_status(VnrStatus* out) {
    if (!out || out->size != sizeof(VnrStatus)) return;
    std::lock_guard<std::recursive_mutex> guard(g_lock);
    *out = VnrStatus{};
    out->size = sizeof(VnrStatus);
    const direct::PassthroughNetStatus net = direct::backend_net_status();
    out->building = net.building;
    out->gpu_ms = net.gpu_ms;
    uint64_t held[nr::vram::kOwners][nr::vram::kKinds] = {};
    nr::vram::totals(held);
    for (const auto& owner : held) for (const uint64_t bytes : owner) out->vram_bytes += bytes;
    out->vram_bytes += nr::vodka::copy_bytes();
    copy_text(out->network, sizeof out->network, direct::status().network);
    copy_text(out->why, sizeof out->why, g_why);
}

// The process ends with the library in it: what it holds is left as it is. AMD's driver stops a process that destroys
// the network's pipelines then (0xC0000409), which the destructors run after this would do.
BOOL WINAPI DllMain(HINSTANCE, DWORD reason, LPVOID process_ends) {
    if (reason == DLL_PROCESS_DETACH && process_ends) {
        nr::dlssnr::abandon_at_exit();
        nr::pe::bridge::Device::abandon_at_exit();
        direct::abandon_at_exit();
    }
    return TRUE;
}

}  // extern "C"
