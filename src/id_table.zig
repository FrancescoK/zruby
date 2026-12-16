const std = @import("std");
const Value = @import("value.zig").Value;
const object = @import("object.zig");
const ObjectHeader = object.ObjectHeader;
const Heap = @import("heap.zig").Heap;
const Runtime = @import("runtime.zig").Runtime;
const RMethod = @import("method.zig").RMethod;
const SymbolId = @import("symbol.zig").SymbolId;

/// Readable from any Ractor without a lock while its one writer, the owning class's
/// Ractor, changes it. A slot only ever goes empty -> key -> removed; a key is stored
/// last, with release, and a removed slot keeps its value for a reader that already
/// saw the key. Only `grow` drops removed slots.
pub const IdTable = struct {
    header: ObjectHeader,
    len: u32,
    /// Capacity minus one; capacity is a power of two.
    mask: u32,
    /// Slots ever filled: `len` plus removed ones.
    used: u32,
    // `cap` values follow the header, then `cap` u32 keys, then `cap` flag bytes.

    /// No interned id reaches these: it would take four billion symbols.
    const empty_key = std.math.maxInt(u32);
    const removed_key = std.math.maxInt(u32) - 1;
    const min_cap = 8;

    pub fn init(rt: *Runtime, cap: u32) !Value {
        std.debug.assert(std.math.isPowerOfTwo(cap) and cap >= min_cap);
        const words = try rt.heap.allocCell(cellSize(cap));
        const tbl: *IdTable = @ptrCast(words.ptr);
        tbl.* = .{
            .header = .{ .bits = .{ .layout = .id_table } },
            .len = 0,
            .mask = cap - 1,
            .used = 0,
        };
        @memset(tbl.values(), Value.absent);
        @memset(tbl.keys(), empty_key);
        @memset(tbl.flagBytes(), 0);
        return Value.fromHeapPtr(tbl);
    }

    pub fn initDefault(rt: *Runtime) !Value {
        return init(rt, min_cap);
    }

    pub fn cellSize(cap: u32) usize {
        const bytes = @sizeOf(IdTable) + cap * (@sizeOf(Value) + @sizeOf(u32) + 1);
        return std.mem.alignForward(usize, bytes, @alignOf(IdTable));
    }

    fn capacity(self: *const IdTable) u32 {
        return self.mask + 1;
    }

    fn values(self: *IdTable) []Value {
        const bytes: [*]u8 = @ptrCast(self);
        const base: [*]Value = @ptrCast(@alignCast(bytes + @sizeOf(IdTable)));
        return base[0..self.capacity()];
    }

    fn keys(self: *IdTable) []u32 {
        const bytes: [*]u8 = @ptrCast(self);
        const base: [*]u32 = @ptrCast(@alignCast(bytes + @sizeOf(IdTable) + self.capacity() * @sizeOf(Value)));
        return base[0..self.capacity()];
    }

    /// Per-entry bits the owner gives meaning to, such as a constant's privacy. Zero
    /// for a new key.
    fn flagBytes(self: *IdTable) []u8 {
        const bytes: [*]u8 = @ptrCast(self);
        const cap = self.capacity();
        return (bytes + @sizeOf(IdTable) + cap * (@sizeOf(Value) + @sizeOf(u32)))[0..cap];
    }

    /// Fibonacci hashing: ids are small dense integers, so a multiply spreads them.
    inline fn home(self: *const IdTable, key: u32) u32 {
        return @truncate(((@as(u64, key) *% 0x9E3779B97F4A7C15) >> 32) & self.mask);
    }

    fn keyAt(self: *IdTable, i: u32) u32 {
        return @atomicLoad(u32, &self.keys()[i], .acquire);
    }

    /// The slot holding `key`, if any.
    fn find(self: *IdTable, key: u32) ?u32 {
        var i = self.home(key);
        while (true) : (i = (i + 1) & self.mask) {
            const k = self.keyAt(i);
            if (k == key) return i;
            if (k == empty_key) return null;
        }
    }

    pub fn get(self: *IdTable, id: SymbolId) ?Value {
        const i = self.find(@backingInt(id)) orelse return null;
        return @atomicLoad(Value, &self.values()[i], .acquire);
    }

    pub const Entry = struct { value: Value, flags: u8 };

    pub fn getEntry(self: *IdTable, id: SymbolId) ?Entry {
        const i = self.find(@backingInt(id)) orelse return null;
        return .{
            .value = @atomicLoad(Value, &self.values()[i], .acquire),
            .flags = @atomicLoad(u8, &self.flagBytes()[i], .acquire),
        };
    }

    /// False when `id` is not there.
    pub fn setFlags(self: *IdTable, id: SymbolId, flags: u8) bool {
        const i = self.find(@backingInt(id)) orelse return false;
        @atomicStore(u8, &self.flagBytes()[i], flags, .release);
        return true;
    }

    pub fn updateFlags(self: *IdTable, id: SymbolId, set_bits: u8, clear_bits: u8) bool {
        const i = self.find(@backingInt(id)) orelse return false;
        const cur = @atomicLoad(u8, &self.flagBytes()[i], .acquire);
        @atomicStore(u8, &self.flagBytes()[i], (cur & ~clear_bits) | set_bits, .release);
        return true;
    }

    /// Insert or rebind `id`. `error.FullTable` when a new key would push the slots
    /// in use past one half; the owner grows and retries. Never allocates.
    pub fn put(self: *IdTable, heap: *Heap, id: SymbolId, value: Value) error{FullTable}!void {
        const key = @backingInt(id);
        std.debug.assert(key < removed_key);
        const obj = Value.fromHeapPtr(self);
        if (self.find(key)) |i| return heap.publishRef(obj, &self.values()[i], value);
        if ((self.used + 1) * 2 > self.capacity()) return error.FullTable;
        var i = self.home(key);
        while (self.keys()[i] != empty_key) i = (i + 1) & self.mask;
        self.flagBytes()[i] = 0;
        heap.writeRef(obj, &self.values()[i], value);
        @atomicStore(u32, &self.keys()[i], key, .release);
        self.len += 1;
        self.used += 1;
    }

    /// Take `id` out; false when it was not there.
    pub fn remove(self: *IdTable, _: *Heap, id: SymbolId) bool {
        const i = self.find(@backingInt(id)) orelse return false;
        @atomicStore(u32, &self.keys()[i], removed_key, .release);
        self.len -= 1;
        return true;
    }

    /// A copy at twice the capacity. Rehashed into the fresh cell with plain stores: a
    /// young object holding old references needs no barrier.
    pub fn grow(self: *IdTable, rt: *Runtime) !Value {
        const scope = rt.newScope();
        defer scope.release();
        const held = scope.hold(IdTable, Value.fromHeapPtr(self));

        const new_val = try init(rt, held.ptr().capacity() * 2);
        // Nothing allocates from here on, so both pointers stay put.
        const old = held.ptr();
        const new = new_val.cast(IdTable);
        for (old.keys(), old.values(), old.flagBytes()) |key, value, flags| {
            if (key == empty_key or key == removed_key) continue;
            var i = new.home(key);
            while (new.keys()[i] != empty_key) i = (i + 1) & new.mask;
            new.keys()[i] = key;
            new.values()[i] = value;
            new.flagBytes()[i] = flags;
        }
        new.len = old.len;
        new.used = old.len;
        return new_val;
    }

    pub fn clone(self: *IdTable, rt: *Runtime) !Value {
        const scope = rt.newScope();
        defer scope.release();
        const held = scope.hold(IdTable, Value.fromHeapPtr(self));

        const new_val = try init(rt, held.ptr().capacity());
        const old = held.ptr();
        const new = new_val.cast(IdTable);
        for (old.keys(), old.values(), old.flagBytes()) |key, value, flags| {
            if (key == empty_key or key == removed_key) continue;
            var i = new.home(key);
            while (new.keys()[i] != empty_key) i = (i + 1) & new.mask;
            new.keys()[i] = key;
            new.values()[i] = value;
            new.flagBytes()[i] = flags;
        }
        new.len = old.len;
        new.used = old.len;
        return new_val;
    }

    /// Allocates a copy of `self` (dropping removed slots), transforming each live
    /// value through `dup_value(rt, ctx, value)`. Keeps `self`, the destination table,
    /// and `ctx` (when `ctx` is a `Value`) rooted across every callback call; callers
    /// passing a struct `ctx` with heap references must hold them as handles, and
    /// `dup_value` must read or hold `value` before allocating.
    pub fn cloneWith(
        self: *IdTable,
        rt: *Runtime,
        ctx: anytype,
        comptime dup_value: fn (*Runtime, @TypeOf(ctx), Value) error{OutOfMemory}!Value,
    ) error{OutOfMemory}!Value {
        const scope = rt.newScope();
        defer scope.release();
        const old = scope.hold(IdTable, Value.fromHeapPtr(self));
        const held_ctx = scope.holdIf(@TypeOf(ctx), ctx);
        const new = scope.hold(IdTable, try init(rt, old.ptr().capacity()));

        const cap = old.ptr().capacity();
        for (0..cap) |idx| {
            const key = old.ptr().keyAt(@intCast(idx));
            if (key == empty_key or key == removed_key) continue;
            const flags = @atomicLoad(u8, &old.ptr().flagBytes()[idx], .acquire);
            const raw_val = @atomicLoad(Value, &old.ptr().values()[idx], .acquire);
            const val = try dup_value(rt, held_ctx.get(), raw_val);
            const dst = new.ptr();
            var i = dst.home(key);
            while (dst.keys()[i] != empty_key) i = (i + 1) & dst.mask;
            dst.flagBytes()[i] = flags;
            rt.heap.writeRef(new.get(), &dst.values()[i], val);
            dst.keys()[i] = key;
            dst.len += 1;
            dst.used += 1;
        }
        return new.get();
    }

    /// Copies a method table for `new_owner`, cloning each `RMethod` entry so its
    /// owner points at `new_owner` while keeping `qundef` tombstones intact.
    pub fn copyTo(self: *IdTable, rt: *Runtime, new_owner: Value) error{OutOfMemory}!Value {
        return self.cloneWith(rt, new_owner, cloneMethodEntry);
    }

    fn cloneMethodEntry(rt: *Runtime, new_owner: Value, val: Value) error{OutOfMemory}!Value {
        // `undef_method` stores `qundef` in the method table to block ancestor lookup.
        if (val == .qundef) return val;
        std.debug.assert(val.isMethod());
        return val.cast(RMethod).clone(rt, new_owner);
    }

    pub fn forEachRef(self: *IdTable, ctx: anytype, comptime visit: fn (@TypeOf(ctx), *Value) void) void {
        for (self.keys(), self.values()) |key, *value| {
            if (key != empty_key and key != removed_key and value.isHeapObject()) visit(ctx, value);
        }
    }

    pub const ValueIterator = struct {
        table: *IdTable,
        i: u32 = 0,

        pub fn next(self: *ValueIterator) ?Value {
            while (self.i < self.table.capacity()) {
                defer self.i += 1;
                const key = self.table.keyAt(self.i);
                if (key != empty_key and key != removed_key) return self.table.values()[self.i];
            }
            return null;
        }
    };

    pub fn valueIterator(self: *IdTable) ValueIterator {
        return .{ .table = self };
    }

    pub const Slot = struct { key: SymbolId, value: *Value };

    pub const Iterator = struct {
        table: *IdTable,
        i: u32 = 0,

        pub fn next(self: *Iterator) ?Slot {
            while (self.i < self.table.capacity()) {
                defer self.i += 1;
                const key = self.table.keyAt(self.i);
                if (key != empty_key and key != removed_key) return .{ .key = @fromBackingInt(key), .value = &self.table.values()[self.i] };
            }
            return null;
        }
    };

    /// Nothing may allocate during the walk: a collection moves the table.
    pub fn iterator(self: *IdTable) Iterator {
        return .{ .table = self };
    }

    pub fn forEachKey(self: *IdTable, ctx: anytype, comptime visit: fn (@TypeOf(ctx), SymbolId) void) void {
        for (0..self.capacity()) |i| {
            const key = self.keyAt(@intCast(i));
            if (key != empty_key and key != removed_key) visit(ctx, @fromBackingInt(key));
        }
    }

    pub fn forEachEntry(self: *IdTable, ctx: anytype, comptime visit: fn (@TypeOf(ctx), SymbolId, Entry) error{OutOfMemory}!void) error{OutOfMemory}!void {
        for (0..self.capacity()) |n| {
            const i: u32 = @intCast(n);
            const key = self.keyAt(i);
            if (key == empty_key or key == removed_key) continue;
            try visit(ctx, @fromBackingInt(key), .{
                .value = @atomicLoad(Value, &self.values()[i], .acquire),
                .flags = @atomicLoad(u8, &self.flagBytes()[i], .acquire),
            });
        }
    }
};

