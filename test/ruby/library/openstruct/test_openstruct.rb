# frozen_string_literal: true

require_relative "../../helper"
require "ostruct"

class TestOpenStruct < ZRuby::TestCase
  class SubOpenStruct < OpenStruct; end

  def test_initialize_and_accessors
    empty = OpenStruct.new
    assert_equal({}, empty.to_h)
    assert_nil empty.unknown
    refute empty.respond_to?(:unknown)
    assert_equal "#<OpenStruct>", empty.inspect
    assert_equal "#<OpenStruct>", empty.to_s

    os = OpenStruct.new("name" => "John", age: 70)
    assert_equal "John", os.name
    assert_equal 70, os.age
    assert_equal "John", os[:name]
    assert_equal "John", os["name"]
    assert os.respond_to?(:name)
    assert os.respond_to?(:name=)

    os.city = "Seattle"
    assert_equal "Seattle", os.city
    assert_equal "Seattle", os[:city]
    os["zip"] = 98101
    assert_equal 98101, os.zip

    # Initialize from another OpenStruct
    copy = OpenStruct.new(os)
    assert_equal os.to_h, copy.to_h
    copy.name = "Jane"
    assert_equal "John", os.name

    assert_equal({}, OpenStruct.new(nil).to_h)
    assert_raise(NoMethodError) { OpenStruct.new(123) }
  end

  def test_delete_field_and_colliding_names
    os = OpenStruct.new(name: "John", age: 70)
    assert_equal "John", os.delete_field(:name)
    assert_nil os[:name]
    assert_nil os.name
    refute os.respond_to?(:name)
    refute os.respond_to?(:name=)

    assert_raise(NameError) { os.delete_field(:missing) }
    assert_equal :fallback, os.delete_field(:missing) { :fallback }

    # Colliding method names (freeze, method)
    c = OpenStruct.new(freeze: 99, method: 42)
    assert_equal 99, c.freeze
    assert_equal 42, c.method
    refute_predicate c, :frozen?
    assert_equal 99, c.delete_field(:freeze)
    assert_predicate c.freeze, :frozen?
  end

  def test_freeze_dup_and_clone
    os = OpenStruct.new(a: 1, b: 2).freeze
    assert_predicate os, :frozen?
    assert_equal 1, os.a
    assert_raise(FrozenError) { os.a = 10 }
    assert_raise(FrozenError) { os.c = 3 }
    assert_raise(FrozenError) { os[:a] = 10 }
    assert_raise(FrozenError) { os.delete_field(:a) }

    d = os.dup
    refute_predicate d, :frozen?
    assert_equal 1, d.a
    assert d.respond_to?(:a)
    d.a = 10
    d.c = 3
    assert_equal 10, d.a
    assert_equal 3, d.c
    assert_equal 1, os.a

    cl = os.clone
    assert_predicate cl, :frozen?
    assert_equal 1, cl.a
    assert_raise(FrozenError) { cl.a = 10 }
    assert_raise(FrozenError) { cl.c = 3 }
  end

  def test_dig_to_h_each_pair
    os = OpenStruct.new(a: { b: [10, 20] }, c: 3)
    assert_equal 20, os.dig(:a, :b, 1)
    assert_equal 20, os.dig("a", :b, 1)
    assert_nil os.dig(:missing, :x)
    assert_raise(TypeError) { os.dig(123) }
    assert_raise(TypeError) { os.dig(:c, :x) }

    h = os.to_h
    assert_equal({ a: { b: [10, 20] }, c: 3 }, h)
    h[:c] = 99
    assert_equal 3, os.c
    assert_equal({ "c" => 6 }, OpenStruct.new(c: 3).to_h { |k, v| [k.to_s, v * 2] })

    enum = OpenStruct.new(x: 1, y: 2).each_pair
    assert_instance_of Enumerator, enum
    assert_equal 2, enum.size
    assert_equal [[:x, 1], [:y, 2]], enum.to_a

    pairs = []
    os2 = OpenStruct.new(x: 1, y: 2)
    assert_same os2, os2.each_pair { |k, v| pairs << [k, v] }
    assert_equal [[:x, 1], [:y, 2]], pairs
  end

  def test_equality_hash_inspect_and_marshal
    a = OpenStruct.new(x: 1)
    b = OpenStruct.new(x: 1)
    c = OpenStruct.new(x: 1.0)
    sub = SubOpenStruct.new(x: 1)

    assert_equal a, b
    assert_equal a, c
    assert_equal a, sub
    assert a.eql?(b)
    refute a.eql?(c)
    assert_equal a.hash, b.hash
    refute_equal a, { x: 1 }

    assert_equal '#<OpenStruct a=1, b="hi">', OpenStruct.new(a: 1, b: "hi").inspect
    assert_equal '#<TestOpenStruct::SubOpenStruct x=1>', sub.inspect

    rec = OpenStruct.new
    rec.self = rec
    assert_equal "#<OpenStruct self=#<OpenStruct ...>>", rec.inspect

    loaded = Marshal.load(Marshal.dump(OpenStruct.new(a: 1, b: "x")))
    assert_instance_of OpenStruct, loaded
    assert_equal 1, loaded.a
    assert_equal "x", loaded.b
  end

  def test_method_missing_errors
    os = OpenStruct.new(exists: 1)
    e1 = assert_raise(ArgumentError) { os.send(:foo=) }
    refute e1.backtrace.first.include?("ostruct.rb")
    assert_raise(ArgumentError) { os.send(:foo=, 1, 2) }
    assert_raise(ArgumentError) { os.exists(1) }
    e2 = assert_raise(NoMethodError) { os.missing(1) }
    refute e2.backtrace.first.include?("ostruct.rb")
    assert_raise(NoMethodError) { os.missing(a: 1) }

    os.send(:kw=, a: 1)
    assert_equal({ a: 1 }, os.kw)

    # method_missing reads @table[mid] if getter was removed
    os.singleton_class.send(:remove_method, :exists)
    assert_equal 1, os.exists
    assert_raise(NoMethodError) { OpenStruct.allocate.foo }
    assert_nil OpenStruct.allocate.to_h
  end

  def test_table_and_helper_collisions_and_bang_aliases
    t1 = OpenStruct.new(table: 42)
    t2 = OpenStruct.new(table: 42)
    assert_equal 42, t1.table
    assert_equal t1, t2
    assert t1.eql?(t2)
    assert_equal 42, t1.dup.table
    assert_equal 42, t1.clone.table

    assert_equal({ a: 1 }, OpenStruct.new(a: 1).table)
    assert_equal OpenStruct, OpenStruct.new(class: 42).class!
    f = OpenStruct.new(freeze: 42)
    assert_equal 42, f.freeze
    refute_predicate f, :frozen?
    f.freeze!
    assert_predicate f, :frozen?

    # Internal !-methods are protected from user fields
    o = OpenStruct.new(new_ostruct_member!: 1, is_method_protected!: 2, set_ostruct_member_value!: 3, table!: 4)
    o.bar = 99
    assert_equal 99, o.bar
    assert_equal 4, o[:table!]

    # Field named :inspect doesn't corrupt delete_field error message
    ins = OpenStruct.new(inspect: 42)
    err = assert_raise(NameError) { ins.delete_field(:nope) }
    assert_match "#<OpenStruct inspect=42>", err.message

    # Field with ! not on OpenStruct still gets accessor
    bang = OpenStruct.new("a!" => 7)
    assert bang.respond_to?(:"a!")
    assert_equal 7, bang.send(:"a!")

    # Field named :singleton_class or :send
    sc_os = OpenStruct.new(singleton_class: 8, a: 1)
    assert_equal 8, sc_os.singleton_class
    assert_equal 1, sc_os.a
    sc_os.b = 2
    assert_equal 2, sc_os.b

    send_os = OpenStruct.new(send: 1)
    assert_equal 1, send_os.clone.send
    assert_predicate send_os.freeze.clone, :frozen?

    assert_equal :__inspect_key__, OpenStruct::InspectKey
  end

  def test_subclass_methods_and_initialize_copy
    mod = Module.new { def from_mod = :mod }
    sub = Class.new(OpenStruct) do
      include mod
      attr_reader :copied

      def foo = :sub

      private def secret = :sub_priv

      def initialize_copy(orig)
        super
        @copied = true
      end
    end

    inst = sub.new(foo: 123, from_mod: 456, secret: 789, normal: 1)
    assert_equal :sub, inst.foo
    assert_equal :mod, inst.from_mod
    assert_equal :sub_priv, inst.send(:secret)
    refute inst.respond_to?(:secret)
    assert_equal 1, inst.normal
    assert_equal 123, inst[:foo]
    assert_equal 123, inst.delete_field(:foo)
    assert_equal :sub, inst.foo

    assert inst.dup.copied
    assert inst.clone.copied

    # Private singleton method is not overwritten
    o = OpenStruct.new
    o.singleton_class.class_eval { private def priv = :ok }
    o[:priv] = 99
    assert_equal :ok, o.send(:priv)
    refute o.respond_to?(:priv)
  end

  def test_dig_coercion_and_mutual_recursion_inspect_and_ractor
    sym_only = Object.new
    def sym_only.to_sym = :a
    str_only = Object.new
    def str_only.to_str = "a"

    os = OpenStruct.new(a: 1, b: false, c: nil)
    assert_equal 1, os.dig(sym_only)
    assert_raise(TypeError) { os.dig(str_only) }
    assert_equal false, os.dig(:b)
    assert_nil os.dig(:c, :x)
    assert_raise(TypeError) { os.dig(:b, :x) }

    # Mutual recursion and exception cleanup in inspect
    a = OpenStruct.new
    b = OpenStruct.new
    a.b = b
    b.a = a
    assert_equal "#<OpenStruct b=#<OpenStruct a=#<OpenStruct ...>>>", a.inspect

    bad = Object.new
    def bad.inspect = raise(RuntimeError, "boom")
    err_os = OpenStruct.new(bad: bad)
    assert_raise(RuntimeError) { err_os.inspect }
    err_os.bad = 1
    assert_equal "#<OpenStruct bad=1>", err_os.inspect

    # YAML encode_with / init_with (including legacy single-key 'table' format)
    coder = {}
    OpenStruct.new(a: 1, b: 2).encode_with(coder)
    assert_equal({ "a" => 1, "b" => 2 }, coder)
    fake_coder = Struct.new(:map).new(coder)
    restored = OpenStruct.allocate
    restored.init_with(fake_coder)
    assert_equal({ a: 1, b: 2 }, restored.to_h)
    assert_equal 1, restored.a

    t_coder = {}
    OpenStruct.new(table: 42).encode_with(t_coder)
    assert_equal({ "table" => 42, "legacy_support!" => true }, t_coder)
    legacy = OpenStruct.allocate
    legacy.init_with(Struct.new(:map).new({ "table" => { a: 1, b: 2 } }))
    assert_equal({ a: 1, b: 2 }, legacy.to_h)

    # Ractor creation and sharing of frozen OpenStruct
    frozen_os = OpenStruct.new(a: 1, b: "hi").freeze
    assert Ractor.shareable?(frozen_os)
    assert_equal [1, '#<OpenStruct a=1, b="hi">', { a: 1, b: "hi" }],
                 Ractor.new(frozen_os) { |x| [x.a, x.inspect, x.dup.to_h] }.value
    assert_equal [2, "#<OpenStruct x=2>", { x: 2 }],
                 Ractor.new { x = OpenStruct.new(x: 2); [x.x, x.inspect, x.dup.to_h] }.value
  end
end
