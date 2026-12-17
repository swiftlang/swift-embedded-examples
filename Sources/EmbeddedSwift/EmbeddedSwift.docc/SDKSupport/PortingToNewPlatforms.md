# Bringing Embedded Swift to a new platform

Implement the small set of runtime entry points that Embedded Swift expects from any platform, hosted or baremetal.

## Overview

A _platform_  is anything from a couple of hand-written functions in a single-file baremetal program, up to a full SDK or RTOS. What every platform has in common is that it supplies the low-level functions that the Embedded Swift compiler and standard library call into whenever a program uses a feature that needs help from the outside world, such as allocating memory, calling `print()`, or creating a `Mutex`.

If your target already has these functions available, either because it exposes an existing C SDK or because your toolchain already ships a matching shim (see "Reuse the built-in shims" below), see <doc:IntegratingWithPlatforms> and <doc:Baremetal> instead: they describe how to connect Swift code to an *existing* SDK, or how to write the startup code and register access for a *specific* board, on top of the layer described here.

Recent Swift toolchains formalize this contract as the **Swift Platform Abstraction Layer (PAL)**, exposed as the built-in `SwiftPlatform` module (`import SwiftPlatform`, backed by the `SwiftPlatform/*.h` headers in the toolchain). None of its entry points are required unconditionally: the linker only pulls in the functions your program actually exercises, so a program that never allocates on the heap doesn't need `_swift_allocate`, and a program that never creates a mutex doesn't need `_swift_mutex_*`.

## Reuse an existing platform implementation

Because every entry point is a plain C-ABI function declared in `SwiftPlatform`, you rarely need to write all of them from scratch. You have two ready-made options:

### Option 1: Use the `EmbeddedPlatform` target in this repository

This repository ships an `EmbeddedPlatform` SwiftPM library (`Sources/EmbeddedPlatform`) written in Swift using `import SwiftPlatform` and `@implementation @c`. It implements console output (via `putchar`), error reporting, random numbers, single-context mutexes, TLS, and exit, with five mutually exclusive Package Traits for heap allocation:

- `NoHeap` *(default)*: defines no allocator, so unexpected heap allocations fail to link (or you can provide your own `_swift_allocate` / `_swift_deallocate`).
- `StaticHeap`: K&R free-list allocator on a static 2 KiB buffer, for baremetal targets with no C library.
- `LinkerHeap`: K&R free-list allocator over `__heap_start`..`__heap_end` linker symbols.
- `C11Heap`: forwards to C11 `aligned_alloc` and `free` (e.g. Pico SDK / Zephyr picolibc).
- `POSIXHeap`: forwards to POSIX `posix_memalign` and `free` (e.g. NuttX, ESP-IDF).

In a SwiftPM package, add a dependency with the heap trait you need:

```swift
dependencies: [
  .package(name: "swift-embedded-examples", path: "..", traits: ["StaticHeap"]),
]
```

In a CMake project (such as Pico SDK, Zephyr, or ESP-IDF), use `Tools/CMake/SwiftPM.cmake` to import `EmbeddedPlatform` directly from `Package.swift`:

```cmake
include(${CMAKE_CURRENT_LIST_DIR}/../Tools/CMake/SwiftPM.cmake)
swift_package_dependency(
    PATH "${CMAKE_CURRENT_LIST_DIR}/.."
    TRAITS C11Heap
)
target_link_libraries(app PRIVATE swift-embedded-examples::EmbeddedPlatform)
```

### Option 2: Link the toolchain's prebuilt static libraries

