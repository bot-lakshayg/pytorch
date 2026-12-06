#include <cuda_runtime.h>

__global__ void smoke_kernel(int* value) {
  *value = 1;
}

// Do not launch a kernel: this smoke test can run on a host without a GPU.
int main() {
  int version = 0;
  const auto result = cudaRuntimeGetVersion(&version);
  return result == cudaSuccess && version >= 12060 ? 0 : 1;
}
