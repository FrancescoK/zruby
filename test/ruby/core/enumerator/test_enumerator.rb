# frozen_string_literal: true

require_relative "../../helper"

class TestEnumerator < ZRuby::TestCase
  def test_feed_and_yielder_return_value
    received = []
    e = Enumerator.new do |y|
      received << y.yield(1)
      received << y.yield(2)
      received << y.yield(3)
    end

    assert_equal 1, e.next
    e.feed :a
    assert_equal 2, e.next
    assert_equal 3, e.next
    assert_raise(StopIteration) { e.next }
    assert_equal [:a, nil, nil], received

    # Calling feed twice without an intervening next raises TypeError
    e.rewind
    assert_equal 1, e.next
    e.feed :x
    assert_raise(TypeError) { e.feed :y }

    # Rewind clears any pending feed value
    e.rewind
    received.clear
    assert_equal 1, e.next
    assert_equal 2, e.next
    assert_equal [nil], received

    # Yielder#yield returns nil inside to_a
    seen = []
    enum = Enumerator.new { |y|
      seen << y.yield(10)
      seen << y.yield(20)
    }
    assert_equal [10, 20], enum.to_a
    assert_equal [nil, nil], seen
  end

  def test_next_restarts_after_exception
    calls = 0
    e = Enumerator.new do |y|
      calls += 1
      y << :first
      raise RuntimeError, "boom" if calls == 1
      y << :second
    end

    assert_equal :first, e.next
    assert_raise(RuntimeError) { e.next }
    assert_equal :first, e.next
    assert_equal :second, e.next
    assert_raise(StopIteration) { e.next }
  end

  def test_inspect_uninitialized_and_recursive
    uninit = Enumerator.allocate
    assert_equal "#<Enumerator: uninitialized>", uninit.inspect

    a = []
    e = a.each
    a << e
    assert_equal "#<Enumerator: [#<Enumerator: ...>]:each>", e.inspect
  end

  def test_with_index_offset_coercion
    assert_equal [[:a, 0], [:b, 1]], [:a, :b].each.with_index.to_a
    assert_equal [[:a, 0], [:b, 1]], [:a, :b].each.with_index(nil).to_a
    assert_equal [[:a, 5], [:b, 6]], [:a, :b].each.with_index(5).to_a
    assert_equal [[:a, -2], [:b, -1]], [:a, :b].each.with_index(-2).to_a
    assert_equal [[:a, 3], [:b, 4]], [:a, :b].each.with_index(3.9).to_a

    big = 1 << 70
    assert_equal [[:a, big], [:b, big + 1]], [:a, :b].each.with_index(big).to_a

    coercible = Object.new
    def coercible.to_int = 10
    assert_equal [[:a, 10], [:b, 11]], [:a, :b].each.with_index(coercible).to_a

    assert_raise(TypeError) { [:a].each.with_index("1").to_a }
    assert_raise(TypeError) { [:a].each.with_index("1") { |x, i| [x, i] } }
  end

  def test_with_object_and_plus
    e = [1, 2, 3].each.with_object([]) { |x, acc| acc << x * 2 }
    assert_equal [2, 4, 6], e

    lazy_with_obj = [1, 2, 3].lazy.with_object(:tag)
    assert_instance_of Enumerator::Lazy, lazy_with_obj
    assert_equal [[1, :tag], [2, :tag], [3, :tag]], lazy_with_obj.force

    chained = [1, 2].each + [3, 4]
    assert_instance_of Enumerator::Chain, chained
    assert_equal [1, 2, 3, 4], chained.to_a
  end

  def test_produce
    e = Enumerator.produce(1) { |n| n * 2 }
    assert_equal [1, 2, 4, 8], e.take(4)
    assert_equal Float::INFINITY, e.size

    no_init = Enumerator.produce { :x }
    assert_equal [:x, :x, :x], no_init.take(3)

    stopped = Enumerator.produce(0) { |n|
      raise StopIteration if n >= 3
      n + 1
    }
    assert_equal [0, 1, 2, 3], stopped.to_a

    sized = Enumerator.produce(1, size: 5) { |n| n + 1 }
    assert_equal 5, sized.size

    proc_sized = Enumerator.produce(1, size: -> { 42 }) { |n| n + 1 }
    assert_equal 42, proc_sized.size

    nil_sized = Enumerator.produce(1, size: nil) { |n| n + 1 }
    assert_nil nil_sized.size

    assert_raise(ArgumentError) { Enumerator.produce 1 }
    assert_raise(ArgumentError) { Enumerator.produce(1, 2) { |n| n } }
    assert_raise(ArgumentError) { Enumerator.produce(1, bad: 1) { |n| n } }
  end

  def test_product_class_and_method
    p0 = Enumerator.product
    assert_instance_of Enumerator::Product, p0
    assert_equal 1, p0.size
    assert_equal [[]], p0.to_a

    p2 = Enumerator.product([1, 2], [:a, :b])
    assert_equal 4, p2.size
    assert_equal [[1, :a], [1, :b], [2, :a], [2, :b]], p2.to_a

    # Block form yields elements and returns nil
    collected = []
    ret = Enumerator.product([1, 2], [:a]) { |pair| collected << pair }
    assert_nil ret
    assert_equal [[1, :a], [2, :a]], collected

    # Size rules: 0 overrides nil and Infinity; missing/non-Integer/NaN -> nil
    inf = Enumerator.new(Float::INFINITY) { |y| y << 1 }
    unsized = Enumerator.new { |y| y << 1 }
    assert_equal 0, Enumerator::Product.new([], inf).size
    assert_equal 0, Enumerator::Product.new(unsized, []).size
    assert_equal 0, Enumerator::Product.new(inf, []).size
    assert_nil Enumerator::Product.new([1, 2], unsized).size
    assert_equal Float::INFINITY, Enumerator::Product.new([1, 2], inf).size

    nan_sized = Object.new
    def nan_sized.size = Float::NAN
    assert_nil Enumerator::Product.new([1], nan_sized).size

    float_sized = Object.new
    def float_sized.size = 2.5
    assert_nil Enumerator::Product.new([1], float_sized).size

    # Rewind calls rewind in direct order
    rewound = []
    mk = ->(name) do
      obj = Object.new
      obj.define_singleton_method(:rewind) { rewound << name }
      obj
    end
    prod = Enumerator::Product.new(mk.call(:first), mk.call(:second))
    assert_same prod, prod.rewind
    assert_equal [:first, :second], rewound

    # Inspect: uninitialized and recursive
    assert_equal "#<Enumerator::Product: uninitialized>", Enumerator::Product.allocate.inspect
    arr = []
    rec = Enumerator::Product.new(arr)
    arr << rec
    assert_equal "#<Enumerator::Product: [[#<Enumerator::Product: ...>]]>", rec.inspect

    # Uses #each_entry on enums
    entry_only = Object.new
    def entry_only.each_entry
      yield 1
      yield 2
    end
    assert_equal [[1, :a], [2, :a]], Enumerator::Product.new(entry_only, [:a]).to_a

    # initialize_copy checks
    dup_prod = p2.dup
    assert_equal [[1, :a], [1, :b], [2, :a], [2, :b]], dup_prod.to_a
    assert_same p2, p2.send(:initialize_copy, p2)
    assert_raise(TypeError) { Enumerator::Product.allocate.send :initialize_copy, 1 }
    assert_raise(ArgumentError) { Enumerator::Product.allocate.send :initialize_copy, Enumerator::Product.allocate }

    # External iteration methods are undefined
    %i[feed next next_values peek peek_values].each do |m|
      refute p2.respond_to?(m), "Product should not respond_to?(#{m})"
    end
  end

  def test_chain
    c = [1, 2].chain([3, 4], [5])
    assert_instance_of Enumerator::Chain, c
    assert_equal 5, c.size
    assert_equal [1, 2, 3, 4, 5], c.to_a

    # Size short-circuits on nil and Infinity
    unsized = Enumerator.new { |y| y << 1 }
    inf = Enumerator.new(Float::INFINITY) { |y| y << 1 }
    assert_nil Enumerator::Chain.new([1], unsized, inf).size
    assert_equal Float::INFINITY, Enumerator::Chain.new([1], inf, unsized).size

    # Rewind only rewinds iterated objects in reverse order
    rewound = []
    mk = ->(name, vals) do
      obj = Object.new
      obj.define_singleton_method(:each) { |&b| vals.each(&b) }
      obj.define_singleton_method(:rewind) { rewound << name }
      obj
    end
    ch = Enumerator::Chain.new(mk.call(:a, [1, 2]), mk.call(:b, [3, 4]), mk.call(:c, [5, 6]))
    ch.each { |x| break if x == 3 }
    ch.rewind
    assert_equal [:b, :a], rewound

    # Inspect uninitialized and recursive
    assert_equal "#<Enumerator::Chain: uninitialized>", Enumerator::Chain.allocate.inspect
    a = []
    rc = Enumerator::Chain.new(a)
    a << rc
    assert_equal "#<Enumerator::Chain: [[#<Enumerator::Chain: ...>]]>", rc.inspect

    # External iteration methods are undefined
    %i[feed next next_values peek peek_values].each do |m|
      refute c.respond_to?(m), "Chain should not respond_to?(#{m})"
    end
  end

  def test_arithmetic_sequence_and_numeric_step
    assert_raise(NoMethodError) { Enumerator::ArithmeticSequence.new }
    assert_raise(TypeError) { Enumerator::ArithmeticSequence.allocate }

    seq = 1.step(10, 2)
    assert_instance_of Enumerator::ArithmeticSequence, seq
    assert_equal 1, seq.begin
    assert_equal 10, seq.end
    assert_equal 2, seq.step
    refute_predicate seq, :exclude_end?
    assert_equal 5, seq.size
    assert_equal [1, 3, 5, 7, 9], seq.to_a
    assert_equal 1, seq.first
    assert_equal [1, 3], seq.first(2)
    assert_equal 9, seq.last
    assert_equal [7, 9], seq.last(2)
    assert_equal "(1.step(10, 2))", seq.inspect

    kw_seq = 1.step(to: 10, by: 2)
    assert_equal seq, kw_seq
    assert_equal seq.hash, kw_seq.hash
    assert seq.eql?(kw_seq)
    assert_equal "(1.step(to: 10))", 1.step(to: 10).inspect
    assert_equal "(1.step(by: 2))", 1.step(by: 2).inspect

    # Range step / %
    rseq = (1..10) % 2
    assert_equal seq, rseq
    assert_equal "((1..10).%(2))", rseq.inspect
    assert_equal "((1..10).step(2))", (1..10).step(2).inspect

    # Endless Numeric#step
    endless = 1.step
    assert_equal Float::INFINITY, endless.size
    assert_equal [1, 2, 3], endless.first(3)
    assert_raise(RangeError) { endless.last }
    assert_raise(RangeError) { endless.last 2 }
    assert_raise(ArgumentError) { endless.first(-1) }
    assert_raise(ArgumentError) { seq.last(-1) }

    # Zero step raises ArgumentError; negative step counts down
    assert_raise(ArgumentError) { 1.step to: 5, by: 0 }
    assert_raise(ArgumentError) { 1.step 5, 0 }
    assert_equal [5, 3, 1], 5.step(1, -2).to_a

    # Keyword + positional conflict raises ArgumentError
    assert_raise(ArgumentError) { 1.step 10, to: 5 }
    assert_raise(ArgumentError) { 1.step 10, 2, by: 3 }
    assert_raise(ArgumentError) { 1.step bad: 1 }
  end

  def test_lazy_core_operations
    lazy = (1..Float::INFINITY).lazy
    assert_instance_of Enumerator::Lazy, lazy
    assert_same lazy, lazy.lazy

    # map / select / reject / filter_map / grep / grep_v
    assert_equal [2, 4, 6], lazy.map { |x| x * 2 }.take(3).force
    assert_equal [2, 4, 6], lazy.select(&:even?).take(3).force
    assert_equal [1, 3, 5], lazy.reject(&:even?).take(3).force
    assert_equal [20, 40], lazy.filter_map { |x| x * 10 if x.even? }.take(2).force
    assert_equal ["a", "b"], [1, "a", 2, "b"].lazy.grep(String).force
    assert_equal ["A", "B"], [1, "a", 2, "b"].lazy.grep(String, &:upcase).force
    assert_equal [1, 2], [1, "a", 2, "b"].lazy.grep_v(String).force

    # flat_map: flattens Arrays, objects responding to :each & :force, and :to_ary; not plain Enumerator
    plain_enum = [10, 20].each
    res = [1, [2, 3], (4..5).lazy, plain_enum].lazy.flat_map { |x| x }.force
    assert_equal [1, 2, 3, 4, 5, plain_enum], res

    # take(0) does not iterate upstream
    iterated = false
    src = Enumerator.new { |y|
      iterated = true
      y << 1
    }
    assert_equal [], src.lazy.take(0).force
    refute iterated

    # take_while / drop / drop_while
    assert_equal [1, 2, 3], lazy.take_while { |x| x <= 3 }.force
    assert_equal [4, 5, 6], lazy.drop(3).take(3).force
    assert_equal [4, 5, 6], lazy.drop_while { |x| x <= 3 }.take(3).force

    # uniq / compact
    assert_equal [1, 2, 3], [1, 2, 1, 3, 2].lazy.uniq.force
    assert_equal [1, 2, 3], [1, nil, 2, nil, 3].lazy.compact.force

    # zip with arrays and infinite enumerators (and re-iterable)
    z = [1, 2, 3].lazy.zip([:a, :b], 10..Float::INFINITY)
    assert_equal [[1, :a, 10], [2, :b, 11], [3, nil, 12]], z.force
    assert_equal [[1, :a, 10], [2, :b, 11], [3, nil, 12]], z.force

    # with_index (with and without block)
    assert_equal [[:a, 1], [:b, 2]], [:a, :b].lazy.with_index(1).force
    pairs = []
    lazy_idx = [:a, :b].lazy.with_index(1) { |x, i|
      pairs << [x, i]
      :ignored
    }
    assert_instance_of Enumerator::Lazy, lazy_idx
    assert_equal [], pairs
    assert_equal [:a, :b], lazy_idx.force
    assert_equal [[:a, 1], [:b, 2]], pairs

    # to_enum / enum_for preserves Lazy and eager returns plain Enumerator
    e_with_idx = [10, 20].lazy.to_enum(:with_index, 5)
    assert_instance_of Enumerator::Lazy, e_with_idx
    assert_equal [[10, 5], [20, 6]], e_with_idx.force

    eager = [1, 2, 3].lazy.map { |x| x + 1 }.eager
    assert_instance_of Enumerator, eager
    assert_equal [2, 3, 4], eager.to_a

    # chunk / chunk_while / slice_before / slice_after / slice_when
    assert_equal [[true, [1, 3]], [false, [2, 4]]], [1, 3, 2, 4].lazy.chunk(&:odd?).force
    assert_equal [[1, 2, 3], [5, 6]], [1, 2, 3, 5, 6].lazy.chunk_while { |a, b| a + 1 == b }.force
    assert_equal [[1, 2], [3, 4]], [1, 2, 3, 4].lazy.slice_before(3).force
    assert_equal [[1, 2], [3, 4]], [1, 2, 3, 4].lazy.slice_after(2).force
    assert_equal [[1, 2], [4, 5]], [1, 2, 4, 5].lazy.slice_when { |a, b| b - a > 1 }.force
  end

  def test_subclass_dispatch_with_index_and_with_object
    assert_equal [[1, 0], [2, 1], [3, 2]], Enumerator::Chain.new([1, 2], [3]).with_index.to_a
    assert_equal [[1, 0], [3, 1], [5, 2]], ((1..5) % 2).with_index.to_a
    assert_equal [1, 3, 5], ((1..5) % 2).with_object([]) { |x, a| a << x }
    assert_equal [10, 20, 30], [1, 2, 3].lazy.map { |x| x * 10 }.with_object([]) { |x, a| a << x }
    assert_equal [[10, :t], [20, :t]], [1, 2].lazy.map { |x| x * 10 }.with_object(:t).force
    assert_equal [[10, 5], [20, 6]], [1, 2].lazy.map { |x| x * 10 }.to_enum(:with_index, 5).force
    assert_equal 3, ((1..5) % 2).with_index.size
    assert_equal 3, ((1..5) % 2).with_object([]).size
    assert_equal 3, ((1..5) % 2).each_with_index.size
    assert_equal "#<Enumerator: #<Enumerator: [1, 2]:each>:with_index>", [1, 2].each.with_index.inspect
  end

  def test_lazy_multi_arg_yield_and_flat_map
    multi = Enumerator.new { |y|
      y.yield 1, 2
      y.yield 3, 4
    }.lazy
    assert_equal [[1, 2], [3, 4]], [multi].lazy.flat_map { |x| x }.map { |*a| a }.force
    assert_equal [[3, 4]], multi.select { |a, b| a + b > 4 }.map { |*a| a }.force
    assert_equal [[1, 2]], multi.reject { |a, b| a + b > 4 }.map { |*a| a }.force
    assert_equal [[1, 2]], multi.take(1).map { |*a| a }.force
    assert_equal [[1, 2]], multi.take_while { |a, b| a < 3 }.map { |*a| a }.force
    assert_equal [[3, 4]], multi.drop(1).map { |*a| a }.force
    assert_equal [[3, 4]], multi.drop_while { |a, b| a < 3 }.map { |*a| a }.force
    assert_equal [[1, 2], [3, 4]], multi.uniq { |a, b| a }.map { |*a| a }.force
    assert_equal [[1, 2], [3, 4]], multi.compact.map { |*a| a }.force

    # External #each packs multi-arg yields from combinators
    seen = []
    multi.take(1).each { |*a| seen << a }
    assert_equal [[[1, 2]]], seen

    # Zero-arg yield: root #each passes 0 args, combinators pass nil
    zero = Enumerator.new { |y| y.yield }.lazy
    zero_each = []
    zero.each { |*a| zero_each << a }
    assert_equal [[]], zero_each
    assert_equal [[nil]], zero.map { |*a| a }.force
    assert_equal [[nil]], zero.filter_map { |*a| a }.force
    assert_equal [[nil]], zero.flat_map { |*a| [a] }.force
    tw_args = []
    assert_equal [nil], zero.take_while { |*a|
      tw_args << a
      true
    }.force
    assert_equal [[nil]], tw_args
    dw_args = []
    assert_equal [nil], zero.drop_while { |*a|
      dw_args << a
      false
    }.force
    assert_equal [[nil]], dw_args

    # Lazy#with_index: lazy offset coercion, inspect, and 2-arg chaining into map
    bad_wi = [:a].lazy.with_index("bad")
    assert_instance_of Enumerator::Lazy, bad_wi
    assert_equal '#<Enumerator::Lazy: #<Enumerator::Lazy: [:a]>:with_index("bad")>', bad_wi.inspect
    assert_raise(TypeError) { bad_wi.force }

    assert_equal "#<Enumerator::Lazy: #<Enumerator::Lazy: [:a]>:with_index(0)>", [:a].lazy.with_index.inspect
    assert_equal "#<Enumerator::Lazy: #<Enumerator::Lazy: [:a]>:with_index(0)>", [:a].lazy.with_index(nil).inspect
    assert_equal "#<Enumerator::Lazy: #<Enumerator::Lazy: [:a]>:each_with_index(0)>", [:a].lazy.each_with_index.inspect
    assert_equal [[:a, 0], [:b, 1]], [:a, :b].lazy.with_index.map(&->(x, i) { [x, i] }).force

    # Lazy#take(0).size preserves nil for unsized sources
    assert_nil Enumerator.new { |y| y << 1 }.lazy.take(0).size
    assert_equal 0, (1..Float::INFINITY).lazy.take(0).size

    # Lazy#to_enum validates symbol/string via to_str only
    assert_raise(TypeError) { [1].lazy.to_enum 123 }
    sym_only = Object.new
    def sym_only.to_sym = :each
    assert_raise(TypeError) { [1].lazy.to_enum sym_only }

    # Lazy.new vs Enumerable#lazy inspect and kwargs inspect
    assert_equal "#<Enumerator::Lazy: [1]:each>", Enumerator::Lazy.new([1]) { |y, v| y << v }.inspect
    assert_equal "#<Enumerator::Lazy: [1]>", [1].lazy.inspect
    assert_equal "#<Enumerator: [1]:foo(1, a: 2)>", [1].to_enum(:foo, 1, a: 2).inspect
    assert_equal "#<Enumerator::Lazy: #<Enumerator::Lazy: [1]>:foo(a: 2)>", [1].lazy.to_enum(:foo, a: 2).inspect
  end

  def test_frozen_chain_and_rewind_retry
    c = Enumerator::Chain.new([1, 2], [3]).freeze
    out = []
    c.each { |x| out << x }
    assert_equal [1, 2, 3], out
    assert_same c, c.rewind

    # If rewind raises on an enum, subsequent rewind retries from that enum
    rewound = []
    fail_once = true
    a = Object.new
    a.define_singleton_method(:each) { |&b| b.call 1 }
    a.define_singleton_method(:rewind) { rewound << :a }
    b = Object.new
    b.define_singleton_method(:each) { |&blk| blk.call 2 }
    b.define_singleton_method :rewind do
      if fail_once
        fail_once = false
        raise RuntimeError, "retry me"
      end
      rewound << :b
    end
    ch = Enumerator::Chain.new(a, b)
    ch.to_a
    assert_raise(RuntimeError) { ch.rewind }
    assert_equal [], rewound
    ch.rewind
    assert_equal [:b, :a], rewound
  end

  def test_product_and_chain_infinite_size_edges
    neg_inf = Enumerator.new(-> { -Float::INFINITY }) { |y| y << 1 }
    pos_inf = Enumerator.new(Float::INFINITY) { |y| y << 1 }
    unsized = Enumerator.new { |y| y << 1 }

    assert_equal Float::INFINITY, Enumerator::Product.new(pos_inf, unsized).size
    assert_nil Enumerator::Product.new(unsized, pos_inf).size
    assert_equal(-Float::INFINITY, Enumerator::Product.new([1, 2], neg_inf).size)
    assert_equal 0, Enumerator::Product.new(neg_inf, []).size
    assert_equal(-Float::INFINITY, Enumerator::Chain.new([1], neg_inf).size)
    assert_equal(-Float::INFINITY, Enumerator::Chain.new([1], neg_inf, unsized).size)
  end

  def test_uninitialized_enumerator_and_dup_and_produce_size
    u = Enumerator.allocate
    assert_raise(ArgumentError) { u.each {} }
    assert_raise(ArgumentError) { u.each }
    assert_raise(ArgumentError) { u.size }
    assert_raise(ArgumentError) { u.rewind }
    assert_raise(ArgumentError) { u.next }
    assert_raise(ArgumentError) { u.feed 1 }
    assert_raise(ArgumentError) { u.dup }

    # Live execution context cannot be duped
    live = [1, 2].each
    assert_equal 1, live.next
    assert_raise(TypeError) { live.dup }

    # Completed enumerator can be duped and restarts cleanly
    assert_equal 2, live.next
    assert_raise(StopIteration) { live.next }
    assert_equal 1, live.dup.next

    # Direct initialize_copy copies state on Enumerator and Enumerator::Lazy
    e2 = [3, 4].each
    e2.send :initialize_copy, [1, 2].each
    assert_equal [1, 2], e2.to_a
    e3 = Enumerator.allocate
    e3.send :initialize_copy, [1, 2].each
    assert_equal [1, 2], e3.to_a
    l2 = Enumerator::Lazy.allocate
    l2.send :initialize_copy, [1, 2].lazy.map { |x| x * 10 }
    assert_equal [10, 20], l2.force

    # Enumerator.produce / Enumerator.new eager size validation
    assert_equal 1, Enumerator.produce(1, size: 1.5) { |x| x }.size
    assert_raise(TypeError) { Enumerator.produce(1, size: "abc") { |x| x } }
    assert_raise(FloatDomainError) { Enumerator.produce(1, size: -Float::INFINITY) { |x| x } }
    assert_raise(FloatDomainError) { Enumerator.produce(1, size: Float::NAN) { |x| x } }

    # Subclass preservation on Enumerator#each(arg)
    sub_e = Class.new(Enumerator)
    assert_instance_of sub_e, sub_e.new { |y| y << 1 }.each(1)
  end

  def test_arithmetic_sequence_and_enumerable_edges
    # Beginless, NaN, dup/clone, and non-Numeric Numeric#step
    beginless = (..10).step(2)
    assert_nil beginless.first
    assert_raise(TypeError) { beginless.size }
    assert_raise(TypeError) { beginless.last }
    assert_raise(TypeError) { beginless.to_a }

    assert_equal [], 1.step(Float::NAN, 1).to_a
    assert_equal [], 1.step(5, Float::NAN).to_a
    assert_equal [], Float::NAN.step(5, 1).to_a
    assert_equal 1, 1.step(Float::NAN, 1).first
    assert_raise(ArgumentError) { 1.step(5, Float::NAN).first }
    assert_raise(FloatDomainError) { 1.step(Float::NAN, 1).size }

    assert_raise(TypeError) { 1.0.step("5") { |x| x } }
    assert_raise(TypeError) { 1.step("5", 2.0) { |x| x } }
    assert_raise(ArgumentError) { 1.0.step(5, "2") { |x| x } }
    assert_raise(ArgumentError) { 1.step(5.0, "2") { |x| x } }

    assert_raise(TypeError) { 1.step(5, 2).dup }
    assert_raise(TypeError) { 1.step(5, 2).clone }
    assert_raise(ArgumentError) { 1.step by: 0 }
    assert_raise(ArgumentError) { 1.step nil, 0 }

    non_num = 1.step("5")
    assert_instance_of Enumerator, non_num
    assert_equal '#<Enumerator: 1:step("5", 1)>', non_num.inspect
    assert_equal "(1.step(to: 10, by: 2))", 1.step(to: 10, by: 2).inspect

    # Direct block Numeric#step
    stepped = []
    ret = 1.step(5, 2) { |x| stepped << x }
    assert_equal 1, ret
    assert_equal [1, 3, 5], stepped

    fstepped = []
    1.0.step(2.0, 0.5) { |x| fstepped << x }
    assert_equal [1.0, 1.5, 2.0], fstepped

    # Enumerable#cycle size and inspect
    assert_equal "#<Enumerator: 1..3:cycle>", (1..3).cycle.inspect
    assert_equal "#<Enumerator: 1..3:cycle(2)>", (1..3).cycle(2).inspect
    assert_equal Float::INFINITY, (1..3).cycle.size
    assert_equal 6, (1..3).cycle(2).size
    assert_equal 0, (1..3).cycle(0).size
    assert_equal 0, (1..3).cycle(-1).size
    assert_equal 0, [].each.cycle.size
    assert_nil Enumerator.new {}.cycle(2).size

    # Enumerable#uniq multi-arg lambda
    assert_equal [[1, 2]], Enumerator.new { |y|
      y.yield 1, 2
      y.yield 1, 3
    }.uniq(&->(a, b) { a })

    # Enumerable#to_a forwards kwargs
    kw_enum = Object.new
    kw_enum.extend Enumerable
    kw_enum.define_singleton_method(:each) { |a: 1, &blk| blk.call a }
    assert_equal [42], kw_enum.to_a(a: 42)

    # Enumerable#slice_after error message with both pattern and block
    err = assert_raise(ArgumentError) { [1].slice_after(1) { |x| x } }
    assert_equal "both pattern and block are given", err.message
  end

  def test_review_regressions
    # Lazy#each_with_index with a block is eager (matches CRuby)
    seen = []
    ret = [:a, :b].lazy.each_with_index { |x, i| seen << [x, i] }
    assert_equal [:a, :b], ret
    assert_equal [[:a, 0], [:b, 1]], seen

    seen2 = []
    ret2 = [:a, :b].lazy.map(&:upcase).each_with_index { |x, i| seen2 << [x, i] }
    assert_nil ret2
    assert_equal [[:A, 0], [:B, 1]], seen2

    assert_instance_of Enumerator::Lazy, [:a, :b].lazy.each_with_index
    assert_equal [[:a, 0], [:b, 1]], [:a, :b].lazy.each_with_index.force

    # Enumerable#cycle propagates StopIteration on pass 2+ and does not dispatch self.loop
    enum_cls = Class.new do
      include Enumerable

      def each
        yield 1
        yield 2
      end

      def loop
        raise "should not dispatch loop"
      end
    end
    n = 0
    assert_raise StopIteration do
      enum_cls.new.cycle do |_|
        n += 1
        raise StopIteration if n == 3
      end
    end
    assert_equal 3, n

    # Enumerator.produce does not dispatch self.loop on subclasses
    sub_enum = Class.new(Enumerator) do
      def self.loop
        raise "should not dispatch loop"
      end
    end
    assert_equal [1, 2, 3], sub_enum.produce(1) { |x| x + 1 }.take(3)

    # Uninitialized Chain#rewind and Product#rewind raise ArgumentError
    assert_raise(ArgumentError) { Enumerator::Chain.allocate.rewind }
    assert_raise(ArgumentError) { Enumerator::Product.allocate.rewind }

    # Numeric#step (block form) and ArithmeticSequence check that Numeric#to_f returns Float
    bad_num = Class.new(Numeric) do
      def to_f
        "nope"
      end
    end
    err_blk = assert_raise(TypeError) { bad_num.new.step(2.0) { |x| x } }
    assert_match(/to_f gives String/, err_blk.message)
    err_seq = assert_raise(TypeError) { bad_num.new.step(2.0).to_a }
    assert_match(/to_f gives String/, err_seq.message)
    err_sz = assert_raise(TypeError) { bad_num.new.step(2.0).size }
    assert_match(/to_f gives String/, err_sz.message)

    # Enumerator::Lazy does not leak internal constants
    assert_equal [], Enumerator::Lazy.constants(false)

    # Endless ArithmeticSequence with NaN begin or step raises FloatDomainError on #size
    assert_raise(FloatDomainError) { Float::NAN.step.size }
    assert_raise(FloatDomainError) { 1.step(by: Float::NAN).size }
  end
end
