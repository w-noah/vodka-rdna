#!/usr/bin/env bash
# vodka_nr.dll and what it needs, as out/nr/ (Ubuntu 24.04; the packages are in .github/workflows/nr.yml):
#   vodka_nr.dll, nr_bench.exe   this folder's, over DLSSNR-AMD's objects
#   dlssnr-amd/                  the network's machine code and shaders, DLSSNR-AMD's
#   dlssnr_extract_model.exe     makes the model from the user's own nvngx_dlssnr.dll
#   licenses/
# No model and no file of NVIDIA's goes in; the last step checks. Nothing is deleted: out/nr must not be there yet.
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
commit=94190508acf079c8aa330c7bd2d778fdc0ca24b9
src=$here/build/DLSSNR-AMD
dest=$here/out/nr
[[ ! -e "$dest" ]] || { echo "$dest is there already: move it away first" >&2; exit 1; }
mkdir -p -- "$here/build" "$dest/licenses"
out=$(mktemp -d)

if [[ ! -d "$src/.git" ]]; then
    git clone -q https://gitlab.com/mochizuki0323/DLSSNR-AMD.git "$src"
fi
git -C "$src" checkout -q "$commit"
cd -- "$src"
package=artifacts/windows/package-build
if [[ ! -f "$package/.done" ]]; then
    # Its downloads are by commit or SHA-256 but for two, which are fetched here first, so that it finds them: DXVK, by
    # the release's name, and the Vulkan loader, by a tag. Both are for routes of its own; neither is in our package.
    # (The loader's own build still takes Vulkan-Headers by its tag, v1.4.357: to build that loader, nothing else.)
    export NR_GE_PROTON=GE-Proton11-19
    downloads=artifacts/ref/downloads
    mkdir -p "$downloads"
    proton=$downloads/$NR_GE_PROTON-x86_64.tar.gz
    curl -fsSL --retry 3 -o "$proton" \
        "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/$NR_GE_PROTON/$NR_GE_PROTON-x86_64.tar.gz"
    echo "84f8a906b3bf0597489050ddc709f205ba13668debeb412e26c921675b877f9f  $proton" | sha256sum -c --quiet -
    loader=artifacts/ref/Vulkan-Loader   # v1.4.357
    if [[ ! -d "$loader" ]]; then
        git init -q "$loader"
        git -C "$loader" fetch -q --depth 1 https://github.com/KhronosGroup/Vulkan-Loader.git 5f157b62e333c63260d05d81bf66faa216ab0fb8
        git -C "$loader" checkout -q FETCH_HEAD
    fi
    bash fetch_deps.sh --windows
    rm -f -- "$proton"
    bash windows/build/build_package.sh
    touch "$package/.done"
fi

objects=artifacts/windows/asi
cxx=x86_64-w64-mingw32-g++
flags=(-std=c++17 -O2 -DNDEBUG -DVNR_BUILD -DNR_INT4=1 -Itoolchain/Vulkan-Headers/include -Iwindows/src -Iwindows/src/core
       -Iwindows/src/pe -I"$objects" -I"$here")
for unit in vodka_nr picture_copy direct_state stubs backend_release; do
    "$cxx" "${flags[@]}" -c "$here/$unit.cpp" -o "$out/$unit.o"
done

# DLSSNR-AMD's plugin without its entry, menu, crash handler and hook library (its backend is in backend_release.o)
objs=("$out/vodka_nr.o" "$out/picture_copy.o" "$out/direct_state.o" "$out/stubs.o" "$out/backend_release.o")
for name in d3d12_passthrough d3d12_passthrough_net renodx_d3d12 frame_reuse_d3d12 nr_wilsjo2 \
            model session bridge d3d12split config interop vram_ledger log vkdevice nr_runtime nr_native_plan \
            nr_renodx nr_frame_reuse renodx_route screenshot; do
    objs+=("$objects/$name.o")
done
ldflags=(-ld3d12 -ld3d11 -ldxgi -lole32 -lversion -static -static-libgcc -static-libstdc++)
bash windows/build/vulkan_lazy.sh "$out" "$cxx" -shared "${objs[@]}" "${ldflags[@]}" > /dev/null
"$cxx" -shared -o "$dest/vodka_nr.dll" "${objs[@]}" "$out/vulkan_lazy_s.o" "$out/vulkan_lazy_c.o" "${ldflags[@]}" \
    -Wl,--out-implib,"$out/libvodka_nr.a"
"$cxx" -std=c++17 -O2 -DNDEBUG -I"$here" "$here/bench.cpp" "$out/libvodka_nr.a" -o "$dest/nr_bench.exe" \
    -ld3d12 -ldxgi -static -static-libgcc -static-libstdc++

cp -r -- "$package/package/dlssnr-amd" "$dest/"
cp -- "$package/package/model-tools/dlssnr_extract_model.exe" "$dest/"
cp -- LICENSE "$dest/licenses/DLSSNR-AMD.txt"
cp -- THIRD_PARTY.md "$dest/licenses/DLSSNR-AMD-THIRD_PARTY.md"
cp -- windows/shaders/renodx/LICENSE "$dest/licenses/RenoDX.txt"
cp -- windows/shaders/passes/include/fsr1/LICENSE.txt "$dest/licenses/AMD-FSR1.txt"
find "$package/package" -iname '*LICENSE*' -type f ! -path '*/dlssnr-amd/*' | while IFS= read -r f; do
    cp -- "$f" "$dest/licenses/$(basename -- "$(dirname -- "$f")")-$(basename -- "$f")"
done

if find "$dest" \( -iname 'CC_*.bin' -o -iname 'nvngx*' \) | grep .; then
    echo "a model or a file of NVIDIA's is in the package" >&2
    exit 1
fi
x86_64-w64-mingw32-objdump -p "$dest/vodka_nr.dll" | grep 'vnr_' || { echo 'no exports' >&2; exit 1; }
du -sh "$dest"