const testing = std.testing;
const Process = @import("process.zig").Process;

test "IdTable: insert, rebind, miss, and grow past the first capacity" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);
    const rt = vm.runtime();

    const scope = rt.newScope();
    defer scope.release();
    const tbl = scope.hold(IdTable, try IdTable.initDefault(rt));

    const n = 100;
    for (0..n) |i| {
        const id: SymbolId = @fromBackingInt(@intCast(i * 7));
        tbl.ptr().put(rt.heap, id, Value.fromInt(@intCast(i))) catch |err| switch (err) {
            error.FullTable => {
                tbl.set(try tbl.ptr().grow(rt));
                try tbl.ptr().put(rt.heap, id, Value.fromInt(@intCast(i)));
            },
        };
    }
    const t = tbl.ptr();
    try testing.expectEqual(n, t.len);
    try testing.expect(t.capacity() >= 2 * n);
    for (0..n) |i| try testing.expectEqual(Value.fromInt(@intCast(i)), t.get(@fromBackingInt(@intCast(i * 7))).?);
    try testing.expectEqual(null, t.get(@fromBackingInt(@intCast(3))));

    // Rebinding an existing key needs no room and leaves the count alone.
    try t.put(rt.heap, @fromBackingInt(@intCast(0)), Value.fromInt(-1));
    try testing.expectEqual(Value.fromInt(-1), t.get(@fromBackingInt(@intCast(0))).?);
    try testing.expectEqual(n, t.len);
}

