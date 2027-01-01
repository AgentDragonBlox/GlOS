cmake_minimum_required(VERSION 3.24)
project(glos-ui LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.8 REQUIRED COMPONENTS Quick Gui DBus ShaderTools)
find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)
find_package(PkgConfig REQUIRED)
pkg_check_modules(WAYLAND REQUIRED IMPORTED_TARGET wayland-client)
pkg_check_modules(XKB REQUIRED IMPORTED_TARGET xkbcommon)
pkg_check_modules(CUPS REQUIRED IMPORTED_TARGET cups)
qt_standard_project_setup(REQUIRES 6.8)

set(MODULE_DIR lib/qt6/qml/GlOS)
set_source_files_properties(Icons.qml Roll.qml Tone.qml When.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_library(glosui SHARED)
qt_add_qml_module(glosui
    URI GlOS
    VERSION 1.0
    PLUGIN_TARGET glosuiplugin
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/GlOS
    SOURCES settings.h settings.cpp frost.h frost.cpp typist.h typist.cpp snap.h snap.cpp printers.h printers.cpp
    QML_FILES Light.qml BarGlass.qml AppWindow.qml Slab.qml Sheet.qml Pane.qml GadgetGlass.qml TipGlass.qml Shaded.qml Glyph.qml
        Press.qml Icons.qml Tone.qml PageText.qml GlassText.qml BackButton.qml GlassKey.qml Field.qml RailRow.qml Flip.qml Choice.qml
        Range.qml PageButton.qml ScrollMark.qml Acts.qml Ask.qml GlassButton.qml LensGlass.qml DigitGlass.qml When.qml Roll.qml)
qt_add_resources(glosui figures PREFIX /glos FILES digits.png)
qt_add_shaders(glosui shaders BATCHABLE PRECOMPILE OPTIMIZED PREFIX /glos
    FILES bar.frag light.frag window.frag pane.frag slab.frag cut.frag lens.frag digits.frag)

# The Wayland messages the frosted panel and the keyboard on the screen speak.
find_program(SCANNER wayland-scanner REQUIRED)
foreach(xml
        /usr/share/wayland-protocols/staging/ext-background-effect/ext-background-effect-v1.xml
        /usr/share/wayland-protocols/staging/single-pixel-buffer/single-pixel-buffer-v1.xml
        /usr/share/wayland-protocols/stable/viewporter/viewporter.xml
        /usr/share/hyprglass/hyprglass-item-v1.xml
        ${CMAKE_SOURCE_DIR}/virtual-keyboard-unstable-v1.xml
        ${CMAKE_SOURCE_DIR}/input-method-unstable-v2.xml)
    get_filename_component(name ${xml} NAME_WE)
    add_custom_command(OUTPUT ${name}.h ${name}.c DEPENDS ${xml}
        COMMAND ${SCANNER} client-header ${xml} ${name}.h
        COMMAND ${SCANNER} private-code ${xml} ${name}.c)
    target_sources(glosui PRIVATE ${CMAKE_BINARY_DIR}/${name}.c ${CMAKE_BINARY_DIR}/${name}.h)
endforeach()
target_include_directories(glosui PRIVATE ${CMAKE_BINARY_DIR})
target_link_libraries(glosui PRIVATE Qt6::Quick Qt6::GuiPrivate Qt6::DBus PkgConfig::WAYLAND PkgConfig::XKB PkgConfig::CUPS)

qt_add_executable(glos-set set.cpp settings.h settings.cpp)
target_link_libraries(glos-set PRIVATE Qt6::Gui Qt6::Qml)

# For Hyprland inside VMware, see the file.
pkg_check_modules(DRM REQUIRED IMPORTED_TARGET libdrm)
add_library(glos-vmware MODULE vmware.c)
set_target_properties(glos-vmware PROPERTIES PREFIX "")
target_link_libraries(glos-vmware PRIVATE PkgConfig::DRM ${CMAKE_DL_LIBS})
install(TARGETS glos-vmware LIBRARY DESTINATION lib/glos)

install(TARGETS glosui LIBRARY DESTINATION lib NAMELINK_SKIP)
install(TARGETS glosuiplugin LIBRARY DESTINATION ${MODULE_DIR})
install(FILES ${CMAKE_BINARY_DIR}/GlOS/qmldir ${CMAKE_BINARY_DIR}/GlOS/glosui.qmltypes DESTINATION ${MODULE_DIR})
install(TARGETS glos-set RUNTIME DESTINATION bin)
