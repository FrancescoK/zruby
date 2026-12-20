const std = @import("std");

// Zig's `std.compress` provides flate/lzma/xz/zstd, not LZ4; we implement the
// standard LZ4 block format here for fast per-entry decompression of embedded
// ZRB1 archives.

const min_match = 4;
const max_distance = 65535;
const last_literals = 5;
const mf_limit = 12;
const hash_bits = 15;
const hash_size = 1 << hash_bits;
const chain_bits = 16;
const chain_size = 1 << chain_bits;
const chain_mask = chain_size - 1;
const max_chain_steps = 64;
const no_pos: u32 = std.math.maxInt(u32);

pub const DecompressError = error{
    CorruptArchive,
};

fn readU32(src: []const u8, pos: usize) u32 {
    return std.mem.readInt(u32, src[pos..][0..4], .little);
}

fn hash4(src: []const u8, pos: usize) u32 {
    return (readU32(src, pos) *% 2654435761) >> (32 - hash_bits);
}

fn commonPrefixLen(src: []const u8, a: usize, b: usize, limit: usize) usize {
    var len: usize = 0;
    while (b + len + 8 <= limit) {
        const wa = std.mem.readInt(u64, src[a + len ..][0..8], .little);
        const wb = std.mem.readInt(u64, src[b + len ..][0..8], .little);
        const diff = wa ^ wb;
        if (diff != 0) return len + (@ctz(diff) >> 3);
        len += 8;
    }
    while (b + len < limit and src[a + len] == src[b + len]) : (len += 1) {}
    return len;
}

const Match = struct {
    offset: u16,
    len: usize,
};

pub const Compressor = struct {
    head: [hash_size]u32,
    chain: [chain_size]u32,

    pub fn init(self: *Compressor) void {
        @memset(&self.head, no_pos);
    }

    fn insert(self: *Compressor, src: []const u8, pos: usize) void {
        const h = hash4(src, pos);
        self.chain[pos & chain_mask] = self.head[h];
        self.head[h] = @intCast(pos);
    }

    fn findBestMatch(self: *const Compressor, src: []const u8, pos: usize, limit: usize) ?Match {
        const h = hash4(src, pos);
        var cand = self.head[h];
        var best_len: usize = min_match - 1;
        var best_off: u16 = 0;
        var steps: usize = 0;
        const first4 = readU32(src, pos);

        while (cand != no_pos and steps < max_chain_steps) : (steps += 1) {
            const dist = pos - cand;
            if (dist == 0 or dist > max_distance) break;
            if (best_len >= min_match and cand + best_len < limit and src[cand + best_len] != src[pos + best_len]) {
                const next = self.chain[cand & chain_mask];
                if (next >= cand) break;
                cand = next;
                continue;
            }
            if (readU32(src, cand) == first4) {
                const len = 4 + commonPrefixLen(src, cand + 4, pos + 4, limit);
                if (len > best_len) {
                    best_len = len;
                    best_off = @intCast(dist);
                    if (pos + len == limit) break;
                }
            }
            const next = self.chain[cand & chain_mask];
            if (next >= cand) break;
            cand = next;
        }

        if (best_len < min_match) return null;
        return .{ .offset = best_off, .len = best_len };
    }

    pub fn compress(self: *Compressor, alloc: std.mem.Allocator, src: []const u8) ![]u8 {
        self.init();
        var out: std.ArrayList(u8) = .empty;
        errdefer out.deinit(alloc);
        try out.ensureTotalCapacity(alloc, src.len / 2 + 16);

        if (src.len < mf_limit) {
            try writeLiterals(&out, alloc, src);
            return try out.toOwnedSlice(alloc);
        }

        const match_limit = src.len - last_literals;
        const mf_end = src.len - mf_limit;
        var anchor: usize = 0;
        var pos: usize = 0;

        while (pos <= mf_end) {
            const m = self.findBestMatch(src, pos, match_limit) orelse {
                self.insert(src, pos);
                pos += 1;
                continue;
            };
            self.insert(src, pos);

            // 1-step lazy match: if `pos + 1` yields a strictly longer match, emit `src[pos]` as a literal.
            if (pos + 1 <= mf_end) {
                if (self.findBestMatch(src, pos + 1, match_limit)) |better| {
                    if (better.len > m.len + 1) {
                        pos += 1;
                        continue;
                    }
                }
            }

            try writeSequence(&out, alloc, src[anchor..pos], m.offset, m.len);
            const end = pos + m.len;
            var p = pos + 1;
            const insert_end = @min(end, mf_end + 1);
            while (p < insert_end) : (p += 1) {
                self.insert(src, p);
            }
            pos = end;
            anchor = pos;
        }

        try writeLiterals(&out, alloc, src[anchor..]);
        return try out.toOwnedSlice(alloc);
    }
};

