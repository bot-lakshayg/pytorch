# Use CMake's CUDA language for the compiler and FindCUDAToolkit for libraries.
# Keep the old inputs as fallbacks while callers migrate to CMake's names.
if(NOT DEFINED CMAKE_CUDA_COMPILER AND NOT DEFINED ENV{CUDACXX})
  if(CUDA_NVCC_EXECUTABLE)
    set(CMAKE_CUDA_COMPILER "${CUDA_NVCC_EXECUTABLE}")
  elseif(DEFINED ENV{CUDA_NVCC_EXECUTABLE})
    set(CMAKE_CUDA_COMPILER "$ENV{CUDA_NVCC_EXECUTABLE}")
  endif()
endif()

if(NOT DEFINED CUDAToolkit_ROOT AND NOT DEFINED ENV{CUDAToolkit_ROOT})
  if(CUDA_TOOLKIT_ROOT_DIR)
    set(CUDAToolkit_ROOT "${CUDA_TOOLKIT_ROOT_DIR}")
  elseif(DEFINED ENV{CUDA_HOME})
    set(CUDAToolkit_ROOT "$ENV{CUDA_HOME}")
  endif()
endif()

# Select the host compiler before enabling CUDA. An explicit native setting
# (including CUDAHOSTCXX) takes precedence over the legacy input and Clang default.
if(NOT DEFINED CMAKE_CUDA_HOST_COMPILER AND NOT DEFINED ENV{CUDAHOSTCXX})
  if(CUDA_HOST_COMPILER)
    set(CMAKE_CUDA_HOST_COMPILER "${CUDA_HOST_COMPILER}")
  elseif(DEFINED ENV{CUDA_HOST_COMPILER})
    set(CMAKE_CUDA_HOST_COMPILER "$ENV{CUDA_HOST_COMPILER}")
  elseif(CMAKE_CXX_COMPILER_ID MATCHES "Clang")
    set(CMAKE_CUDA_HOST_COMPILER "${CMAKE_CXX_COMPILER}")
  endif()
endif()

# Optional CUDA builds must still configure on machines without a toolkit.
# Probe with the native finder only when no compiler was explicitly selected.
# In that case use its nvcc, so a root hint cannot select libraries from one
# installation and a compiler from another installation on PATH.
if(NOT CMAKE_CUDA_COMPILER AND NOT DEFINED ENV{CUDACXX})
  find_package(CUDAToolkit QUIET)
  if(NOT CUDAToolkit_FOUND OR NOT CUDAToolkit_NVCC_EXECUTABLE)
    if(_USE_CUDA_EXPLICITLY_SET AND USE_CUDA)
      message(FATAL_ERROR
        "PyTorch: CUDA was explicitly requested (USE_CUDA=1) but cannot be found. "
        "Install the CUDA toolkit and set CUDAToolkit_ROOT or CMAKE_CUDA_COMPILER. "
        "To build without CUDA, set USE_CUDA=0.")
    endif()
    message(WARNING "PyTorch: CUDA cannot be found. Building without CUDA support.")
    set(CUDA_FOUND OFF)
    set(CAFFE2_USE_CUDA OFF)
    return()
  endif()
  set(CMAKE_CUDA_COMPILER "${CUDAToolkit_NVCC_EXECUTABLE}")
endif()

enable_language(CUDA)
if(NOT DEFINED CMAKE_CUDA_STANDARD)
  set(CMAKE_CUDA_STANDARD "${CMAKE_CXX_STANDARD}")
endif()
set(CMAKE_CUDA_STANDARD_REQUIRED ON)

# Once the compiler is enabled, CMake finds the toolkit belonging to it.
# This also handles explicitly selected compilers outside PATH and cross builds.
find_package(CUDAToolkit REQUIRED)
if(NOT CMAKE_CUDA_COMPILER_VERSION VERSION_EQUAL CUDAToolkit_VERSION)
  message(FATAL_ERROR
    "Found two conflicting CUDA versions: compiler ${CMAKE_CUDA_COMPILER_VERSION} "
    "(${CMAKE_CUDA_COMPILER}) and toolkit ${CUDAToolkit_VERSION} "
    "(${CUDAToolkit_INCLUDE_DIRS}). Configure with a consistent CUDA toolchain.")
endif()
if(CUDAToolkit_VERSION VERSION_LESS 12.6)
  message(FATAL_ERROR "PyTorch requires CUDA 12.6 or above.")
endif()

# Retain the mixed-header diagnostic without executing a target binary. The
# imported target supplies the toolkit headers, including in cross builds.
block()
  include(CheckCXXSourceCompiles)
  set(CMAKE_REQUIRED_LIBRARIES CUDA::cudart)
  set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
  math(EXPR _torch_cuda_header_version
    "${CUDAToolkit_VERSION_MAJOR} * 1000 + ${CUDAToolkit_VERSION_MINOR} * 10")
  unset(_torch_cuda_headers_match CACHE)
  check_cxx_source_compiles("
    #include <cuda.h>
    static_assert(CUDA_VERSION == ${_torch_cuda_header_version}, \"CUDA header/toolkit mismatch\");
    int main() { return 0; }
  " _torch_cuda_headers_match)
  if(NOT _torch_cuda_headers_match)
    message(FATAL_ERROR "PyTorch: CUDA headers do not match toolkit ${CUDAToolkit_VERSION}. See the CMake configure log.")
  endif()
endblock()

# Temporary output compatibility for ATen, NCCL, packaging and other callers.
# These are aliases of CMake's results, not a second discovery implementation.
# Preserve the legacy major.minor spelling: some callers compare against 12.9.
set(CUDA_FOUND "${CUDAToolkit_FOUND}")
set(CUDA_VERSION_MAJOR "${CUDAToolkit_VERSION_MAJOR}")
set(CUDA_VERSION_MINOR "${CUDAToolkit_VERSION_MINOR}")
set(CUDA_VERSION "${CUDA_VERSION_MAJOR}.${CUDA_VERSION_MINOR}")
set(CUDA_VERSION_STRING "${CUDA_VERSION}")
set(CUDA_NVCC_EXECUTABLE "${CMAKE_CUDA_COMPILER}")
get_filename_component(CUDA_TOOLKIT_ROOT_DIR "${CUDAToolkit_BIN_DIR}" DIRECTORY)
set(CUDA_INCLUDE_DIRS "${CUDAToolkit_INCLUDE_DIRS}")
# Preserve the old explicit-runtime linkage, including the Windows default.
# CMAKE_CUDA_RUNTIME_LIBRARY remains available for native target configuration.
if(NOT MSVC)
  set(CUDA_USE_STATIC_CUDA_RUNTIME OFF)
elseif(NOT DEFINED CUDA_USE_STATIC_CUDA_RUNTIME)
  set(CUDA_USE_STATIC_CUDA_RUNTIME ON)
endif()
if(CUDA_USE_STATIC_CUDA_RUNTIME)
  set(CUDA_LIBRARIES CUDA::cudart_static)
else()
  set(CUDA_LIBRARIES CUDA::cudart)
endif()

message(STATUS "PyTorch: CUDA detected: ${CUDAToolkit_VERSION}")
message(STATUS "PyTorch: CUDA compiler is: ${CMAKE_CUDA_COMPILER}")
message(STATUS "PyTorch: CUDA toolkit directory: ${CUDA_TOOLKIT_ROOT_DIR}")
