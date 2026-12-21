//! Psych's extension: the private methods of `Psych::Parser` and
//! `Psych::Emitter`, on top of psych's own parser and emitter APIs
//! (`ext/psych/psych_parser.h` and `psych_emitter.h`) and libyaml. psych's
//! Ruby does everything else. `src/builtin/zruby/psych.rb` loads this when
//! psych requires `psych.so`.
//!
//! The libraries call back into Ruby to read and write, in the middle of a C
//! call. A Zig error can't unwind through their frames, so a callback that fails
//! keeps the error in the box and tells the library it failed, and the method
//! returns the error once the library gives control back.

const std = @import("std");
const runtime = @import("runtime.zig");
const Runtime = runtime.Runtime;
const Error = runtime.Error;
const Value = @import("value.zig").Value;
const RString = @import("string.zig").RString;
const RArray = @import("array.zig").RArray;
const RNumeric = @import("numeric.zig").RNumeric;
const REncoding = @import("encoding.zig").REncoding;
const data = @import("data.zig");
const RData = data.RData;
const DataType = data.DataType;

const CParser = opaque {};
const CEmitter = opaque {};

const TagDirective = extern struct {
    handle: [*:0]const u8,
    prefix: [*:0]const u8,
};

const ReadFn = fn (?*anyopaque, ?*anyopaque, usize) callconv(.c) usize;
const WriteFn = fn (?*anyopaque, [*]const u8, usize) callconv(.c) c_int;

extern fn yaml_get_version(major: *c_int, minor: *c_int, patch: *c_int) void;

extern fn psych_parser_new() *CParser;
extern fn psych_parser_free(parser: *CParser) void;
extern fn psych_parser_set_string(parser: *CParser, string: [*]const u8, length: usize, encoding: c_int) c_int;
extern fn psych_parser_set_reader(parser: *CParser, read: *const ReadFn, data: ?*anyopaque, encoding: c_int) c_int;
extern fn psych_parser_next_event(parser: *CParser) c_int;
extern fn psych_parser_scalar_value(parser: *const CParser) [*]const u8;
extern fn psych_parser_scalar_length(parser: *const CParser) usize;
extern fn psych_parser_document_tag_directive_count(parser: *const CParser) usize;

extern fn psych_emitter_new() *CEmitter;
extern fn psych_emitter_free(emitter: *CEmitter) void;
extern fn psych_emitter_set_output(emitter: *CEmitter, write: *const WriteFn, data: ?*anyopaque) void;
extern fn psych_emitter_line_width(emitter: *const CEmitter) c_int;
extern fn psych_emitter_set_line_width(emitter: *CEmitter, width: c_int) void;
extern fn psych_emitter_indentation(emitter: *const CEmitter) c_int;
extern fn psych_emitter_set_indentation(emitter: *CEmitter, indentation: c_int) void;
extern fn psych_emitter_canonical(emitter: *const CEmitter) c_int;
extern fn psych_emitter_set_canonical(emitter: *CEmitter, canonical: c_int) c_int;
extern fn psych_emitter_stream_start(emitter: *CEmitter, encoding: c_int) c_int;
extern fn psych_emitter_stream_end(emitter: *CEmitter) c_int;
extern fn psych_emitter_document_start(emitter: *CEmitter, version: ?*const [2]c_int, tags: [*]const TagDirective, tag_count: usize, implicit: c_int) c_int;
extern fn psych_emitter_document_end(emitter: *CEmitter, implicit: c_int) c_int;
extern fn psych_emitter_scalar(emitter: *CEmitter, value: [*]const u8, length: usize, anchor: ?[*:0]const u8, tag: ?[*:0]const u8, plain_implicit: c_int, quoted_implicit: c_int, style: c_int) c_int;
extern fn psych_emitter_sequence_start(emitter: *CEmitter, anchor: ?[*:0]const u8, tag: ?[*:0]const u8, implicit: c_int, style: c_int) c_int;
extern fn psych_emitter_sequence_end(emitter: *CEmitter) c_int;
extern fn psych_emitter_mapping_start(emitter: *CEmitter, anchor: ?[*:0]const u8, tag: ?[*:0]const u8, implicit: c_int, style: c_int) c_int;
extern fn psych_emitter_mapping_end(emitter: *CEmitter) c_int;
extern fn psych_emitter_alias(emitter: *CEmitter, anchor: [*:0]const u8) c_int;
extern fn psych_emitter_error_problem(emitter: *const CEmitter) ?[*:0]const u8;

