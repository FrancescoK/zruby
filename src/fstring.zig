const std = @import("std");
const Value = @import("value.zig").Value;
const object = @import("object.zig");
const ObjectHeader = object.ObjectHeader;
const RString = @import("string.zig").RString;
const encoding = @import("encoding.zig");
const Runtime = @import("runtime.zig").Runtime;

pub const FstringTable = struct {
    header: ObjectHeader,
    cap: u32,
    /// Slots that aren't `absent`, cleared ones included.
    used: u32,
    // `cap` hashes, then `cap` slots.

    const min_cap = 1024;

    pub fn cellSize(cap: u32) usize {
        return @sizeOf(FstringTable) + @as(usize, cap) * (@sizeOf(u64) + @sizeOf(Value));
    }

    fn init(rt: *Runtime, cap: u32) !Value {
        std.debug.assert(std.math.isPowerOfTwo(cap));
        const words = try rt.heap.allocCell(cellSize(cap));
        const t: *FstringTable = @ptrCast(words.ptr);
        t.* = .{ .header = .{ .bits = .{ .layout = .fstring_table } }, .cap = cap, .used = 0 };
        @memset(t.hashes(), 0);
        @memset(t.slots(), Value.absent);
        return Value.fromHeapPtr(t);
    }

    fn hashes(self: *FstringTable) []u64 {
        const base: [*]u64 = @ptrCast(@alignCast(@as([*]u8, @ptrCast(self)) + @sizeOf(FstringTable)));
        return base[0..self.cap];
    }

    fn slots(self: *FstringTable) []Value {
        const base: [*]Value = @ptrCast(@alignCast(@as([*]u8, @ptrCast(self.hashes().ptr + self.cap))));
        return base[0..self.cap];
    }

    fn find(self: *FstringTable, bytes: []const u8, enc: encoding.Enc, hash: u64) ?Value {
        const mask = self.cap - 1;
        var i: u32 = @truncate(hash & mask);
        var d: u32 = 0;
        while (true) {
            const k = @atomicLoad(Value, &self.slots()[i], .acquire);
            if (k == Value.absent) return null;
            if (k.isHeapObject() and self.hashes()[i] == hash and k.encodingIndex() == enc and
                std.mem.eql(u8, k.cast(RString).slice(), bytes)) return k;
            d += 1;
            i = (i + d) & mask;
        }
    }

    /// The first slot on `hash`'s probe path a new entry can take. Under the lock.
    fn freeSlot(self: *FstringTable, hash: u64) u32 {
        const mask = self.cap - 1;
        var i: u32 = @truncate(hash & mask);
        var d: u32 = 0;
        while (self.slots()[i].isHeapObject()) {
            d += 1;
            i = (i + d) & mask;
        }
        return i;
    }

    fn liveCount(self: *FstringTable) u32 {
        var n: u32 = 0;
        for (self.slots()) |k| n += @intFromBool(k.isHeapObject());
        return n;
    }

    pub fn forEachWeakRef(self: *FstringTable, ctx: anytype, comptime visit: fn (@TypeOf(ctx), *Value) void) void {
        for (self.slots()) |*slot| {
            if (slot.isHeapObject()) visit(ctx, slot);
        }
    }
};

fn hashOf(bytes: []const u8, enc: encoding.Enc) u64 {
    return object.mix64(object.memHash(bytes) ^ @intFromEnum(enc));
}

fn current(rt: *Runtime) ?*FstringTable {
    const t = @atomicLoad(Value, &rt.shared.fstrings, .acquire);
    return if (t.isHeapObject()) t.cast(FstringTable) else null;
}

/// The interned String with `str`'s bytes and encoding. `str` itself becomes it when
/// it is a frozen String with no ivars or singleton class and none is interned yet.
pub fn intern(rt: *Runtime, str: Value) !Value {
    if (object.isFstring(str)) return str;
    const bytes = str.cast(RString).slice();
    const enc = str.encodingIndex();
    const hash = hashOf(bytes, enc);
    if (current(rt)) |t| if (t.find(bytes, enc, hash)) |found| return found;

    const scope = rt.newScope();
    defer scope.release();
    const fresh = scope.holdRef(if (str.isFrozen() and isBare(rt, str)) str else try rt.dupFrozenString(str));
    return insert(rt, fresh, hash);
}

/// `intern` for bytes that aren't in a String yet, such as a literal.
pub fn internBytes(rt: *Runtime, bytes: []const u8, enc: encoding.Enc) !Value {
    const hash = hashOf(bytes, enc);
    if (current(rt)) |t| if (t.find(bytes, enc, hash)) |found| return found;

    const scope = rt.newScope();
    defer scope.release();
    const fresh = scope.holdRef(try rt.newFrozenStringIn(bytes, enc));
    return insert(rt, fresh, hash);
}