test "IdTable: the collector sees each value and nothing else" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);
    const rt = vm.runtime();

    const scope = rt.newScope();
    defer scope.release();
    const str = scope.holdRef(try rt.newString("kept"));
    const tbl = scope.hold(IdTable, try IdTable.initDefault(rt));
    try tbl.ptr().put(rt.heap, @fromBackingInt(@intCast(1)), str.get());
    try tbl.ptr().put(rt.heap, @fromBackingInt(@intCast(2)), Value.fromInt(5));

    const Collect = struct {
        n: usize = 0,
        last: Value = Value.absent,
        fn f(c: *@This(), slot: *Value) void {
            c.n += 1;
            c.last = slot.*;
        }
    };
    var c: Collect = .{};
    object.forEachReference(tbl.get(), &c, Collect.f);
    // A classless cell: the string is the only reference.
    try testing.expectEqual(1, c.n);
    try testing.expectEqual(str.get(), c.last);
}

test "IdTable: flags follow their entry through a grow and a removal" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);
    const rt = vm.runtime();

    const scope = rt.newScope();
    defer scope.release();
    const tbl = scope.hold(IdTable, try IdTable.initDefault(rt));

    const n = 40;
    for (0..n) |i| {
        const id: SymbolId = @fromBackingInt(@intCast(i));
        tbl.ptr().put(rt.heap, id, Value.fromInt(@intCast(i))) catch |err| switch (err) {
            error.FullTable => {
                tbl.set(try tbl.ptr().grow(rt));
                try tbl.ptr().put(rt.heap, id, Value.fromInt(@intCast(i)));
            },
        };
        if (i % 3 == 0) try testing.expect(tbl.ptr().setFlags(id, 1));
    }
    // Removed entries read as missing, and the rest keep their flags.
    for (0..n) |i| if (i % 5 == 0) try testing.expect(tbl.ptr().remove(rt.heap, @fromBackingInt(@intCast(i))));

    const t = tbl.ptr();
    for (0..n) |i| {
        const e = t.getEntry(@fromBackingInt(@intCast(i)));
        if (i % 5 == 0) {
            try testing.expectEqual(null, e);
            continue;
        }
        try testing.expectEqual(Value.fromInt(@intCast(i)), e.?.value);
        try testing.expectEqual(@as(u8, if (i % 3 == 0) 1 else 0), e.?.flags);
    }
    try testing.expect(!t.setFlags(@fromBackingInt(@intCast(999)), 1));

    // Rebinding keeps the flags; a fresh key starts at zero.
    try t.put(rt.heap, @fromBackingInt(@intCast(3)), Value.fromInt(-3));
    try testing.expectEqual(@as(u8, 1), t.getEntry(@fromBackingInt(@intCast(3))).?.flags);
}

