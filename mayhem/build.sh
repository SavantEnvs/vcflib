#!/usr/bin/env bash
# mayhem/build.sh — vcflib: sanitized AFL build of libvcflib and its CLI tools (fuzz targets),
# two AFL file-input harnesses, one libFuzzer harness (+ -standalone reproducer), and a clean build for mayhem/test.sh.
# Re-runnable and offline: every dependency is an apt -dev package or a checked-out submodule.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS
cd "$SRC"

# build/ is gitignored upstream, so `git clean -ffdX` removes all of this.
FUZZ=build/fuzz ; ORACLE=build/oracle ; OUT=build/fuzzers
mkdir -p "$FUZZ" "$ORACLE" "$OUT"

# upstream's CMake force-enables IPO/LTO when supported; clang's LTO needs lld.
LD_FLAGS="-fuse-ld=lld"
# libFuzzer (vcf-std-validate only): SanCov on the fuzzed code too
FFLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link"

# LeakSanitizer off at build time (linked into every fuzz binary and CLI tool).
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o "$OUT/lsan_off.o"

# 1) the project, AFL-instrumented (custom build type "Fuzz": upstream adds no -O/-march for it).
# Every vcflib target except vcf-std-validate is a file-input program: vcflib's parser and filter
# evaluator call exit() on malformed input (src/Variant.cpp), so they cannot be in-process libFuzzer
# targets. They are built with afl-clang-fast (Mayhemfile `afl: true`) so Mayhem gets real edge
# coverage; an uninstrumented-engine raw target put mayhem-fuzz in a restart loop (rc 254, 0 edges).
# afl-clang-fast handles upstream's forced IPO/LTO (needs lld). AFL binaries are their own reproducers.
AFL_CC=afl-clang-fast ; AFL_CXX=afl-clang-fast++
export AFL_QUIET=1
AFLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS"
CC=$AFL_CC CXX=$AFL_CXX cmake -S . -B "$FUZZ" -DCMAKE_BUILD_TYPE=Fuzz -DBUILD_DOC=OFF -DBUILD_STATIC_LIBS=ON \
    -DCMAKE_C_FLAGS="-O1 $AFLAGS" -DCMAKE_CXX_FLAGS="-O1 $AFLAGS" \
    -DCMAKE_EXE_LINKER_FLAGS="$LD_FLAGS $SRC/$OUT/lsan_off.o"
cmake --build "$FUZZ" -j"$MAYHEM_JOBS"

# 2) the two library harnesses as AFL file-input programs: the harness TU (entry point renamed) plus
# mayhem/harnesses/file_main.cc, one process per input.
INC="-Isrc -Icontrib/fastahack -Icontrib/intervaltree -Icontrib/smithwaterman -Icontrib/filevercmp \
     -Icontrib/tabixpp -Icontrib/c-progress-bar -Iinclude -I/usr/include/wfa2lib"
LIBS="$FUZZ/libvcflib.a -lhts -lwfa2 -lz -lbz2 -llzma -lpthread -fopenmp -lm"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$OUT/standalone_main.o"
$AFL_CXX -O1 $AFLAGS -std=c++17 -c mayhem/harnesses/file_main.cc -o "$OUT/file_main.o"
for p in "fuzz_variant variant_parse" "fuzz_vcffilter vcffilter_expr"; do
  set -- $p
  $AFL_CXX -O1 $AFLAGS -std=c++17 -DNO_ZIG=1 -DLLVMFuzzerTestOneInput=vcflib_harness_one $INC \
      -c mayhem/harnesses/$1.cpp -o "$OUT/$2.o"
  $AFL_CXX $AFLAGS $LD_FLAGS "$OUT/$2.o" "$OUT/file_main.o" "$OUT/lsan_off.o" $LIBS -o "$OUT/$2"
done
# vcf-std is self-contained C: compile it straight into the harness
$CC -O1 $FFLAGS $LIB_FUZZING_ENGINE -Isrc mayhem/harnesses/fuzz_vcfstd.c src/vcf-std.c \
    "$OUT/lsan_off.o" -o "$OUT/fuzz_vcfstd"
$CC -O1 $FFLAGS -Isrc mayhem/harnesses/fuzz_vcfstd.c src/vcf-std.c "$OUT/standalone_main.o" \
    "$OUT/lsan_off.o" -o "$OUT/fuzz_vcfstd-standalone" -lstdc++

# 3) the test suite's binaries with upstream's normal flags (no sanitizer, no SanCov)
cmake -S . -B "$ORACLE" -DCMAKE_BUILD_TYPE=RelWithDebInfo -DBUILD_DOC=OFF -DBUILD_STATIC_LIBS=ON \
    -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS" \
    -DCMAKE_EXE_LINKER_FLAGS="$LD_FLAGS $COVERAGE_FLAGS"
cmake --build "$ORACLE" -j"$MAYHEM_JOBS"
