# ==============================================================================
# ESP-IDF Component Configuration for Swift-Based Applications
# ==============================================================================
# This CMakeLists.txt configures the "main" component of an ESP-IDF project
# that uses Embedded Swift instead of traditional C/C++.
# ==============================================================================
# ------------------------------------------------------------------------------
# Step 1: Register the component with ESP-IDF
# ------------------------------------------------------------------------------
# idf_component_register() tells the build system about this component's files
# and dependencies. Even though we're using Swift, we still need to register
# as an IDF component.
#
# Parameters:
#   SRCS: C/C++ source files to compile.
#   PRIV_INCLUDE_DIRS: Private header directories for this component only.
#                      Set to "." so the BridgingHeader.h can be found.
#   PRIV_REQUIRES: Components this component depends on (linked privately):
#     - idf_swift: Provides Embedded Swift runtime and compilation support
#     - esp_driver_gpio: ESP-IDF GPIO driver for controlling hardware pins
#
# IMPORTANT: All dependencies must be explicitly listed.
if(WIN32)
  set(devnull NUL)
else()
  set(devnull /dev/null)
endif()
idf_component_register(
    SRCS ${devnull}
    PRIV_INCLUDE_DIRS "."
    LDFRAGMENTS "linker.lf"
    PRIV_REQUIRES idf_swift esp_driver_gpio
)

# ------------------------------------------------------------------------------
# Step 2: Configure Embedded Swift compilation
# ------------------------------------------------------------------------------
# idf_component_register_swift() is a custom function (provided by the 'idf_swift'
# component) that configures the Swift compiler for embedded systems.
#
# Parameters:
#   ${COMPONENT_LIB}: The CMake library target created by idf_component_register()
#                     (automatically available after registration)
#   BRIDGING_HEADER: C header file that exposes C APIs to Swift code.
#                    This allows Swift to call ESP-IDF C functions.
#   SRCS: Swift source files to compile. List all .swift files in your project.
idf_component_register_swift(
    ${COMPONENT_LIB}
    BRIDGING_HEADER ${CMAKE_CURRENT_LIST_DIR}/BridgingHeader.h
    SRCS Main.swift LedStrip.swift
)

# ------------------------------------------------------------------------------
# Step 3: Link the Embedded platform libraries
# ------------------------------------------------------------------------------
# Recent toolchains ship the runtime hooks the Embedded standard library calls
# (heap allocation, print, locking) as libraries that the program has to link.
# Ask the active toolchain where they are, and link them when both exist, so
# older toolchains keep working as before.
execute_process(
    COMMAND swiftc -print-target-info -target riscv32-none-none-eabi
    OUTPUT_VARIABLE swift_target_info
    RESULT_VARIABLE swift_target_info_result
    ERROR_QUIET
)
if(swift_target_info_result EQUAL 0)
    string(JSON swift_resource_dir ERROR_VARIABLE swift_json_error
           GET "${swift_target_info}" paths runtimeResourcePath)
    set(swift_platform_dir "${swift_resource_dir}/embedded/riscv32-none-none-eabi")
    if(EXISTS "${swift_platform_dir}/libswiftEmbeddedPlatformPOSIX.a" AND
       EXISTS "${swift_platform_dir}/libswiftEmbeddedPlatformSingleThreaded.a")
        target_link_libraries(${COMPONENT_LIB} PUBLIC
            "${swift_platform_dir}/libswiftEmbeddedPlatformPOSIX.a"
            "${swift_platform_dir}/libswiftEmbeddedPlatformSingleThreaded.a")
    endif()
endif()