// psych_parser.h's enum psych_encoding
const max_encoding = 3;

fn num2int(rt: *Runtime, v: Value) Error!c_int {
    const n = try RNumeric.toLong(rt, v);
    if (n > std.math.maxInt(c_int)) return rt.raisef(rt.eRangeError, "integer {d} too big to convert to 'int'", .{n});
    if (n < std.math.minInt(c_int)) return rt.raisef(rt.eRangeError, "integer {d} too small to convert to 'int'", .{n});
    return @intCast(n);
}

fn encodingArg(rt: *Runtime, v: Value) Error!c_int {
    const enc = try num2int(rt, v);
    if (enc < 0 or enc > max_encoding) return rt.raisef(rt.eArgumentError, "invalid encoding {d}", .{enc});
    return enc;
}

/// Booleans test against false alone, as the C binding does.
fn flag(v: Value) c_int {
    return @intFromBool(!v.isFalse());
}

fn expectString(rt: *Runtime, v: Value) Error!void {
    if (!v.isString()) return rt.raisef(rt.eTypeError, "wrong argument type {s} (expected String)", .{rt.nameOfClassOf(v)});
}

/// A NUL-terminated copy of a String, which the caller frees. Copied so the
/// libraries never hold a pointer into a String the collector can move.
fn dupeCString(rt: *Runtime, v: Value) Error![:0]u8 {
    try expectString(rt, v);
    const bytes = v.cast(RString).slice();
    if (std.mem.indexOfScalar(u8, bytes, 0) != null) return rt.raiseWith(rt.eArgumentError, "string contains null byte");
    return rt.mem.dupeSentinel(u8, bytes, 0);
}

fn dupeOptionalCString(rt: *Runtime, v: Value) Error!?[:0]u8 {
    if (v.isNil()) return null;
    return try dupeCString(rt, v);
}

fn freeOptional(rt: *Runtime, s: ?[:0]u8) void {
    if (s) |p| rt.mem.free(p);
}

fn optionalPtr(s: ?[:0]u8) ?[*:0]const u8 {
    return if (s) |p| p.ptr else null;
}

fn cStringValue(rt: *Runtime, ptr: ?[*:0]const u8) Error!Value {
    const p = ptr orelse return Value.qnil;
    return rt.newString(std.mem.span(p));
}

// Psych::Parser

const ParserBox = struct {
    mem: std.mem.Allocator,
    parser: *CParser,
    /// The IO `_set_io` reads from
    input: Value = .qnil,
    /// `_set_string`'s input, copied; the parser reads it for the whole parse
    string: []u8 = &.{},
    has_input: bool = false,
    rt: ?*Runtime = null,
    failure: ?Error = null,

    const data_type: DataType = .{ .name = "psych/parser", .mark = mark, .free = free };

    fn mark(ptr: *anyopaque, ctx: *anyopaque, visit: data.VisitSlot) callconv(.c) void {
        const box: *ParserBox = @ptrCast(@alignCast(ptr));
        visit(ctx, &box.input);
    }

    fn free(ptr: *anyopaque) callconv(.c) void {
        const box: *ParserBox = @ptrCast(@alignCast(ptr));
        psych_parser_free(box.parser);
        box.mem.free(box.string);
        box.mem.destroy(box);
    }

    fn get(rt: *Runtime, self: Value) Error!*ParserBox {
        const ptr = RData.unwrap(self, &data_type) orelse
            return rt.raisef(rt.eTypeError, "wrong argument type {s} (expected Psych::Parser)", .{rt.nameOfClassOf(self)});
        return @ptrCast(@alignCast(ptr));
    }

    /// The parser, once it has input; the library asserts on a parser without.
    fn ready(rt: *Runtime, self: Value) Error!*CParser {
        const box = try get(rt, self);
        if (!box.has_input) return rt.raiseWith(rt.eRuntimeError, "Psych::Parser has no input");
        return box.parser;
    }

    /// Marks, errors, and the event's position read fields that start out zero,
    /// so they answer before any input. Other readers need an event.
    fn forReader(comptime name: []const u8, rt: *Runtime, self: Value) Error!*CParser {
        const reads_event = comptime !(std.mem.startsWith(u8, name, "mark_") or
            std.mem.startsWith(u8, name, "error_") or
            std.mem.startsWith(u8, name, "start_") or
            std.mem.startsWith(u8, name, "end_"));
        if (reads_event) return ready(rt, self);
        return (try get(rt, self)).parser;
    }
};

