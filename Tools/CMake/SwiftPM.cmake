#===----------------------------------------------------------------------===#
#
# This source file is part of the Swift open source project
#
# Copyright (c) 2026 Apple Inc. and the Swift project authors.
# Licensed under Apache License v2.0 with Runtime Library Exception
#
# See https://swift.org/LICENSE.txt for license information
#
#===----------------------------------------------------------------------===#

# Imports a local SwiftPM package into CMake as native library targets.
#
# Usage:
#   swift_package_dependency(
#       PATH <dir>
#       [NAME <package-name>]
#       [TRAITS <trait>... | NONE]
#   )
#
# Creates a CMake STATIC library target (with EXCLUDE_FROM_ALL) for each
# library target in the package, applies its Swift settings and enabled
# traits, wires transitive target_dependencies via target_link_libraries,
# and exposes each library product as `<package>::<product>`.
#
# Call after `enable_language(Swift)`. Embedded target/ABI flags should be
# set via `add_compile_options` or `CMAKE_Swift_FLAGS` before calling.

function(_swiftpm_resolve_traits DUMP_JSON OUT_VAR)
    cmake_parse_arguments(ARG "" "" "REQUESTED" ${ARGN})

    set(_enabled "")
    string(JSON _traits_type ERROR_VARIABLE _err TYPE "${DUMP_JSON}" "traits")
    if(_err OR NOT _traits_type STREQUAL "ARRAY")
        set(${OUT_VAR} "" PARENT_SCOPE)
        return()
    endif()

    string(JSON _trait_count LENGTH "${DUMP_JSON}" "traits")
    if(_trait_count EQUAL 0)
        set(${OUT_VAR} "" PARENT_SCOPE)
        return()
    endif()
    math(EXPR _last_trait "${_trait_count} - 1")

    # Seed queue with requested traits, or the package's `default` trait.
    set(_queue "")
    if(ARG_REQUESTED)
        if(NOT ARG_REQUESTED STREQUAL "NONE")
            set(_queue ${ARG_REQUESTED})
        endif()
    else()
        foreach(_i RANGE 0 ${_last_trait})
            string(JSON _tname GET "${DUMP_JSON}" "traits" ${_i} "name")
            if(_tname STREQUAL "default")
                string(JSON _def_len LENGTH "${DUMP_JSON}" "traits" ${_i} "enabledTraits")
                if(_def_len GREATER 0)
                    math(EXPR _last_def "${_def_len} - 1")
                    foreach(_j RANGE 0 ${_last_def})
                        string(JSON _dt GET "${DUMP_JSON}" "traits" ${_i} "enabledTraits" ${_j})
                        list(APPEND _queue "${_dt}")
                    endforeach()
                endif()
            endif()
        endforeach()
    endif()

    # Expand transitive `enabledTraits`.
    while(_queue)
        list(POP_FRONT _queue _cur)
        if(_cur IN_LIST _enabled)
            continue()
        endif()
        list(APPEND _enabled "${_cur}")
        foreach(_i RANGE 0 ${_last_trait})
            string(JSON _tname GET "${DUMP_JSON}" "traits" ${_i} "name")
            if(_tname STREQUAL "${_cur}")
                string(JSON _sub_len LENGTH "${DUMP_JSON}" "traits" ${_i} "enabledTraits")
                if(_sub_len GREATER 0)
                    math(EXPR _last_sub "${_sub_len} - 1")
                    foreach(_j RANGE 0 ${_last_sub})
                        string(JSON _sub GET "${DUMP_JSON}" "traits" ${_i} "enabledTraits" ${_j})
                        if(NOT _sub IN_LIST _enabled)
                            list(APPEND _queue "${_sub}")
                        endif()
                    endforeach()
                endif()
            endif()
        endforeach()
    endwhile()

    set(${OUT_VAR} "${_enabled}" PARENT_SCOPE)
endfunction()

