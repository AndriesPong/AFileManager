cmake_minimum_required(VERSION 3.15)
cmake_policy(SET CMP0091 NEW)
cmake_policy(SET CMP0114 NEW)

project(AFileManager LANGUAGES Swift C)

set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING "Minimum macOS deployment target")
set(CMAKE_OSX_ARCHITECTURES "arm64" CACHE STRING "Target architectures")
set(CMAKE_SWIFT_LANGUAGE_VERSION 5)

# ─── Build libusb out-of-source ────────────────────────────────────────────────
# Building out-of-source (WORKING_DIRECTORY inside CMAKE_BINARY_DIR) means the
# submodule source tree is never modified, so rm -rf build gives a truly clean state.
set(LIBUSB_BUILD_DIR  "${CMAKE_BINARY_DIR}/libusb-build")
set(LIBUSB_INSTALL_DIR "${CMAKE_BINARY_DIR}/libusb-install")
set(LIBUSB_INCLUDE_DIR "${LIBUSB_INSTALL_DIR}/include/libusb-1.0")
set(LIBUSB_LIBRARY     "${LIBUSB_INSTALL_DIR}/lib/libusb-1.0.a")

if(NOT EXISTS "${LIBUSB_LIBRARY}")
    message(STATUS "Building libusb (out-of-source)...")
    file(MAKE_DIRECTORY "${LIBUSB_BUILD_DIR}")
    execute_process(
        COMMAND autoreconf -fi
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}/third_party/libusb"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "autoreconf failed for libusb (rc=${rc})")
    endif()
    # Clean any prior in-source configure state before running out-of-source
    execute_process(
        COMMAND make distclean
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}/third_party/libusb"
    )
    execute_process(
        COMMAND "${CMAKE_SOURCE_DIR}/third_party/libusb/configure"
            --host=aarch64-apple-darwin
            --enable-static --disable-shared
            "--prefix=${LIBUSB_INSTALL_DIR}"
            "CFLAGS=-arch arm64 -mmacosx-version-min=11.0"
        WORKING_DIRECTORY "${LIBUSB_BUILD_DIR}"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "libusb configure failed (rc=${rc})")
    endif()
    execute_process(
        COMMAND make -j4 install
        WORKING_DIRECTORY "${LIBUSB_BUILD_DIR}"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "libusb make install failed (rc=${rc})")
    endif()
    message(STATUS "libusb built: ${LIBUSB_LIBRARY}")
endif()

# ─── Build libmtp out-of-source ────────────────────────────────────────────────
set(LIBMTP_BUILD_DIR  "${CMAKE_BINARY_DIR}/libmtp-build")
set(LIBMTP_INSTALL_DIR "${CMAKE_BINARY_DIR}/libmtp-install")
set(LIBMTP_INCLUDE_DIR "${LIBMTP_INSTALL_DIR}/include")
set(LIBMTP_LIBRARY     "${LIBMTP_INSTALL_DIR}/lib/libmtp.a")
set(LIBMTP_STAMP       "${LIBMTP_INSTALL_DIR}/libmtp-merged.stamp")

