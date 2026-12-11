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

// The names of the entry points come from SwiftPlatform.
// swift-format-ignore-file: AlwaysUseLowerCamelCase

import SwiftPlatform

@_extern(c, "posix_memalign")
private func posix_memalign(
  _ memptr: UnsafeMutablePointer<UnsafeMutableRawPointer?>,
  _ alignment: Int,
  _ size: Int
) -> CInt

@_extern(c, "free")
private func free(_ pointer: UnsafeMutableRawPointer?)

@implementation @c
public func _swift_allocate(
  _ alignment: Int, _ size: Int, _ flags: SwiftAllocateFlags
) -> UnsafeMutableRawPointer? {
  var pointer: UnsafeMutableRawPointer?
  guard posix_memalign(&pointer, alignment, size) == 0, let pointer else {
    return nil
  }
  if flags.contains(.zeroMemory) {
    pointer.initializeMemory(as: UInt8.self, repeating: 0, count: size)
  }
  return pointer
}

@implementation @c
public func _swift_deallocate(
  _ pointer: UnsafeMutableRawPointer, _ alignment: Int, _ size: Int,
  _ flags: SwiftDeallocFlags
) {
  free(pointer)
}
