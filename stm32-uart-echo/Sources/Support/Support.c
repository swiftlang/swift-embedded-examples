//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift open source project
//
// Copyright (c) 2024 Apple Inc. and the Swift project authors.
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
//
//===----------------------------------------------------------------------===//

#if defined(__arm__)

#include <stdint.h>
#include <stddef.h>

void *memset(void *b, int c, size_t len) {
  for (int i = 0; i < len; i++) {
    ((char *)b)[i] = c;
  }
  return b;
}

void *memcpy(void *restrict dst, const void *restrict src, size_t n) {
  for (int i = 0; i < n; i++) {
    ((char *)dst)[i] = ((char *)src)[i];
  }
  return dst;
}

// Runtime hooks needed by libswiftEmbeddedPlatformPOSIX.

void exit(int status) {
  (void)status;
  __builtin_trap();
}

// The platform library is built with the stack protector enabled.
uintptr_t __stack_chk_guard = 0xA5A5A5A5;

void __stack_chk_fail(void) {
  __builtin_trap();
}

// There is no entropy source in this example, so this is a deterministic
// xorshift sequence: stable from run to run and NOT suitable for security.
void arc4random_buf(void *buf, size_t nbytes) {
  static uint32_t state = 0x2545F491;
  for (size_t i = 0; i < nbytes; i++) {
    state ^= state << 13;
    state ^= state >> 17;
    state ^= state << 5;
    ((unsigned char *)buf)[i] = (unsigned char)state;
  }
}

extern void reset(void);

void interrupt(void) {
  while (1) {}
}

__attribute((used)) __attribute((section("__VECTORS,__text")))
void *vector_table[114] = {
  (void *)0x2000fffc, // initial SP
  (void *)((uintptr_t)reset - (0x20010000 - 0x08000000)), // Reset

  (void *)((uintptr_t)interrupt - (0x20010000 - 0x08000000)), // NMI
  (void *)((uintptr_t)interrupt - (0x20010000 - 0x08000000)), // HardFault
  (void *)((uintptr_t)interrupt - (0x20010000 - 0x08000000)), // MemManage
  (void *)((uintptr_t)interrupt - (0x20010000 - 0x08000000)), // BusFault
  (void *)((uintptr_t)interrupt - (0x20010000 - 0x08000000)), // UsageFault
  
  0 // NULL for all the other handlers
};

#endif
