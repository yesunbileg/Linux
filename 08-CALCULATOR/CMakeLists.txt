cmake_minimum_required(VERSION 3.24)

project(yesko-win-calc VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 Test)
find_package(PkgConfig REQUIRED)
pkg_check_modules(GMP REQUIRED IMPORTED_TARGET gmpxx gmp)
pkg_check_modules(MPFR REQUIRED IMPORTED_TARGET mpfr)

qt_standard_project_setup(REQUIRES 6.5)
qt_policy(SET QTP0004 NEW)

qt_add_executable(yesko-win-calc
    src/main.cpp
)

qt_add_qml_module(yesko-win-calc
    URI Yesko.WinCalc
    VERSION 1.0
    QML_FILES
        qml/Main.qml
        qml/windows/CalculatorWindow.qml
        qml/views/StandardView.qml
        qml/views/CurrencyConverterView.qml
        qml/components/CalcButton.qml
        qml/components/CalculatorDisplay.qml
        qml/components/CurrencyPicker.qml
        qml/components/IconButton.qml
        qml/components/IconGlyph.qml
        qml/components/MemoryBar.qml
        qml/components/TitleBar.qml
        qml/theme/Metrics.qml
        qml/theme/WindowsDark.qml
        qml/theme/WindowsLight.qml
    SOURCES
        src/CalculatorEngine.cpp
        src/CalculatorEngine.hpp
        src/ClipboardBridge.cpp
        src/ClipboardBridge.hpp
        src/CurrencyConverter.cpp
        src/CurrencyConverter.hpp
)

target_link_libraries(yesko-win-calc PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Network
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
    PkgConfig::GMP
    PkgConfig::MPFR
)

set_target_properties(yesko-win-calc PROPERTIES
    OUTPUT_NAME yesko-win-calc
    CXX_EXTENSIONS OFF
)

include(GNUInstallDirs)
install(TARGETS yesko-win-calc RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES assets/yesko-win-calc.desktop
    DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)

include(CTest)
if(BUILD_TESTING)
    add_executable(yesko-win-calc-tests
        tests/test_calculator_engine.cpp
        src/CalculatorEngine.cpp
        src/CalculatorEngine.hpp
        src/CurrencyConverter.cpp
        src/CurrencyConverter.hpp
    )
    target_include_directories(yesko-win-calc-tests PRIVATE src)
    target_link_libraries(yesko-win-calc-tests PRIVATE
        Qt6::Core
        Qt6::Network
        Qt6::Test
        PkgConfig::GMP
        PkgConfig::MPFR
    )
    add_test(NAME calculator-engine COMMAND yesko-win-calc-tests)
endif()
