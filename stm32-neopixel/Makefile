##===----------------------------------------------------------------------===##
##
## This source file is part of the Swift open source project
##
## Copyright (c) 2025 Apple Inc. and the Swift project authors.
## Licensed under Apache License v2.0 with Runtime Library Exception
##
## See https://swift.org/LICENSE.txt for license information
##
##===----------------------------------------------------------------------===##

# Paths
REPOROOT         := $(shell git rev-parse --show-toplevel)
TOOLSROOT        := $(REPOROOT)/Tools
TOOLSET          := $(TOOLSROOT)/Toolsets/stm32f74x.json
MACHO2BIN        := $(TOOLSROOT)/macho2bin.py
SWIFT_BUILD      := swift build
BUILD_SYSTEM     := native

# Flags
ARCH             := armv7em
TARGET           := $(ARCH)-apple-none-macho
# The Embedded standard library in recent toolchains calls into hooks for heap
# allocation, printing, error reporting and locking, which the toolchain
# provides as two libraries (libswiftEmbeddedPlatformPOSIX and
# libswiftEmbeddedPlatformSingleThreaded) that the program has to link. Ask the
# active toolchain where they are, so no path is hardcoded. A toolchain that does
# not ship both of them keeps the toolset as is.
COMMA            := ,
RESOURCE_DIR     := $(shell swiftc -print-target-info -target $(TARGET) 2>/dev/null \
                      | sed -n 's|.*"runtimeResourcePath": *"\(.*\)".*|\1|p' | head -n 1)
PLATFORM_DIR     := $(RESOURCE_DIR)/embedded/$(TARGET)
ifneq ($(and $(wildcard $(PLATFORM_DIR)/libswiftEmbeddedPlatformPOSIX.a),$(wildcard $(PLATFORM_DIR)/libswiftEmbeddedPlatformSingleThreaded.a)),)
  PLATFORM_FLAGS := "-L"$(COMMA) "$(PLATFORM_DIR)"$(COMMA) \
                    "-lswiftEmbeddedPlatformPOSIX"$(COMMA) \
                    "-lswiftEmbeddedPlatformSingleThreaded"$(COMMA)
  # Insert the flags after "-arch" in a generated copy of the shared toolset;
  # Tools/Toolsets stays untouched. This runs while the Makefile is read because
  # BUILDROOT below needs the toolset to run `swift build --show-bin-path`.
  TOOLSET_BASE      := $(TOOLSET)
  GENERATED_TOOLSET := $(CURDIR)/.build/toolset.platform.json
  $(shell mkdir -p $(CURDIR)/.build && sed -e 's|"-arch", "$(ARCH)",|"-arch", "$(ARCH)", $(PLATFORM_FLAGS)|' $(TOOLSET_BASE) > $(GENERATED_TOOLSET))
  ifeq ($(shell grep -c swiftEmbeddedPlatformPOSIX $(GENERATED_TOOLSET)),0)
    $(error cannot add the Embedded platform libraries: no "-arch", "$(ARCH)", entry in $(TOOLSET_BASE))
  endif
  TOOLSET           := $(GENERATED_TOOLSET)
endif

SWIFT_BUILD_ARGS := \
	--build-system $(BUILD_SYSTEM) \
	--configuration release \
	--triple $(TARGET) \
	--toolset $(TOOLSET)
BUILDROOT        := $(shell $(SWIFT_BUILD) $(SWIFT_BUILD_ARGS) --show-bin-path)

.PHONY: build
build:
	@echo "building..."
	$(SWIFT_BUILD) \
		$(SWIFT_BUILD_ARGS) \
		--verbose

	@echo "demangling linker map..."
	cat $(CURDIR)/.build/Application.mangled.map \
		| c++filt | swift demangle > $(BUILDROOT)/Application.map

	@echo "disassembling..."
	otool \
		-arch $(ARCH) -v -V -d -t \
		$(BUILDROOT)/Application \
		| c++filt | swift demangle > $(BUILDROOT)/Application.disassembly

	@echo "extracting binary..."
	$(MACHO2BIN) \
		$(BUILDROOT)/Application \
		$(BUILDROOT)/Application.bin \
		--base-address 0x20010000 \
		--segments '__TEXT,__DATA,__VECTORS'

.PHONY: clean
clean:
	@echo "cleaning..."
	@swift package clean
	@rm -rf .build
