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

// The names of the entry points come from SwiftPlatform.
// swift-format-ignore-file: AlwaysUseLowerCamelCase

import SwiftPlatform

// The Pico SDK C library provides aligned_alloc and free, so back the
// Embedded Swift allocator with them.
@implementation @c
public func _swift_allocate(
  _ alignment: Int, _ size: Int, _ flags: SwiftAllocateFlags
) -> UnsafeMutableRawPointer? {
  guard let pointer = aligned_alloc(size_t(alignment), size_t(size)) else {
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

// FIXME: document
@_cdecl("swift_isEscapingClosureAtFileLocation")
func swift_isEscapingClosureAtFileLocation(
  object: UnsafeRawPointer,
  filename: UnsafePointer<CUnsignedChar>,
  filenameLength: Int32,
  line: Int32,
  column: Int32,
  type: UInt
) -> Bool {
  false
}
