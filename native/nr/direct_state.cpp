// In place of DLSSNR-AMD's nr_d3d12_direct_state.cpp, which hooks D3D12Core to learn a game's command list state and
// when its lists have run. Here the caller says both: it sets its own state again after a record, and calls
// vnr_frame_done. So nothing is hooked.
#include "nr_d3d12_direct_state.hpp"

namespace nr::vodka {
nr::gpu::Ticket current_ticket();   // vodka_nr.cpp: the record in progress, else empty
}

namespace nr::pe::d3d12_direct {

bool install_hooks(ID3D12Device*, ID3D12GraphicsCommandList*, std::string*) { return true; }
bool in_record() { return false; }
void refresh_peer() {}
void note_command_signature(ID3D12CommandSignature*, const D3D12_COMMAND_SIGNATURE_DESC*) {}
bool ready(ID3D12Device*, ID3D12GraphicsCommandList*, std::string*, bool* waiting_reset) {
    if (waiting_reset) *waiting_reset = false;
    return true;
}

Scope::Scope(ID3D12GraphicsCommandList* cl, bool) : cl_(cl) {}
Scope::~Scope() = default;
void Scope::release() { cl_ = nullptr; }

nr::gpu::Ticket book(ID3D12CommandList*) { return nr::vodka::current_ticket(); }
void own_list_opened(ID3D12GraphicsCommandList*, ID3D12CommandAllocator*) {}
bool completed(const nr::gpu::Ticket& ticket) { return ticket && ticket->strict_ready(); }
void note_execution(ID3D12CommandQueue*, UINT, ID3D12CommandList* const*) {}
void begin_split_execution() {}
void end_split_execution(ID3D12CommandQueue*, UINT, ID3D12CommandList* const*) {}
void seal(const nr::gpu::Ticket& ticket) { if (ticket) ticket->seal(); }
void invalidate(const nr::gpu::Ticket&) {}

// None: the backend then checks the card on a queue of its own.
ID3D12CommandQueue* last_direct_queue() { return nullptr; }

bool hooks_installed() { return false; }
uint64_t host_table_replays() { return 0; }
uint64_t nr_set_heap_count() { return 0; }
uint64_t nr_set_table_count() { return 0; }
void reset_counters() {}
size_t tracked_list_count() { return 0; }
size_t tracked_recording_count() { return 0; }
size_t tracked_queue_fence_count() { return 0; }

}  // namespace nr::pe::d3d12_direct
