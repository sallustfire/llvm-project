#!/bin/bash
# usage: verify.sh <llvm-src> <fixed|old-guard|main>
set -euo pipefail
SRC=$1; VARIANT=$2; BUILD=$PWD/build; F=compiler-rt/lib/builtins/truncxfhf2.c
OS=$(uname -s)

echo "=== host"; uname -a
EXTRA=()
if [ "$OS" = Darwin ]; then
  sw_vers; sysctl -n machdep.cpu.brand_string
  echo "sysctl.proc_translated (1 = Rosetta): $(sysctl -n sysctl.proc_translated 2>/dev/null || echo 'not present, so native')"
  EXTRA=(-DCOMPILER_RT_ENABLE_IOS=OFF -DCOMPILER_RT_ENABLE_WATCHOS=OFF
         -DCOMPILER_RT_ENABLE_TVOS=OFF -DCOMPILER_RT_ENABLE_XROS=OFF
         -DDARWIN_osx_ARCHS=x86_64 -DDARWIN_osx_BUILTIN_ARCHS=x86_64)
fi
clang --version

echo "=== source: $VARIANT"
git -C "$SRC" log -1 --format='%H %s'
case $VARIANT in
  fixed) ;;
  old-guard) sed -i.bak 's/defined(CRT_HAS_128BIT)/defined(CRT_HAS_TF_MODE)/' "$SRC/$F"; rm "$SRC/$F.bak" ;;
  main) git -C "$SRC" show "HEAD~1:$F" > "$SRC/$F.new"; mv "$SRC/$F.new" "$SRC/$F" ;;
  *) echo "unknown variant"; exit 2 ;;
esac
git -C "$SRC" --no-pager diff -- "$F"
if [ "$VARIANT" != fixed ] && git -C "$SRC" diff --quiet -- "$F"; then echo "variant not applied"; exit 2; fi

echo "=== build"
cmake -G Ninja -S "$SRC/runtimes" -B "$BUILD" \
  -DLLVM_ENABLE_RUNTIMES=compiler-rt -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
  -DCOMPILER_RT_BUILD_SANITIZERS=OFF -DCOMPILER_RT_BUILD_XRAY=OFF \
  -DCOMPILER_RT_BUILD_LIBFUZZER=OFF -DCOMPILER_RT_BUILD_PROFILE=OFF \
  -DCOMPILER_RT_BUILD_MEMPROF=OFF -DCOMPILER_RT_BUILD_ORC=OFF \
  -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF -DCOMPILER_RT_INCLUDE_TESTS=ON \
  -DLLVM_EXTERNAL_LIT="$(command -v lit)" \
  -DPython3_EXECUTABLE="$(command -v python3)" \
  ${TOOLS:+-DLLVM_TOOLS_BINARY_DIR="$TOOLS"} ${EXTRA[@]+"${EXTRA[@]}"} ${CMAKE_EXTRA:-}
ninja -C "$BUILD" builtins

echo "=== truncxfhf2_test ($VARIANT)"
SUITE=$(dirname "$(find "$BUILD/compiler-rt/test/builtins/Unit" -name lit.site.cfg.py | head -1)")
rc=0; lit -a "$SUITE" --filter 'truncxfhf2_test' > lit.log 2>&1 || rc=$?
cat lit.log

echo "=== disassembly of ___truncxfhf2 in the linked test executable"
EXE=$SUITE/Output/truncxfhf2_test.c.tmp
file "$EXE"
nm "$EXE" | grep truncxfhf2
if [ "$OS" = Darwin ]; then xcrun objdump --disassemble-symbols=___truncxfhf2 --no-show-raw-insn "$EXE" > fn.s
else llvm-objdump --disassemble-symbols=__truncxfhf2 --no-show-raw-insn "$EXE" > fn.s; fi
cat fn.s
[ "$(wc -l < fn.s)" -gt 10 ] || { echo "function body not found"; exit 1; }
# fstps is the 32-bit store that rounds to float. fldt and fstpt move the full
# 80-bit value and lose nothing, so they are fine.
FSTPS=$(grep -cE '[[:space:]]fstps' fn.s || true); echo "fstps in __truncxfhf2: $FSTPS"

echo "=== verdict"
# lit also exits 0 for a skipped test, so require an explicit PASS, or a FAIL
# caused by a wrong conversion result rather than by a build problem.
need() { echo "check: $1"; shift; "$@" || { echo "VERDICT: FAILED"; exit 1; }; }
if [ "$VARIANT" = fixed ]; then
  need "test passes" grep -q '^PASS: .*truncxfhf2_test' lit.log
  need "no fstps" test "$FSTPS" -eq 0
else
  need "test fails" grep -q '^FAIL: .*truncxfhf2_test' lit.log
  need "it fails on a wrong result" grep -q 'error in test__truncxfhf2' lit.log
  need "fstps present" test "$FSTPS" -gt 0
fi
echo "VERDICT: as expected for $VARIANT"
