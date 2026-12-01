# hapLrt: infinite loop in haplotype block extension

`hapLrt -y GT -t 0 -b 1,2 -f hang-scaffold612-mini.vcf` never terminates (also `samples/test-multi.vcf`).

Cause: `src/hapLrt.cpp`, the `while(len < smax)` loop that extends a matching haplotype block.
When both iterators reach the ends of the window (`citB == cBeg` and `citE == cEnd-1`) while
`len < smax`, `to_add` stays 0 and `len` never grows, so the loop spins forever (CPU-bound DoS).

Fix: `if (to_add == 0) break;` after the two extension steps.