if(NOT EXISTS "${LIBMTP_STAMP}")
    file(REMOVE "${LIBMTP_LIBRARY}")
    message(STATUS "Building libmtp (out-of-source)...")
    file(MAKE_DIRECTORY "${LIBMTP_BUILD_DIR}")
    execute_process(
        COMMAND autoreconf -fi
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}/third_party/libmtp"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "autoreconf failed for libmtp (rc=${rc})")
    endif()
    # Clean any prior in-source configure state
    execute_process(
        COMMAND make distclean
        WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}/third_party/libmtp"
    )
    execute_process(
        COMMAND "${CMAKE_SOURCE_DIR}/third_party/libmtp/configure"
            --host=aarch64-apple-darwin
            --enable-static --disable-shared
            "--prefix=${LIBMTP_INSTALL_DIR}"
            "CFLAGS=-arch arm64 -mmacosx-version-min=11.0"
            "PKG_CONFIG_PATH=${LIBUSB_INSTALL_DIR}/lib/pkgconfig"
            "LIBUSB_CFLAGS=-I${LIBUSB_INCLUDE_DIR}"
            "LIBUSB_LIBS=${LIBUSB_LIBRARY}"
        WORKING_DIRECTORY "${LIBMTP_BUILD_DIR}"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "libmtp configure failed (rc=${rc})")
    endif()
    # Build only the src/ subdirectory (skip examples that need shared libusb)
    execute_process(
        COMMAND make -j4
        WORKING_DIRECTORY "${LIBMTP_BUILD_DIR}/src"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "libmtp make failed (rc=${rc})")
    endif()

    # libtool embeds libusb-1.0.a as a nested archive inside libmtp.a, which
    # macOS ld and ar both reject. Bypass the archive entirely: the .lo-compiled
    # .o files are already in the out-of-source build tree. Collect them directly
    # and merge with libusb's .o files using libtool -static.
    file(MAKE_DIRECTORY "${LIBMTP_INSTALL_DIR}/lib" "${LIBMTP_INSTALL_DIR}/include")

    # libmtp .o files are in the out-of-source src/ build dir
    file(GLOB MTP_OBJS "${LIBMTP_BUILD_DIR}/src/*.o")
    if(NOT MTP_OBJS)
        message(FATAL_ERROR "No libmtp .o files found in ${LIBMTP_BUILD_DIR}/src/ — make may have failed")
    endif()

    # libusb .o files: extract from its installed static library
    set(LIBUSB_OBJ_DIR "${CMAKE_BINARY_DIR}/libusb-objs")
    file(REMOVE_RECURSE "${LIBUSB_OBJ_DIR}")
    file(MAKE_DIRECTORY "${LIBUSB_OBJ_DIR}")
    execute_process(
        COMMAND ar -x "${LIBUSB_LIBRARY}"
        WORKING_DIRECTORY "${LIBUSB_OBJ_DIR}"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "ar -x libusb.a failed (rc=${rc})")
    endif()
    file(GLOB USB_OBJS "${LIBUSB_OBJ_DIR}/*.o")
    if(NOT USB_OBJS)
        message(FATAL_ERROR "No libusb .o files extracted from ${LIBUSB_LIBRARY}")
    endif()

    execute_process(
        COMMAND libtool -static -o "${LIBMTP_LIBRARY}" ${MTP_OBJS} ${USB_OBJS}
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "libtool merge failed (rc=${rc})")
    endif()

    # Install header from build dir (configure generates it there)
    execute_process(
        COMMAND make -C src install-includeHEADERS
        WORKING_DIRECTORY "${LIBMTP_BUILD_DIR}"
        RESULT_VARIABLE rc
    )
    if(NOT rc EQUAL 0)
        # Fallback: copy directly from build dir
        file(COPY "${LIBMTP_BUILD_DIR}/src/libmtp.h"
             DESTINATION "${LIBMTP_INSTALL_DIR}/include/")
    endif()

    file(WRITE "${LIBMTP_STAMP}" "merged\n")
    message(STATUS "libmtp built (merged): ${LIBMTP_LIBRARY}")
endif()

# ─── App Sources ───────────────────────────────────────────────────────────────
set(APP_SOURCES
    src/main.swift
    src/App/AFileManagerApp.swift
    src/App/AppDelegate.swift
    src/App/MainWindowController.swift
    src/MTP/MTPDevice.swift
    src/MTP/MTPStorage.swift
    src/MTP/MTPSession.swift
    src/MTP/MTPFileOperation.swift
    src/MTP/MTPDeviceMonitor.swift
    src/Models/AndroidFile.swift
    src/Models/DeviceManager.swift
    src/Views/SidebarViewController.swift
    src/Views/FileListViewController.swift
    src/Views/FileColumnViewController.swift
    src/Views/FileBrowserContainerVC.swift
    src/Views/ToolbarDelegate.swift
    src/Views/ProgressSheet.swift
    src/Utilities/FileFormatter.swift
    src/Utilities/DragDropHelper.swift
)

# ─── App Bundle ────────────────────────────────────────────────────────────────
add_executable(AFileManager MACOSX_BUNDLE ${APP_SOURCES})

set_target_properties(AFileManager PROPERTIES
    MACOSX_BUNDLE TRUE
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_SOURCE_DIR}/resources/Info.plist"
    XCODE_ATTRIBUTE_SWIFT_VERSION "5.0"
    XCODE_ATTRIBUTE_SWIFT_OBJC_BRIDGING_HEADER "${CMAKE_SOURCE_DIR}/src/Bridging/MTPBridge.h"
    XCODE_ATTRIBUTE_SWIFT_INCLUDE_PATHS "${LIBMTP_INCLUDE_DIR} ${LIBUSB_INCLUDE_DIR}"
    XCODE_ATTRIBUTE_ENABLE_APP_SANDBOX "NO"
    XCODE_ATTRIBUTE_CODE_SIGN_STYLE "Automatic"
    XCODE_ATTRIBUTE_OTHER_LDFLAGS "-lresolv"
)

target_include_directories(AFileManager PRIVATE
    "${LIBMTP_INCLUDE_DIR}"
    "${LIBUSB_INCLUDE_DIR}"
)

target_link_libraries(AFileManager
    "${LIBMTP_LIBRARY}"
    "${LIBUSB_LIBRARY}"
    "-framework AppKit"
    "-framework Foundation"
    "-framework IOKit"
    "-framework CoreFoundation"
    "-liconv"
)

# ─── Tests ─────────────────────────────────────────────────────────────────────
enable_testing()
add_subdirectory(tests)
