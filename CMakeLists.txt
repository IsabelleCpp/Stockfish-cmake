cmake_minimum_required(VERSION 3.16)
project(stockfish LANGUAGES CXX)

set(SRC_DIR "${CMAKE_SOURCE_DIR}/src")
set(SCRIPTS_DIR "${CMAKE_SOURCE_DIR}/scripts")

file(GLOB_RECURSE STOCKFISH_SOURCES
  "${SRC_DIR}/*.cpp"
)
file(GLOB_RECURSE STOCKFISH_HEADERS
  "${SRC_DIR}/*.h" "${SRC_DIR}/*.hpp"
)
if(WIN32)
  set(EMBED_RC "${SRC_DIR}/embedded_nnue.rc")

  list(APPEND STOCKFISH_SOURCES "${EMBED_RC}")

  set_source_files_properties("${EMBED_RC}" PROPERTIES
    COMPILE_FLAGS "/I\"${SRC_DIR}\""
  )
endif()

option(ENABLE_AVX2 "Enable AVX2" OFF)
option(ENABLE_AVX512 "Enable AVX512" OFF)
option(ENABLE_SSSE3 "Enable SSSE3" OFF)
option(ENABLE_SSE2 "Enable SSE2" OFF)
option(ENABLE_MMX "Enable MMX" OFF)
option(ENABLE_AVXVNNI "Enable AVXVNNI (VNNI support)" OFF)
option(OPTIMIZE "Enable optimizations" ON)
option(DEBUG_BUILD "Enable debug build" OFF)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_executable(stockfish ${STOCKFISH_SOURCES})

target_include_directories(stockfish PRIVATE
  "${SRC_DIR}"
  "${SRC_DIR}/nnue"
  "${SRC_DIR}/nnue/features"
  "${SRC_DIR}/syzygy"
)

target_compile_definitions(stockfish PRIVATE NDEBUG USE_POPCNT USE_PEXT)

if(ENABLE_AVX512)
  target_compile_definitions(stockfish PRIVATE USE_AVX512)
endif()
if(ENABLE_AVX2)
  target_compile_definitions(stockfish PRIVATE USE_AVX2)
endif()
if(ENABLE_AVXVNNI)
  target_compile_definitions(stockfish PRIVATE USE_AVXVNNI USE_VNNI)
endif()
if(ENABLE_SSSE3)
  target_compile_definitions(stockfish PRIVATE USE_SSSE3)
endif()
if(ENABLE_SSE2)
  target_compile_definitions(stockfish PRIVATE USE_SSE2)
endif()
if(ENABLE_MMX)
  target_compile_definitions(stockfish PRIVATE USE_MMX)
endif()

if(MSVC)
  set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded" CACHE STRING "" FORCE)
  if(OPTIMIZE)
    target_compile_options(stockfish PRIVATE /O2 /Oi /Ot /Oy /GL)
  endif()
  target_compile_options(stockfish PRIVATE /GS-)
  if(NOT DEBUG_BUILD)
    foreach(cfg IN ITEMS Release RelWithDebInfo MinSizeRel)
      string(TOUPPER "${cfg}" CFG_UP)
      set_property(TARGET stockfish PROPERTY "COMPILE_OPTIONS_${CFG_UP}" "/DNDEBUG")
    endforeach()
  endif()
  if(ENABLE_AVX512)
    target_compile_options(stockfish PRIVATE /arch:AVX512)
  elseif(ENABLE_AVX2)
    target_compile_options(stockfish PRIVATE /arch:AVX2)
  endif()
  target_link_options(stockfish PRIVATE "/STACK:reserve=8388608")
  if(OPTIMIZE)
    target_link_options(stockfish PRIVATE $<$<CONFIG:Release>:/LTCG>)
  endif()
else()
  if(OPTIMIZE)
    target_compile_options(stockfish PRIVATE -O3 -funroll-loops -flto)
    target_link_options(stockfish PRIVATE -flto)
  endif()
  if(NOT DEBUG_BUILD)
    target_compile_definitions(stockfish PRIVATE NDEBUG)
  else()
    target_compile_options(stockfish PRIVATE -g)
  endif()
  find_package(Threads REQUIRED)
  target_link_libraries(stockfish PRIVATE Threads::Threads)
  if(UNIX AND NOT APPLE)
    find_library(RT_LIB rt)
    if(RT_LIB)
      target_link_libraries(stockfish PRIVATE ${RT_LIB})
    endif()
  endif()
  if(ENABLE_AVX512)
    target_compile_options(stockfish PRIVATE -mavx512f -mavx512bw -mavx512dq -mavx512vl)
  endif()
  if(ENABLE_AVX2)
    target_compile_options(stockfish PRIVATE -mavx2 -mbmi)
  endif()
  if(ENABLE_AVXVNNI)
    target_compile_options(stockfish PRIVATE -mavxvnni)
  endif()
  if(ENABLE_SSSE3)
    target_compile_options(stockfish PRIVATE -mssse3)
  endif()
  if(ENABLE_SSE2)
    target_compile_options(stockfish PRIVATE -msse2)
  endif()
  if(ENABLE_MMX)
    target_compile_options(stockfish PRIVATE -mmmx)
  endif()
endif()

execute_process(COMMAND git rev-parse --short=8 HEAD
  WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
  OUTPUT_VARIABLE GIT_SHA
  OUTPUT_STRIP_TRAILING_WHITESPACE
  ERROR_QUIET)
if(GIT_SHA)
  target_compile_definitions(stockfish PRIVATE GIT_SHA="${GIT_SHA}")
endif()

execute_process(COMMAND git show -s --date=format:%Y%m%d --format=%cd HEAD
  WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
  OUTPUT_VARIABLE GIT_DATE
  OUTPUT_STRIP_TRAILING_WHITESPACE
  ERROR_QUIET)
if(GIT_DATE)
  target_compile_definitions(stockfish PRIVATE GIT_DATE="${GIT_DATE}")
endif()

if(WIN32)
  set(NET_SCRIPT "${SCRIPTS_DIR}\\net.ps1")
  add_custom_target(net
    COMMAND powershell -NoProfile -ExecutionPolicy Bypass -File "${NET_SCRIPT}"
    WORKING_DIRECTORY ${SRC_DIR}
  )
else()
  set(NET_SCRIPT "${SCRIPTS_DIR}/net.sh")
  find_program(BASH_EXECUTABLE bash)
  if(BASH_EXECUTABLE)
    add_custom_target(net
      COMMAND ${BASH_EXECUTABLE} "${NET_SCRIPT}"
      WORKING_DIRECTORY ${SRC_DIR}
    )
  else()
    add_custom_target(net
      COMMAND ${CMAKE_COMMAND} -E echo "net.sh requires bash; run ${NET_SCRIPT} manually"
      WORKING_DIRECTORY ${SRC_DIR}
    )
  endif()
endif()

add_dependencies(stockfish net)

find_program(CLANG_FORMAT clang-format-20 clang-format)
if(CLANG_FORMAT)
  add_custom_target(format
    COMMAND ${CLANG_FORMAT} -i ${STOCKFISH_SOURCES} ${STOCKFISH_HEADERS} -style=file
    WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
  )
endif()

add_custom_target(bench
  COMMAND $<TARGET_FILE:stockfish> bench
  DEPENDS stockfish
  WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
)

find_program(STRIP_TOOL strip)
if(STRIP_TOOL AND NOT MSVC)
  add_custom_target(strip
    COMMAND ${STRIP_TOOL} $<TARGET_FILE:stockfish>
    DEPENDS stockfish
  )
endif()

install(TARGETS stockfish RUNTIME DESTINATION bin)