fn parserAlloc(rt: *Runtime, class: Value) Error!Value {
    const box = try rt.mem.create(ParserBox);
    errdefer rt.mem.destroy(box);
    box.* = .{ .mem = rt.mem, .parser = psych_parser_new() };
    errdefer psych_parser_free(box.parser);
    return RData.init(rt, class, &ParserBox.data_type, box);
}

fn parserSetString(rt: *Runtime, self: Value, string: Value, encoding: Value) Error!Value {
    const box = try ParserBox.get(rt, self);
    try expectString(rt, string);
    const copy = try rt.mem.dupe(u8, string.cast(RString).slice());
    errdefer rt.mem.free(copy);
    const enc = try encodingArg(rt, encoding);

    const status = psych_parser_set_string(box.parser, copy.ptr, copy.len, enc);
    rt.mem.free(box.string);
    box.string = copy;
    box.has_input = true;
    return Value.fromInt(status);
}

fn parserSetIo(rt: *Runtime, self: Value, io: Value, encoding: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const held_self = scope.holdRef(self);
    const held_io = scope.holdRef(io);
    const enc = try encodingArg(rt, encoding);
    const box = try ParserBox.get(rt, held_self.get());

    rt.heap.writeRef(held_self.get(), &box.input, held_io.get());
    box.has_input = true;
    return Value.fromInt(psych_parser_set_reader(box.parser, ioRead, box, enc));
}

fn ioRead(ptr: ?*anyopaque, buffer: ?*anyopaque, size: usize) callconv(.c) usize {
    const box: *ParserBox = @ptrCast(@alignCast(ptr.?));
    if (box.failure != null) return 0;
    const out: [*]u8 = @ptrCast(buffer.?);
    return readInto(box.rt.?, box, out[0..size]) catch |err| {
        box.failure = err;
        return 0;
    };
}

fn readInto(rt: *Runtime, box: *ParserBox, out: []u8) Error!usize {
    const id_read = try rt.intern("read");
    const result = try rt.funcall(box.input, id_read, &.{Value.fromInt(@intCast(out.len))});
    if (result.isNil()) return 0;
    const string = try REncoding.coerceToStr(rt, result);
    const bytes = string.cast(RString).slice();

    // IO#read(size) returns at most size bytes, but an IO-like object may return
    // more. Cut at a character boundary so a UTF-8 character is never split.
    var n = bytes.len;
    if (n > out.len) {
        n = out.len;
        if (string.encodingIndex() == .utf_8) {
            while (n > 0 and bytes[n] & 0xC0 == 0x80) n -= 1;
        }
    }
    @memcpy(out[0..n], bytes[0..n]);
    return n;
}

fn parserNextEvent(rt: *Runtime, self: Value) Error!Value {
    const box = try ParserBox.get(rt, self);
    const p = try ParserBox.ready(rt, self);
    box.rt = rt;
    box.failure = null;
    const event = psych_parser_next_event(p);
    if (box.failure) |err| {
        box.failure = null;
        return err;
    }
    return Value.fromInt(event);
}

fn parserExtern(comptime T: type, comptime name: []const u8) *const T {
    return @extern(*const T, .{ .name = "psych_parser_" ++ name });
}

const SizeReader = fn (*const CParser) callconv(.c) usize;
const IntReader = fn (*const CParser) callconv(.c) c_int;
const CStringReader = fn (*const CParser) callconv(.c) ?[*:0]const u8;
const IndexedReader = fn (*const CParser, usize) callconv(.c) ?[*:0]const u8;

fn sizeReader(comptime name: []const u8) fn (*Runtime, Value) Error!Value {
    const f = parserExtern(SizeReader, name);
    return struct {
        fn call(rt: *Runtime, self: Value) Error!Value {
            return Value.fromInt(@intCast(f(try ParserBox.forReader(name, rt, self))));
        }
    }.call;
}

fn intReader(comptime name: []const u8) fn (*Runtime, Value) Error!Value {
    const f = parserExtern(IntReader, name);
    return struct {
        fn call(rt: *Runtime, self: Value) Error!Value {
            return Value.fromInt(f(try ParserBox.ready(rt, self)));
        }
    }.call;
}

