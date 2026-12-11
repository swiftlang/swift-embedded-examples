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
TOOLSET          := $(CURDIR)/toolset.json
ELF2HEX          := $(TOOLSROOT)/elf2hex.py
SWIFT_BUILD      := swift build
BUILD_SYSTEM     := native
NM               := nm
LLVM_TOOLCHAIN   := $(CURDIR)/llvm-toolchain
BUILD_SYSTEM     := native

# The swiftbuild backend runs compile tasks from outside the package directory, so the relative
# include path in toolset.json must be absolute. Generate a patched copy for that backend; the
# native build keeps using toolset.json as is.
ifeq ($(BUILD_SYSTEM),swiftbuild)
ifeq ($(origin TOOLSET),file)
TOOLSET_SRC      := $(TOOLSET)
TOOLSET          := $(CURDIR)/.build/toolset.swiftbuild.json
$(shell mkdir -p $(CURDIR)/.build && sed -e 's|"-Illvm-toolchain|"-I$(CURDIR)/llvm-toolchain|' $(TOOLSET_SRC) > $(TOOLSET))
endif
endif

# Flags
ARCH             := armv7em
TARGET           := $(ARCH)-none-none-eabi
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
  PLATFORM_FLAGS := "-L$(PLATFORM_DIR)"$(COMMA) \
                    "-lswiftEmbeddedPlatformPOSIX"$(COMMA) \
                    "-lswiftEmbeddedPlatformSingleThreaded"$(COMMA)
  # Insert the flags before "-lc" in the linker options of a generated copy of the
  # toolset, so the libraries' own references to libc are resolved by it.
  TOOLSET_BASE      := $(TOOLSET)
  GENERATED_TOOLSET := $(CURDIR)/.build/toolset.platform.json
  $(shell mkdir -p $(CURDIR)/.build && sed -e 's|"-lc",|$(PLATFORM_FLAGS) "-lc",|' $(TOOLSET_BASE) > $(GENERATED_TOOLSET))
  ifeq ($(shell grep -c swiftEmbeddedPlatformPOSIX $(GENERATED_TOOLSET)),0)
    $(error cannot add the Embedded platform libraries: no "-lc", entry in $(TOOLSET_BASE))
  endif
  TOOLSET           := $(GENERATED_TOOLSET)
endif

SWIFT_BUILD_ARGS := \
	--build-system $(BUILD_SYSTEM) \
	--configuration release \
	--triple $(TARGET) \
	--toolset $(TOOLSET) \
	--product Application
BUILDROOT        := $(shell $(SWIFT_BUILD) $(SWIFT_BUILD_ARGS) --show-bin-path)

.PHONY: build
build:
	@echo "checking dependencies..."

	if [[ ! -d $(CURDIR)/lvgl ]]; then echo "\n  *** LVGL checkout not found, please run ./fetch-dependencies.sh\n" ; exit 1 ; fi
	if [[ ! -d $(CURDIR)/llvm-toolchain ]]; then echo "\n  *** LLVM toolchain checkout not found, please run ./fetch-dependencies.sh\n" ; exit 1 ; fi

	mkdir -p .build

	@echo "configuring LVGL..."
	cmake -B .build/lvgl -G Ninja ./lvgl \
        -DCMAKE_EXPORT_COMPILE_COMMANDS=On \
        -DTOOLCHAIN_PATH=$(LLVM_TOOLCHAIN) \
        -DCMAKE_TOOLCHAIN_FILE=../clang-arm-toolchain.cmake \
        -DLV_CONF_PATH=../Sources/CLVGL/include/lv_conf.h

	@echo "building LVGL..."
	cmake --build .build/lvgl

	@echo "building..."
	$(SWIFT_BUILD) \
		$(SWIFT_BUILD_ARGS) \
		--verbose

	@echo "disassembling..."
	$(LLVM_TOOLCHAIN)/bin/llvm-objdump --all-headers --disassemble --mcpu=cortex-m7 \
		$(BUILDROOT)/Application \
		| c++filt | swift demangle > $(BUILDROOT)/Application.disassembly

	@echo "extracting binary..."
	$(ELF2HEX) \
		$(BUILDROOT)/Application $(BUILDROOT)/Application.hex --relocate
	ls -al $(BUILDROOT)/Application.hex
	@echo "\n   *** All done, build succeeded!\n"

flash:
	@echo "flashing..."
	st-flash --reset --format ihex write $(BUILDROOT)/Application.hex

simulator:
	mkdir -p .build

	@echo "configuring LVGL..."
	cmake -B .build/lvgl-host -G Ninja ./lvgl \
        -DCMAKE_EXPORT_COMPILE_COMMANDS=On \
        -DLV_CONF_PATH=../Sources/CLVGL/include/lv_conf.h

	@echo "building LVGL..."
	cmake --build .build/lvgl-host

	@echo "building..."
	$(SWIFT_BUILD) \
	    --build-system $(BUILD_SYSTEM) \
	    --configuration release \
		--product HostSDLApp \
		--verbose

	@echo "running..."
	$(CURDIR)/.build/release/HostSDLApp

.PHONY: clean
clean:
	@echo "cleaning..."
	@swift package clean
	@rm -rf .build
