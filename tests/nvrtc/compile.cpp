/*
 * SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
 * SPDX-License-Identifier: Apache-2.0
 */

#include <nvrtc.h>

#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
#include <vector>

int main(int argc, char ** argv) {
    if (argc != 3) {
        std::cerr << "Usage: scada-client-nvrtc-compile KERNELS OPTIONS\n";
        return 1;
    }

    std::ifstream kernel_file(argv[1]);
    std::ifstream options_file(argv[2]);
    if (!kernel_file || !options_file) {
        std::cerr << "Could not read NVRTC test kernels or options\n";
        return 1;
    }
    const std::string source((std::istreambuf_iterator<char>(kernel_file)), std::istreambuf_iterator<char>());
    std::vector<std::string> options;
    for (std::string line; std::getline(options_file, line);) {
        if (!line.empty())
            options.push_back(line);
    }
#ifdef NDEBUG
    options.emplace_back("-DNDEBUG");
#endif
    std::vector<const char *> raw_options;
    for (const auto & option : options)
        raw_options.push_back(option.c_str());

    nvrtcProgram program;
    auto status = nvrtcCreateProgram(&program, source.c_str(), "portal_kernels.cu", 0, nullptr, nullptr);
    if (status != NVRTC_SUCCESS) {
        std::cerr << nvrtcGetErrorString(status) << '\n';
        return 1;
    }

    // Referencing each specialization makes NVRTC instantiate the kernel body.
    const char * kernels[] = {
        "scada_nvrtc_test::span_read<scada_nvrtc_test::portal_type::span>",
        "scada_nvrtc_test::span_write<scada_nvrtc_test::portal_type::span>",
        "scada_nvrtc_test::group_access<32, scada_nvrtc_test::portal_type>",
        "scada_nvrtc_test::coop_apply_access<32, 128, scada_nvrtc_test::portal_type>",
        "scada_nvrtc_test::coop_apply_scratch_access<32, 128, scada_nvrtc_test::portal_type>",
        "scada_nvrtc_test::single_access<scada_nvrtc_test::portal_type>",
    };
    for (const auto * kernel : kernels) {
        status = nvrtcAddNameExpression(program, kernel);
        if (status != NVRTC_SUCCESS)
            break;
    }
    if (status == NVRTC_SUCCESS)
        status = nvrtcCompileProgram(program, static_cast<int>(raw_options.size()), raw_options.data());
    if (status != NVRTC_SUCCESS) {
        std::cerr << nvrtcGetErrorString(status) << '\n';
        std::size_t log_size = 0;
        if (nvrtcGetProgramLogSize(program, &log_size) == NVRTC_SUCCESS && log_size > 1) {
            std::string log(log_size, '\0');
            if (nvrtcGetProgramLog(program, log.data()) == NVRTC_SUCCESS)
                std::cerr << log.c_str();
        }
    }
    nvrtcDestroyProgram(&program);
    return status == NVRTC_SUCCESS ? 0 : 1;
}
