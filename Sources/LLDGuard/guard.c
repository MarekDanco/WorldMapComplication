// Workaround for an LLD bug on arm64_32 (see Package.swift).
//
// LLD writes each lazy symbol pointer as 8 bytes with a 4-byte stride, so the last one spills
// 4 bytes past __la_symbol_ptr into the first word of __data. Those bytes are always zero (the
// upper half of a 32-bit address), so a zero word placed first in __data absorbs them harmlessly.
// Package.swift's order file puts this symbol first.
__attribute__((used, section("__DATA,__data"), aligned(8)))
unsigned long long world_map_lld_guard = 0;
