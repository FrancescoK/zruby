const std = @import("std");
const errno = @import("errno.zig");
const runtime = @import("runtime.zig");
const Runtime = runtime.Runtime;
const Error = runtime.Error;
const object = @import("object.zig");
const RObject = object.RObject;
const Value = @import("value.zig").Value;
const RString = @import("string.zig").RString;
const RArray = @import("array.zig").RArray;

/// `Primitive.rb_env_get(key)`: returns a fresh mutable String with the raw bytes
/// of the environment variable, or nil if unset. Caller sets locale/internal encoding
/// and freezes it.
pub fn builtinEnvGet(rt: *Runtime, key: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const key_h = scope.holdRef(key);
    _ = try envString(rt, key_h.get(), "name");
    rt.lockEnv();
    defer rt.unlockEnv();
    // Re-slice after locking: parking on `env_lock` can allow a moving GC.
    const k = key_h.get().cast(RString).slice();
    // Copied while locked: an `ENV[]=` on another Ractor frees the old value.
    const value = rt.shared.environ_map.get(k) orelse return Value.qnil;
    return rt.newString(value);
}

/// `Primitive.rb_env_set(key, val)`: sets or deletes (when `val` is nil) an entry.
pub fn builtinEnvSet(rt: *Runtime, key: Value, val: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const key_h = scope.holdRef(key);
    const val_h = scope.holdRef(val);
    // Validate and raise before taking `env_lock`: raising invokes Ruby exception
    // construction, which would deadlock if it re-entered `ENV`.
    const k_check = try envString(rt, key_h.get(), "name");
    if (!val_h.get().isNil()) {
        _ = try envString(rt, val_h.get(), "value");
        try validateEnvKey(rt, k_check);
    }
    rt.lockEnv();
    defer rt.unlockEnv();
    // Re-slice after locking: parking on `env_lock` can allow a moving GC.
    const k = key_h.get().cast(RString).slice();
    if (val_h.get().isNil()) {
        _ = rt.shared.environ_map.swapRemove(k);
        return Value.qnil;
    }
    const v = val_h.get().cast(RString).slice();
    try rt.shared.environ_map.put(k, v);
    return val_h.get();
}

/// `Primitive.rb_env_has_key(key)`: returns true if `key` is present in `ENV`.
pub fn builtinEnvHasKey(rt: *Runtime, key: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const key_h = scope.holdRef(key);
    _ = try envString(rt, key_h.get(), "name");
    rt.lockEnv();
    defer rt.unlockEnv();
    return Value.fromBool(rt.shared.environ_map.contains(key_h.get().cast(RString).slice()));
}

/// `Primitive.rb_env_delete(key)`: atomically removes `key` and returns its
/// previous raw value as a fresh mutable String, or nil if unset.
pub fn builtinEnvDelete(rt: *Runtime, key: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const key_h = scope.holdRef(key);
    _ = try envString(rt, key_h.get(), "name");
    rt.lockEnv();
    defer rt.unlockEnv();
    const k = key_h.get().cast(RString).slice();
    const value = rt.shared.environ_map.get(k) orelse return Value.qnil;
    // Allocate before removing so OOM leaves ENV intact; re-slice `key_h`
    // afterwards since `newString` may move the heap.
    const out = try rt.newString(value);
    _ = rt.shared.environ_map.swapRemove(key_h.get().cast(RString).slice());
    return out;
}

/// `Primitive.rb_env_size()`: number of entries in `ENV`.
pub fn builtinEnvSize(rt: *Runtime) Error!Value {
    rt.lockEnv();
    defer rt.unlockEnv();
    return Value.fromInt(@intCast(rt.shared.environ_map.count()));
}

/// `Primitive.rb_env_clear()`: removes all entries from `ENV`.
pub fn builtinEnvClear(rt: *Runtime) Error!Value {
    rt.lockEnv();
    defer rt.unlockEnv();
    rt.shared.environ_map.clearRetainingCapacity();
    return Value.qnil;
}

/// `Primitive.rb_env_pairs()`: snapshots all entries into a flat `Array`
/// `[k0, v0, k1, v1, ...]` of fresh mutable Strings while holding `env_lock`.
pub fn builtinEnvPairs(rt: *Runtime) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    rt.lockEnv();
    defer rt.unlockEnv();

    const map = &rt.shared.environ_map;
    const keys = map.keys();
    const vals = map.values();
    const ary = scope.hold(RArray, try rt.newArray(keys.len * 2));
    for (keys, vals) |k, v| {
        const ks = try rt.newString(k);
        ary.ptr().pushPresized(rt.heap, ks);
        const vs = try rt.newString(v);
        ary.ptr().pushPresized(rt.heap, vs);
    }
    return ary.get();
}