fn boolReader(comptime name: []const u8) fn (*Runtime, Value) Error!Value {
    const f = parserExtern(IntReader, name);
    return struct {
        fn call(rt: *Runtime, self: Value) Error!Value {
            return Value.fromBool(f(try ParserBox.ready(rt, self)) != 0);
        }
    }.call;
}

fn cStringReader(comptime name: []const u8) fn (*Runtime, Value) Error!Value {
    const f = parserExtern(CStringReader, name);
    return struct {
        fn call(rt: *Runtime, self: Value) Error!Value {
            return cStringValue(rt, f(try ParserBox.forReader(name, rt, self)));
        }
    }.call;
}

/// The library asserts the index is in range, so it is checked here first.
fn tagDirectiveReader(comptime name: []const u8) fn (*Runtime, Value, Value) Error!Value {
    const f = parserExtern(IndexedReader, name);
    return struct {
        fn call(rt: *Runtime, self: Value, index: Value) Error!Value {
            const i = try RNumeric.toLong(rt, index);
            const p = try ParserBox.ready(rt, self);
            if (i < 0 or i >= psych_parser_document_tag_directive_count(p))
                return rt.raisef(rt.eIndexError, "index {d} out of tag directives", .{i});
            return cStringValue(rt, f(p, @intCast(i)));
        }
    }.call;
}

fn parserScalarValue(rt: *Runtime, self: Value) Error!Value {
    const p = try ParserBox.ready(rt, self);
    return rt.newString(psych_parser_scalar_value(p)[0..psych_parser_scalar_length(p)]);
}

const size_readers = [_][]const u8{
    "start_line",   "start_column", "end_line",                     "end_column",
    "mark_index",   "mark_line",    "mark_column",                  "error_line",
    "error_column", "error_offset", "document_tag_directive_count",
};

const int_readers = [_][]const u8{
    "stream_encoding", "document_version_major", "document_version_minor",
    "scalar_style",    "sequence_style",         "mapping_style",
};

const bool_readers = [_][]const u8{
    "document_has_version",  "document_start_implicit", "document_end_implicit",
    "scalar_plain_implicit", "scalar_quoted_implicit",  "sequence_implicit",
    "mapping_implicit",
};

const cstring_readers = [_][]const u8{
    "error_problem", "error_context",  "alias_anchor",
    "scalar_anchor", "scalar_tag",     "sequence_anchor",
    "sequence_tag",  "mapping_anchor", "mapping_tag",
};

// Psych::Emitter

const EmitterBox = struct {
    mem: std.mem.Allocator,
    emitter: *CEmitter,
    output: Value = .qnil,
    has_output: bool = false,
    rt: ?*Runtime = null,
    failure: ?Error = null,

    const data_type: DataType = .{ .name = "psych/emitter", .mark = mark, .free = free };

    fn mark(ptr: *anyopaque, ctx: *anyopaque, visit: data.VisitSlot) callconv(.c) void {
        const box: *EmitterBox = @ptrCast(@alignCast(ptr));
        visit(ctx, &box.output);
    }

    fn free(ptr: *anyopaque) callconv(.c) void {
        const box: *EmitterBox = @ptrCast(@alignCast(ptr));
        psych_emitter_free(box.emitter);
        box.mem.destroy(box);
    }

    fn get(rt: *Runtime, self: Value) Error!*EmitterBox {
        const ptr = RData.unwrap(self, &data_type) orelse
            return rt.raisef(rt.eTypeError, "wrong argument type {s} (expected Psych::Emitter)", .{rt.nameOfClassOf(self)});
        return @ptrCast(@alignCast(ptr));
    }

    /// An emitter made by allocate or dup, or by a subclass that skips super,
    /// has nowhere to write, and the library aborts when it flushes.
    fn initialized(rt: *Runtime, self: Value) Error!*EmitterBox {
        const box = try get(rt, self);
        if (!box.has_output) return rt.raiseWith(rt.eTypeError, "uninitialized Psych::Emitter");
        return box;
    }

    /// Runs one event and raises if it failed, with the writer's error first.
    fn check(box: *EmitterBox, rt: *Runtime, ok: c_int) Error!Value {
        if (box.failure) |err| {
            box.failure = null;
            return err;
        }
        if (ok == 0) {
            const problem = psych_emitter_error_problem(box.emitter) orelse "emit failed";
            return rt.raisef(rt.eRuntimeError, "{s}", .{std.mem.span(problem)});
        }
        return Value.qnil;
    }

    fn begin(box: *EmitterBox, rt: *Runtime) *CEmitter {
        box.rt = rt;
        box.failure = null;
        return box.emitter;
    }
};

