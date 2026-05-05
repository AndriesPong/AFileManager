cmake_minimum_required(VERSION 3.15)

function(add_swift_test TARGET_NAME TEST_MAIN)
    add_executable(${TARGET_NAME} ${TEST_MAIN})
    set_target_properties(${TARGET_NAME} PROPERTIES
        XCODE_ATTRIBUTE_SWIFT_VERSION "5.0"
        OSX_ARCHITECTURES "arm64"
    )
    target_link_libraries(${TARGET_NAME} "-framework Foundation")
    add_test(NAME ${TARGET_NAME} COMMAND ${TARGET_NAME})
endfunction()

add_swift_test(MTPParsingTests    ${CMAKE_CURRENT_SOURCE_DIR}/MTPParsingTests/main.swift)
add_swift_test(FileFormatterTests ${CMAKE_CURRENT_SOURCE_DIR}/FileFormatterTests/main.swift)
add_swift_test(DeviceManagerTests ${CMAKE_CURRENT_SOURCE_DIR}/DeviceManagerTests/main.swift)
add_swift_test(FileOperationTests ${CMAKE_CURRENT_SOURCE_DIR}/FileOperationTests/main.swift)