function(_swiftpm_apply_settings CMAKE_TARGET DUMP_JSON TARGET_NAME)
    string(JSON _tcount LENGTH "${DUMP_JSON}" "targets")
    if(_tcount EQUAL 0)
        return()
    endif()
    math(EXPR _last_t "${_tcount} - 1")

    foreach(_i RANGE 0 ${_last_t})
        string(JSON _name GET "${DUMP_JSON}" "targets" ${_i} "name")
        if(NOT _name STREQUAL "${TARGET_NAME}")
            continue()
        endif()

        string(JSON _scount LENGTH "${DUMP_JSON}" "targets" ${_i} "settings")
        if(_scount EQUAL 0)
            return()
        endif()
        math(EXPR _last_s "${_scount} - 1")

        foreach(_j RANGE 0 ${_last_s})
            string(JSON _tool GET "${DUMP_JSON}" "targets" ${_i} "settings" ${_j} "tool")
            if(NOT _tool STREQUAL "swift")
                continue()
            endif()

            string(JSON _feat ERROR_VARIABLE _e1 GET "${DUMP_JSON}" "targets" ${_i} "settings" ${_j} "kind" "enableExperimentalFeature" "_0")
            if(NOT _e1)
                target_compile_options(${CMAKE_TARGET} PRIVATE
                    "$<$<COMPILE_LANGUAGE:Swift>:SHELL:-enable-experimental-feature ${_feat}>")
                continue()
            endif()

            string(JSON _up ERROR_VARIABLE _e2 GET "${DUMP_JSON}" "targets" ${_i} "settings" ${_j} "kind" "enableUpcomingFeature" "_0")
            if(NOT _e2)
                target_compile_options(${CMAKE_TARGET} PRIVATE
                    "$<$<COMPILE_LANGUAGE:Swift>:SHELL:-enable-upcoming-feature ${_up}>")
                continue()
            endif()

            string(JSON _def ERROR_VARIABLE _e3 GET "${DUMP_JSON}" "targets" ${_i} "settings" ${_j} "kind" "define" "_0")
            if(NOT _e3)
                target_compile_options(${CMAKE_TARGET} PRIVATE
                    "$<$<COMPILE_LANGUAGE:Swift>:-D${_def}>")
                continue()
            endif()

            string(JSON _uf_type ERROR_VARIABLE _e4 TYPE "${DUMP_JSON}" "targets" ${_i} "settings" ${_j} "kind" "unsafeFlags" "_0")
            if(NOT _e4 AND _uf_type STREQUAL "ARRAY")
                string(JSON _uf_len LENGTH "${DUMP_JSON}" "targets" ${_i} "settings" ${_j} "kind" "unsafeFlags" "_0")
                if(_uf_len GREATER 0)
                    math(EXPR _last_uf "${_uf_len} - 1")
                    set(_flags "")
                    foreach(_k RANGE 0 ${_last_uf})
                        string(JSON _fl GET "${DUMP_JSON}" "targets" ${_i} "settings" ${_j} "kind" "unsafeFlags" "_0" ${_k})
                        list(APPEND _flags "${_fl}")
                    endforeach()
                    target_compile_options(${CMAKE_TARGET} PRIVATE "$<$<COMPILE_LANGUAGE:Swift>:${_flags}>")
                endif()
            endif()
        endforeach()
        return()
    endforeach()
endfunction()