fn emitterAlloc(rt: *Runtime, class: Value) Error!Value {
    const box = try rt.mem.create(EmitterBox);
    errdefer rt.mem.destroy(box);
    box.* = .{ .mem = rt.mem, .emitter = psych_emitter_new() };
    errdefer psych_emitter_free(box.emitter);
    return RData.init(rt, class, &EmitterBox.data_type, box);
}

fn writer(ptr: ?*anyopaque, buffer: [*]const u8, size: usize) callconv(.c) c_int {
    const box: *EmitterBox = @ptrCast(@alignCast(ptr.?));
    if (box.failure != null) return 0;
    return writeOut(box.rt.?, box, buffer[0..size]) catch |err| {
        box.failure = err;
        return 0;
    };
}

fn writeOut(rt: *Runtime, box: *EmitterBox, bytes: []const u8) Error!c_int {
    const string = try rt.newString(bytes);
    const wrote = try rt.funcall(box.output, .write, &.{string});
    return num2int(rt, wrote);
}

fn emitterSetOutput(rt: *Runtime, self: Value, output: Value) Error!Value {
    const box = try EmitterBox.get(rt, self);
    // libyaml asserts when the output is set twice.
    if (box.has_output) return rt.raiseWith(rt.eTypeError, "already initialized Psych::Emitter");
    rt.heap.writeRef(self, &box.output, output);
    box.has_output = true;
    psych_emitter_set_output(box.emitter, writer, box);
    return Value.qnil;
}

fn emitterStartStream(rt: *Runtime, self: Value, encoding: Value) Error!Value {
    if (!encoding.isFixnum()) return rt.raisef(rt.eTypeError, "wrong argument type {s} (expected Integer)", .{rt.nameOfClassOf(encoding)});
    const enc = try encodingArg(rt, encoding);
    const box = try EmitterBox.initialized(rt, self);
    return box.check(rt, psych_emitter_stream_start(box.begin(rt), enc));
}

fn emitterEndStream(rt: *Runtime, self: Value) Error!Value {
    const box = try EmitterBox.initialized(rt, self);
    return box.check(rt, psych_emitter_stream_end(box.begin(rt)));
}

/// `tags` is a flat Array of handles and prefixes.
fn emitterStartDocument(rt: *Runtime, self: Value, version: Value, tags: Value, implicit: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const held_self = scope.holdRef(self);
    const held_version = scope.holdRef(version);
    const imp = flag(implicit);

    if (!version.isArray()) return rt.raisef(rt.eTypeError, "wrong argument type {s} (expected Array)", .{rt.nameOfClassOf(version)});
    if (!tags.isArray()) return rt.raisef(rt.eTypeError, "wrong argument type {s} (expected Array)", .{rt.nameOfClassOf(tags)});

    // Copied before anything below can run Ruby and move the Strings.
    var strings: std.ArrayList([:0]u8) = .empty;
    defer {
        for (strings.items) |s| rt.mem.free(s);
        strings.deinit(rt.mem);
    }
    const tag_values = tags.cast(RArray).slice();
    const count = tag_values.len / 2;
    for (tag_values[0 .. count * 2]) |v| {
        const s = try dupeCString(rt, v);
        strings.append(rt.mem, s) catch |err| {
            rt.mem.free(s);
            return err;
        };
    }
    const directives = try rt.mem.alloc(TagDirective, count);
    defer rt.mem.free(directives);
    for (directives, 0..) |*d, i| d.* = .{ .handle = strings.items[i * 2], .prefix = strings.items[i * 2 + 1] };

    var numbers: [2]c_int = undefined;
    var version_ptr: ?*const [2]c_int = null;
    if (held_version.get().cast(RArray).len() > 0) {
        numbers[0] = try num2int(rt, try held_version.get().cast(RArray).get(0));
        numbers[1] = try num2int(rt, try held_version.get().cast(RArray).get(1));
        version_ptr = &numbers;
    }

    const box = try EmitterBox.initialized(rt, held_self.get());
    return box.check(rt, psych_emitter_document_start(box.begin(rt), version_ptr, directives.ptr, count, imp));
}

fn emitterEndDocument(rt: *Runtime, self: Value, implicit: Value) Error!Value {
    const box = try EmitterBox.initialized(rt, self);
    return box.check(rt, psych_emitter_document_end(box.begin(rt), flag(implicit)));
}

