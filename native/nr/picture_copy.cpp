#include "picture_copy.h"

#include "picture_copy_cs.h"

#include <cstdio>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

namespace nr::vodka {
namespace {

// Frames whose descriptors are kept apart; far more than are ever under way.
constexpr uint64_t kSlots = 64;
constexpr UINT kEach = 4;   // two copies a frame, of a texture read and one written

struct Work {
    ID3D12Resource* texture = nullptr;
    uint64_t bytes = 0;
    uint64_t last = 0;   // the token of the last frame that used it
};

// Made once, with the one device the library is given, and kept: next to nothing.
ID3D12RootSignature* g_root = nullptr;
ID3D12PipelineState* g_pipeline = nullptr;
ID3D12DescriptorHeap* g_heap = nullptr;
UINT g_step = 0;

Work g_work;
std::vector<Work> g_old;
uint64_t g_slot = 0;

void check(HRESULT hr, const char* what) {
    if (SUCCEEDED(hr)) return;
    char code[16];
    std::snprintf(code, sizeof code, "0x%08lx", static_cast<unsigned long>(hr));
    throw std::runtime_error(std::string(what) + " could not be made: " + code);
}

void make_program(ID3D12Device* device) {
    if (!g_root) {
        D3D12_DESCRIPTOR_RANGE ranges[2]{};
        ranges[0].RangeType = D3D12_DESCRIPTOR_RANGE_TYPE_SRV;
        ranges[1].RangeType = D3D12_DESCRIPTOR_RANGE_TYPE_UAV;
        ranges[0].NumDescriptors = ranges[1].NumDescriptors = 1;
        ranges[1].OffsetInDescriptorsFromTableStart = 1;
        D3D12_ROOT_PARAMETER table{};
        table.ParameterType = D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE;
        table.DescriptorTable.NumDescriptorRanges = 2;
        table.DescriptorTable.pDescriptorRanges = ranges;
        D3D12_ROOT_SIGNATURE_DESC desc{};
        desc.NumParameters = 1;
        desc.pParameters = &table;
        ID3DBlob *blob = nullptr, *error = nullptr;
        const HRESULT hr = D3D12SerializeRootSignature(&desc, D3D_ROOT_SIGNATURE_VERSION_1, &blob, &error);
        if (error) error->Release();
        check(hr, "the picture copy's root signature");
        const HRESULT made = device->CreateRootSignature(0, blob->GetBufferPointer(), blob->GetBufferSize(), IID_PPV_ARGS(&g_root));
        blob->Release();
        check(made, "the picture copy's root signature");
    }
    if (!g_pipeline) {
        D3D12_COMPUTE_PIPELINE_STATE_DESC desc{};
        desc.pRootSignature = g_root;
        desc.CS = {kPictureCopyCs, sizeof kPictureCopyCs};
        check(device->CreateComputePipelineState(&desc, IID_PPV_ARGS(&g_pipeline)), "the picture copy's program");
    }
    if (!g_heap) {
        D3D12_DESCRIPTOR_HEAP_DESC desc{};
        desc.Type = D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV;
        desc.NumDescriptors = UINT(kSlots) * kEach;
        desc.Flags = D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE;
        check(device->CreateDescriptorHeap(&desc, IID_PPV_ARGS(&g_heap)), "the picture copy's descriptors");
        g_step = device->GetDescriptorHandleIncrementSize(desc.Type);
    }
}

void make_work(ID3D12Device* device, const D3D12_RESOURCE_DESC& picture) {
    if (g_work.texture) {
        const D3D12_RESOURCE_DESC have = g_work.texture->GetDesc();
        if (have.Width == picture.Width && have.Height == picture.Height) return;
        drop_copy();
    }
    D3D12_HEAP_PROPERTIES heap{};
    heap.Type = D3D12_HEAP_TYPE_DEFAULT;
    D3D12_RESOURCE_DESC desc{};
    desc.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D;
    desc.Width = picture.Width;
    desc.Height = picture.Height;
    desc.DepthOrArraySize = desc.MipLevels = 1;
    desc.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
    desc.SampleDesc.Count = 1;
    desc.Flags = D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS;
    check(device->CreateCommittedResource(&heap, D3D12_HEAP_FLAG_NONE, &desc, D3D12_RESOURCE_STATE_COMMON, nullptr,
                                          IID_PPV_ARGS(&g_work.texture)), "the picture's copy");
    g_work.bytes = desc.Width * desc.Height * 8;
}

// Both in COMMON before and after.
void copy(ID3D12GraphicsCommandList* list, ID3D12Resource* from, ID3D12Resource* to, UINT at) {
    D3D12_RESOURCE_BARRIER b[2]{};
    for (auto& one : b) {
        one.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
        one.Transition.Subresource = D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES;
        one.Transition.StateBefore = D3D12_RESOURCE_STATE_COMMON;
    }
    b[0].Transition.pResource = from;
    b[0].Transition.StateAfter = D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE;
    b[1].Transition.pResource = to;
    b[1].Transition.StateAfter = D3D12_RESOURCE_STATE_UNORDERED_ACCESS;
    list->ResourceBarrier(2, b);
    list->SetDescriptorHeaps(1, &g_heap);
    list->SetComputeRootSignature(g_root);
    list->SetPipelineState(g_pipeline);
    D3D12_GPU_DESCRIPTOR_HANDLE table = g_heap->GetGPUDescriptorHandleForHeapStart();
    table.ptr += UINT64(g_slot * kEach + at) * g_step;
    list->SetComputeRootDescriptorTable(0, table);
    const D3D12_RESOURCE_DESC size = to->GetDesc();
    list->Dispatch((UINT(size.Width) + 7) / 8, (size.Height + 7) / 8, 1);
    for (auto& one : b) std::swap(one.Transition.StateBefore, one.Transition.StateAfter);
    list->ResourceBarrier(2, b);
}

}  // namespace

bool needs_copy(ID3D12Resource* picture) { return picture->GetDesc().Format == DXGI_FORMAT_R9G9B9E5_SHAREDEXP; }

ID3D12Resource* copy_in(ID3D12Device* device, ID3D12GraphicsCommandList* list, ID3D12Resource* picture, uint64_t token,
                        uint64_t done) {
    if (token > done + kSlots) throw std::runtime_error("too many frames are under way for the picture's copy");
    make_program(device);
    make_work(device, picture->GetDesc());
    g_work.last = token;
    g_slot = token % kSlots;
    D3D12_CPU_DESCRIPTOR_HANDLE at = g_heap->GetCPUDescriptorHandleForHeapStart();
    at.ptr += SIZE_T(g_slot * kEach) * g_step;
    ID3D12Resource* const order[kEach] = {picture, g_work.texture, g_work.texture, picture};   // read, written, twice
    for (UINT i = 0; i < kEach; ++i, at.ptr += g_step) {
        if (i % 2) device->CreateUnorderedAccessView(order[i], nullptr, nullptr, at);
        else device->CreateShaderResourceView(order[i], nullptr, at);
    }
    copy(list, picture, g_work.texture, 0);
    return g_work.texture;
}

void copy_out(ID3D12GraphicsCommandList* list, ID3D12Resource* picture) { copy(list, g_work.texture, picture, 2); }

void drop_copy() {
    if (g_work.texture) g_old.push_back(g_work);
    g_work = Work{};
}

bool sweep_copies(uint64_t done) {
    for (size_t i = g_old.size(); i-- > 0;) {
        if (g_old[i].last > done) continue;
        g_old[i].texture->Release();
        g_old.erase(g_old.begin() + ptrdiff_t(i));
    }
    return g_old.empty();
}

uint64_t copy_bytes() {
    uint64_t bytes = g_work.bytes;
    for (const Work& w : g_old) bytes += w.bytes;
    return bytes;
}

}  // namespace nr::vodka
