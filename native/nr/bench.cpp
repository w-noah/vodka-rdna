// nr_bench.exe <width> <height> <frames> <reused frames> [scale] [rgb9e5]: vodka_nr.dll outside the game, on the card
// with the most memory; the picture is RGBA16F, or R9G9B9E5 as the game's is on a card that can write it. One line of
// JSON, and exit code 0 when the network ran and changed the picture; 2: it never ran; 3: the picture came back as it
// was; 4: it kept card memory after vnr_release, or did not run again after it; 1: anything else.
#include <windows.h>
#include <d3d12.h>
#include <dxgi1_4.h>

#include "vodka_nr.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

constexpr UINT kSlots = 3;
constexpr int kWarmup = 120;
constexpr ULONGLONG kPatienceMs = 60000;

[[noreturn]] void fail(const char* what, HRESULT hr) {
    std::fprintf(stderr, "%s: 0x%08lx\n", what, static_cast<unsigned long>(hr));
    std::exit(1);
}
void check(HRESULT hr, const char* what) { if (FAILED(hr)) fail(what, hr); }

uint16_t half(float v) {   // v in 0..65504, not subnormal
    if (v < 6.2e-5f) return 0;
    int e;
    const float m = std::frexp(v, &e);   // m in [0.5, 1)
    return uint16_t(((e + 14) << 10) + int((m * 2.0f - 1.0f) * 1024.0f));
}

uint32_t rgb9e5(const float (&c)[3]) {   // as the card packs it: the largest of the three sets the exponent
    int e;
    std::frexp(std::max({c[0], c[1], c[2], 1.0f / 65536.0f}), &e);
    if (std::lround(std::ldexp(std::max({c[0], c[1], c[2]}), 9 - e)) == 512) ++e;
    uint32_t packed = uint32_t(e + 15) << 27;
    for (int i = 0; i < 3; ++i) packed |= uint32_t(std::lround(std::ldexp(c[i], 9 - e))) << (9 * i);
    return packed;
}

ID3D12Resource* buffer(ID3D12Device* d, D3D12_HEAP_TYPE type, UINT64 size, D3D12_RESOURCE_STATES state) {
    D3D12_HEAP_PROPERTIES heap{};
    heap.Type = type;
    D3D12_RESOURCE_DESC desc{};
    desc.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
    desc.Width = size;
    desc.Height = desc.DepthOrArraySize = desc.MipLevels = 1;
    desc.SampleDesc.Count = 1;
    desc.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
    ID3D12Resource* r = nullptr;
    check(d->CreateCommittedResource(&heap, D3D12_HEAP_FLAG_NONE, &desc, state, nullptr, IID_PPV_ARGS(&r)), "buffer");
    return r;
}

struct Texture {
    ID3D12Resource* texture = nullptr;
    ID3D12Resource* upload = nullptr;
    D3D12_PLACED_SUBRESOURCE_FOOTPRINT layout{};
    UINT64 bytes = 0;
    UINT texel = 0;
};

template <class Fill>
Texture texture(ID3D12Device* d, DXGI_FORMAT format, UINT texel, UINT w, UINT h, Fill fill) {
    Texture t;
    t.texel = texel;
    D3D12_HEAP_PROPERTIES heap{};
    heap.Type = D3D12_HEAP_TYPE_DEFAULT;
    D3D12_RESOURCE_DESC desc{};
    desc.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D;
    desc.Width = w;
    desc.Height = h;
    desc.DepthOrArraySize = desc.MipLevels = 1;
    desc.Format = format;
    desc.SampleDesc.Count = 1;
    desc.Flags = D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS;
    check(d->CreateCommittedResource(&heap, D3D12_HEAP_FLAG_NONE, &desc, D3D12_RESOURCE_STATE_COPY_DEST, nullptr,
                                     IID_PPV_ARGS(&t.texture)), "texture");
    d->GetCopyableFootprints(&desc, 0, 1, 0, &t.layout, nullptr, nullptr, &t.bytes);
    t.upload = buffer(d, D3D12_HEAP_TYPE_UPLOAD, t.bytes, D3D12_RESOURCE_STATE_GENERIC_READ);
    uint8_t* p = nullptr;
    check(t.upload->Map(0, nullptr, reinterpret_cast<void**>(&p)), "map");
    for (UINT y = 0; y < h; ++y)
        for (UINT x = 0; x < w; ++x) fill(p + UINT64(y) * t.layout.Footprint.RowPitch + UINT64(x) * texel, x, y);
    t.upload->Unmap(0, nullptr);
    return t;
}

