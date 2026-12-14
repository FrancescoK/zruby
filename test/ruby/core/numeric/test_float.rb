require_relative "../../helper"

class TestFloat < ZRuby::TestCase
  def test_floor_and_ceil_with_digits_round_tiny_values_away_from_zero
    assert_equal(-0.01, -1.0e-20.floor(2))
    assert_equal 0.0, -1.0e-20.ceil(2)
    assert_equal 0.01, 1.0e-20.ceil(2)
    assert_equal 0.0, 1.0e-20.floor(2)
    assert_equal 0.100000000000001, 0.1.ceil(15)
    assert_equal 12345.67, -12345.6789.truncate(2).abs
    assert_equal(-13000, -12345.6789.floor(-3))
  end

  def test_divmod_keeps_the_sign_of_the_divisor
    assert_equal [-1, Float::INFINITY], -1.5.divmod(Float::INFINITY)
    assert_equal [2, -0.10000000000000009], -1.5.divmod(-0.7)
    q, r = -0.0.divmod(3)
    assert_equal 0, q
    assert_equal(-Float::INFINITY, 1 / r)
    assert_equal 7602092113, 0.59.divmod(7.761021455128987e-11).first
  end

  def test_rationalize_picks_the_simplest_rational_within_one_ulp
    assert_equal Rational(3, 10), 0.3.rationalize
    assert_equal Rational(-333, 1000), -0.333.rationalize
    assert_equal Rational(1, 999999999999999829082425372113), 1.0e-30.rationalize
    assert_equal Rational(22, 7), 3.14.rationalize(0.01)
    assert_equal Rational(197531, 16), 12345.6789.rationalize(Rational(1, 100))
  end

  def test_compare_with_infinite_object
    big = Object.new
    def big.infinite? = 1
    finite = Object.new
    def finite.infinite? = nil
    assert_equal 0, Float::INFINITY <=> big
    assert_equal(-1, -Float::INFINITY <=> finite)
    assert_nil 1.0 <=> finite
  end

  def test_arg_of_negative_zero_is_pi
    assert_equal Math::PI, -0.0.arg
    assert_equal 0, 0.0.arg
    assert_predicate Float::NAN.phase, :nan?
  end
end