test "IdTable: a removal leaves later keys in its probe run findable, and its slot is not reused" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);
    const rt = vm.runtime();

    const scope = rt.newScope();
    defer scope.release();
    const tbl = scope.hold(IdTable, try IdTable.init(rt, 64));

    // Three ids with the same home slot, so they sit in one probe run.
    var same: [3]u32 = undefined;
    var n: usize = 0;
    var k: u32 = 0;
    const home = tbl.ptr().home(0);
    while (n < same.len) : (k += 1) {
        if (tbl.ptr().home(k) == home) {
            same[n] = k;
            n += 1;
        }
    }
    for (same, 0..) |id, i| try tbl.ptr().put(rt.heap, @fromBackingInt(id), Value.fromInt(@intCast(i)));

    try testing.expect(tbl.ptr().remove(rt.heap, @fromBackingInt(same[0])));
    try testing.expectEqual(null, tbl.ptr().get(@fromBackingInt(same[0])));
    try testing.expectEqual(Value.fromInt(1), tbl.ptr().get(@fromBackingInt(same[1])).?);
    try testing.expectEqual(Value.fromInt(2), tbl.ptr().get(@fromBackingInt(same[2])).?);

    // Back in, in a fresh slot: a reader that loaded the old key may still read the
    // old slot's value.
    try tbl.ptr().put(rt.heap, @fromBackingInt(same[0]), Value.fromInt(9));
    try testing.expectEqual(Value.fromInt(9), tbl.ptr().get(@fromBackingInt(same[0])).?);
    try testing.expectEqual(3, tbl.ptr().len);
    try testing.expectEqual(4, tbl.ptr().used);

    // A grow keeps the three and drops the removed slot.
    tbl.set(try tbl.ptr().grow(rt));
    try testing.expectEqual(3, tbl.ptr().used);
    for (same, [_]i64{ 9, 1, 2 }) |id, v| try testing.expectEqual(Value.fromInt(v), tbl.ptr().get(@fromBackingInt(id)).?);
}

