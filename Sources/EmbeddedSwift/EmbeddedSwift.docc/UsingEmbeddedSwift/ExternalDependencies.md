# Managing external dependencies

Learn what external system dependencies to expect from Embedded Swift compilations.

Embedded Swift minimizes external dependencies (that is, functions that need to be available at link-time), but they still exist. There are generally two categories of dependencies: (1) functions that the Swift standard library or Embedded Swift runtime need to call, and (2) functions/symbols that are implicitly added by LLVM and the compiler pipeline.

For (1), the Embedded Swift runtime and standard library call into the `SwiftPlatform` abstraction layer (`import SwiftPlatform`). Entry points are only referenced when the program actually uses the corresponding feature:

- instantiating a class, or using `UnsafeMutablePointer.allocate()`
  - dependency: `_swift_allocate`, `_swift_deallocate` (and `_swift_typedAllocate`, `_swift_typedDeallocate` when using typed allocation)
- using `print()` or `debugPrint()`
  - dependency: `_swift_lockStandardOutput`, `_swift_unlockStandardOutput`, `_swift_writeToStandardOutput`
- reporting runtime traps (`precondition`, `assertionFailure`, `fatalError`)
  - dependency: `_swift_reportError`, `_swift_reportErrorAt`
- using `Hashable`, `Set`, `Dictionary`, or `SystemRandomNumberGenerator`
  - dependency: `_swift_generateRandom`, `_swift_generateRandomHashSeed`
- **dynamic exclusivity checking** (enabled with `-enforce-exclusivity=checked`)
  - dependency: `_swift_tls_init`, `_swift_tls_get`, `_swift_tls_set`, `_swift_thread_isMain`
- using `Synchronization.Mutex`
  - dependency: `_swift_mutex_init`, `_swift_mutex_destroy`, `_swift_mutex_lock`, `_swift_mutex_unlock`, `_swift_mutex_tryLock`

You can satisfy these dependencies by depending on the `EmbeddedPlatform` target in this repository, linking the prebuilt `swiftEmbeddedPlatform*` static libraries shipped with the toolchain, or implementing the entry points yourself via `import SwiftPlatform`. See <doc:PortingToNewPlatforms> for details.

For (2), external dependencies are also triggered by specific code needing them, but they are somewhat lower-level patterns where it might not be obvious that such patterns should cause external dependencies:

- **basic memory copying and zeroing functions**
  - usage added for a variety of reasons (for example, using structs on the stack)
  - dependency: `void *memset(void *, int, size_t);`
  - dependency: `void *memcpy(void *, const void *, size_t);`
- **stack protectors** (aka stack cookies or stack canaries)
  - dependency: `void *__stack_chk_guard;`
  - dependency: `void __stack_chk_fail(void);`
  - stack protectors can be disabled with `-disable-stack-protector` swiftc flag
- **atomics intrinsics**
  - on CPU architectures that don't have direct load-acquire/store-release support in the ISA, LLVM calls helper functions for atomic operations
  - needed by refcounting in the Embedded Swift runtime (so any class usage will trigger this dependency)
  - also needed when using atomics from the Synchronization module
- **multiplication/division/modulo intrinsics**
  - on CPU architectures that don't have direct support for the math operations in the ISA
  - dependency (on Mach-O): `__divti3`
  - dependency (on Mach-O): `__modti3`
  - dependency (with EABI): `__aeabi_ldivmod`

The user and/or the platform (through basic libraries like libc or compiler builtins) is expected to provide these APIs.