void copy(ID3D12GraphicsCommandList* list, const Texture& t, ID3D12Resource* back = nullptr) {
    D3D12_TEXTURE_COPY_LOCATION image{}, linear{};
    image.pResource = t.texture;
    image.Type = D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
    linear.pResource = back ? back : t.upload;
    linear.Type = D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
    linear.PlacedFootprint = t.layout;
    if (back) list->CopyTextureRegion(&linear, 0, 0, 0, &image, nullptr);
    else list->CopyTextureRegion(&image, 0, 0, 0, &linear, nullptr);
}

void move(ID3D12GraphicsCommandList* list, ID3D12Resource* r, D3D12_RESOURCE_STATES from, D3D12_RESOURCE_STATES to) {
    D3D12_RESOURCE_BARRIER b{};
    b.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
    b.Transition.pResource = r;
    b.Transition.Subresource = D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES;
    b.Transition.StateBefore = from;
    b.Transition.StateAfter = to;
    list->ResourceBarrier(1, &b);
}

// Ends as the game may, with the DLLs told of it: its exit code does not come through when AMD's driver stops a process
// that destroys the network's pipelines at its end, which the library has to keep from happening.
[[noreturn]] void quit(int code) {
    std::fflush(stdout);
    ExitProcess(UINT(code));
}

struct Slot {
    ID3D12CommandAllocator* allocator = nullptr;
    ID3D12GraphicsCommandList* list = nullptr;
    UINT64 fence = 0;
    uint64_t token = 0;
    bool timed = false;
};

}  // namespace

