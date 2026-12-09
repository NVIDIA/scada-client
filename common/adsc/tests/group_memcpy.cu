/*
 * SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
 * SPDX-License-Identifier: Apache-2.0
 */

#include <gdakis/adsc/util>
#include <gtest/gtest.h>

#include <cooperative_groups.h>
#include <cuda_runtime_api.h>

#include <cstddef>
#include <cstdint>

namespace {

constexpr std::size_t allocation_size = 256;
constexpr std::uint8_t guard_value = 0xa5;

struct copy_case {
    std::size_t offset;
    std::size_t bytes;
};

__global__ void copy_group(std::uint8_t * dst, const std::uint8_t * src, std::size_t offset, std::size_t bytes) {
    auto group = cooperative_groups::tiled_partition<32>(cooperative_groups::this_thread_block());
    gdakis::adsc::group_memcpy(group, dst + offset, src + offset, bytes);
}

class GroupMemcpyBounds : public testing::TestWithParam<copy_case> {};

TEST_P(GroupMemcpyBounds, CopiesOnlyRequestedBytes) {
    std::uint8_t * src = nullptr;
    std::uint8_t * dst = nullptr;
    ASSERT_EQ(cudaSuccess, cudaMallocManaged(&src, allocation_size));
    ASSERT_EQ(cudaSuccess, cudaMallocManaged(&dst, allocation_size));
    ASSERT_EQ(0u, reinterpret_cast<std::uintptr_t>(src) % 128);
    ASSERT_EQ(0u, reinterpret_cast<std::uintptr_t>(dst) % 128);

    for (std::size_t i = 0; i < allocation_size; ++i) {
        src[i] = static_cast<std::uint8_t>((i * 37 + 11) & 0xff);
        dst[i] = guard_value;
    }

    const auto test = GetParam();
    ASSERT_LE(test.offset + test.bytes, allocation_size);
    copy_group<<<1, 32>>>(dst, src, test.offset, test.bytes);
    ASSERT_EQ(cudaSuccess, cudaGetLastError());
    ASSERT_EQ(cudaSuccess, cudaDeviceSynchronize());

    for (std::size_t i = 0; i < allocation_size; ++i) {
        if (i >= test.offset && i < test.offset + test.bytes)
            EXPECT_EQ(src[i], dst[i]) << "mismatch at byte " << i;
        else
            EXPECT_EQ(guard_value, dst[i]) << "guard changed at byte " << i;
    }

    EXPECT_EQ(cudaSuccess, cudaFree(dst));
    EXPECT_EQ(cudaSuccess, cudaFree(src));
}

INSTANTIATE_TEST_SUITE_P(VectorAndTailPaths, GroupMemcpyBounds,
    testing::Values(copy_case { 0, 33 }, // 128-byte aligned: one 32-byte vector and a one-byte tail.
        copy_case { 8, 17 }, // 8-byte aligned: two vectors and a one-byte tail.
        copy_case { 4, 9 }, // 4-byte aligned: two vectors and a one-byte tail.
        copy_case { 1, 15 }, // Byte fallback.
        copy_case { 0, 64 }, // Exact 32-byte vector multiple.
        copy_case { 8, 16 }, // Exact 8-byte vector multiple.
        copy_case { 4, 8 })); // Exact 4-byte vector multiple.

} // namespace
