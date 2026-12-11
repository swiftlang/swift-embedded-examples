##===----------------------------------------------------------------------===##
##
## This source file is part of the Swift open source project
##
## Copyright (c) 2024 Apple Inc. and the Swift project authors.
## Licensed under Apache License v2.0 with Runtime Library Exception
##
## See https://swift.org/LICENSE.txt for license information
##
##===----------------------------------------------------------------------===##

# Determine file paths
REPOROOT         := $(shell git rev-parse --show-toplevel)
TOOLSROOT        := $(REPOROOT)/Tools
MACHO2UF2        := $(TOOLSROOT)/macho2uf2.py
MACHO2ELF        := $(TOOLSROOT)/macho2elf.py
SWIFT_BUILD      := swift build
BUILD_SYSTEM     := native

# Board-specific configuration
ifndef BOARD
  $(error BOARD is required. Use: make BOARD=RP2040 or make BOARD=RP2350)
endif

BOARD_LC := $(shell echo $(BOARD) | tr A-Z a-z)

ifeq ($(BOARD_LC),rp2040)
  TOOLSET     := $(TOOLSROOT)/Toolsets/pico.json
  ARCH        := armv6m
  TRAIT       := RP2040
  PICO_FAMILY := rp2040
else ifeq ($(BOARD_LC),rp2350)
  TOOLSET     := $(TOOLSROOT)/Toolsets/pico2.json
  ARCH        := armv7em
  TRAIT       := RP2350
  PICO_FAMILY := rp2350
else
  $(error Unknown BOARD '$(BOARD)'. Use BOARD=RP2040 or BOARD=RP2350)
endif

# Setup tools and build flags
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
	--configuration debug \
	--triple $(TARGET) \
	--toolset $(TOOLSET) \
	--traits $(TRAIT)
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
	$(MACHO2UF2) \
		$(BUILDROOT)/Application \
		$(BUILDROOT)/Application.uf2 \
		--pico-family $(PICO_FAMILY) \
		--base-address 0x20000000 \
		--segments '__TEXT,__DATA,__VECTORS,__RESET'
	
	

.PHONY: clean
clean:
	@echo "cleaning..."
	@swift package clean
	@rm -rf .build
