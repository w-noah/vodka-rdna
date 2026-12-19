// A picture the frame reuse has no shaders for, worked on in RGBA16F: copied there before the network and back after.
// The game's is R9G9B9E5 where the card can write that; each of its values is a 16-bit float exactly.
#pragma once
#include <d3d12.h>
#include <stdint.h>

namespace nr::vodka {

// Whether `picture` has to be worked on elsewhere when frames are reused.
bool needs_copy(ID3D12Resource* picture);

// Records `picture` into a texture of ours, which is returned; both in COMMON before and after. Throws before anything
// is recorded. `token`: the frame's; frames of tokens up to `done` have left the card.
ID3D12Resource* copy_in(ID3D12Device* device, ID3D12GraphicsCommandList* list, ID3D12Resource* picture, uint64_t token,
                        uint64_t done);
// Records it back into the picture of the copy_in before it, of the same list.
void copy_out(ID3D12GraphicsCommandList* list, ID3D12Resource* picture);

// The texture is not wanted any more: it goes once its frames are done.
void drop_copy();
// Frees what frames up to `done` used; true when nothing is left but the texture in use.
bool sweep_copies(uint64_t done);
// What the textures take on the card.
uint64_t copy_bytes();

}  // namespace nr::vodka