fn emitterScalar(rt: *Runtime, self: Value, value: Value, anchor: Value, tag: Value, plain: Value, quoted: Value, style: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const held_self = scope.holdRef(self);
    const held_value = scope.holdRef(value);
    const held_anchor = scope.holdRef(anchor);
    const held_tag = scope.holdRef(tag);
    const plain_flag = flag(plain);
    const quoted_flag = flag(quoted);

    // The style first: its to_int can change the strings.
    const scalar_style = try num2int(rt, style);
    try expectString(rt, held_value.get());
    const value_copy = try rt.mem.dupe(u8, held_value.get().cast(RString).slice());
    defer rt.mem.free(value_copy);
    const anchor_copy = try dupeOptionalCString(rt, held_anchor.get());
    defer freeOptional(rt, anchor_copy);
    const tag_copy = try dupeOptionalCString(rt, held_tag.get());
    defer freeOptional(rt, tag_copy);

    const box = try EmitterBox.initialized(rt, held_self.get());
    return box.check(rt, psych_emitter_scalar(box.begin(rt), value_copy.ptr, value_copy.len, optionalPtr(anchor_copy), optionalPtr(tag_copy), plain_flag, quoted_flag, scalar_style));
}

const CollectionStart = fn (*CEmitter, ?[*:0]const u8, ?[*:0]const u8, c_int, c_int) callconv(.c) c_int;

fn collectionStart(comptime f: CollectionStart) fn (*Runtime, Value, Value, Value, Value, Value) Error!Value {
    return struct {
        fn call(rt: *Runtime, self: Value, anchor: Value, tag: Value, implicit: Value, style: Value) Error!Value {
            const scope = rt.newScope();
            defer scope.release();
            const held_self = scope.holdRef(self);
            const held_anchor = scope.holdRef(anchor);
            const held_tag = scope.holdRef(tag);
            const imp = flag(implicit);

            // The style first: its to_int can change the strings.
            const collection_style = try num2int(rt, style);
            const anchor_copy = try dupeOptionalCString(rt, held_anchor.get());
            defer freeOptional(rt, anchor_copy);
            const tag_copy = try dupeOptionalCString(rt, held_tag.get());
            defer freeOptional(rt, tag_copy);

            const box = try EmitterBox.initialized(rt, held_self.get());
            return box.check(rt, f(box.begin(rt), optionalPtr(anchor_copy), optionalPtr(tag_copy), imp, collection_style));
        }
    }.call;
}

fn emitterEndSequence(rt: *Runtime, self: Value) Error!Value {
    const box = try EmitterBox.initialized(rt, self);
    return box.check(rt, psych_emitter_sequence_end(box.begin(rt)));
}

fn emitterEndMapping(rt: *Runtime, self: Value) Error!Value {
    const box = try EmitterBox.initialized(rt, self);
    return box.check(rt, psych_emitter_mapping_end(box.begin(rt)));
}

/// An alias always has an anchor.
fn emitterAlias(rt: *Runtime, self: Value, anchor: Value) Error!Value {
    const box = try EmitterBox.initialized(rt, self);
    const anchor_copy = try dupeCString(rt, anchor);
    defer rt.mem.free(anchor_copy);
    return box.check(rt, psych_emitter_alias(box.begin(rt), anchor_copy));
}

fn emitterCanonical(rt: *Runtime, self: Value) Error!Value {
    return Value.fromBool(psych_emitter_canonical((try EmitterBox.get(rt, self)).emitter) != 0);
}

fn emitterSetCanonical(rt: *Runtime, self: Value, canonical: Value) Error!Value {
    const box = try EmitterBox.get(rt, self);
    if (psych_emitter_set_canonical(box.emitter, @intFromBool(canonical == Value.qtrue)) == 0) {
        const problem = psych_emitter_error_problem(box.emitter) orelse "canonical output is not supported";
        return rt.raisef(rt.eNotImplementedError, "{s}", .{std.mem.span(problem)});
    }
    return Value.qnil;
}

fn emitterIndentation(rt: *Runtime, self: Value) Error!Value {
    return Value.fromInt(psych_emitter_indentation((try EmitterBox.get(rt, self)).emitter));
}

fn emitterSetIndentation(rt: *Runtime, self: Value, level: Value) Error!Value {
    const n = try num2int(rt, level);
    psych_emitter_set_indentation((try EmitterBox.get(rt, self)).emitter, n);
    return Value.qnil;
}

