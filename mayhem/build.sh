#!/usr/bin/env bash
#
# mayhem/build.sh — build surf go-fuzz harnesses as sanitized libFuzzer binaries.
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

SRC="${SRC:-/mayhem}"
cd "$SRC"

: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${SANITIZER_FLAGS=-fsanitize=address}"
: "${GO_DEBUG_FLAGS:=-g -gdwarf-3}"
export CGO_CFLAGS="${CGO_CFLAGS:+$CGO_CFLAGS }$GO_DEBUG_FLAGS"
export CGO_CXXFLAGS="${CGO_CXXFLAGS:+$CGO_CXXFLAGS }$GO_DEBUG_FLAGS"
export GO_DEBUG_FLAGS
: "${MAYHEM_JOBS:=$(nproc)}"
export CC CXX LIB_FUZZING_ENGINE SANITIZER_FLAGS MAYHEM_JOBS
export GOFLAGS="${GOFLAGS:--mod=mod}"
export GOPROXY="${GOPROXY:-file://$(go env GOMODCACHE)/cache/download,https://proxy.golang.org,direct}"

ANCHOR="${MAYHEM_DWARF3_ANCHOR:-/opt/mayhem-dwarf3-anchor/anchor.o}"

go version

# Go 1.23+ rejects old golang.org/x/net internal/socket links — bump for go-fuzz-build.
go get golang.org/x/net@v0.34.0 golang.org/x/sys@v0.29.0

go get github.com/dvyukov/go-fuzz/go-fuzz-dep
go get github.com/AdaLogics/go-fuzz-headers

mkdir -p "$SRC/mayhem-build"

build_target() {
  local harness_dir="$1"
  local target="$2"
  echo "=== building $target (go-fuzz-build -libfuzzer) ==="
  (
    cd "$SRC/$harness_dir"
    go-fuzz-build -libfuzzer -o "$SRC/mayhem-build/$target.a"
  )
  $CXX $SANITIZER_FLAGS $GO_DEBUG_FLAGS $LIB_FUZZING_ENGINE \
    "$ANCHOR" "$SRC/mayhem-build/$target.a" -o "/mayhem/$target"
  echo "built /mayhem/$target"

  $CC $SANITIZER_FLAGS $GO_DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" \
    -o "$SRC/mayhem-build/${target}_standalone.o"
  $CXX $SANITIZER_FLAGS $GO_DEBUG_FLAGS \
    "$SRC/mayhem-build/${target}_standalone.o" "$SRC/mayhem-build/$target.a" \
    -o "/mayhem/${target}-standalone"
  echo "built /mayhem/${target}-standalone"
}

build_target mayhem/fuzz_surf_awsu fuzz_surf_awsu
build_target mayhem/fuzz_surf_jsonutil fuzz_surf_jsonutil
build_target mayhem/fuzz_surf_proto fuzz_surf_proto

echo "build.sh complete"
