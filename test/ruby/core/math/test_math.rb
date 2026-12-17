require_relative "../../helper"

class TestMath < ZRuby::TestCase
  class Includer
    include Math

    def root(x) = sqrt(x)
  end

  def test_functions_are_private_when_included
    assert_equal 2.0, Includer.new.root(4)
    assert_raise(NoMethodError) { Includer.new.sqrt(4) }
    refute Math.constants.include?(:Arg)
  end

  def test_arguments_convert_like_rb_num_to_dbl
    assert_equal 1.5, Math.sqrt(Rational(9, 4))
    e = assert_raise(TypeError) { Math.sin(nil) }
    assert_equal "can't convert nil into Float", e.message
    e = assert_raise(TypeError) { Math.sin("1") }
    assert_equal "can't convert String into Float", e.message
  end

  def test_domain_error_messages
    e = assert_raise(Math::DomainError) { Math.acos(2) }
    assert_equal "Numerical argument is out of domain - acos", e.message
    e = assert_raise(Math::DomainError) { Math.log(-1) }
    assert_equal "Numerical argument is out of domain - log", e.message
  end

  def test_sqrt_of_complex
    assert_equal Complex(2.0, 0.0), Math.sqrt(Complex(4, 0))
    assert_equal Complex(0.0, -2.0), Math.sqrt(Complex(-4, -0.0))
  end

  def test_logs_of_big_integers
    assert_equal 400.0, Math.log10(10**400)
    assert_equal 2000.0, Math.log2(2**2000)
    assert_equal Math.log(2**2000), Math.log1p(2**2000)
  end

  def test_gamma_and_lgamma
    assert_equal 1_124_000_727_777_607_680_000.0, Math.gamma(23)
    assert_equal [Float::INFINITY, -1], Math.lgamma(-0.0)
    assert_equal(-1, Math.lgamma(-0.5)[1])
    assert_equal 1, Math.lgamma(-1.5)[1]
  end

  def test_ldexp_exponent_must_fit_an_int
    assert_equal 4.0, Math.ldexp(1.0, 2.9)
    assert_raise(RangeError) { Math.ldexp(1.0, 2**40) }
  end
end
