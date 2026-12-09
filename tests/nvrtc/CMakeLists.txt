# SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
# SPDX-License-Identifier: Apache-2.0

add_executable(scada-client-nvrtc-compile compile.cpp)
target_compile_features(scada-client-nvrtc-compile PRIVATE cxx_std_17)
target_link_libraries(scada-client-nvrtc-compile PRIVATE CUDA::nvrtc)

# Use the source consumer's transitive headers, including CCCL, ahead of the
# toolkit include directory. NVRTC needs the include paths as compiler options.
set(include_dirs "$<TARGET_PROPERTY:scada-client-api-compile,INCLUDE_DIRECTORIES>")
set(options_file "${CMAKE_CURRENT_BINARY_DIR}/options-$<CONFIG>.txt")
file(
    GENERATE OUTPUT "${options_file}"
    CONTENT "--std=c++20\n--device-as-default-execution-space\n-I$<JOIN:${include_dirs};${CUDAToolkit_INCLUDE_DIRS},\n-I>\n"
)
add_test(
    NAME scada-client-nvrtc-compile
    COMMAND scada-client-nvrtc-compile "${CMAKE_CURRENT_SOURCE_DIR}/portal_kernels.cu" "${options_file}"
)
set_tests_properties(scada-client-nvrtc-compile PROPERTIES TIMEOUT 600)
