cmake_minimum_required(VERSION 3.27)
project(torch_cuda_discovery_smoke LANGUAGES CXX)

# Exercise the same public entry point used by the build and installed LibTorch,
# without initializing PyTorch's unrelated dependencies or requiring a GPU.
get_filename_component(TORCH_SOURCE_DIR "${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)
set(TORCH_CMAKE_DIR "${TORCH_SOURCE_DIR}/cmake" CACHE PATH
  "Source cmake directory or installed share/cmake/Caffe2 directory")
list(PREPEND CMAKE_MODULE_PATH
  "${CMAKE_CURRENT_LIST_DIR}/no_find_cuda"
  "${TORCH_CMAKE_DIR}/Modules"
  "${TORCH_CMAKE_DIR}")
set(CMAKE_CXX_STANDARD 20)
set(TORCH_CUDA_ARCH_LIST "8.0" CACHE STRING "Architectures for the smoke build")
option(TEST_CUDA_REQUIRED "Fail if CUDA is unavailable" ON)
option(TEST_EXPECT_NO_CUDA "Require the optional-CUDA fallback" OFF)
set(USE_CUDA ON)
set(CAFFE2_USE_CUDA ON)
set(_USE_CUDA_EXPLICITLY_SET "${TEST_CUDA_REQUIRED}")
include("${TORCH_CMAKE_DIR}/public/utils.cmake")
include("${TORCH_CMAKE_DIR}/public/cuda.cmake")

if(NOT CAFFE2_USE_CUDA)
  if(NOT TEST_EXPECT_NO_CUDA)
    message(FATAL_ERROR "The smoke build requires a CUDA toolkit")
  endif()
  message(STATUS "Optional CUDA fallback passed")
  return()
endif()
if(TEST_EXPECT_NO_CUDA)
  message(FATAL_ERROR "Unexpectedly enabled CUDA")
endif()
if(COMMAND cuda_add_library)
  message(FATAL_ERROR "The public CUDA configuration loaded legacy FindCUDA")
endif()
if(NOT CUDA_FOUND OR NOT CUDA_VERSION STREQUAL "${CUDAToolkit_VERSION_MAJOR}.${CUDAToolkit_VERSION_MINOR}")
  message(FATAL_ERROR "The legacy result aliases do not match the native toolkit")
endif()
foreach(cuda_target torch::cudart caffe2::cuda caffe2::cublas caffe2::cufft
    caffe2::curand caffe2::nvrtc caffe2::nvrtc_runtime)
  if(NOT TARGET ${cuda_target})
    message(FATAL_ERROR "Missing public target ${cuda_target}")
  endif()
endforeach()
if(NOT CUDA_NVRTC_LIB OR NOT EXISTS "${CUDA_NVRTC_LIB}")
  message(FATAL_ERROR "NVRTC was not found by the native toolkit finder")
endif()

# Ordinary CMake targets must compile .cu sources and inherit runtime headers
# and linkage from the imported target. Building this needs nvcc, not a GPU.
add_executable(cuda_discovery_smoke smoke.cu)
target_link_libraries(cuda_discovery_smoke PRIVATE torch::cudart caffe2::cublas
  caffe2::cufft caffe2::curand caffe2::nvrtc_runtime)
