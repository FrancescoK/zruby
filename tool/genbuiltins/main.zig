const std = @import("std");
const builtins = @import("builtins");
const iseq_binary = builtins.iseq_binary;
const primitive = builtins.primitive;

const EmbeddedRecord = struct {
    path: []const u8,
    offset: usize,
    len: usize,
};

const PackedArchive = struct {
    blob: []const u8,
    entries: []const EmbeddedRecord,
};

fn packArchive(
    alloc: std.mem.Allocator,
    paths: []const []const u8,
    encoded: []const builtins.EncodedISeq,
    target_hash: u64,
) !PackedArchive {
    std.debug.assert(paths.len == encoded.len);
    var blob: std.ArrayList(u8) = .empty;
    var records: std.ArrayList(EmbeddedRecord) = .empty;

    for (paths, encoded) |path, enc| {
        while (blob.items.len % 8 != 0) try blob.append(alloc, 0);
        const offset = blob.items.len;
        const bytes = try iseq_binary.dumpWithTargetHash(alloc, &.{enc}, target_hash);
        try blob.appendSlice(alloc, bytes);
        try records.append(alloc, .{
            .path = path,
            .offset = offset,
            .len = bytes.len,
        });
    }

    std.mem.sort(EmbeddedRecord, records.items, {}, struct {
        fn lessThan(_: void, a: EmbeddedRecord, b: EmbeddedRecord) bool {
            return std.mem.lessThan(u8, a.path, b.path);
        }
    }.lessThan);

    for (records.items[0..records.items.len -| 1], records.items[1..]) |a, b| {
        if (std.mem.eql(u8, a.path, b.path)) {
            std.debug.panic("duplicate embedded path: {s}", .{a.path});
        }
    }

    return .{
        .blob = try blob.toOwnedSlice(alloc),
        .entries = try records.toOwnedSlice(alloc),
    };
}

fn writeEntries(w: *std.Io.Writer, name: []const u8, entries: []const EmbeddedRecord) !void {
    try w.print("pub const {s} = [_]EmbeddedEntry{{\n", .{name});
    for (entries) |e| {
        try w.print("    .{{ .path = \"{f}\", .offset = {d}, .len = {d} }},\n", .{
            std.zig.fmtString(e.path),
            e.offset,
            e.len,
        });
    }
    try w.writeAll("};\n");
}

pub fn main(init: std.process.Init) !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const scratch = arena.allocator();
    const io = init.io;

    var args = try init.minimal.args.iterateAllocator(scratch);
    defer args.deinit();

    _ = args.next(); // exe
    const out_dir_path = args.next() orelse {
        std.debug.print("Usage: genbuiltins <output_dir> [--embed <logical_path> <file_path>]... [dep_files...]\n", .{});
        return error.InvalidArgs;
    };

    var embed_paths: std.ArrayList([]const u8) = .empty;
    var embed_encoded: std.ArrayList(builtins.EncodedISeq) = .empty;
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--embed")) {
            const logical_path = args.next() orelse return error.InvalidArgs;
            const file_path = args.next() orelse return error.InvalidArgs;
            const src = try std.Io.Dir.cwd().readFileAlloc(io, file_path, scratch, .unlimited);
            const enc = try builtins.compileUserFile(scratch, logical_path, src);
            try embed_paths.append(scratch, logical_path);
            try embed_encoded.append(scratch, enc);
        }
    }

    var lazy_names: [builtins.lazy_features.len][]const u8 = undefined;
    for (builtins.lazy_features, 0..) |f, i| lazy_names[i] = f.name;

    // 1. Release bundle: eager core + lazy builtins + embedded stdlib, base primitives only
    const release_split = try builtins.compileSplitFeatures(scratch, &builtins.eager_features, &builtins.lazy_features, &primitive.base_table);
    const release_hash = iseq_binary.computeTargetHashForTable(&primitive.base_table);
    const release_bytes = try iseq_binary.dumpWithTargetHash(scratch, release_split.eager, release_hash);
    const release_lazy = try packArchive(scratch, &lazy_names, release_split.lazy, release_hash);
    const release_embedded = try packArchive(scratch, embed_paths.items, embed_encoded.items, release_hash);

    // 2. Test/Debug bundle: eager core + test builtins + lazy builtins + embedded stdlib, all primitives
    const test_split = try builtins.compileSplitFeatures(scratch, &builtins.all_eager_features, &builtins.lazy_features, &primitive.all_table);
    const test_hash = iseq_binary.computeTargetHashForTable(&primitive.all_table);
    const test_bytes = try iseq_binary.dumpWithTargetHash(scratch, test_split.eager, test_hash);
    const test_lazy = try packArchive(scratch, &lazy_names, test_split.lazy, test_hash);
    const test_embedded = try packArchive(scratch, embed_paths.items, embed_encoded.items, test_hash);

    var out_dir = try std.Io.Dir.cwd().createDirPathOpen(io, out_dir_path, .{});
    defer out_dir.close(io);

    try out_dir.writeFile(io, .{ .sub_path = "builtins.bin", .data = release_bytes });
    try out_dir.writeFile(io, .{ .sub_path = "builtins_test.bin", .data = test_bytes });
    try out_dir.writeFile(io, .{ .sub_path = "lazy_builtins.bin", .data = release_lazy.blob });
    try out_dir.writeFile(io, .{ .sub_path = "lazy_builtins_test.bin", .data = test_lazy.blob });
    try out_dir.writeFile(io, .{ .sub_path = "embedded.bin", .data = release_embedded.blob });
    try out_dir.writeFile(io, .{ .sub_path = "embedded_test.bin", .data = test_embedded.blob });

    var zig_src: std.Io.Writer.Allocating = .init(scratch);
    try zig_src.writer.writeAll(
        \\pub const EmbeddedEntry = struct {
        \\    path: []const u8,
        \\    offset: usize,
        \\    len: usize,
        \\};
        \\pub const release_data: []align(8) const u8 = @alignCast(@embedFile("builtins.bin"));
        \\pub const test_data: []align(8) const u8 = @alignCast(@embedFile("builtins_test.bin"));
        \\pub const release_lazy_builtins_blob: []align(8) const u8 = @alignCast(@embedFile("lazy_builtins.bin"));
        \\pub const test_lazy_builtins_blob: []align(8) const u8 = @alignCast(@embedFile("lazy_builtins_test.bin"));
        \\pub const release_embedded_blob: []align(8) const u8 = @alignCast(@embedFile("embedded.bin"));
        \\pub const test_embedded_blob: []align(8) const u8 = @alignCast(@embedFile("embedded_test.bin"));
        \\
    );
    try writeEntries(&zig_src.writer, "release_lazy_builtins_entries", release_lazy.entries);
    try writeEntries(&zig_src.writer, "test_lazy_builtins_entries", test_lazy.entries);
    try writeEntries(&zig_src.writer, "release_embedded_entries", release_embedded.entries);
    try writeEntries(&zig_src.writer, "test_embedded_entries", test_embedded.entries);

    try out_dir.writeFile(io, .{ .sub_path = "builtins_data.zig", .data = zig_src.written() });
}
