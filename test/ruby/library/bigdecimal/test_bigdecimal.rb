# frozen_string_literal: true

require_relative "../../helper"
require "bigdecimal"

class TestBigDecimal < ZRuby::TestCase
  def test_rational_precision_arithmetic
    one = BigDecimal("1")
    r3 = Rational(1, 3)
    r7 = Rational(1, 7)

    assert_equal "0.1#{'3' * 49}e1", one.add(r3, 50).to_s
    assert_equal "0.#{'6' * 49}7e0", one.sub(r3, 50).to_s
    assert_equal "0.#{'3' * 50}e0", one.mult(r3, 50).to_s
    assert_equal "0.3e1", one.quo(r3, 50).to_s
    assert_equal "0.3e1", one.div(r3, 50).to_s
    assert_equal "0.7#{'0' * 48}1e1", one.quo(r7, 50).to_s
    assert_equal "0.7#{'0' * 48}1e1", one.div(r7, 50).to_s

    near_one = Rational(300_000_000_000_000_000_001, 300_000_000_000_000_000_000)
    assert_equal "-0.#{'3' * 50}e-20", one.sub(near_one, 50).to_s
    assert_equal "-0.#{'3' * 50}e-20", one.add(-near_one, 50).to_s

    assert_raise(TypeError) { one.quo(Complex(1, 2), 10) }
  end

  def test_signed_zero_hash
    pos = BigDecimal("0")
    neg = BigDecimal("-0")

    assert pos.eql?(neg)
    assert_equal pos.hash, neg.hash
    h = { pos => :ok }
    assert_equal :ok, h[neg]
  end
end