function(swift_package_dependency)
    cmake_parse_arguments(ARG "" "PATH;NAME" "TRAITS" ${ARGN})
    if(NOT ARG_PATH)
        message(FATAL_ERROR "swift_package_dependency requires PATH")
    endif()
    get_filename_component(_pkg_path "${ARG_PATH}" REALPATH)

    execute_process(
        COMMAND swift package --package-path "${_pkg_path}" describe --type json
        OUTPUT_VARIABLE _desc_json
        RESULT_VARIABLE _res1
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )
    if(NOT _res1 EQUAL 0)
        message(FATAL_ERROR "swift package describe failed for ${_pkg_path}")
    endif()

    execute_process(
        COMMAND swift package --package-path "${_pkg_path}" dump-package
        OUTPUT_VARIABLE _dump_json
        RESULT_VARIABLE _res2
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )
    if(NOT _res2 EQUAL 0)
        message(FATAL_ERROR "swift package dump-package failed for ${_pkg_path}")
    endif()

    if(ARG_NAME)
        set(_pkg_name "${ARG_NAME}")
    else()
        string(JSON _pkg_name GET "${_desc_json}" "name")
    endif()

    # Re-configure automatically if Package.swift changes.
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${_pkg_path}/Package.swift")

    # Resolve enabled traits.
    if(DEFINED ARG_TRAITS)
        _swiftpm_resolve_traits("${_dump_json}" _enabled_traits REQUESTED ${ARG_TRAITS})
    else()
        _swiftpm_resolve_traits("${_dump_json}" _enabled_traits)
    endif()

    # Create a CMake library target for each library target in the package.
    string(JSON _target_count LENGTH "${_desc_json}" "targets")
    if(_target_count GREATER 0)
        math(EXPR _last_target "${_target_count} - 1")
        foreach(_i RANGE 0 ${_last_target})
            string(JSON _ttype GET "${_desc_json}" "targets" ${_i} "type")
            if(NOT _ttype STREQUAL "library")
                continue()
            endif()

            string(JSON _tname GET "${_desc_json}" "targets" ${_i} "name")
            string(JSON _mtype GET "${_desc_json}" "targets" ${_i} "module_type")
            string(JSON _rel_path GET "${_desc_json}" "targets" ${_i} "path")
            set(_cmake_target "${_pkg_name}__${_tname}")
            if(TARGET "${_cmake_target}")
                continue()
            endif()

            set(_sources "")
            string(JSON _src_count LENGTH "${_desc_json}" "targets" ${_i} "sources")
            if(_src_count GREATER 0)
                math(EXPR _last_src "${_src_count} - 1")
                foreach(_j RANGE 0 ${_last_src})
                    string(JSON _src GET "${_desc_json}" "targets" ${_i} "sources" ${_j})
                    list(APPEND _sources "${_pkg_path}/${_rel_path}/${_src}")
                endforeach()
            endif()

            add_library("${_cmake_target}" STATIC EXCLUDE_FROM_ALL ${_sources})
            if(_mtype STREQUAL "SwiftTarget")
                set_target_properties("${_cmake_target}" PROPERTIES
                    Swift_MODULE_NAME "${_tname}"
                    Swift_COMPILATION_MODE wholemodule
                )
                target_compile_options("${_cmake_target}" PRIVATE
                    "$<$<COMPILE_LANGUAGE:Swift>:-DSWIFT_PACKAGE>")
                foreach(_trait IN LISTS _enabled_traits)
                    target_compile_options("${_cmake_target}" PRIVATE
                        "$<$<COMPILE_LANGUAGE:Swift>:-D${_trait}>")
                endforeach()
                _swiftpm_apply_settings("${_cmake_target}" "${_dump_json}" "${_tname}")
            elseif(_mtype STREQUAL "ClangTarget")
                if(EXISTS "${_pkg_path}/${_rel_path}/include")
                    target_include_directories("${_cmake_target}" PUBLIC
                        "${_pkg_path}/${_rel_path}/include")
                endif()
            endif()
        endforeach()

        # Wire intra-package target_dependencies.
        foreach(_i RANGE 0 ${_last_target})
            string(JSON _ttype GET "${_desc_json}" "targets" ${_i} "type")
            if(NOT _ttype STREQUAL "library")
                continue()
            endif()
            string(JSON _tname GET "${_desc_json}" "targets" ${_i} "name")
            set(_cmake_target "${_pkg_name}__${_tname}")

            string(JSON _deps_type ERROR_VARIABLE _derr TYPE "${_desc_json}" "targets" ${_i} "target_dependencies")
            if(NOT _derr AND _deps_type STREQUAL "ARRAY")
                string(JSON _dcount LENGTH "${_desc_json}" "targets" ${_i} "target_dependencies")
                if(_dcount GREATER 0)
                    math(EXPR _last_d "${_dcount} - 1")
                    foreach(_j RANGE 0 ${_last_d})
                        string(JSON _dep GET "${_desc_json}" "targets" ${_i} "target_dependencies" ${_j})
                        if(TARGET "${_pkg_name}__${_dep}")
                            target_link_libraries("${_cmake_target}" PUBLIC "${_pkg_name}__${_dep}")
                        endif()
                    endforeach()
                endif()
            endif()
        endforeach()
    endif()

    # Expose each library product as `<package>::<product>`.
    string(JSON _prod_count LENGTH "${_desc_json}" "products")
    if(_prod_count GREATER 0)
        math(EXPR _last_prod "${_prod_count} - 1")
        foreach(_i RANGE 0 ${_last_prod})
            string(JSON _lib_type ERROR_VARIABLE _perr TYPE "${_desc_json}" "products" ${_i} "type" "library")
            if(_perr)
                continue()
            endif()
            string(JSON _pname GET "${_desc_json}" "products" ${_i} "name")
            set(_alias "${_pkg_name}::${_pname}")
            if(TARGET "${_alias}")
                continue()
            endif()

            string(JSON _pt_count LENGTH "${_desc_json}" "products" ${_i} "targets")
            if(_pt_count EQUAL 1)
                string(JSON _pt GET "${_desc_json}" "products" ${_i} "targets" 0)
                if(TARGET "${_pkg_name}__${_pt}")
                    add_library("${_alias}" ALIAS "${_pkg_name}__${_pt}")
                endif()
            elseif(_pt_count GREATER 1)
                set(_iface "${_pkg_name}__product_${_pname}")
                add_library("${_iface}" INTERFACE)
                math(EXPR _last_pt "${_pt_count} - 1")
                foreach(_j RANGE 0 ${_last_pt})
                    string(JSON _pt GET "${_desc_json}" "products" ${_i} "targets" ${_j})
                    if(TARGET "${_pkg_name}__${_pt}")
                        target_link_libraries("${_iface}" INTERFACE "${_pkg_name}__${_pt}")
                    endif()
                endforeach()
                add_library("${_alias}" ALIAS "${_iface}")
            endif()
        endforeach()
    endif()
