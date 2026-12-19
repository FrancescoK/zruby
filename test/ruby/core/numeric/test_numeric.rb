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

  def test_sign_predicates_compare_with_zero
    assert_equal [true, false, false], [Num.new(0).zero?, Num.new(0).positive?, Num.new(0).negative?]
    assert_equal [false, true, false], [Num.new(3).zero?, Num.new(3).positive?, Num.new(3).negative?]
    assert_equal [false, false, true], [Num.new(-3).zero?, Num.new(-3).positive?, Num.new(-3).negative?]
  end

  def test_division_family
    n = Num.new(7)
    assert_equal 2, n.div(3)
    assert_equal 1, (n % 3).v
    assert_equal 1, n.modulo(3).v
    q, r = n.divmod(3)
    assert_equal [2, 1], [q, r.v]
    assert_equal 1.75, n.fdiv(4)
    assert_equal Rational(7, 4), n.quo(4)
    assert_raise(ZeroDivisionError) { n.div(0) }
    assert_raise(ZeroDivisionError) { n.div(0.0) }
  end

  def test_remainder_takes_the_sign_of_self
    assert_equal 1, Num.new(7).remainder(-3).v
    assert_equal(-1, Num.new(-7).remainder(3).v)
  end

  def test_unary_minus_coerces_zero
    assert_equal(-5, (-Num.new(5)).v)
  end

  def test_eql_requires_the_same_class
    assert Num.new(1).eql?(Num.new(1))
    refute Num.new(1).eql?(1)
  end

  def test_fraction_parts_and_polar
    n = Num.new(Rational(3, 4))
    assert_equal [3, 4], [n.numerator, n.denominator]
    abs, arg = Num.new(-2).polar
    assert_equal [2, Math::PI], [abs.v, arg]
    assert_equal [2, Math::PI], -2.polar
    assert_equal [2.5, 0], 2.5.polar
  end

  def test_aliases_are_the_same_method
    assert_equal Numeric.instance_method(:conjugate), Numeric.instance_method(:conj)
    assert_equal Numeric.instance_method(:imaginary), Numeric.instance_method(:imag)
    assert_equal Numeric.instance_method(:rectangular), Numeric.instance_method(:rect)
    assert_equal Numeric.instance_method(:%), Numeric.instance_method(:modulo)
  end

  def test_complex_does_not_inherit_real_only_methods
    c = Complex(1, 2)
    %i[% div divmod floor ceil modulo remainder round step truncate i positive? negative? < >].each do |m|
      refute c.respond_to?(m), m.to_s
    end
  end

  def test_step_size_with_a_string_step_raises
    e = 1.step(5, "1")
    assert_kind_of Enumerator, e
    assert_raise(ArgumentError) { e.size }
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
