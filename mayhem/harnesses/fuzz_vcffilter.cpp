// libFuzzer harness: vcffilter's expression language (VariantFilter tokenizer, infix->prefix
// conversion, evaluator) applied to a VCF, as vcffilter.cpp's main does for -f (RECORD) and
// -g (SAMPLE) filters. Input = first line: "-f EXPR" (site filter, INFO fields) or "-g EXPR"
// (genotype filter, FORMAT fields), exactly as vcffilter's flags; remaining bytes: the VCF.
#include <cstdint>
#include <sstream>
#include <string>
#include <vector>
#include "Variant.h"

using namespace vcflib;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    std::string in(reinterpret_cast<const char *>(data), size);
    size_t nl = in.find('\n');
    if (nl == std::string::npos) return -1;
    std::string first = in.substr(0, nl);
    if (first.size() < 3 || first[0] != '-' || (first[1] != 'f' && first[1] != 'g') || first[2] != ' ')
        return -1;
    bool sample = first[1] == 'g';
    std::string expr = first.substr(3);
    std::istringstream ss(in.substr(nl + 1));
    VariantCallFile vcf;
    vcf.open(ss);
    if (!vcf.is_open()) return 0;
    VariantFilter filter(expr, sample ? VariantFilter::SAMPLE : VariantFilter::RECORD,
                         sample ? vcf.formatTypes : vcf.infoTypes);
    Variant var(vcf);
    while (vcf.getNextVariant(var)) {
        if (sample) {
            filter.removeFilteredGenotypes(var, false);
        } else {
            std::string s;
            (void)filter.passes(var, s);
            for (auto &alt : var.alt) {
                std::string a = alt;
                (void)filter.passes(var, s, a);
            }
        }
        std::ostringstream o;
        o << var;
    }
    return 0;
}
