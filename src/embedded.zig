const std = @import("std");
const lz4 = @import("lz4.zig");

pub const Entry = struct {
    path: []const u8,
    offset: usize,
    len: usize,
    raw_len: usize,
};

/// Immutable table of precompiled, per-entry LZ4-compressed ZRB1 blobs.
/// `entries` must be sorted ascending by `path`.
pub const Archive = struct {
    blob: []const u8 = &.{},
    entries: []const Entry = &.{},

    pub fn findIndex(self: Archive, path: []const u8) ?usize {
        return std.sort.binarySearch(Entry, self.entries, path, comparePath);
    }

    pub fn find(self: Archive, path: []const u8) ?Entry {
        const idx = self.findIndex(path) orelse return null;
        return self.entries[idx];
    }

    pub fn decompress(self: Archive, alloc: std.mem.Allocator, entry: Entry) ![]align(8) const u8 {
        const out = try alloc.alignedAlloc(u8, .@"8", entry.raw_len);
        errdefer alloc.free(out);
        const n = try lz4.decompress(self.blob[entry.offset..][0..entry.len], out);
        if (n != entry.raw_len) return error.CorruptArchive;
        return out;
    }

    fn comparePath(key: []const u8, item: Entry) std.math.Order {
        return std.mem.order(u8, key, item.path);
    }
};

pub fn fromGenerated(blob: []const u8, comptime raw_entries: anytype) Archive {
    const converted = comptime blk: {
        var out: [raw_entries.len]Entry = undefined;
        for (raw_entries, 0..) |e, i| {
            out[i] = .{
                .path = e.path,
                .offset = e.offset,
                .len = e.len,
                .raw_len = e.raw_len,
            };
        }
        break :blk out;
    };
    return .{
        .blob = blob,
        .entries = &converted,
    };
}