/// No ivars and plain `String` as its class, singleton or subclass excluded.
pub fn isBare(rt: *Runtime, str: Value) bool {
    if (str.classOf() != rt.cString) return false;
    const shape = str.header().shape();
    return shape.layout == .none or rt.shared.shapes.at(shape.id).fieldCount() == 0;
}

/// Adds `fresh`, a frozen bare String, unless another Ractor interned its bytes
/// first; returns whichever is in the table.
fn insert(rt: *Runtime, fresh: anytype, hash: u64) !Value {
    const lock = &rt.shared.fstring_lock;
    rt.shared.barrier.lock(rt, lock);
    defer lock.unlock(rt.io);

    if (current(rt)) |t| {
        const s = fresh.get();
        if (t.find(s.cast(RString).slice(), s.encodingIndex(), hash)) |found| return found;
    }
    try ensureRoom(rt);

    const table_v = rt.shared.fstrings;
    const t = table_v.cast(FstringTable);
    const s = fresh.get();
    object.markFstring(s);
    object.markShareable(s);
    const i = t.freeSlot(hash);
    if (t.slots()[i] == Value.absent) t.used += 1;
    t.hashes()[i] = hash;
    rt.heap.publishRef(table_v, &t.slots()[i], s);
    return s;
}

/// Makes room for one more entry, rebuilding the table when it is three-quarters
/// full. The rebuild drops cleared slots, so it can come out the same size or
/// smaller. Under the lock.
fn ensureRoom(rt: *Runtime) !void {
    if (current(rt)) |t| {
        if (@as(u64, t.used + 1) * 4 <= @as(u64, t.cap) * 3) return;
    }

    const live = if (current(rt)) |t| t.liveCount() else 0;
    const cap = std.math.ceilPowerOfTwo(u32, @max(FstringTable.min_cap, (live + 1) * 2)) catch return error.OutOfMemory;
    const fresh = try FstringTable.init(rt, cap);

    // Collection may have cleared or moved entries during `init`, so read the old table
    // only now. Nothing allocates from here on.
    const to = fresh.cast(FstringTable);
    if (current(rt)) |from| {
        for (from.slots(), from.hashes()) |k, hash| {
            if (!k.isHeapObject()) continue;
            const i = to.freeSlot(hash);
            to.hashes()[i] = hash;
            rt.heap.writeRef(fresh, &to.slots()[i], k);
            to.used += 1;
        }
    }
    @atomicStore(Value, &rt.shared.fstrings, fresh, .release);
}

const testing = std.testing;
const Process = @import("process.zig").Process;

fn expectEval(src: []const u8, want: []const u8) !void {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);
    const result = try vm.evalString(mem, src);
    try testing.expectEqualStrings(want, result.cast(RString).slice());
}

test "-@ returns one object for equal strings built different ways" {
    try expectEval(
        \\# frozen_string_literal: false
        \\a = "a string"
        \\b = %w(a string).join(" ")
        \\[(-a).equal?(-b), (-a).equal?("a string".freeze), (-a).frozen?, a.frozen?].inspect
    , "[true, true, true, false]");
}

test "-@ keeps strings apart by encoding" {
    try expectEval("(-\"x\".b).equal?(-\"x\").inspect", "false");
}

test "-@ only freezes a subclass instance or a string with ivars" {
    try expectEval(
        \\class Sub < String; end
        \\s = Sub.new("x")
        \\i = %w(x).join
        \\i.instance_variable_set(:@a, 1)
        \\i.freeze
        \\[(-s).class, (-s).frozen?, (-s).equal?(-"x"), (-i).equal?(i)].inspect
    , "[Sub, true, false, true]");
}

test "interned strings survive collection and growth" {
    try expectEval(
        \\held = (0...5000).map { |i| -"s#{i}" }
        \\GC.start
        \\(0...5000).all? { |i| held[i].equal?(-"s#{i}") }.inspect
    , "true");
}

test "a collection drops an interned string nothing else holds" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);
    const rt = vm.runtime();

    const name = "nobody holds this";
    _ = try internBytes(rt, name, .utf_8);
    try testing.expect(current(rt).?.find(name, .utf_8, hashOf(name, .utf_8)) != null);
    rt.collectNow();
    try testing.expect(current(rt).?.find(name, .utf_8, hashOf(name, .utf_8)) == null);
}