test "IdTable: cloneWith transforms values, preserves flags, skips removed slots, and survives GC" {
    const RString = @import("string.zig").RString;
    const Ref = @import("handle.zig").Ref;
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);
    const rt = vm.runtime();

    const scope = rt.newScope();
    defer scope.release();
    const tbl = scope.hold(IdTable, try IdTable.init(rt, 16));
    const prefix = scope.holdRef(try rt.newString("v:"));

    const k0: SymbolId = @fromBackingInt(1);
    const k1: SymbolId = @fromBackingInt(2);
    const k2: SymbolId = @fromBackingInt(3);
    const k3: SymbolId = @fromBackingInt(4);

    const v0 = try rt.newString("a");
    try tbl.ptr().put(rt.heap, k0, v0);
    const v1 = try rt.newString("b");
    try tbl.ptr().put(rt.heap, k1, v1);
    try tbl.ptr().put(rt.heap, k2, Value.qundef);
    const v3 = try rt.newString("removed");
    try tbl.ptr().put(rt.heap, k3, v3);
    try testing.expect(tbl.ptr().setFlags(k0, 0x5a));
    try testing.expect(tbl.ptr().setFlags(k2, 0x03));
    try testing.expect(tbl.ptr().remove(rt.heap, k3));

    if (@import("build_options").gc_backend == .zig) rt.gc().gc_stress = true;

    const Ctx = struct {
        prefix: Ref,
        calls: *usize,
    };
    var calls: usize = 0;
    const cloned = scope.hold(IdTable, try tbl.ptr().cloneWith(rt, Ctx{ .prefix = prefix, .calls = &calls }, struct {
        fn dup(r: *Runtime, ctx: Ctx, val: Value) error{OutOfMemory}!Value {
            ctx.calls.* += 1;
            if (val == .qundef) return val;
            const s = r.newScope();
            defer s.release();
            const v = s.hold(RString, val);
            var buf: [16]u8 = undefined;
            const out = std.fmt.bufPrint(&buf, "{s}{s}", .{ ctx.prefix.get().cast(RString).slice(), v.ptr().slice() }) catch unreachable;
            return r.newString(out);
        }
    }.dup));

    try testing.expectEqual(@as(usize, 3), calls);
    try testing.expectEqual(@as(u32, 3), cloned.ptr().len);
    try testing.expectEqual(@as(u32, 3), cloned.ptr().used);

    // Original table is untouched.
    try testing.expectEqualStrings("a", tbl.ptr().get(k0).?.cast(RString).slice());
    try testing.expectEqualStrings("b", tbl.ptr().get(k1).?.cast(RString).slice());

    // Cloned table has transformed values, preserved flags, and no removed slot.
    const e0 = cloned.ptr().getEntry(k0).?;
    try testing.expectEqualStrings("v:a", e0.value.cast(RString).slice());
    try testing.expectEqual(@as(u8, 0x5a), e0.flags);
    try testing.expectEqualStrings("v:b", cloned.ptr().get(k1).?.cast(RString).slice());
    const e2 = cloned.ptr().getEntry(k2).?;
    try testing.expectEqual(Value.qundef, e2.value);
    try testing.expectEqual(@as(u8, 0x03), e2.flags);
    try testing.expectEqual(null, cloned.ptr().getEntry(k3));

    // Passing a bare `Value` ctx roots it across callback allocations too.
    const val_cloned = scope.hold(IdTable, try tbl.ptr().cloneWith(rt, prefix.get(), struct {
        fn dup(r: *Runtime, pref: Value, val: Value) error{OutOfMemory}!Value {
            if (val == .qundef) return val;
            const s = r.newScope();
            defer s.release();
            const p = s.hold(RString, pref);
            const v = s.hold(RString, val);
            var buf: [16]u8 = undefined;
            const out = std.fmt.bufPrint(&buf, "{s}{s}", .{ p.ptr().slice(), v.ptr().slice() }) catch unreachable;
            return r.newString(out);
        }
    }.dup));
    try testing.expectEqualStrings("v:a", val_cloned.ptr().get(k0).?.cast(RString).slice());
    try testing.expectEqualStrings("v:b", val_cloned.ptr().get(k1).?.cast(RString).slice());
    try testing.expectEqual(Value.qundef, val_cloned.ptr().get(k2).?);
    try testing.expectEqual(null, val_cloned.ptr().getEntry(k3));
}
