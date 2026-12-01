/* libFuzzer harness: vcflib's standalone C VCFv4.5 record validator (src/vcf-std.c, the code
 * behind vcfvalidate). Input is split on newlines; each line (NUL-terminated, no trailing
 * newline, as the API requires) is validated at the BASIC and DEEP levels. */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "vcf-std.h"

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    char *buf = malloc(size + 1);
    if (!buf) return 0;
    memcpy(buf, data, size);
    buf[size] = 0;
    char *line = buf;
    while (line && line <= buf + size) {
        char *nl = strchr(line, '\n');
        if (nl) *nl = 0;
        if (*line && *line != '#') {
            vcfstd_error err;
            char msg[512];
            if (vcfstd_validate_record_flags(line, VCFSTD_BASIC, &err) != 0)
                vcfstd_error_string(&err, msg, sizeof msg);
            if (vcfstd_validate_record_flags(line, VCFSTD_DEEP, &err) != 0)
                vcfstd_error_string(&err, msg, sizeof msg);
        }
        line = nl ? nl + 1 : NULL;
    }
    free(buf);
    return 0;
}
