require_relative "../../helper"

class TestRangeOverride < ZRuby::TestCase
  module Signed
    #: (top) -> bool
    def ===(value)
      value.is_a?(::Range) ? cover?(value) : super
    end

    #: (top) -> bool
    def include?(value)
      value.is_a?(::Range) ? cover?(value) : super
    end
  end

  module Undefines
    def ===(value) = true
    undef_method :===
  end

  # Compiled before anything is prepended.
  def in_case x
    case x
    when 1..5 then :in
    else :out
    end
  end

  def included?(x) = (1..5).include?(x)

  def assert_refused message = /can't redefine/
    yield
  rescue RuntimeError => e
    assert_match message, e.message
  else
    flunk "Expected the override to raise"
  end

  def refuse_unsigned
    assert_refused(/without a matching RBS signature/) { Range.prepend Module.new { def ===(v) = true } }
    assert_refused(/without a matching RBS signature/) { Range.prepend Module.new { define_method(:include?) { |v| true } } }
    assert_refused { Range.prepend Undefines }
  end

  def refuse_mismatched
    returns_more = Module.new do
      #: (untyped) -> Integer
      def ===(v) = 1
    end
    untyped = Module.new do
      #: (untyped) -> untyped
      def ===(v) = 1
    end
    takes_less = Module.new do
      #: (Integer) -> bool
      def ===(v) = true
    end
    more_arguments = Module.new do
      #: (untyped, untyped) -> bool
      def ===(v, w) = true
    end
    one_overload_differs = Module.new do
      #: (untyped) -> bool
      #: (Integer) -> String
      def ===(v) = true
    end
    [returns_more, untyped, takes_less, more_arguments, one_overload_differs].each do |mod|
      assert_refused(/without a matching RBS signature/) { Range.prepend mod }
    end
  end

  # One test, since a prepend can't be undone.
  def test_override
    refuse_unsigned
    refuse_mismatched
    assert_equal [:in, :out, :out], [in_case(3), in_case(9), in_case(2..3)]
    assert_equal false, included?(2..3)

    Range.prepend Signed
    assert_equal [:in, :out, :in, :out], [in_case(3), in_case(9), in_case(2..3), in_case(2..6)]
    assert_equal [true, false, true, false], [included?(3), included?(9), included?(2..3), included?(2..6)]

    # Nothing unsigned can go above, below, or in place of the signed one.
    refuse_unsigned
    refuse_mismatched
    assert_refused { Range.class_eval { def ===(v) = nil } }
    assert_refused { Range.undef_method :=== }
    assert_refused { Range.remove_method :=== }
    assert_refused { Signed.module_eval { def ===(v) = nil } }
    assert_refused { Signed.include Module.new { def include?(v) = nil } }
    assert_equal :in, in_case(2..3)
  end

  def test_other_methods_stay_locked
    signed = Module.new do
      #: (untyped) -> bool
      def cover?(v) = true
    end
    assert_refused { Range.prepend signed }
  end

  # `member?` is an alias of the tagged `include?`.
  def test_alias_of_a_tagged_builtin_stays_locked
    signed = Module.new do
      #: (untyped) -> bool
      def member?(v) = true
    end
    assert_refused(/can't redefine frozen method/) { Range.prepend signed }
  end

  def test_tag_does_nothing_outside_the_builtins
    klass = Class.new do
      # @overridable
      #: () -> Integer
      def one = 1
    end
    klass.class_eval { def one = :one }
    assert_equal :one, klass.new.one
  end

  def test_subclass_needs_no_signature
    klass = Class.new(Range) { def ===(v) = :mine }
    assert_equal :mine, klass.new(1, 2) === 3
  end
end
