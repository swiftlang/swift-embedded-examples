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

// The allocation entry points of the Embedded Swift platform layer.
//
// Select one heap trait:
//
// - `NoHeap` (default): no allocator; supply `_swift_allocate` and
//   `_swift_deallocate` yourself (or leave undefined to forbid allocation).
// - `StaticHeap`: K&R free-list allocator on a static 2 KiB heap.
// - `LinkerHeap`: K&R free-list allocator on `__heap_start`..`__heap_end`.
// - `C11Heap`: forwards to C11 `aligned_alloc` and `free`.
// - `POSIXHeap`: forwards to POSIX `posix_memalign` and `free`.
//
// K&R free-list notes (Kernighan and Ritchie, "The C Programming Language",
// section 8.7):
//
// - Memory is in blocks. Each block starts with a header and has a size that
//   is a whole number of headers ("units").
// - The free blocks are in a circular list, in address order. Allocation
//   takes the first free block that is large enough, from its end.
// - Deallocation puts the block back in the list, and merges it with the
//   free blocks immediately before and after it.
// - There is no `morecore`: on first use, the heap becomes a sentinel block
//   of size zero and one large free block.
// - When the requested alignment is larger than a unit's alignment, the start
//   of the block moves down to an aligned address; the front stays free and
//   the block keeps the trailing space.

// The names of the entry points come from SwiftPlatform.
// swift-format-ignore-file: AlwaysUseLowerCamelCase

// Only one heap trait may be enabled at a time; enabling more than one
// produces an invalid redeclaration error.
#if NoHeap
private enum HeapTrait {}
#endif
#if StaticHeap
private enum HeapTrait {}
#endif
#if LinkerHeap
private enum HeapTrait {}
#endif
#if C11Heap
private enum HeapTrait {}
#endif
#if POSIXHeap
private enum HeapTrait {}
#endif

#if StaticHeap || LinkerHeap

import SwiftPlatform

/// The header of a block.
private struct Header {
  /// The next free block.
  ///
  /// Only a free block uses this value.
  var next: UnsafeMutablePointer<Header>
  /// The size of the block in units, including this header.
  var size: Int
}

#if StaticHeap
/// Static 2 KiB heap storage.
///
/// Stored as nested plain structs rather than `InlineArray` so `-Onone` builds
/// initialize it statically without calling `swift_once` (which requires
/// atomic compare-and-exchange unavailable on armv6m).
private struct Heap64 {
  var w0: UInt64 = 0
  var w1: UInt64 = 0
  var w2: UInt64 = 0
  var w3: UInt64 = 0
  var w4: UInt64 = 0
  var w5: UInt64 = 0
  var w6: UInt64 = 0
  var w7: UInt64 = 0
}

private struct Heap512 {
  var b0 = Heap64()
  var b1 = Heap64()
  var b2 = Heap64()
  var b3 = Heap64()
  var b4 = Heap64()
  var b5 = Heap64()
  var b6 = Heap64()
  var b7 = Heap64()
}

private struct Heap2048 {
  var b0 = Heap512()
  var b1 = Heap512()
  var b2 = Heap512()
  var b3 = Heap512()
}

nonisolated(unsafe) private var heap = Heap2048()
#elseif LinkerHeap
@_extern(c, "__heap_start")
nonisolated(unsafe) private var __heap_start: UInt8

@_extern(c, "__heap_end")
nonisolated(unsafe) private var __heap_end: UInt8
#endif

/// The free block where the next search starts, or `nil` before first use.
nonisolated(unsafe) private var freeList: UnsafeMutablePointer<Header>? = nil

/// The size of the heap in bytes, or zero before first use.
nonisolated(unsafe) private var heapSize = 0

