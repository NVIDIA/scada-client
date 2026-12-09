/*
 * SPDX-FileCopyrightText: Copyright (c) 2026 NVIDIA CORPORATION & AFFILIATES. All rights reserved.
 * SPDX-License-Identifier: Apache-2.0
 */

#include <scada/swap/portal>

static_assert(!scada::swap::detail::valid_cache_geometry<32>(0));
static_assert(!scada::swap::detail::valid_cache_geometry<32>(16));
static_assert(!scada::swap::detail::valid_cache_geometry<7>(8));
static_assert(!scada::swap::detail::valid_cache_geometry<7>(128));
static_assert(scada::swap::detail::valid_cache_geometry<32>(32));
static_assert(scada::swap::detail::valid_cache_geometry<32>(128));
static_assert(scada::swap::detail::valid_cache_geometry<7>(14));