fn writeExtraLen(out: *std.ArrayList(u8), alloc: std.mem.Allocator, extra: usize) !void {
    var rem = extra;
    while (rem >= 255) : (rem -= 255) {
        try out.append(alloc, 255);
    }
    try out.append(alloc, @intCast(rem));
}

fn writeLiterals(out: *std.ArrayList(u8), alloc: std.mem.Allocator, lits: []const u8) !void {
    const token: u8 = @as(u8, @intCast(@min(lits.len, 15))) << 4;
    try out.append(alloc, token);
    if (lits.len >= 15) try writeExtraLen(out, alloc, lits.len - 15);
    try out.appendSlice(alloc, lits);
}

fn writeSequence(out: *std.ArrayList(u8), alloc: std.mem.Allocator, lits: []const u8, offset: u16, match_len: usize) !void {
    const ml_code = match_len - min_match;
    const token: u8 = (@as(u8, @intCast(@min(lits.len, 15))) << 4) | @as(u8, @intCast(@min(ml_code, 15)));
    try out.append(alloc, token);
    if (lits.len >= 15) try writeExtraLen(out, alloc, lits.len - 15);
    try out.appendSlice(alloc, lits);
    var off_bytes: [2]u8 = undefined;
    std.mem.writeInt(u16, &off_bytes, offset, .little);
    try out.appendSlice(alloc, &off_bytes);
    if (ml_code >= 15) try writeExtraLen(out, alloc, ml_code - 15);
}

pub fn decompress(src: []const u8, dst: []u8) DecompressError!usize {
    var ip: usize = 0;
    var op: usize = 0;

    while (ip < src.len) {
        const token = src[ip];
        ip += 1;

        var lit_len: usize = token >> 4;
        if (lit_len == 15) {
            while (true) {
                if (ip >= src.len) return error.CorruptArchive;
                const b = src[ip];
                ip += 1;
                lit_len += b;
                if (b != 255) break;
            }
        }

        if (ip + lit_len > src.len or op + lit_len > dst.len) return error.CorruptArchive;
        @memcpy(dst[op..][0..lit_len], src[ip..][0..lit_len]);
        ip += lit_len;
        op += lit_len;

        if (ip == src.len) break;

        if (ip + 2 > src.len) return error.CorruptArchive;
        const offset: usize = std.mem.readInt(u16, src[ip..][0..2], .little);
        ip += 2;
        if (offset == 0 or offset > op) return error.CorruptArchive;

        var match_len: usize = (token & 0x0f) + min_match;
        if ((token & 0x0f) == 15) {
            while (true) {
                if (ip >= src.len) return error.CorruptArchive;
                const b = src[ip];
                ip += 1;
                match_len += b;
                if (b != 255) break;
            }
        }

        if (op + match_len > dst.len) return error.CorruptArchive;
        const match_start = op - offset;
        if (offset >= match_len) {
            @memcpy(dst[op..][0..match_len], dst[match_start..][0..match_len]);
        } else if (offset == 1) {
            @memset(dst[op..][0..match_len], dst[match_start]);
        } else {
            for (0..match_len) |i| {
                dst[op + i] = dst[match_start + i];
            }
        }
        op += match_len;
    }

    return op;
}

const testing = std.testing;

test "LZ4 round-trip across empty, small, overlapping, and repetitive inputs" {
    const alloc = testing.allocator;
    const comp = try alloc.create(Compressor);
    defer alloc.destroy(comp);

    var repeating: [4096]u8 = undefined;
    for (&repeating, 0..) |*b, i| b.* = @intCast(i % 3);

    var zeros: [2048]u8 = @splat(0);
    var mixed: [8192]u8 = undefined;
    for (&mixed, 0..) |*b, i| {
        b.* = if (i % 64 < 40) 0 else @intCast((i *% 37) & 0xff);
    }

    const cases = [_][]const u8{
        "",
        "a",
        "hello world",
        "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        &repeating,
        &zeros,
        &mixed,
    };

    for (cases) |input| {
        const encoded = try comp.compress(alloc, input);
        defer alloc.free(encoded);
        const decoded = try alloc.alloc(u8, input.len);
        defer alloc.free(decoded);
        const n = try decompress(encoded, decoded);
        try testing.expectEqual(input.len, n);
        try testing.expectEqualSlices(u8, input, decoded);
    }
}
