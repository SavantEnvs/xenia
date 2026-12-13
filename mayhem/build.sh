#!/usr/bin/env bash
#
# mayhem/build.sh — build xenia's fuzz harnesses and its xenia-base/xenia-vfs Catch2 test suite.
#
# Upstream's build (premake5 + GTK/Vulkan/SDL + ~30 submodules) builds the whole emulator. The
# harnesses only need the parsers, so this compiles exactly the upstream sources they reach, with
# upstream's own flags (C++17, AVX, UNICODE): xenia-base, xenia-vfs, the Linux-buildable gpu
# ucode/texture/trace/PM4 sources and the DXBC shader translator, kernel/util/xdbf_utils, cpu/lzx + mspack, and the snappy/fmt
# third_party libraries. Pinned submodule sources come from /opt/toolchains/deps (see Dockerfile);
# out/inc/third_party/<name> links make xenia's "third_party/<name>/..." includes resolve to them.
#
# Outputs: /mayhem/fuzz_<t> (libFuzzer), /mayhem/fuzz_<t>-standalone, mayhem/out/xenia-tests.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
: "${XENIA_DEPS:=/opt/toolchains/deps}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
OUT="$SRC/mayhem/out"
mkdir -p "$OUT/inc/third_party"
for d in fmt utfcpp date cxxopts cpptoml xxhash disruptorplus snappy SDL2 catch; do
  [ -d "$XENIA_DEPS/$d/" ] || { echo "missing dependency $XENIA_DEPS/$d" >&2; exit 1; }
  ln -sfn "$XENIA_DEPS/$d" "$OUT/inc/third_party/$d"
done
# trace_writer.cc includes build/version.h, which upstream's `xb premake` generates from git; a
# fixed one keeps the build reproducible.
mkdir -p "$OUT/inc/build"
printf '%s\n' '#ifndef GENERATED_VERSION_H_' '#define GENERATED_VERSION_H_' \
  '#define XE_BUILD_BRANCH "mayhem"' '#define XE_BUILD_COMMIT "unknown"' \
  '#define XE_BUILD_COMMIT_SHORT "unknown"' '#define XE_BUILD_DATE __DATE__' '#endif' \
  > "$OUT/inc/build/version.h"
FMT="$OUT/inc/third_party/fmt"
SNAPPY="$OUT/inc/third_party/snappy"

INCS=(-I"$OUT/inc" -I"$SRC" -I"$SRC/src" -I"$SRC/third_party" -I"$FMT/include")
DEFS=(-D_UNICODE -DUNICODE)
CXXSTD=(-std=c++17 -mavx -stdlib=libstdc++ -Wno-deprecated-register -Wno-everything)

# --- source lists (upstream files, as premake would pick them for Linux) -----------------------
BASE_SRCS=()
for f in src/xenia/base/*.cc; do
  case "$f" in
    *_win.cc|*_android.cc|*_mac.cc|*/console_app_main_*|*/main_init_*|*/main_win.cc|*/main_posix.cc) ;;
    *) BASE_SRCS+=("$f") ;;
  esac
done
VFS_SRCS=()
for f in src/xenia/vfs/*.cc src/xenia/vfs/devices/*.cc; do
  case "$f" in */vfs_dump.cc|*/stfs_container_device.cc) ;; *) VFS_SRCS+=("$f") ;; esac
done
GPU_SRCS=(src/xenia/gpu/{shader,ucode,xenos,gpu_flags,shader_translator,shader_translator_disasm,trace_reader,texture_util,texture_info,texture_info_formats,texture_extent,packet_disassembler}.cc)
# DXBC shader translator (xenia-gpu-shader-compiler --shader_output_type=dxbc) and what it links:
# draw_util (sample positions) + ui/graphics_util, render_target_cache (its
# draw_resolution_scaled_texture_offsets cvar), which pulls in draw_extent_estimator, register_file,
# registers, shader_interpreter and trace_writer. None of it needs a GPU, D3D or a live xe::Memory.
DXBC_SRCS=(src/xenia/gpu/{dxbc_shader_translator,dxbc_shader_translator_alu,dxbc_shader_translator_fetch,dxbc_shader_translator_memexport,dxbc_shader_translator_om,dxbc_shader,draw_util,registers,render_target_cache,draw_extent_estimator,register_file,shader_interpreter,trace_writer}.cc
           src/xenia/ui/graphics_util.cc third_party/dxbc/DXBCChecksum.cpp)
MISC_SRCS=(src/xenia/cpu/lzx.cc third_party/mspack/logging.cc)
TP_CXX_SRCS=("$FMT/src/format.cc" "$FMT/src/os.cc"
             "$SNAPPY/snappy.cc" "$SNAPPY/snappy-sinksource.cc" "$SNAPPY/snappy-stubs-internal.cc")
MSPACK_C_SRCS=(third_party/mspack/lzxd.c third_party/mspack/system.c)

# compile <objdir> <c|c++> <flags...> -- <sources...>   (parallel, MAYHEM_JOBS at a time)
compile() {
  local objdir=$1 lang=$2; shift 2
  local flags=()
  while [ "$1" != "--" ]; do flags+=("$1"); shift; done; shift
  mkdir -p "$objdir"
  local pids=() src obj
  for src in "$@"; do
    obj="$objdir/$(echo "$src" | sed 's#^/##; s#[/.]#_#g').o"
    if [ "$lang" = c ]; then
      "$CC" "${flags[@]}" -c "$src" -o "$obj" &
    else
      "$CXX" "${flags[@]}" -c "$src" -o "$obj" &
    fi
    pids+=($!)
    if [ "${#pids[@]}" -ge "$MAYHEM_JOBS" ]; then wait "${pids[0]}"; pids=("${pids[@]:1}"); fi
  done
  for p in "${pids[@]}"; do wait "$p"; done
}

