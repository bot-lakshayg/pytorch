# Native CUDA discovery prototype

PyTorch already enables the CUDA language and links most toolkit libraries via
`CUDA::*` targets. It also runs a vendored `FindCUDA` first and shadows CMake's
`FindCUDAToolkit` with a backport originally intended for CMake 3.10. The source
build now requires CMake 3.27, which provides the toolkit targets used here.

This prototype makes native CMake responsible for compiler and toolkit discovery.
`cmake/public/cuda_discovery.cmake` is the new entry point. The existing
`torch::*` and `caffe2::*` library wrappers remain in `public/cuda.cmake`.

- Prefer `CMAKE_CUDA_COMPILER` / `CUDACXX`, `CMAKE_CUDA_HOST_COMPILER` /
  `CUDAHOSTCXX`, and `CUDAToolkit_ROOT`. Legacy `CUDA_NVCC_EXECUTABLE`,
  `CUDA_HOST_COMPILER`, `CUDA_TOOLKIT_ROOT_DIR`, and `CUDA_HOME` remain fallbacks.
- With no explicit compiler, probe the native toolkit finder to preserve the
  optional-CUDA fallback, then enable the compiler it selected. With an explicit
  compiler, enable it first so CMake derives its toolkit without depending on PATH.
- Keep temporary `CUDA_*` result aliases for ATen, NCCL and packaging. Preserve
  the major.minor version spelling and existing explicit-runtime linkage.
- Replace the header-version `try_run` with a compile-only check through
  `CUDA::cudart`; this check does not execute target code when cross-compiling.
- Remove the shadow `FindCUDAToolkit`, move the separate cuDNN finder into
  `cmake/Modules`, and install the new discovery helper for LibTorch consumers.

## Verification

From the repository root, the deterministic checks need CMake, Ninja, a C++
compiler and Python, but no CUDA installation:

```sh
python3 cmake/tests/cuda/test_discovery.py -v
```

On Linux with CUDA 12.6 or newer, the standalone project configures the actual
public CUDA module, rejects any attempt to load `FindCUDA`, and builds an ordinary
CMake executable against the public runtime, BLAS, FFT, RNG and NVRTC wrappers.
It does not initialize submodules or build PyTorch. The executable queries the
runtime version without launching a kernel, so a GPU is not required.

```sh
cmake -S cmake/tests/cuda -B build/cuda-smoke -G Ninja \
  -DCUDAToolkit_ROOT=/usr/local/cuda
cmake --build build/cuda-smoke
build/cuda-smoke/cuda_discovery_smoke
```

Use a fresh build directory to test `-DCMAKE_CUDA_COMPILER=/path/to/nvcc`,
`CUDACXX`, `CUDA_HOME`, or `-DCAFFE2_STATIC_LINK_CUDA=ON`. To exercise installed
public modules, also pass
`-DTORCH_CMAKE_DIR=/path/to/libtorch/share/cmake/Caffe2`.
The `Native CUDA CMake smoke` workflow covers CUDA 12.6 / CMake 3.27 and CUDA 13.0 /
CMake 4.0 using CUDA development containers on ordinary GitHub runners.

## Remaining work

1. Migrate TensorPipe's `find_package(CUDA)` calls and test-kernel
   `cuda_add_library` in its own repository, then update the submodule. This
   prototype scopes the vendored finder to TensorPipe instead of exposing it
   through PyTorch's public module path. Gloo's enabled toolkit path and the
   vendored Kineto build already use `FindCUDAToolkit`.
2. Migrate architecture selection and compiler flags separately.
   `TORCH_CUDA_ARCH_LIST` still uses the standalone vendored selector for named
   architectures, `+PTX`, autodetection and newer architecture suffixes.
   `CMAKE_CUDA_ARCHITECTURES` is still disabled by the existing code. Audit
   `Codegen.cmake` and the NCCL/NCCL-EP architecture handling before switching it.
3. Change the remaining `CUDA_*` result consumers to native variables or targets,
   then remove the compatibility aliases and the unused legacy finder files.
   cuDNN, NCCL, cuSPARSELt and cuDSS still need separate discovery because CMake's
   toolkit module does not provide these packages.
4. Validate a complete CUDA-enabled PyTorch build and an installed
   `find_package(Torch)` consumer. Include Windows/MSVC, static libraries,
   distributed builds, cross-compilation and multiple installed CUDA versions.
   The standalone smoke build does not establish full-build compatibility.
