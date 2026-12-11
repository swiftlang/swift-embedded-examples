//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift open source project
//
// Copyright (c) 2026 Apple Inc. and the Swift project authors.
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
//
//===----------------------------------------------------------------------===//

#include <errno.h>
#include <malloc.h>
#include <stddef.h>
#include <stdlib.h>

// The Embedded Swift platform library allocates through posix_memalign, which
// the Arm GNU newlib does not provide. Forward to newlib's memalign.
int posix_memalign(void **memptr, size_t alignment, size_t size) {
  if (alignment < sizeof(void *) || (alignment & (alignment - 1)) != 0) {
    return EINVAL;
  }
  void *p = memalign(alignment, size);
  if (!p) {
    return ENOMEM;
  }
  *memptr = p;
  return 0;
}