build_tree() {   # build_tree <objdir> <extra flags...>
  local objdir=$1; shift
  rm -rf "$objdir"
  compile "$objdir" c++ "${CXXSTD[@]}" "${DEFS[@]}" "${INCS[@]}" "$@" -- \
    "${BASE_SRCS[@]}" "${VFS_SRCS[@]}" "${GPU_SRCS[@]}" "${DXBC_SRCS[@]}" "${MISC_SRCS[@]}" "${TP_CXX_SRCS[@]}"
  # mspack's MSB-first bit reader builds values with `(i << 16) | j` on a signed int
  # (lzxd.c:468 and friends); with a high bit set that is a signed-shift UB report on
  # nearly every input, which stops the lzx target before it can explore anything.
  # Relax ONLY shift-base, ONLY for the mspack C files; ASan and the rest of UBSan
  # (incl. shift-exponent) stay halting.
  # XDBF's on-disk structs are #pragma pack(1) big-endian records (XbdfEntry puts a be<uint64_t>
  # at offset 2, XdbfSectionHeader is 14 bytes), read in place by design; every such member read
  # is a UBSan misaligned-load report, harmless on x86, that halts the xdbf target on any input
  # with one entry. Relax ONLY alignment, ONLY for xdbf_utils.cc; ASan and the rest of UBSan
  # stay halting.
  compile "$objdir" c++ "${CXXSTD[@]}" "${DEFS[@]}" "${INCS[@]}" "$@" -fno-sanitize=alignment -- \
    src/xenia/kernel/util/xdbf_utils.cc
  # Same for STFS: StfsHeader is a #pragma pack(1) struct of be<> members (volume_type sits at
  # 0x3A9), so ReadHeaderAndVerify (stfs_container_device.cc:184) halts with a misaligned load on
  # every package whose magic is valid. Relax ONLY alignment, ONLY for this file.
  compile "$objdir" c++ "${CXXSTD[@]}" "${DEFS[@]}" "${INCS[@]}" "$@" -fno-sanitize=alignment -- \
    src/xenia/vfs/devices/stfs_container_device.cc
  compile "$objdir" c -DHAVE_CONFIG_H -I"$SRC/third_party/mspack" "$@" -fno-sanitize=shift-base -- "${MSPACK_C_SRCS[@]}"
  rm -f "$objdir.a"
  ar rcs "$objdir.a" "$objdir"/*.o
}
LIBS=(-lpthread -ldl -lrt)

# 1) The project, instrumented (ASan+UBSan halting, DWARF 3).
# -fsanitize=fuzzer-no-link: SanCov on the project objects so the fuzzer sees their coverage.
FUZZ_FLAGS=($SANITIZER_FLAGS $DEBUG_FLAGS -O1)
COV_FLAGS=(-fsanitize=fuzzer-no-link)
build_tree "$OUT/fuzz" "${FUZZ_FLAGS[@]}" "${COV_FLAGS[@]}"

# 2) Harnesses: libFuzzer binary + standalone reproducer each.
"$CXX" "${FUZZ_FLAGS[@]}" -c "$SRC/mayhem/lsan_off.cc" -o "$OUT/lsan_off.o"
"$CC" $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$OUT/standalone_main.o"
TARGETS=(stfs disc_image shader_ucode shader_dxbc xdbf trace_reader texture_fetch pm4_packets lzx guest_path)
for t in "${TARGETS[@]}"; do
  h="$SRC/mayhem/harnesses/fuzz_$t.cc"
  "$CXX" "${CXXSTD[@]}" "${DEFS[@]}" "${INCS[@]}" "${FUZZ_FLAGS[@]}" "${COV_FLAGS[@]}" -c "$h" -o "$OUT/fuzz_$t.o"
  "$CXX" "${FUZZ_FLAGS[@]}" $LIB_FUZZING_ENGINE "$OUT/fuzz_$t.o" "$OUT/lsan_off.o" \
    "$OUT/fuzz.a" "${LIBS[@]}" -o "$SRC/fuzz_$t"
  "$CXX" "${FUZZ_FLAGS[@]}" "$OUT/fuzz_$t.o" "$OUT/standalone_main.o" "$OUT/lsan_off.o" \
    "$OUT/fuzz.a" "${LIBS[@]}" -o "$SRC/fuzz_$t-standalone"
done

# 3) Upstream's xenia-base + xenia-vfs Catch2 tests, with normal flags (the functional oracle).
# All of upstream's xenia-base-tests (base/testing/*.cc, as base/testing/premake5.lua builds them,
# threading_test.cc included) plus vfs_test.cc. test.sh applies upstream CI's three timer
# exclusions (.drone.star xenia_base_tests_filters, issue #2036).
TEST_FLAGS=(-O1 $COVERAGE_FLAGS)
build_tree "$OUT/test" "${TEST_FLAGS[@]}"
compile "$OUT/test-main" c++ "${CXXSTD[@]}" "${DEFS[@]}" "${INCS[@]}" "${TEST_FLAGS[@]}" \
  -DXE_TEST_SUITE_NAME='"xenia-tests"' -- \
  tools/build/src/test_suite_main.cc src/xenia/base/console_app_main_posix.cc \
  src/xenia/base/testing/utf8_test.cc src/xenia/base/testing/memory_test.cc \
  src/xenia/base/testing/chrono_test.cc src/xenia/base/testing/threading_test.cc \
  src/xenia/vfs/testing/vfs_test.cc
"$CXX" "${TEST_FLAGS[@]}" "$OUT/test-main"/*.o "$OUT/test.a" "${LIBS[@]}" -o "$OUT/xenia-tests"
echo "build.sh: done"
