cmake_minimum_required(VERSION 3.24)
project(glos-apps LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.8 REQUIRED COMPONENTS Quick Gui DBus Test)
find_package(KF6Holidays REQUIRED)
qt_standard_project_setup(REQUIRES 6.8)

# Every app is one or more .qml files here; what they share comes from glos-ui.
file(GLOB PAGES RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} CONFIGURE_DEPENDS *.qml)
file(GLOB PARTS RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} CONFIGURE_DEPENDS *.cpp *.h)
list(FILTER PARTS EXCLUDE REGEX "^(test-|main|glos\\.)")

# The names of colours and commands are ours alone, one for all windows.
set_source_files_properties(Know.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_executable(glos-app main.cpp)
qt_add_qml_module(glos-app URI GlOSApps VERSION 1.0 SOURCES ${PARTS} QML_FILES ${PAGES} IMPORTS GlOS)
target_link_libraries(glos-app PRIVATE Qt6::Quick Qt6::DBus KF6::Holidays util quadmath ${CMAKE_DL_LIBS})

add_executable(glos glos.cpp kinds.cpp days.cpp)
target_link_libraries(glos PRIVATE Qt6::Core)
add_executable(glos-sums main-sums.cpp sums.cpp sums.h)
target_link_libraries(glos-sums PRIVATE Qt6::Gui Qt6::Qml quadmath)
target_compile_options(glos-app PRIVATE -Wall -Wextra)

enable_testing()
function(try name)
	add_executable(test-${name} test-${name}.cpp ${ARGN})
	target_link_libraries(test-${name} PRIVATE Qt6::Quick Qt6::Gui Qt6::Qml Qt6::Test)
	add_test(NAME ${name} COMMAND test-${name})
	set_tests_properties(${name} PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
endfunction()
try(files safe.cpp mover.cpp mover.h pack.cpp pack.h kinds.cpp still.cpp)
try(terminal vt.cpp)
try(probe probe.cpp)
try(sums sums.cpp sums.h)
try(calendar days.cpp days.h)
try(exe exe.cpp exe.h)
target_link_libraries(test-sums PRIVATE quadmath)

install(TARGETS glos-app glos RUNTIME DESTINATION bin)
install(TARGETS glos-sums RUNTIME DESTINATION lib/glos)