/// `Primitive.rb_env_shift()`: atomically removes and returns `[key, value]` for
/// one entry, or nil if `ENV` is empty.
pub fn builtinEnvShift(rt: *Runtime) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    rt.lockEnv();
    defer rt.unlockEnv();

    const map = &rt.shared.environ_map;
    if (map.keys().len == 0) return Value.qnil;
    const k = map.keys()[0];
    const v = map.values()[0];

    // Allocate Ruby strings and pair array before removing so OOM leaves ENV intact.
    const ks = scope.holdRef(try rt.newString(k));
    const vs = scope.holdRef(try rt.newString(v));
    const pair = scope.hold(RArray, try rt.newArray(2));
    pair.ptr().pushPresized(rt.heap, ks.get());
    pair.ptr().pushPresized(rt.heap, vs.get());

    _ = map.swapRemove(k);
    return pair.get();
}

/// `Primitive.rb_env_replace(pairs)`: atomically replaces `ENV` with the validated
/// flat `[k0, v0, ...]` array of Strings (nil values omit/delete that key).
/// Any validation error or OOM leaves `ENV` untouched.
pub fn builtinEnvReplace(rt: *Runtime, pairs_val: Value) Error!Value {
    const scope = rt.newScope();
    defer scope.release();
    const pairs_h = scope.hold(RArray, pairs_val);

    // Build and validate outside `env_lock`: validation errors invoke Ruby exception
    // construction, which would deadlock if `env_lock` were held. All Ractors share
    // the same `rt.mem` allocator (`Runtime.init` / `Runtime.initRactor`), so we never
    // read `rt.shared.environ_map` outside `env_lock`.
    var new_map = std.process.Environ.Map.init(rt.mem);
    errdefer new_map.deinit();

    const items = pairs_h.ptr().slice();
    std.debug.assert(items.len % 2 == 0);
    var i: usize = 0;
    while (i < items.len) : (i += 2) {
        const k = try envString(rt, items[i], "name");
        const val = items[i + 1];
        if (val.isNil()) {
            _ = new_map.swapRemove(k);
            continue;
        }
        const v = try envString(rt, val, "value");
        try validateEnvKey(rt, k);
        try new_map.put(k, v);
    }

    rt.lockEnv();
    var old_map = rt.shared.environ_map;
    rt.shared.environ_map = new_map;
    rt.unlockEnv();

    old_map.deinit();
    return Value.qnil;
}

fn validateEnvKey(rt: *Runtime, k: []const u8) Error!void {
    if (k.len == 0 or std.mem.indexOfScalar(u8, k, '=') != null)
        return errno.raisef(rt, .INVAL, null, "setenv({s})", .{k});
}

fn envString(rt: *Runtime, v: Value, what: []const u8) Error![]const u8 {
    std.debug.assert(v.isString());
    const bytes = v.cast(RString).slice();
    if (std.mem.indexOfScalar(u8, bytes, 0) != null)
        return rt.raisef(rt.eArgumentError, "bad environment variable {s}: contains null byte", .{what});
    return bytes;
}

pub fn initialize(rt: *Runtime) !void {
    const env = try RObject.init(rt, rt.cObject);
    // Every Ractor shares the one `ENV`, behind `Shared.env_lock`.
    object.markShareable(env);
    _ = try rt.defineConst("ENV", env);
}

const testing = std.testing;
const Process = @import("process.zig").Process;

test "ENV#[] returns the value for a present key" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);

    try vm.setEnv("ZRUBY_ENV_TEST", "hello");

    const result = try vm.evalString(mem, "ENV['ZRUBY_ENV_TEST']");

    try testing.expect(result.isString());
    try testing.expectEqualStrings("hello", result.cast(RString).slice());
}

test "ENV#[] returns nil for a missing key" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);

    const result = try vm.evalString(mem, "ENV['ZRUBY_ENV_DEFINITELY_UNSET_KEY']");
    try testing.expectEqual(Value.qnil, result);
}

