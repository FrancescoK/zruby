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

const GemMeta = struct {
    name: []const u8,
    version: []const u8,
    deps: []const []const u8,
    files: []const []const u8,
};

const FilePatch = struct {
    logical_path: []const u8,
    needle: []const u8,
    replacement: []const u8,
    applied: bool = false,
};

fn applyPatches(alloc: std.mem.Allocator, patches: []FilePatch, logical_path: []const u8, raw: []const u8) ![]const u8 {
    var src = raw;
    for (patches) |*p| {
        if (!std.mem.eql(u8, p.logical_path, logical_path)) continue;
        const pos = std.mem.indexOf(u8, src, p.needle) orelse
            std.debug.panic("patch target not found in {s}: {s}", .{ logical_path, p.needle });
        src = try std.mem.concat(alloc, u8, &.{
            src[0..pos],
            p.replacement,
            src[pos + p.needle.len ..],
        });
        p.applied = true;
    }
    return src;
}

fn splitCsv(alloc: std.mem.Allocator, raw: []const u8) ![]const []const u8 {
    if (raw.len == 0) return &.{};
    var out: std.ArrayList([]const u8) = .empty;
    var it = std.mem.splitScalar(u8, raw, ',');
    while (it.next()) |item| {
        if (item.len > 0) try out.append(alloc, item);
    }
    return try out.toOwnedSlice(alloc);
}

fn writeRubyString(w: *std.Io.Writer, s: []const u8) !void {
    try w.print("\"{f}\"", .{std.zig.fmtString(s)});
}

fn writeGemList(w: *std.Io.Writer, const_name: []const u8, gems: []const GemMeta) !void {
    try w.print("    {s} = [\n", .{const_name});
    for (gems) |g| {
        try w.writeAll("      [");
        try writeRubyString(w, g.name);
        try w.writeAll(", ");
        try writeRubyString(w, g.version);
        try w.writeAll(", [\"lib\"].freeze, [");
        for (g.deps, 0..) |d, i| {
            if (i > 0) try w.writeAll(", ");
            try writeRubyString(w, d);
        }
        try w.writeAll("].freeze, {");
        for (g.files, 0..) |f, i| {
            if (i > 0) try w.writeAll(", ");
            try writeRubyString(w, f);
            try w.writeAll(" => true");
        }
        try w.writeAll("}.freeze].freeze,\n");
    }
    try w.writeAll("    ].freeze\n");
}

