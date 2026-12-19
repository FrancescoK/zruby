const std = @import("std");

pub const Entry = struct {
    path: []const u8,
    offset: usize,
    len: usize,
};

/// Immutable table of precompiled ZRB1 blobs embedded in the binary.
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

    pub fn slice(self: Archive, entry: Entry) []const u8 {
        return self.blob[entry.offset..][0..entry.len];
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
            };
        }
        break :blk out;
    };
    return .{
        .blob = blob,
        .entries = &converted,
    };
}
