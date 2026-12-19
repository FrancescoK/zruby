require_relative "../../helper"

class TestSymbolToProc < ZRuby::TestCase
  class Box
    attr_reader :val

    def initialize val
      @val = val
    end

    def add other
      @val + other
    end

    def combine a, b, scale: 1
      (@val + a + b) * scale
    end

    def with_block
      yield @val
    end

    def method_missing name, *args
      return [:missing, name, args] if name == :ghost
      super
    end

    def respond_to_missing? name, include_private = false
      name == :ghost || super
    end

    protected

    def prot_val
      @val
    end

    private

    def priv_val
      @val
    end
  end

  module RefMod
    refine String do
      def shout
        upcase + "!"
      end

      def tag suffix
        "#{self}-#{suffix}"
      end
    end
  end

  module RefCaller
    using RefMod

    def self.run proxy
      [
        %w[a b].map(&:shout),
        %w[a b].map(&proxy),
        ["hi", "ok"].reduce(&:tag),
        ["hi"].map { |s| :tag.to_proc.call(s, "ok") }
      ]
    end
  end

  def test_one_and_two_arg_fast_paths_return_expected_results
    assert_equal %w[A B C], %w[a b c].map(&:upcase)
    assert_equal 15, [1, 2, 3, 4, 5].reduce(&:+)
    assert_equal 120, [1, 2, 3, 4, 5].inject(1, &:*)
    assert_equal [1, 2, 3], [Box.new(3), Box.new(1), Box.new(2)].sort_by(&:val).map(&:val)

    p1 = :upcase.to_proc
    assert_equal "HI", p1.call("hi")
    assert_equal "HI", p1.dup.call("hi")

    p2 = :+.to_proc
    assert_equal 7, p2.call(3, 4)
    assert_equal 7, p2.dup.call(3, 4)
  end

  def test_fallback_handles_zero_args_many_args_kwargs_and_blocks
    assert_raise(ArgumentError) { :to_s.to_proc.call }
    box = Box.new(10)
    assert_equal 36, :combine.to_proc.call(box, 1, 1, scale: 3)
    assert_equal 20, :with_block.to_proc.call(box) { |v| v * 2 }
    assert_equal [:missing, :ghost, [7]], :ghost.to_proc.call(box, 7)
  end

  def test_visibility_checks_reject_private_and_protected
    box = Box.new(5)
    assert_raise(NoMethodError) { :priv_val.to_proc.call(box) }
    assert_raise(NoMethodError) { :prot_val.to_proc.call(box) }
    assert_raise(NoMethodError) { [box].map(&:priv_val) }
    assert_raise(NoMethodError) { [box].map(&:prot_val) }
  end

  def test_metadata_and_static_lut_caching_without_eviction
    p1 = :upcase.to_proc
    assert_equal(-2, p1.arity)
    assert_equal [[:req], [:rest]], p1.parameters
    assert_nil p1.source_location
    assert p1.lambda?

    # Populate > 67 distinct static symbols (previously caused % 67 collisions)
    # and verify the LUT keeps every entry without eviction.
    syms = %i[
      s00 s01 s02 s03 s04 s05 s06 s07 s08 s09
      s10 s11 s12 s13 s14 s15 s16 s17 s18 s19
      s20 s21 s22 s23 s24 s25 s26 s27 s28 s29
      s30 s31 s32 s33 s34 s35 s36 s37 s38 s39
      s40 s41 s42 s43 s44 s45 s46 s47 s48 s49
      s50 s51 s52 s53 s54 s55 s56 s57 s58 s59
      s60 s61 s62 s63 s64 s65 s66 s67 s68 s69
      s70 s71 s72 s73 s74 s75 s76 s77 s78 s79
    ]
    procs = syms.map(&:to_proc)
    syms.each_with_index do |sym, i|
      assert_equal procs[i], sym.to_proc
    end
  end

  def test_dynamic_symbol_to_proc_works_on_slow_path
    klass = Class.new
    dyn_name = "dyn_meth_#{9876}"
    klass.define_method(dyn_name) { |x = 0, scale: 1| (10 + x) * scale }
    sym = dyn_name.to_sym
    obj = klass.new

    pr = sym.to_proc
    assert_equal(-2, pr.arity)
    assert_equal [[:req], [:rest]], pr.parameters
    assert_nil pr.source_location
    assert_equal [10], [obj].map(&sym)
    assert_equal 15, pr.call(obj, 5)
    assert_equal 30, pr.call(obj, 5, scale: 2)
  end

  def test_refinements_apply_to_both_inline_and_precreated_symbol_procs
    pre_shout = :shout.to_proc
    proxy = Object.new
    proxy.define_singleton_method(:to_proc) { pre_shout }
    res = RefCaller.run(proxy)
    assert_equal [%w[A! B!], %w[A! B!], "hi-ok", ["hi-ok"]], res
  end

  def test_indirect_static_symbol_to_proc_returns_expected_results
    sym1 = :reverse
    sym2 = :-
    assert_equal %w[cb ed], %w[bc de].map(&sym1)
    assert_equal 4, [10, 4, 2].reduce(&sym2)
    assert_equal "cba", sym1.to_proc.call("abc")
    assert_equal 7, sym2.to_proc.call(10, 3)
  end

  def test_ractor_runs_symbol_to_proc_fast_paths
    res = Ractor.new do
      [%w[a b c].map(&:upcase), [1, 2, 3, 4].reduce(&:+)]
    end.value
    assert_equal [%w[A B C], 10], res
  end
end