endfunction()

# Adds a SwiftPM target's sources, trait defines, and Swift settings directly
# to an existing CMake target. Useful when a framework (such as ESP-IDF's
# `idf_component_register_swift`) attaches per-chip compiler flags only to its
# own component target.
function(swift_package_add_sources)
    cmake_parse_arguments(ARG "" "TARGET;PATH;SWIFTPM_TARGET" "TRAITS" ${ARGN})
    if(NOT ARG_TARGET OR NOT ARG_PATH OR NOT ARG_SWIFTPM_TARGET)
        message(FATAL_ERROR "swift_package_add_sources requires TARGET, PATH, and SWIFTPM_TARGET")
    endif()
    get_filename_component(_pkg_path "${ARG_PATH}" REALPATH)

    execute_process(
        COMMAND swift package --package-path "${_pkg_path}" describe --type json
        OUTPUT_VARIABLE _desc_json
        RESULT_VARIABLE _res1
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )
    if(NOT _res1 EQUAL 0)
        message(FATAL_ERROR "swift package describe failed for ${_pkg_path}")
    endif()

    execute_process(
        COMMAND swift package --package-path "${_pkg_path}" dump-package
        OUTPUT_VARIABLE _dump_json
        RESULT_VARIABLE _res2
        OUTPUT_STRIP_TRAILING_WHITESPACE
    )
    if(NOT _res2 EQUAL 0)
        message(FATAL_ERROR "swift package dump-package failed for ${_pkg_path}")
    endif()

    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${_pkg_path}/Package.swift")

    if(DEFINED ARG_TRAITS)
        _swiftpm_resolve_traits("${_dump_json}" _enabled_traits REQUESTED ${ARG_TRAITS})
    else()
        _swiftpm_resolve_traits("${_dump_json}" _enabled_traits)
    endif()

    string(JSON _target_count LENGTH "${_desc_json}" "targets")
    math(EXPR _last_target "${_target_count} - 1")
    set(_found FALSE)
    foreach(_i RANGE 0 ${_last_target})
        string(JSON _tname GET "${_desc_json}" "targets" ${_i} "name")
        if(_tname STREQUAL "${ARG_SWIFTPM_TARGET}")
            set(_found TRUE)
            string(JSON _rel_path GET "${_desc_json}" "targets" ${_i} "path")
            string(JSON _src_count LENGTH "${_desc_json}" "targets" ${_i} "sources")
            if(_src_count GREATER 0)
                math(EXPR _last_src "${_src_count} - 1")
                foreach(_j RANGE 0 ${_last_src})
                    string(JSON _src GET "${_desc_json}" "targets" ${_i} "sources" ${_j})
                    target_sources("${ARG_TARGET}" PRIVATE "${_pkg_path}/${_rel_path}/${_src}")
                endforeach()
            endif()
            break()
        endif()
    endforeach()
    if(NOT _found)
        message(FATAL_ERROR "SwiftPM target '${ARG_SWIFTPM_TARGET}' not found in ${_pkg_path}")
    endif()

    foreach(_trait IN LISTS _enabled_traits)
        target_compile_options("${ARG_TARGET}" PRIVATE
            "$<$<COMPILE_LANGUAGE:Swift>:-D${_trait}>")
    endforeach()
    _swiftpm_apply_settings("${ARG_TARGET}" "${_dump_json}" "${ARG_SWIFTPM_TARGET}")
endfunction()
