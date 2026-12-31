// RUN: %clang_builtins %s %librt -o %t && %run %t
// REQUIRES: librt_has_truncxfbf2

#include <stdio.h>

#include "fp_test.h"

#if defined(CRT_HAS_128BIT) && __LDBL_MANT_DIG__ == 64 && defined(__x86_64__)

__bf16 __truncxfbf2(xf_float f);

int test_truncxfbf2(uint16_t inputHi, uint64_t inputLo, uint16_t e) {
  xf_float a = F80FromRep80(inputHi, inputLo);
  __bf16 x = __truncxfbf2(a);
  uint16_t rep;
  memcpy(&rep, &x, sizeof(rep));
  int ret = rep != e;
  if (ret) {
    printf("error in test__truncxfbf2(%La) = %#.4x, "
           "expected %#.4x\n",
           a, rep, e);
  }
  return ret;
}

int main() {
  // 1
  if (test_truncxfbf2(UINT16_C(0x3fff), UINT64_C(0x8000000000000000),
                      UINT16_C(0x3f80)))
    return 1;

  // -2
  if (test_truncxfbf2(UINT16_C(0xc000), UINT64_C(0x8000000000000000),
                      UINT16_C(0xc000)))
    return 1;

  // 1 + 2^-8, a midpoint, rounds down to even
  if (test_truncxfbf2(UINT16_C(0x3fff), UINT64_C(0x8080000000000000),
                      UINT16_C(0x3f80)))
    return 1;

  // 1 + 2^-7 + 2^-8, a midpoint, rounds up to even
  if (test_truncxfbf2(UINT16_C(0x3fff), UINT64_C(0x8180000000000000),
                      UINT16_C(0x3f82)))
    return 1;

  // 1 + 2^-8 + 2^-40, just above a midpoint
  if (test_truncxfbf2(UINT16_C(0x3fff), UINT64_C(0x8080000000800000),
                      UINT16_C(0x3f81)))
    return 1;

  // 1 + 2^-7 + 2^-8 - 2^-40, just below a midpoint
  if (test_truncxfbf2(UINT16_C(0x3fff), UINT64_C(0x817fffffff800000),
                      UINT16_C(0x3f81)))
    return 1;

  // Largest finite value
  if (test_truncxfbf2(UINT16_C(0x407e), UINT64_C(0xff00000000000000),
                      UINT16_C(0x7f7f)))
    return 1;

  // Just below the midpoint between the largest finite value and 2^128
  if (test_truncxfbf2(UINT16_C(0x407e), UINT64_C(0xff7fffffffffffff),
                      UINT16_C(0x7f7f)))
    return 1;

  // The midpoint between the largest finite value and 2^128
  if (test_truncxfbf2(UINT16_C(0x407e), UINT64_C(0xff80000000000000),
                      UINT16_C(0x7f80)))
    return 1;

  // 2^128, the smallest power of two out of range
  if (test_truncxfbf2(UINT16_C(0x407f), UINT64_C(0x8000000000000000),
                      UINT16_C(0x7f80)))
    return 1;

  // -2^1024, far out of range
  if (test_truncxfbf2(UINT16_C(0xc3ff), UINT64_C(0x8000000000000000),
                      UINT16_C(0xff80)))
    return 1;

  // 2^-133, the smallest subnormal
  if (test_truncxfbf2(UINT16_C(0x3f7a), UINT64_C(0x8000000000000000),
                      UINT16_C(0x0001)))
    return 1;

  // 2^-134, the midpoint between zero and the smallest subnormal
  if (test_truncxfbf2(UINT16_C(0x3f79), UINT64_C(0x8000000000000000),
                      UINT16_C(0x0000)))
    return 1;

  // 2^-134 + 2^-197, just above that midpoint
  if (test_truncxfbf2(UINT16_C(0x3f79), UINT64_C(0x8000000000000001),
                      UINT16_C(0x0001)))
    return 1;

  // Zero
  if (test_truncxfbf2(UINT16_C(0x0000), UINT64_C(0x0), UINT16_C(0x0000)))
    return 1;

  // Negative zero
  if (test_truncxfbf2(UINT16_C(0x8000), UINT64_C(0x0), UINT16_C(0x8000)))
    return 1;

  // Positive infinity
  if (test_truncxfbf2(UINT16_C(0x7fff), UINT64_C(0x8000000000000000),
                      UINT16_C(0x7f80)))
    return 1;

  // Negative infinity
  if (test_truncxfbf2(UINT16_C(0xffff), UINT64_C(0x8000000000000000),
                      UINT16_C(0xff80)))
    return 1;

  // NaN
  if (test_truncxfbf2(UINT16_C(0x7fff), UINT64_C(0xc000000000000000),
                      UINT16_C(0x7fc0)))
    return 1;

  return 0;
}

#else

int main() {
  printf("skipped\n");
  return 0;
}

#endif