/// Makes the heap into a sentinel block and one large free block.
///
/// - Returns: The sentinel block, or `nil` if the region is too small.
private func makeFreeList() -> UnsafeMutablePointer<Header>? {
  let start: UnsafeMutableRawPointer
  let count: Int
  #if StaticHeap
  start = withUnsafeMutablePointer(to: &heap) {
    UnsafeMutableRawPointer($0)
  }
  count = MemoryLayout<Heap2048>.size
  #elseif LinkerHeap
  start = withUnsafeMutablePointer(to: &__heap_start) {
    UnsafeMutableRawPointer($0)
  }
  let end = withUnsafeMutablePointer(to: &__heap_end) {
    UnsafeMutableRawPointer($0)
  }
  count = end - start
  #endif

  // Align the first header, because the heap may only be byte aligned.
  let first = start.alignedUp(for: Header.self)
  let units = (count - (first - start)) / MemoryLayout<Header>.stride
  guard units >= 2 else { return nil }

  let sentinel = first.bindMemory(to: Header.self, capacity: units)
  let block = sentinel + 1
  block.initialize(to: Header(next: sentinel, size: units - 1))
  sentinel.initialize(to: Header(next: block, size: 0))
  heapSize = count
  return sentinel
}

@implementation @c
public func _swift_allocate(
  _ alignment: Int, _ size: Int, _ flags: SwiftAllocateFlags
) -> UnsafeMutableRawPointer? {
  let start: UnsafeMutablePointer<Header>
  if let existing = freeList {
    start = existing
  } else if let created = makeFreeList() {
    freeList = created
    start = created
  } else {
    return nil
  }

  // A larger request can never fit, and the unit count below must not
  // overflow.
  guard size <= heapSize else { return nil }
  let unit = MemoryLayout<Header>.stride
  // The data of a block starts after its header.
  let units = (size + unit - 1) / unit + 1

  var previous = start
  var block = previous.pointee.next
  while true {
    // The last position for the header, so that the data is aligned and fits
    // in the block.
    let end = block + block.pointee.size
    let data = UnsafeMutableRawPointer(end - units + 1)
      .alignedDown(toMultipleOf: alignment)
    let header = data.assumingMemoryBound(to: Header.self) - 1

    if header >= block {
      if header == block {
        // The block fits: remove it from the list.
        previous.pointee.next = block.pointee.next
      } else {
        // Allocate the end of the block. The front stays free.
        block.pointee.size = header - block
      }
      header.pointee.size = end - header
      freeList = previous

      if flags.contains(.zeroMemory) {
        data.initializeMemory(as: UInt8.self, repeating: 0, count: size)
      }
      return data
    }

    if block == start {
      // The search went around the list, and no free block is large enough.
      return nil
    }
    previous = block
    block = block.pointee.next
  }
}

@implementation @c
public func _swift_deallocate(
  _ pointer: UnsafeMutableRawPointer, _ alignment: Int, _ size: Int,
  _ flags: SwiftDeallocFlags
) {
  // Only memory from `_swift_allocate` comes here, so the list exists.
  guard var previous = freeList else { return }
  let block = pointer.assumingMemoryBound(to: Header.self) - 1

  // Find the free blocks before and after the block, in address order.
  while !(block > previous && block < previous.pointee.next) {
    // At the end of the list, the block is after the last free block or
    // before the first free block.
    if previous >= previous.pointee.next
      && (block > previous || block < previous.pointee.next)
    {
      break
    }
    previous = previous.pointee.next
  }

  // Merge with the next free block.
  let next = previous.pointee.next
  if block + block.pointee.size == next {
    block.pointee.size += next.pointee.size
    block.pointee.next = next.pointee.next
  } else {
    block.pointee.next = next
  }

  // Merge with the previous free block.
  if previous + previous.pointee.size == block {
    previous.pointee.size += block.pointee.size
    previous.pointee.next = block.pointee.next
  } else {
    previous.pointee.next = block
  }
  freeList = previous
}

#elseif C11Heap

import SwiftPlatform

@_extern(c, "aligned_alloc")
private func aligned_alloc(_ alignment: Int, _ size: Int)
  -> UnsafeMutableRawPointer?

@_extern(c, "free")
private func free(_ pointer: UnsafeMutableRawPointer?)

@implementation @c
public func _swift_allocate(
  _ alignment: Int, _ size: Int, _ flags: SwiftAllocateFlags
) -> UnsafeMutableRawPointer? {
  // C11 requires `size` to be a multiple of `alignment`.
  let roundedSize = (size + alignment - 1) & ~(alignment - 1)
  guard let pointer = aligned_alloc(alignment, roundedSize) else {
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

#elseif POSIXHeap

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

#endif