fn emitterLineWidth(rt: *Runtime, self: Value) Error!Value {
    return Value.fromInt(psych_emitter_line_width((try EmitterBox.get(rt, self)).emitter));
}

fn emitterSetLineWidth(rt: *Runtime, self: Value, width: Value) Error!Value {
    const n = try num2int(rt, width);
    psych_emitter_set_line_width((try EmitterBox.get(rt, self)).emitter, n);
    return Value.qnil;
}

fn libyamlVersion(rt: *Runtime, _: Value) Error!Value {
    var major: c_int = 0;
    var minor: c_int = 0;
    var patch: c_int = 0;
    yaml_get_version(&major, &minor, &patch);
    const ary = try rt.newArray(3);
    for ([_]c_int{ major, minor, patch }) |n| try ary.cast(RArray).push(rt, Value.fromInt(n));
    return ary;
}

/// `Primitive.rb_psych_init(psych, parser, emitter)`
pub fn primInit(rt: *Runtime, psych: Value, parser: Value, emitter: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const held_psych = scope.holdRef(psych);
    const held_parser = scope.holdRef(parser);
    const held_emitter = scope.holdRef(emitter);

    try rt.defineSingletonMethod(held_psych.get(), "libyaml_version", libyamlVersion);

    try rt.defineAllocFunc(held_parser.get(), parserAlloc);
    try rt.definePrivateMethod(held_parser.get(), "_set_string", parserSetString);
    try rt.definePrivateMethod(held_parser.get(), "_set_io", parserSetIo);
    try rt.definePrivateMethod(held_parser.get(), "_next_event", parserNextEvent);
    try rt.definePrivateMethod(held_parser.get(), "_scalar_value", parserScalarValue);
    inline for (size_readers) |name| try rt.definePrivateMethod(held_parser.get(), "_" ++ name, sizeReader(name));
    inline for (int_readers) |name| try rt.definePrivateMethod(held_parser.get(), "_" ++ name, intReader(name));
    inline for (bool_readers) |name| try rt.definePrivateMethod(held_parser.get(), "_" ++ name, boolReader(name));
    inline for (cstring_readers) |name| try rt.definePrivateMethod(held_parser.get(), "_" ++ name, cStringReader(name));
    inline for (.{ "document_tag_directive_handle", "document_tag_directive_prefix" }) |name|
        try rt.definePrivateMethod(held_parser.get(), "_" ++ name, tagDirectiveReader(name));

    try rt.defineAllocFunc(held_emitter.get(), emitterAlloc);
    try rt.definePrivateMethod(held_emitter.get(), "_set_output", emitterSetOutput);
    try rt.definePrivateMethod(held_emitter.get(), "_start_stream", emitterStartStream);
    try rt.definePrivateMethod(held_emitter.get(), "_end_stream", emitterEndStream);
    try rt.definePrivateMethod(held_emitter.get(), "_start_document", emitterStartDocument);
    try rt.definePrivateMethod(held_emitter.get(), "_end_document", emitterEndDocument);
    try rt.definePrivateMethod(held_emitter.get(), "_scalar", emitterScalar);
    try rt.definePrivateMethod(held_emitter.get(), "_start_sequence", collectionStart(psych_emitter_sequence_start));
    try rt.definePrivateMethod(held_emitter.get(), "_end_sequence", emitterEndSequence);
    try rt.definePrivateMethod(held_emitter.get(), "_start_mapping", collectionStart(psych_emitter_mapping_start));
    try rt.definePrivateMethod(held_emitter.get(), "_end_mapping", emitterEndMapping);
    try rt.definePrivateMethod(held_emitter.get(), "_alias", emitterAlias);
    try rt.definePrivateMethod(held_emitter.get(), "_canonical", emitterCanonical);
    try rt.definePrivateMethod(held_emitter.get(), "_set_canonical", emitterSetCanonical);
    try rt.definePrivateMethod(held_emitter.get(), "_indentation", emitterIndentation);
    try rt.definePrivateMethod(held_emitter.get(), "_set_indentation", emitterSetIndentation);
    try rt.definePrivateMethod(held_emitter.get(), "_line_width", emitterLineWidth);
    try rt.definePrivateMethod(held_emitter.get(), "_set_line_width", emitterSetLineWidth);
    return Value.qnil;
}
