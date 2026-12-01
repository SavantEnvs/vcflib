// libFuzzer harness: vcflib's core VCF parser through the public API used by every C++ tool.
// Input = a whole VCF file (header + records). Parses the header, then every record, and
// re-serialises each record (operator<<), exercising INFO/FORMAT/sample maps and type lookup.
#include <cstdint>
#include <sstream>
#include <string>
#include "Variant.h"

using namespace vcflib;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    std::string in(reinterpret_cast<const char *>(data), size);
    std::istringstream ss(in);
    VariantCallFile vcf;
    vcf.open(ss);
    if (!vcf.is_open()) return 0;
    Variant var(vcf);
    while (vcf.getNextVariant(var)) {
        std::ostringstream o;
        o << var;
        (void)var.getMaxReferencePos();
    }
    return 0;
}