The Swift toolchain also ships prebuilt static libraries under `usr/lib/swift/embedded/<triple>/` (built from [`stdlib/public/EmbeddedPlatform`](https://github.com/swiftlang/swift/tree/main/stdlib/public/EmbeddedPlatform)) that you can link directly:

- `libswiftEmbeddedPlatformPOSIX.a` (`-lswiftEmbeddedPlatformPOSIX`): implements allocation, randomness, console output, error reporting, and exit on top of `posix_memalign`, `free`, `arc4random_buf`, `putchar`, and `exit`.
- `libswiftEmbeddedPlatformSingleThreaded.a` (`-lswiftEmbeddedPlatformSingleThreaded`): implements mutexes, stdout locking, and TLS for a single execution context with no real locking.
- `libswiftEmbeddedPlatformMultiThreadedPOSIX.a` (`-lswiftEmbeddedPlatformMultiThreadedPOSIX`): implements mutexes and TLS on top of `pthread_mutex_t` and `pthread_key_t`.
- `libswiftEmbeddedPlatformMultiThreadedDarwin.a` (`-lswiftEmbeddedPlatformMultiThreadedDarwin`): implements mutexes on top of `os_unfair_lock` / `pthread_mutex_t` for Darwin targets.

These libraries are independent, so you can mix and match them on your link line (for example, `-lswiftEmbeddedPlatformPOSIX -lswiftEmbeddedPlatformSingleThreaded`).

If your platform doesn't fit either option — because it lacks a POSIX/C11 libc, or needs a custom threading or logging model — implement the entry points yourself as described below.

## Implement entry points in Swift or in C

The recommended way to implement platform entry points is directly in Swift using `import SwiftPlatform` and `@implementation @c`. The compiler checks every function signature against the toolchain's `SwiftPlatform` headers and exports the C symbol directly, without needing a bridging header:

```swift
import SwiftPlatform

@implementation @c
public func _swift_exit(_ code: CInt) -> Never {
  while true {}
}
```

If you prefer C (or need to call C macros directly), you can also define any of these functions in a `.c` file matching the declarations in `<toolchain>/usr/include/SwiftPlatform/` and link it into your firmware.

## Provide memory allocation

`_swift_allocate(alignment:size:flags:)` and `_swift_deallocate(pointer:alignment:size:flags:)` back every heap allocation Embedded Swift performs implicitly (class instances, copy-on-write buffers for `Array`/`Dictionary`/`Set`/`String`) and explicitly (`UnsafeMutablePointer.allocate`). When `flags.contains(.zeroMemory)` is true, return zeroed memory. `_swift_typedAllocate` and `_swift_typedDeallocate` can forward directly to `_swift_allocate` and `_swift_deallocate` unless you implement type-segregated heaps:

```swift
import SwiftPlatform

@_extern(c, "posix_memalign")
private func posix_memalign(
  _ memptr: UnsafeMutablePointer<UnsafeMutableRawPointer?>,
  _ alignment: Int, _ size: Int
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
```

## Provide console output

`_swift_writeToStandardOutput(chars:count:)` (along with `_swift_lockStandardOutput()` and `_swift_unlockStandardOutput()`) is only needed if you use `print()` or `debugPrint()`. It receives a buffer of UTF-8 bytes (not null-terminated) and returns the number of bytes written:

```swift
import SwiftPlatform

@_extern(c, "putchar")
private func putchar(_ character: CInt) -> CInt

@implementation @c
public func _swift_lockStandardOutput() {}

@implementation @c
public func _swift_unlockStandardOutput() {}

@implementation @c
public func _swift_writeToStandardOutput(
  _ chars: UnsafePointer<UInt8>?, _ count: Int
) -> Int {
  guard let chars else { return 0 }
  for index in 0..<count {
    _ = putchar(CInt(chars[index]))
  }
  return count
}
```

## Provide randomness

`_swift_generateRandom(buffer:nbytes:)` is only needed if your program uses `SystemRandomNumberGenerator`, the default random source behind `shuffle()` and friends. It's encouraged to use a cryptographically secure source but isn't required to; it can typically forward to a hardware RNG or `arc4random_buf` where available.

`_swift_generateRandomHashSeed(buffer:nbytes:)` is a separate entry point that seeds the hashing used by `Set` and `Dictionary`. It doesn't need to be cryptographically secure, and can even return a fixed value if you want deterministic hashing.

## Provide mutexes

`_swift_mutex_init`, `_swift_mutex_destroy`, `_swift_mutex_lock`, `_swift_mutex_unlock`, and `_swift_mutex_tryLock` are only needed if you use `Synchronization.Mutex`. The caller allocates the storage for you — at least `EMBEDDED_SWIFT_MUTEX_NUM_WORDS` pointer-sized words (8 by default; override with `-Xcc -DEMBEDDED_SWIFT_MUTEX_NUM_WORDS=<n>` if your mutex representation needs more) — and hands it to `_swift_mutex_init` along with a `.checked` flag to opt into misuse diagnostics.

A separate `_swift_mutexRecursive_init`, `_swift_mutexRecursive_destroy`, `_swift_mutexRecursive_lock`, and `_swift_mutexRecursive_unlock` family backs reentrant locking, i.e. a mutex that the same execution context can acquire more than once without deadlocking. Its storage is sized independently, by `EMBEDDED_SWIFT_MUTEX_RECURSIVE_NUM_WORDS`. `Synchronization.Mutex` only needs the non-recursive family; the recursive functions are currently used internally by the Concurrency library, so you can skip them unless you're also bringing up Concurrency support.

If your program is single-threaded and never preempted, you don't need a real lock at all: it's enough to track whether the mutex is currently held and trap on misuse, which is exactly what the standard library's single-threaded shim does. If you do have real concurrency, implement these on top of whatever your platform provides — a hardware spinlock, an RTOS mutex, or `pthread_mutex_t` on a POSIX-like target.

## Provide thread-local storage

`_swift_tls_init`, `_swift_tls_get`, and `_swift_tls_set` give the runtime a small, fixed set of thread-local storage slots — `SWIFT_TLS_KEY_COUNT` of them — used internally for things like exclusivity checking (when the compiler is built with `-enforce-exclusivity=checked`), Concurrency's task-local values, and other runtime bookkeeping. The key values are dense in the range `[0, SWIFT_TLS_KEY_COUNT)`, so you can use them directly as array indices. `_swift_thread_isMain` reports whether the calling execution context is the platform's designated main thread.

On a single-threaded platform, storage for these keys can just be a fixed-size array of pointers, since there's only ever one execution context. On a multi-threaded platform, back them with real thread-local storage, e.g. `pthread_key_t` together with `pthread_getspecific`/`pthread_setspecific` on a POSIX-like target.

## Provide exiting

`_swift_exit(code:)` terminates the program and must not return. On a hosted platform this is a direct call to `exit()`; on baremetal it's usually an infinite loop or a reset.

## Check the platform layer version

The standard library itself exposes `swift_getPlatformLayerVersion(major:minor:)`, which reports the `EMBEDDED_SWIFT_PLATFORM_VERSION_MAJOR`/`MINOR` that it was built expecting. Call it from your own startup code to confirm the linked standard library agrees with the header version you built your shims against. A mismatched major version means the ABI of these entry points has changed and your shims need updating:

```swift
var major = 0
var minor = 0
swift_getPlatformLayerVersion(&major, &minor)
precondition(major == EMBEDDED_SWIFT_PLATFORM_VERSION_MAJOR)
```
