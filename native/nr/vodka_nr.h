// vodka_nr.dll: neural rendering on the card's own D3D12 device, behind a C ABI. The network, its machine code and its
// D3D12 backend are DLSSNR-AMD's (mochizuki0323, MIT); nothing of NVIDIA's is in it. The caller's side is
// crates/larp-gpu/src/nr.rs: the two change together, with VNR_ABI.
#pragma once
#include <stdint.h>

#ifdef VNR_BUILD
#define VNR_API __declspec(dllexport)
#else
#define VNR_API __declspec(dllimport)
#endif

struct ID3D12Device;
struct ID3D12GraphicsCommandList;
struct ID3D12Resource;

#define VNR_ABI 2u

// vnr_record's results: the network ran; it is not ready yet (building, or its check runs); it does not run
// (vnr_status says why). The last two leave the picture as it was.
enum { VNR_RAN = 0, VNR_WAITING = 1, VNR_FAILED = 2 };
// VnrFrame::flags
enum { VNR_HDR = 1, VNR_DEPTH_INVERTED = 2, VNR_RESET = 4, VNR_AUTO_EXPOSURE = 8 };

#ifdef __cplusplus
extern "C" {
#endif

typedef struct VnrFrame {
    uint32_t size;   // sizeof(VnrFrame)
    uint32_t flags;
    struct ID3D12GraphicsCommandList* list;
    struct ID3D12Resource* output;     // worked on in place; it and the exposure in COMMON before and after, the
                                       // state legacy and enhanced barriers may both name
    struct ID3D12Resource* depth;      // these two in NON_PIXEL_SHADER_RESOURCE
    struct ID3D12Resource* motion;
    struct ID3D12Resource* exposure;   // or null
    uint32_t width, height;            // the output's
    uint32_t motion_w, motion_h;       // the part of `motion` and `depth` the frame used
    uint32_t depth_w, depth_h;
    float motion_scale_x, motion_scale_y;   // a vector times this is a fraction of the screen
    float pre_exposure;
    uint32_t reuse_frames;   // frames rebuilt after each one the network runs on: 0 to 3
    float scale;             // the network's size as a part of the output's: 0.5 to 1
    uint32_t reserved;
} VnrFrame;

typedef struct VnrStatus {
    uint32_t size;   // sizeof(VnrStatus)
    uint32_t building;
    float gpu_ms;           // the network's, averaged over its last runs
    uint32_t reserved;
    uint64_t vram_bytes;    // what it holds on the card
    char network[64];
    char why[256];          // why the last frame did not run; empty when it did
} VnrStatus;

VNR_API uint32_t vnr_abi(void);
// Once, before the first frame. 0: ready to be given frames.
VNR_API uint32_t vnr_create(struct ID3D12Device* device);
// Records into the frame's list, whose compute state is the caller's to restore, whatever it returns. `token`, when
// not 0, goes to vnr_frame_done once the list has run or was dropped.
VNR_API uint32_t vnr_record(const VnrFrame* frame, uint64_t* token);
VNR_API void vnr_frame_done(uint64_t token);
// Lets go of the networks and everything made for them, and of any refusal it holds on to; the next record starts
// afresh. What lists still running use goes once they are done: called again until it returns 0, nothing held.
VNR_API uint32_t vnr_release(void);
VNR_API void vnr_status(VnrStatus* out);

#ifdef __cplusplus
}
static_assert(sizeof(VnrFrame) == 96, "nr.rs lays it out the same");
static_assert(sizeof(VnrStatus) == 344, "nr.rs lays it out the same");
#endif