fn generateEmbeddedGemsRuby(
    alloc: std.mem.Allocator,
    bundled: []const GemMeta,
    defaults: []const GemMeta,
) ![]const u8 {
    var out: std.Io.Writer.Allocating = .init(alloc);
    try out.writer.writeAll(
        \\# frozen_string_literal: true
        \\module Gem
        \\  module ZRubyEmbedded
        \\
    );
    try writeGemList(&out.writer, "BUNDLED_GEMS", bundled);
    try writeGemList(&out.writer, "DEFAULT_GEMS", defaults);
    try out.writer.writeAll(
        \\  end
        \\end
        \\
    );
    return out.written();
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
        std.debug.print("Usage: genbuiltins <output_dir> [--ruby-version <v>] [--embed <logical> <file>]... [--embed-gem <name> <ver> <deps> <lib_dir>]... [--default-gem <name> <ver> <files>]... [dep_files...]\n", .{});
        return error.InvalidArgs;
    };

    var ruby_version: []const u8 = "4.1.0";
    var patches: std.ArrayList(FilePatch) = .empty;
    var embed_paths: std.ArrayList([]const u8) = .empty;
    var release_embed_encoded: std.ArrayList(builtins.EncodedISeq) = .empty;
    var test_embed_encoded: std.ArrayList(builtins.EncodedISeq) = .empty;
    var bundled_gems: std.ArrayList(GemMeta) = .empty;
    var default_gems: std.ArrayList(GemMeta) = .empty;

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--ruby-version")) {
            ruby_version = args.next() orelse return error.InvalidArgs;
        } else if (std.mem.eql(u8, arg, "--patch")) {
            const logical_path = args.next() orelse return error.InvalidArgs;
            const needle = args.next() orelse return error.InvalidArgs;
            const replacement = args.next() orelse return error.InvalidArgs;
            try patches.append(scratch, .{
                .logical_path = logical_path,
                .needle = needle,
                .replacement = replacement,
            });
        } else if (std.mem.eql(u8, arg, "--embed")) {
            const logical_path = args.next() orelse return error.InvalidArgs;
            const file_path = args.next() orelse return error.InvalidArgs;
            const raw = try std.Io.Dir.cwd().readFileAlloc(io, file_path, scratch, .unlimited);
            const src = try applyPatches(scratch, patches.items, logical_path, raw);
            const enc = try builtins.compileUserFile(scratch, logical_path, src, null);
            try embed_paths.append(scratch, logical_path);
            try release_embed_encoded.append(scratch, enc);
            try test_embed_encoded.append(scratch, enc);
        } else if (std.mem.eql(u8, arg, "--embed-prim")) {
            const logical_path = args.next() orelse return error.InvalidArgs;
            const file_path = args.next() orelse return error.InvalidArgs;
            const needle = args.next() orelse return error.InvalidArgs;
            const replacement = args.next() orelse return error.InvalidArgs;
            const raw = try std.Io.Dir.cwd().readFileAlloc(io, file_path, scratch, .unlimited);
            const pos = std.mem.indexOf(u8, raw, needle) orelse
                std.debug.panic("patch target not found in {s}: {s}", .{ file_path, needle });
            const src = try std.mem.concat(scratch, u8, &.{
                raw[0..pos],
                replacement,
                raw[pos + needle.len ..],
            });
            try embed_paths.append(scratch, logical_path);
            try release_embed_encoded.append(scratch, try builtins.compileUserFile(scratch, logical_path, src, &primitive.base_table));
            try test_embed_encoded.append(scratch, try builtins.compileUserFile(scratch, logical_path, src, &primitive.all_table));
        } else if (std.mem.eql(u8, arg, "--embed-gem")) {
            const name = args.next() orelse return error.InvalidArgs;
            const version = args.next() orelse return error.InvalidArgs;
            const deps_csv = args.next() orelse return error.InvalidArgs;
            const lib_dir_path = args.next() orelse return error.InvalidArgs;

            var dir = try std.Io.Dir.cwd().openDir(io, lib_dir_path, .{ .iterate = true });
            defer dir.close(io);

            var rel_files: std.ArrayList([]const u8) = .empty;
            var walker = try dir.walk(scratch);
            defer walker.deinit(io);
            while (try walker.next(io)) |entry| {
                if (entry.kind != .file) continue;
                if (!std.mem.endsWith(u8, entry.basename, ".rb")) continue;
                try rel_files.append(scratch, try scratch.dupe(u8, entry.path));
            }
            std.mem.sort([]const u8, rel_files.items, {}, struct {
                fn lessThan(_: void, a: []const u8, b: []const u8) bool {
                    return std.mem.lessThan(u8, a, b);
                }
            }.lessThan);

            for (rel_files.items) |rel| {
                const raw = try dir.readFileAlloc(io, rel, scratch, .unlimited);
                const logical_path = try std.fmt.allocPrint(
                    scratch,
                    "gems/{s}/gems/{s}-{s}/lib/{s}",
                    .{ ruby_version, name, version, rel },
                );
                const src = try applyPatches(scratch, patches.items, logical_path, raw);
                const enc = try builtins.compileUserFile(scratch, logical_path, src, null);
                try embed_paths.append(scratch, logical_path);
                try release_embed_encoded.append(scratch, enc);
                try test_embed_encoded.append(scratch, enc);
            }

            try bundled_gems.append(scratch, .{
                .name = name,
                .version = version,
                .deps = try splitCsv(scratch, deps_csv),
                .files = try rel_files.toOwnedSlice(scratch),
            });
        } else if (std.mem.eql(u8, arg, "--default-gem")) {
            const name = args.next() orelse return error.InvalidArgs;
            const version = args.next() orelse return error.InvalidArgs;
            const files_csv = args.next() orelse return error.InvalidArgs;
            try default_gems.append(scratch, .{
                .name = name,
                .version = version,
                .deps = &.{},
                .files = try splitCsv(scratch, files_csv),
            });
        }
    }

    for (patches.items) |p| {
        if (!p.applied) std.debug.panic("unused --patch for {s}", .{p.logical_path});
    }

    if (bundled_gems.items.len > 0 or default_gems.items.len > 0) {
        const gems_logical_path = try std.fmt.allocPrint(
            scratch,
            "{s}/rubygems/defaults/zruby_gems.rb",
            .{ruby_version},
        );
        const gems_src = try generateEmbeddedGemsRuby(scratch, bundled_gems.items, default_gems.items);
        const enc = try builtins.compileUserFile(scratch, gems_logical_path, gems_src, null);
        try embed_paths.append(scratch, gems_logical_path);
        try release_embed_encoded.append(scratch, enc);
        try test_embed_encoded.append(scratch, enc);
    }

    var lazy_names: [builtins.lazy_features.len][]const u8 = undefined;
    for (builtins.lazy_features, 0..) |f, i| lazy_names[i] = f.name;

    // 1. Release bundle: eager core + lazy builtins + embedded stdlib, base primitives only
    const release_split = try builtins.compileSplitFeatures(scratch, &builtins.eager_features, &builtins.lazy_features, &primitive.base_table);
    const release_hash = iseq_binary.computeTargetHashForTable(&primitive.base_table);
    const release_bytes = try iseq_binary.dumpWithTargetHash(scratch, release_split.eager, release_hash);
    const release_lazy = try packArchive(scratch, &lazy_names, release_split.lazy, release_hash);
    const release_embedded = try packArchive(scratch, embed_paths.items, release_embed_encoded.items, release_hash);

    // 2. Test/Debug bundle: eager core + test builtins + lazy builtins + embedded stdlib, all primitives
    const test_split = try builtins.compileSplitFeatures(scratch, &builtins.all_eager_features, &builtins.lazy_features, &primitive.all_table);
    const test_hash = iseq_binary.computeTargetHashForTable(&primitive.all_table);
    const test_bytes = try iseq_binary.dumpWithTargetHash(scratch, test_split.eager, test_hash);
    const test_lazy = try packArchive(scratch, &lazy_names, test_split.lazy, test_hash);
    const test_embedded = try packArchive(scratch, embed_paths.items, test_embed_encoded.items, test_hash);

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
