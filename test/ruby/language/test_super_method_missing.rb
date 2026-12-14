require_relative "../helper"

class TestSuperMethodMissing < ZRuby::TestCase
  class RefinedTarget
    def method_missing(name, *args) = [:refined_mm, name, args]
  end

  module SuperRefinement
    refine RefinedTarget do
      def greet(x) = super
    end
  end

  module RefinementCaller
    using SuperRefinement

    def self.call(target, x) = target.greet(x)
  end

  def test_super_forms_forward_to_method_missing
    parent = Class.new do
      def method_missing(name, *args, **kw, &blk) = [:mm, name, args, kw, blk&.call]
    end
    child = Class.new(parent) do
      def bare(x, y = 2, **kw) = super
      def explicit(x) = super(x, 99, k: 3) { :blk }
      def zero(x) = super()
      def splat(*a) = super(*a, 4)
      def fwd(...) = super
      def in_block(x) = [1].map { super }.first
      def in_lambda(x) = -> { super(x) }.call
      alias aliased_bare bare
      define_method(:dyn) { |x| super(x) }
    end

    c = child.new
    assert_equal [:mm, :bare, [1, 2], { a: 10 }, :hi], c.bare(1, a: 10) { :hi }
    assert_equal [:mm, :explicit, [1, 99], { k: 3 }, :blk], c.explicit(1)
    assert_equal [:mm, :zero, [], {}, :zblk], c.zero(1) { :zblk }
    assert_equal [:mm, :splat, [1, 2, 4], {}, nil], c.splat(1, 2)
    assert_equal [:mm, :fwd, [1, 2], { k: 3 }, :ok], c.fwd(1, 2, k: 3) { :ok }
    assert_equal [:mm, :in_block, [5], {}, nil], c.in_block(5)
    assert_equal [:mm, :in_lambda, [6], {}, nil], c.in_lambda(6)
    assert_equal [:mm, :bare, [7, 2], {}, nil], c.aliased_bare(7)
    assert_equal [:mm, :dyn, [8], {}, nil], c.dyn(8)
  end

  def test_super_lookup_across_classes_modules_and_refinements
    own = Class.new do
      def method_missing(name, *args) = [:own, name, args]
      def f(x) = super
    end
    assert_equal [:own, :f, [1]], own.new.f(1)

    obj = own.new
    def obj.sing(x) = super
    assert_equal [:own, :sing, [2]], obj.sing(2)

    priv = Class.new do
      def f(x) = super
      private
      def method_missing(name, *args) = [:priv, name, args]
    end
    assert_equal [:priv, :f, [3]], priv.new.f(3)

    sub_priv = Class.new(own) do
      private :method_missing
      def g(x) = super
    end
    assert_equal [:own, :g, [4]], sub_priv.new.g(4)

    inc = Module.new { def m(x) = super }
    includer = Class.new do
      include inc
      def method_missing(name, *args) = [:inc, name, args]
    end
    assert_equal [:inc, :m, [5]], includer.new.m(5)

    prep = Module.new { def ping(x) = [:prep, super] }
    prepender = Class.new do
      prepend prep
      def method_missing(name, *args) = [:prep_mm, name, args]
    end
    assert_equal [:prep, [:prep_mm, :ping, [6]]], prepender.new.ping(6)

    bmethod = Class.new do
      define_method(:method_missing) { |name, *args| [:bmethod, name, args] }
      def f(x) = super
    end
    assert_equal [:bmethod, :f, [7]], bmethod.new.f(7)

    bo = Class.new(BasicObject) do
      def method_missing(name, *args) = [:bo, name, args]
      def f(x) = super
    end
    assert_equal [:bo, :f, [8]], bo.new.f(8)

    assert_equal [:refined_mm, :greet, [9]], RefinementCaller.call(RefinedTarget.new, 9)
  end

  def test_super_wide_args_and_arity_errors
    wide = Class.new do
      def method_missing(name, *args) = [name, args.size, args.first, args.last]
      def fixed(a, b, c, d, e, f, g, h) = super
      def fwd(...) = super
    end
    assert_equal [:fixed, 8, 1, 8], wide.new.fixed(1, 2, 3, 4, 5, 6, 7, 8)
    assert_equal [:fwd, 8, 1, 8], wide.new.fwd(1, 2, 3, 4, 5, 6, 7, 8)

    bad_arity = Class.new do
      def method_missing(name) = name
      def f(x) = super
    end
    assert_raise(ArgumentError) { bad_arity.new.f(1) }
  end

  def test_super_with_zsuper_and_chained_or_undef_method_missing
    parent = Class.new do
      def foo(x) = :parent
      def method_missing(name, *args) = [:parent_mm, name, args]
    end
    mid = Class.new(parent) { private :foo }
    parent.undef_method :foo
    child = Class.new(mid) { def foo(x) = super }
    assert_equal [:parent_mm, :foo, [3]], child.new.foo(3)

    chain_child = Class.new(parent) do
      def method_missing(name, *args) = [:child_mm, super]
      def trigger(x) = super
    end
    assert_equal [:child_mm, [:parent_mm, :trigger, [4]]], chain_child.new.trigger(4)

    # `super` inside `method_missing` with no superclass `method_missing` must not recurse.
    no_parent_mm = Class.new(BasicObject) { undef_method :method_missing }
    recursing = Class.new(no_parent_mm) do
      def method_missing(name, *args) = super
    end
    err_mm = assert_raise(NoMethodError) { recursing.new.bar }
    assert_match "super: no superclass method", err_mm.message

    # `public :method_missing` wrapping BasicObject#method_missing must raise no-super.
    pub = Class.new do
      public :method_missing
      def foo(x) = super
      def wide(a, b, c, d, e, f, g, h) = super
    end
    assert_match "super: no superclass method 'foo'", assert_raise(NoMethodError) { pub.new.foo(1) }.message
    assert_match "super: no superclass method 'wide'", assert_raise(NoMethodError) { pub.new.wide(1, 2, 3, 4, 5, 6, 7, 8) }.message

    # Dangling `.zsuper` on `method_missing` must also raise no-super with original method name.
    mm_parent = Class.new { def method_missing(name, *args) = [name, args] }
    mm_mid = Class.new(mm_parent) { private :method_missing }
    mm_parent.undef_method :method_missing
    mm_child = Class.new(mm_mid) { def bar = [1].map { super } }
    assert_match "super: no superclass method 'bar'", assert_raise(NoMethodError) { mm_child.new.bar }.message
  end
end
