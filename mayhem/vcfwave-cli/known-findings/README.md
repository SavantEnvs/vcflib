# vcfwave: misaligned 64-bit load in MurmurHash3 (UBSan)

`vcfwave --quiet -t 1 -L 1000 ubsan-misaligned-murmur3.vcf` (upstream `samples/inversion.vcf`) stops with
`src/murmur3.cpp:254:19: runtime error: load of misaligned address ... for type 'const uint64_t'`.

Cause: the inversion k-mer sketch hashes k-mers at arbitrary string offsets and MurmurHash3's
`getblock64` casts the byte pointer to `const uint64_t*`. Undefined behaviour (and a fault on strict
alignment targets). Fix: read blocks with `memcpy` into a local `uint64_t`.
