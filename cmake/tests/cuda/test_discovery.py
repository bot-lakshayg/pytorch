"""Check optional CUDA configuration and diagnostics without a CUDA install."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class CudaDiscoveryTest(unittest.TestCase):
    def configure(self, *options):
        env = os.environ.copy()
        # Make these checks deterministic even on CUDA development machines.
        for name in (
            "CUDACXX",
            "CUDAHOSTCXX",
            "CUDA_HOME",
            "CUDA_PATH",
            "CUDA_NVCC_EXECUTABLE",
            "CUDA_HOST_COMPILER",
            "CUDAToolkit_ROOT",
        ):
            env.pop(name, None)
        with tempfile.TemporaryDirectory(prefix="torch-cuda-discovery-") as build:
            return subprocess.run(
                [
                    "cmake",
                    "-S",
                    str(Path(__file__).resolve().parent),
                    "-B",
                    build,
                    "-G",
                    "Ninja",
                    "-DCMAKE_DISABLE_FIND_PACKAGE_CUDAToolkit=ON",
                    *options,
                ],
                env=env,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                check=False,
            )

    def test_optional_cuda_falls_back(self):
        result = self.configure(
            "-DTEST_CUDA_REQUIRED=OFF", "-DTEST_EXPECT_NO_CUDA=ON"
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("Optional CUDA fallback passed", result.stdout)

    def test_explicit_cuda_fails_with_actionable_diagnostic(self):
        result = self.configure("-DTEST_CUDA_REQUIRED=ON")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("CUDA was explicitly requested", result.stdout)
        self.assertIn("CUDAToolkit_ROOT or CMAKE_CUDA_COMPILER", result.stdout)

    def test_explicit_bad_compiler_is_not_silently_disabled(self):
        result = self.configure(
            "-DTEST_CUDA_REQUIRED=OFF",
            "-DCMAKE_CUDA_COMPILER=/does-not-exist/nvcc",
        )
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("Optional CUDA fallback passed", result.stdout)
        self.assertIn("enable_language", result.stdout)


if __name__ == "__main__":
    unittest.main()
