require_relative "../../helper"

class TestNumeric < ZRuby::TestCase
  class Num < Numeric
    def initialize v
      @v = v
    end

    attr_reader :v

    def to_f = @v.to_f
    def to_r = @v.to_r
    def abs = Num.new(@v.abs)

    def coerce other
      [Num.new(other), self]
    end

    def == other
      @v == unwrap(other)
    end

    def <=> other
      @v <=> unwrap(other)
    end

    def / other
      Num.new(@v.quo(unwrap(other)))
    end

    def - other
      Num.new(@v - unwrap(other))
    end

    def * other
      Num.new(@v * unwrap(other))
    end

    private def unwrap other
      other.is_a?(Num) ? other.v : other
    end
  end

  def test_rounding_goes_through_to_f
    n = Num.new(Rational(7, 2))
    assert_equal [3, 4, 4, 3, 3.5], [n.floor, n.ceil, n.round, n.truncate, n.round(1)]
    assert_equal 2, Num.new(2.5).round(half: :even)
  end

  def test_fraction_parts_and_polar
    n = Num.new(Rational(3, 4))
    assert_equal [3, 4], [n.numerator, n.denominator]
    abs, arg = Num.new(-2).polar
    assert_equal [2, Math::PI], [abs.v, arg]
    assert_equal [2, Math::PI], -2.polar
    assert_equal [2.5, 0], 2.5.polar
  end

  def test_complex_does_not_inherit_real_only_methods
    c = Complex(1, 2)
    %i[% div divmod floor ceil modulo remainder round step truncate i positive? negative? < >].each do |m|
      refute c.respond_to?(m), m.to_s
    end
  end

  def test_float_step_from_infinity_to_infinity_does_not_yield
    assert_equal [], Float::INFINITY.step(Float::INFINITY, 2).to_a
    assert_equal [], (-Float::INFINITY).step(-Float::INFINITY, -2.0).to_a
    assert_raise(FloatDomainError) { Float::INFINITY.step(Float::INFINITY, 2.0).size }
  end

  def test_bignums_and_floats_refuse_singleton_methods
    [2**70, 1.0e300].each do |n|
      assert_raise(TypeError) { n.singleton_class }
      assert_raise(TypeError) { def n.foo; end }
    end
    o = Object.new.freeze
    assert_raise(FrozenError) { def o.foo; end }
  end
end
