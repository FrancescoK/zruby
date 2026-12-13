require_relative "../../helper"

class TestData < ZRuby::TestCase
  Measure = Data.define(:amount, :unit)
  Single = Data.define(:value)
  Empty = Data.define

  class SubData < Data; end

  def test_data_class_interface
    assert_equal Object, Data.superclass
    assert_equal [Data, Object, Kernel, BasicObject], Data.ancestors
    refute Data.respond_to?(:new)
    refute Data.respond_to?(:members)
    assert Data.respond_to?(:define)
    err = assert_raise(TypeError) { Data.allocate }
    assert_equal "allocator undefined for Data", err.message
  end

  def test_data_subclass_interface
    refute SubData.respond_to?(:new)
    refute SubData.respond_to?(:members)
    assert SubData.respond_to?(:define)
    err = assert_raise(TypeError) { SubData.allocate }
    assert_equal "allocator undefined for TestData::SubData", err.message

    klass = SubData.define(:x)
    assert_equal SubData, klass.superclass
    refute klass.respond_to?(:define)
    assert_kind_of SubData, klass.new(1)
  end

  def test_define_validation_and_block
    err = assert_raise(ArgumentError) { Data.define(:a=) }
    assert_equal "invalid data member: a=", err.message

    err = assert_raise(ArgumentError) { Data.define(:a, :a) }
    assert_equal "duplicate member: a", err.message

    err = assert_raise(ArgumentError) { Data.define(:a, "a") }
    assert_equal "duplicate member: a", err.message

    err = assert_raise(TypeError) { Data.define(1) }
    assert_equal "1 is not a symbol nor a string", err.message

    o_str = Object.new
    def o_str.to_str = "foo"
    assert_equal [:foo], Data.define(o_str).members

    o_bad = Object.new
    def o_bad.to_str = 0
    assert_raise(TypeError) { Data.define(o_bad) }

    o_nil = Object.new
    def o_nil.to_str = nil
    assert_raise(TypeError) { Data.define(o_nil) }

    yielded = nil
    klass = Data.define(:x) do |c|
      yielded = c
      def doubled = x * 2
    end
    assert_same klass, yielded
    assert_equal 6, klass.new(3).doubled
  end

  def test_immutability_and_copy
    m = Measure.new(10, "km")
    refute m.respond_to?(:amount=)
    assert_predicate m, :frozen?
    assert_predicate Empty.new, :frozen?

    d = m.dup
    refute_same m, d
    assert_equal m, d
    assert_predicate d, :frozen?

    c = m.clone(freeze: false)
    assert_equal m, c
    assert_predicate c, :frozen?

    assert_raise(FrozenError) { m.send(:initialize, amount: 1, unit: "m") }
  end

  def test_members_returns_copy
    m = Measure.members
    m << :extra
    assert_equal [:amount, :unit], Measure.members

    inst_m = Measure.new(1, "m").members
    inst_m << :extra
    assert_equal [:amount, :unit], Measure.new(1, "m").members
  end

  def test_construction_and_errors
    assert_equal 42, Single.new(42, **{}).value
    assert_equal({ value: 1 }, Single.new({ value: 1 }).value)
    assert_equal 1, Single.new(**{ value: 1 }).value

    err = assert_raise(ArgumentError) { Measure.new }
    assert_equal "missing keywords: :amount, :unit", err.message

    err = assert_raise(ArgumentError) { Measure.new(amount: 1) }
    assert_equal "missing keyword: :unit", err.message

    err = assert_raise(ArgumentError) { Measure.new(amount: 1, unit: "m", extra: 2) }
    assert_equal "unknown keyword: :extra", err.message

    err = assert_raise(ArgumentError) { Measure.new(amount: 1, unit: "m", a: 2, b: 3) }
    assert_equal "unknown keywords: :a, :b", err.message

    err = assert_raise(ArgumentError) { Measure.new(extra: 1) }
    assert_equal "missing keywords: :amount, :unit", err.message

    err = assert_raise(ArgumentError) { Measure.new(1, 2, 3) }
    assert_equal "wrong number of arguments (given 3, expected 0..2)", err.message

    err = assert_raise(ArgumentError) { Empty.new(1) }
    assert_equal "wrong number of arguments (given 1, expected 0)", err.message

    err = assert_raise(ArgumentError) { Measure.new(1, unit: "m") }
    assert_equal "wrong number of arguments (given 2, expected 0)", err.message
  end

  def test_block_forwarding_and_bracket_override
    klass = Data.define(:a) do
      def initialize a:, &blk
        super(a: blk ? blk.call(a) : a)
      end
    end
    assert_equal 11, klass.new(1) { |x| x + 10 }.a
    assert_equal 21, klass[1] { |x| x + 20 }.a
    assert_equal 31, klass.new(a: 1) { |x| x + 30 }.a
    assert_equal 1, klass.new(1).a

    sub = Class.new(Measure) do
      def self.new *args
        :override
      end

      def to_h
        { wrong: 1 }
      end
    end
    m = sub[1, "km"]
    assert_equal 1, m.amount
    assert_equal 9, m.with(amount: 9).amount
  end

  def test_with
    m = Measure.new(42, "km")
    assert_same m, m.with
    assert_same m, m.with(**{})
    assert_equal Measure.new(10, "km"), m.with(amount: 10)
    assert_equal Measure.new(10, "km"), m.with("amount" => 10)

    err = assert_raise(ArgumentError) { m.with(1, 2) }
    assert_equal "wrong number of arguments (given 2, expected 0)", err.message

    err = assert_raise(ArgumentError) { m.with(1, amount: 2) }
    assert_equal "wrong number of arguments (given 1, expected 0)", err.message

    err = assert_raise(ArgumentError) { m.with(z: 1) }
    assert_equal "unknown keyword: :z", err.message

    err = assert_raise(TypeError) { m.with(1 => 2) }
    assert_equal "1 is not a symbol nor a string", err.message
  end

  def test_equality_and_hash
    nan = Float::NAN
    assert_equal Single.new(nan), Single.new(nan)
    assert Single.new(nan).eql?(Single.new(nan))
    assert_equal Single.new(1), Single.new(1.0)
    refute Single.new(1).eql?(Single.new(1.0))

    other = Data.define(:amount, :unit)
    refute_equal Measure.new(1, "km"), other.new(1, "km")
    refute_equal Measure.new(1, "km").hash, other.new(1, "km").hash

    a = Measure.allocate
    a.send(:initialize, amount: a, unit: "km")
    b = Measure.allocate
    b.send(:initialize, amount: a, unit: "km")
    assert a.eql?(b)
    assert_equal a.hash, b.hash
  end

  def test_pattern_matching
    m = Measure.new(42, "km")
    pos = case m
          in Measure(42, u)
            u
          end
    assert_equal "km", pos

    kw = case m
         in Measure(amount: a, unit: "km")
           a
         end
    assert_equal 42, kw
  end

  def test_inspect_edge_cases
    assert_equal "#<data TestData::Empty>", Empty.new.inspect
    assert_equal "#<data>", Data.define.new.inspect
    assert_equal '#<data :"a b"=1>', Data.define(:"a b").new(1).inspect
  end

  def test_ractor_shareable
    assert Ractor.shareable?(Measure.new(1, "km".freeze))
    refute Ractor.shareable?(Measure.new(1, +"km"))
  end
end