test "ENV#[]= sets, deletes with nil, and rejects names the environment cannot hold" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);

    const v = try vm.evalString(mem,
        \\def t
        \\  yield
        \\rescue => e
        \\  [e.class, e.message]
        \\end
        \\[(ENV["ZRUBY_ENV_SET"] = "1"), ENV["ZRUBY_ENV_SET"], `echo $ZRUBY_ENV_SET`, (ENV["ZRUBY_ENV_SET"] = nil), ENV["ZRUBY_ENV_SET"],
        \\ t { ENV[1] = "x" }, t { ENV["a"] = 1 }, t { ENV["a=b"] = "x" }, t { ENV[""] = "x" }, t { ENV["a\0b"] = "x" }, t { ENV["a"] = "x\0y" }].inspect
    );
    try testing.expectEqualStrings(
        \\["1", "1", "1\n", nil, nil, [TypeError, "no implicit conversion of Integer into String"], [TypeError, "no implicit conversion of Integer into String"], [Errno::EINVAL, "Invalid argument - setenv(a=b)"], [Errno::EINVAL, "Invalid argument - setenv()"], [ArgumentError, "bad environment variable name: contains null byte"], [ArgumentError, "bad environment variable value: contains null byte"]]
    , v.cast(RString).slice());
}

test "ENV#[] raises TypeError for a non-string key" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);

    const ex = try vm.expectRaises(mem, vm.eTypeError(), "ENV[1]");
    try testing.expectEqualStrings("no implicit conversion of Integer into String", ex.getMessage().?.slice());
}

test "ENV.key? and its aliases report whether a name is set" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);

    try vm.setEnv("ZRUBY_ENV_KEY", "1");
    const v = try vm.evalString(mem,
        \\bad = begin
        \\  ENV.key?(1)
        \\rescue TypeError => e
        \\  e.message
        \\end
        \\[ENV.key?("ZRUBY_ENV_KEY"), ENV.has_key?("ZRUBY_ENV_KEY"), ENV.include?("ZRUBY_ENV_KEY"),
        \\ ENV.member?("ZRUBY_ENV_KEY"), ENV.key?("ZRUBY_ENV_DEFINITELY_UNSET_KEY"), bad].inspect
    );
    try testing.expectEqualStrings("[true, true, true, true, false, \"no implicit conversion of Integer into String\"]", v.cast(RString).slice());
}

test "ENV.merge! and update set, resolve with a block, delete on nil, and convert to Hash" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);

    const v = try vm.evalString(mem,
        \\def t
        \\  yield
        \\rescue => e
        \\  [e.class, e.message]
        \\end
        \\h = Object.new
        \\def h.to_hash = {"ZRUBY_ENV_MERGE" => "4"}
        \\[ENV.merge!("ZRUBY_ENV_MERGE" => "1") { raise }.equal?(ENV),
        \\ ENV.update({"ZRUBY_ENV_MERGE" => "2"}, {"ZRUBY_ENV_MERGE" => "3"}) { |k, old, new| old + new }["ZRUBY_ENV_MERGE"],
        \\ ENV.merge!(h)["ZRUBY_ENV_MERGE"], ENV.merge!("ZRUBY_ENV_MERGE" => nil)["ZRUBY_ENV_MERGE"],
        \\ ENV.update(ENV).equal?(ENV), t { ENV.merge!(1) }, t { ENV.merge!("a" => 1) }].inspect
    );
    try testing.expectEqualStrings(
        \\[true, "123", "4", nil, true, [TypeError, "no implicit conversion of Integer into Hash"], [TypeError, "no implicit conversion of Integer into String"]]
    , v.cast(RString).slice());
}

test "ENV.fetch returns the value, the block's or the default, or raises KeyError" {
    const mem = testing.allocator;
    const vm = try Process.init(mem);
    defer vm.deinit(mem);

    try vm.setEnv("ZRUBY_ENV_FETCH", "1");
    const v = try vm.evalString(mem,
        \\missing = begin
        \\  ENV.fetch("ZRUBY_ENV_FETCH_UNSET")
        \\rescue KeyError => e
        \\  [e.message, e.receiver.equal?(ENV), e.key]
        \\end
        \\[ENV.fetch("ZRUBY_ENV_FETCH"), ENV.fetch("ZRUBY_ENV_FETCH").frozen?, ENV.fetch("ZRUBY_ENV_FETCH_UNSET", 5),
        \\ ENV.fetch("ZRUBY_ENV_FETCH_UNSET") { |k| k.size }, missing].inspect
    );
    try testing.expectEqualStrings(
        \\["1", true, 5, 21, ["key not found: \"ZRUBY_ENV_FETCH_UNSET\"", true, "ZRUBY_ENV_FETCH_UNSET"]]
    , v.cast(RString).slice());
}