int main(int argc, char** argv) {
    if (argc < 5) {
        std::fprintf(stderr, "usage: nr_bench <width> <height> <frames> <reused frames> [scale] [rgb9e5]\n");
        return 1;
    }
    const UINT w = std::atoi(argv[1]), h = std::atoi(argv[2]), reuse = std::atoi(argv[4]);
    const int frames = std::atoi(argv[3]);
    const float scale = argc > 5 ? float(std::atof(argv[5])) : 1.0f;
    const bool shared_exponent = argc > 6 && !std::strcmp(argv[6], "rgb9e5");
    if (!w || !h || frames < 1) return 1;

    IDXGIFactory4* factory = nullptr;
    check(CreateDXGIFactory1(IID_PPV_ARGS(&factory)), "factory");
    IDXGIAdapter1* adapter = nullptr;
    DXGI_ADAPTER_DESC1 chosen{};
    for (UINT i = 0;; ++i) {
        IDXGIAdapter1* a = nullptr;
        if (factory->EnumAdapters1(i, &a) != S_OK) break;
        DXGI_ADAPTER_DESC1 desc{};
        a->GetDesc1(&desc);
        if (!(desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) && desc.DedicatedVideoMemory > chosen.DedicatedVideoMemory) {
            adapter = a;
            chosen = desc;
        }
    }
    if (!adapter) fail("no adapter", E_FAIL);
    ID3D12Device* device = nullptr;
    check(D3D12CreateDevice(adapter, D3D_FEATURE_LEVEL_12_0, IID_PPV_ARGS(&device)), "device");
    ID3D12CommandQueue* queue = nullptr;
    D3D12_COMMAND_QUEUE_DESC qd{};
    check(device->CreateCommandQueue(&qd, IID_PPV_ARGS(&queue)), "queue");
    ID3D12Fence* fence = nullptr;
    check(device->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&fence)), "fence");
    HANDLE event = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    UINT64 sent = 0;
    const auto wait = [&](UINT64 value) {
        if (fence->GetCompletedValue() >= value) return;
        check(fence->SetEventOnCompletion(value, event), "wait");
        if (WaitForSingleObject(event, 20000) != WAIT_OBJECT_0) fail("the card did not answer", device->GetDeviceRemovedReason());
    };

    // Linear HDR light: gradients with edges and fine texture, so the network has something to work on.
    const DXGI_FORMAT format = shared_exponent ? DXGI_FORMAT_R9G9B9E5_SHAREDEXP : DXGI_FORMAT_R16G16B16A16_FLOAT;
    const Texture colour = texture(device, format, shared_exponent ? 4 : 8, w, h, [&](uint8_t* p, UINT x, UINT y) {
        const float u = float(x) / float(w), v = float(y) / float(h);
        const float edge = ((x / 48 + y / 48) & 1) ? 1.0f : 0.35f;
        const float grain = float((x * 7919u + y * 104729u) % 97u) / 97.0f * 0.08f;
        const float light[3] = {(0.05f + u) * edge + grain, (0.05f + v) * edge + grain, (0.05f + 1.0f - u) * edge * 0.7f + grain};
        if (shared_exponent) {
            const uint32_t c = rgb9e5(light);
            std::memcpy(p, &c, sizeof c);
            return;
        }
        const uint16_t c[4] = {half(light[0]), half(light[1]), half(light[2]), half(1.0f)};
        std::memcpy(p, c, sizeof c);
    });
    const Texture motion = texture(device, DXGI_FORMAT_R16G16_FLOAT, 4, w, h, [](uint8_t* p, UINT, UINT) { std::memset(p, 0, 4); });
    const Texture depth = texture(device, DXGI_FORMAT_R32_FLOAT, 4, w, h, [&](uint8_t* p, UINT, UINT y) {
        const float d = 0.1f + 0.8f * float(y) / float(h);
        std::memcpy(p, &d, 4);
    });
    ID3D12Resource* back = buffer(device, D3D12_HEAP_TYPE_READBACK, colour.bytes, D3D12_RESOURCE_STATE_COPY_DEST);

    D3D12_QUERY_HEAP_DESC stamps_desc{};
    stamps_desc.Type = D3D12_QUERY_HEAP_TYPE_TIMESTAMP;
    stamps_desc.Count = kSlots * 2;
    ID3D12QueryHeap* stamps = nullptr;
    check(device->CreateQueryHeap(&stamps_desc, IID_PPV_ARGS(&stamps)), "timestamps");
    ID3D12Resource* stamps_back = buffer(device, D3D12_HEAP_TYPE_READBACK, kSlots * 16, D3D12_RESOURCE_STATE_COPY_DEST);
    void* mapped = nullptr;
    check(stamps_back->Map(0, nullptr, &mapped), "map timestamps");
    const volatile UINT64* ticks = static_cast<const volatile UINT64*>(mapped);
    UINT64 frequency = 0;
    check(queue->GetTimestampFrequency(&frequency), "timestamp frequency");

    Slot slots[kSlots];
    for (Slot& s : slots) {
        check(device->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT, IID_PPV_ARGS(&s.allocator)), "allocator");
        check(device->CreateCommandList(0, D3D12_COMMAND_LIST_TYPE_DIRECT, s.allocator, nullptr, IID_PPV_ARGS(&s.list)), "list");
        check(s.list->Close(), "close");
    }

    if (vnr_abi() != VNR_ABI) { std::fprintf(stderr, "another ABI\n"); return 1; }
    VnrStatus status{};
    status.size = sizeof status;
    if (const uint32_t code = vnr_create(device)) {
        vnr_status(&status);
        std::fprintf(stderr, "vnr_create: %u %s\n", code, status.why);
        return 2;
    }

    std::vector<double> ms;
    const auto land = [&](UINT i) {
        Slot& s = slots[i];
        wait(s.fence);
        if (s.timed) ms.push_back(double(ticks[i * 2 + 1] - ticks[i * 2]) * 1000.0 / double(frequency));
        s.timed = false;
        if (s.token) vnr_frame_done(s.token);
        s.token = 0;
    };

    bool first = true, changed = false;
    UINT64 n = 0;
    // `count` frames with the network after `warm` of them; the last is read back and they are timed when `keep`.
    const auto play = [&](int warm, int count, bool keep) -> int {
    ULONGLONG last_ran = GetTickCount64();
    for (int ran = 0; ran < warm + count; ++n) {
        const UINT i = UINT(n % kSlots);
        Slot& s = slots[i];
        land(i);
        check(s.allocator->Reset(), "reset allocator");
        check(s.list->Reset(s.allocator, nullptr), "reset list");
        if (first) {
            copy(s.list, motion);
            copy(s.list, depth);
            move(s.list, motion.texture, D3D12_RESOURCE_STATE_COPY_DEST, D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
            move(s.list, depth.texture, D3D12_RESOURCE_STATE_COPY_DEST, D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
        }
        copy(s.list, colour);
        move(s.list, colour.texture, D3D12_RESOURCE_STATE_COPY_DEST, D3D12_RESOURCE_STATE_COMMON);

        VnrFrame f{};
        f.size = sizeof f;
        f.flags = VNR_HDR | VNR_AUTO_EXPOSURE | (first ? VNR_RESET : 0);
        f.list = s.list;
        f.output = colour.texture;
        f.depth = depth.texture;
        f.motion = motion.texture;
        f.width = f.motion_w = f.depth_w = w;
        f.height = f.motion_h = f.depth_h = h;
        f.motion_scale_x = 1.0f / float(w);
        f.motion_scale_y = 1.0f / float(h);
        f.pre_exposure = 1.0f;
        f.reuse_frames = reuse;
        f.scale = scale;
        s.list->EndQuery(stamps, D3D12_QUERY_TYPE_TIMESTAMP, i * 2);
        const uint32_t result = vnr_record(&f, &s.token);
        s.list->EndQuery(stamps, D3D12_QUERY_TYPE_TIMESTAMP, i * 2 + 1);
        s.list->ResolveQueryData(stamps, D3D12_QUERY_TYPE_TIMESTAMP, i * 2, 2, stamps_back, i * 16);
        first = false;
        bool last = false;
        if (result == VNR_RAN) {
            s.timed = ++ran > warm && keep;
            last = ran == warm + count && keep;
            last_ran = GetTickCount64();
        }
        if (last) {
            move(s.list, colour.texture, D3D12_RESOURCE_STATE_COMMON, D3D12_RESOURCE_STATE_COPY_SOURCE);
            copy(s.list, colour, back);
            move(s.list, colour.texture, D3D12_RESOURCE_STATE_COPY_SOURCE, D3D12_RESOURCE_STATE_COPY_DEST);
        } else {
            move(s.list, colour.texture, D3D12_RESOURCE_STATE_COMMON, D3D12_RESOURCE_STATE_COPY_DEST);
        }
        check(s.list->Close(), "close");
        ID3D12CommandList* lists[] = {s.list};
        queue->ExecuteCommandLists(1, lists);
        s.fence = ++sent;
        check(queue->Signal(fence, sent), "signal");
        if (result != VNR_RAN) {
            if (GetTickCount64() - last_ran > kPatienceMs) {
                vnr_status(&status);
                std::fprintf(stderr, "the network did not run (%d frames before): %s\n", ran, status.why);
                return ran ? 1 : 2;
            }
            Sleep(5);
        }
    }
    return 0;
    };
    // Everything given back, as when it is turned off in a game: the card memory left, in bytes.
    const auto let_go = [&] {
        for (UINT i = 0; i < kSlots; ++i) land(i);
        const ULONGLONG until = GetTickCount64() + 5000;
        while (vnr_release() && GetTickCount64() < until) Sleep(1);
        VnrStatus after{};
        after.size = sizeof after;
        vnr_status(&after);
        return after.vram_bytes;
    };
    if (const int code = play(kWarmup, frames, true)) quit(code);
    vnr_status(&status);
    const UINT64 left = let_go();
    // Turned off and on while the card still works on its frames, as a player does.
    for (int round = 0; round < 3; ++round) {
        if (play(0, 30, false)) quit(4);
        vnr_release();
    }
    if (play(0, 30, false)) quit(4);
    const UINT64 left_again = let_go();
    if (left || left_again) {
        std::fprintf(stderr, "card memory kept after vnr_release: %.0f MB, then %.0f MB\n", double(left) / 1048576.0,
                     double(left_again) / 1048576.0);
        quit(4);
    }
    if (play(0, 30, false)) quit(4);   // the game ends with the network in use: so does this
    if (const HRESULT removed = device->GetDeviceRemovedReason(); FAILED(removed)) fail("device removed", removed);

    void *was = nullptr, *is = nullptr;
    check(colour.upload->Map(0, nullptr, &was), "map input");
    check(back->Map(0, nullptr, &is), "map output");
    for (UINT y = 0; y < h && !changed; ++y) {
        const UINT64 at = UINT64(y) * colour.layout.Footprint.RowPitch;
        changed = std::memcmp(static_cast<uint8_t*>(was) + at, static_cast<uint8_t*>(is) + at, size_t(w) * colour.texel) != 0;
    }

    std::vector<double> sorted = ms;
    std::sort(sorted.begin(), sorted.end());
    double sum = 0.0;
    for (const double v : ms) sum += v;
    char name[128] = {};
    WideCharToMultiByte(CP_UTF8, 0, chosen.Description, -1, name, sizeof name - 1, nullptr, nullptr);
    std::printf("{\"gpu\":\"%s\",\"network\":\"%s\",\"w\":%u,\"h\":%u,\"reuse\":%u,\"scale\":%.2f,\"format\":%d,"
                "\"median_ms\":%.3f,\"p99_ms\":%.3f,\"mean_ms\":%.3f,\"vram_mb\":%.0f,\"changed\":%s}\n",
                name, status.network, w, h, reuse, double(scale), int(format), sorted[sorted.size() / 2],
                sorted[sorted.size() * 99 / 100], sum / double(ms.size()), double(status.vram_bytes) / 1048576.0, changed ? "true" : "false");
    std::fflush(stdout);
    quit(changed ? 0 : 3);
}
