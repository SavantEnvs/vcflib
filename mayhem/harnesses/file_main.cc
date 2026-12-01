// File-input driver for the harnesses whose code under test calls exit() on malformed input
// (vcflib's parser, src/Variant.cpp): one process per input, so an exit() is harmless.
// Reads the file named by argv[1] and runs the harness body once on its bytes. The harness TU
// is compiled with -DLLVMFuzzerTestOneInput=vcflib_harness_one for these binaries.
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>

extern "C" int vcflib_harness_one(const uint8_t *data, size_t size);

int main(int argc, char **argv) {
    if (argc < 2) { std::fprintf(stderr, "usage: %s FILE\n", argv[0]); return 2; }
    std::ifstream f(argv[1], std::ios::binary);
    if (!f) { std::perror(argv[1]); return 2; }
    std::string buf((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
    vcflib_harness_one(reinterpret_cast<const uint8_t *>(buf.data()), buf.size());
    return 0;
}
