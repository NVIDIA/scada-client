/*
 * SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
 * SPDX-License-Identifier: Apache-2.0
 */

#include <cooperative_groups.h>

#include <cuda/std/cstddef>
#include <cuda/std/cstdint>

#include <scada/swap/apply_sm>
#include <scada/swap/portal>

namespace scada_nvrtc_test {

struct alignas(4096) page_type {
    ::cuda::std::uint8_t vals_[4096];
};

using portal_type = scada::swap::portal<page_type, 1, scada::device_type::cuda, gdakis::thread_scope_device, 8>;
using state_type = scada::swap::apply_sm::state_t;

template<typename _Span>
__global__ void span_read(_Span span, ::cuda::std::size_t n, typename _Span::element_type * out) {
    const auto i = static_cast<::cuda::std::size_t>(blockIdx.x) * blockDim.x + threadIdx.x;
    if (i < n)
        out[i] = span[i];
}

template<typename _Span>
__global__ void span_write(_Span span, ::cuda::std::size_t n, const typename _Span::element_type * in) {
    const auto i = static_cast<::cuda::std::size_t>(blockIdx.x) * blockDim.x + threadIdx.x;
    if (i < n)
        span[i] = in[i];
}

template<unsigned _Tile, typename _Portal>
__global__ void group_access(_Portal * portal, unsigned slab_id, ::cuda::std::size_t n, page_type * out) {
    auto tile = cooperative_groups::tiled_partition<_Tile>(cooperative_groups::this_thread_block());
    const auto record = static_cast<::cuda::std::size_t>(blockIdx.x) * tile.meta_group_size() + tile.meta_group_rank();
    if (record >= n)
        return;
    typename _Portal::index_type index {
        .offset = static_cast<::cuda::std::uint64_t>(record),
        .id = static_cast<::cuda::std::uint16_t>(slab_id),
    };
    auto & page = out[record];
    portal->get_group(tile, index, page).ok();
    // invert the page before putting it back, so a later get shows whether the put landed
    tile.sync();
    auto * words = reinterpret_cast<::cuda::std::uint64_t *>(&page);
    for (::cuda::std::size_t i = tile.thread_rank(); i < sizeof(page_type) / sizeof(*words); i += _Tile)
        words[i] = ~words[i];
    tile.sync();
    portal->put_group(tile, index, page).ok();
}

template<unsigned _Tile, unsigned _Block, typename _Portal>
__global__ void coop_apply_access(_Portal * portal, unsigned slab_id, ::cuda::std::size_t n, page_type * records) {
    __shared__ __align__(alignof(state_type)) unsigned char state_storage[_Block * sizeof(state_type)];
    auto * all_states = reinterpret_cast<state_type *>(state_storage);

    auto block = cooperative_groups::this_thread_block();
    auto tile = cooperative_groups::tiled_partition<_Tile>(block);
    const unsigned lane = tile.thread_rank();
    auto * states = all_states + tile.meta_group_rank() * _Tile;

    const auto record = static_cast<::cuda::std::size_t>(blockIdx.x) * _Block + threadIdx.x;
    const bool active = record < n;
    new (&states[lane]) state_type();
    block.sync();

    typename _Portal::index_type index {
        .offset = static_cast<::cuda::std::uint64_t>(active ? record : 0),
        .id = static_cast<::cuda::std::uint16_t>(slab_id),
    };
    auto callback = [&](auto & group, page_type & destination, unsigned request_slot) noexcept {
        (void)group;
        (void)destination;
        (void)request_slot;
    };
    auto result = portal->template coop_apply_target<_Tile, _Block>(
        tile, states, index, records + tile.meta_group_rank() * _Tile, callback, active);
    if (result.is_err() || (active && states[lane].is_invalid()))
        __trap();
    tile.sync();
    block.sync();
}

template<unsigned _Tile, unsigned _Block, typename _Portal>
__global__ void coop_apply_scratch_access(
    _Portal * portal, unsigned slab_id, ::cuda::std::size_t n, page_type * scratch) {
    __shared__ __align__(alignof(state_type)) unsigned char state_storage[_Block * sizeof(state_type)];
    auto * all_states = reinterpret_cast<state_type *>(state_storage);

    auto block = cooperative_groups::this_thread_block();
    auto tile = cooperative_groups::tiled_partition<_Tile>(block);
    const unsigned lane = tile.thread_rank();
    auto * states = all_states + tile.meta_group_rank() * _Tile;

    const auto record = static_cast<::cuda::std::size_t>(blockIdx.x) * _Block + threadIdx.x;
    const bool active = record < n;
    new (&states[lane]) state_type();
    block.sync();

    typename _Portal::index_type index {
        .offset = static_cast<::cuda::std::uint64_t>(active ? record : 0),
        .id = static_cast<::cuda::std::uint16_t>(slab_id),
    };
    auto callback = [&](auto & group, page_type & source, unsigned request_slot) noexcept {
        (void)group;
        (void)source;
        (void)request_slot;
    };
    auto result = portal->template coop_apply<_Tile, _Block>(
        tile, states, index, scratch + tile.meta_group_rank() * _Tile, callback, active);
    if (result.is_err())
        __trap();
    tile.sync();
    block.sync();
}

template<typename _Portal>
__global__ void single_access(
    _Portal * portal, unsigned slab_id, ::cuda::std::size_t n, typename _Portal::value_type * out) {
    const auto i = static_cast<::cuda::std::size_t>(blockIdx.x) * blockDim.x + threadIdx.x;
    if (i >= n)
        return;
    typename _Portal::index_type index {
        .offset = static_cast<::cuda::std::uint64_t>(i),
        .id = static_cast<::cuda::std::uint16_t>(slab_id),
    };
    auto value = portal->get(index);
    if (value.is_ok())
        out[i] = value.ok();
    typename _Portal::value_type element {};
    portal->put(index, element).ok();
}

}
