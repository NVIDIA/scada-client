<!--
SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
SPDX-License-Identifier: Apache-2.0
-->

# Changelog

## 0.6.1

- Fix cooperative portal transfers, cache geometry validation and store cleanup.
- Support compiling portal kernels with CUDA Runtime Compilation (NVRTC).
- Update shared cache, IPC, result, memory and synchronization headers for
  cooperative access and NVRTC.

## Initial release

- Initial source distribution of client APIs, service contracts and utilities
  under Apache-2.0.
- Standalone/source CMake consumption and installed CMake targets.
- Static/shared compile, installation and IPC frame checks.
