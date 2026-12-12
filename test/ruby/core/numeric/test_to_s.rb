require_relative "../../helper"

class TestNumericToS < ZRuby::TestCase
  def test_fixnum_to_s_is_frozen
    assert_predicate 1.to_s, :frozen?
    assert_predicate(-42.to_s, :frozen?)
    assert_predicate 255.to_s(16), :frozen?
    assert_equal "ff", 255.to_s(16)
  end

  # 0 through 19 come from a table built at boot, so each is one shared string.
  def test_small_fixnum_to_s_is_shared
    20.times { |i| assert_same i.to_s, i.to_s }
    assert_equal "19", 19.to_s
    assert_same(-"7", 7.to_s)
    assert_raise(TypeError) { 7.to_s.singleton_class }
    refute_same 20.to_s, 20.to_s
    refute_same(-1.to_s, -1.to_s)
    assert_equal "f", 15.to_s(16)
    assert_equal "11", 3.to_s(2)
  end

  def test_bignum_to_s_is_frozen
    assert_predicate (2**70).to_s, :frozen?
    assert_predicate (-(2**70)).to_s(36), :frozen?
    assert_equal "1180591620717411303424", (2**70).to_s
  end

  def test_float_to_s_is_frozen
    assert_predicate 1.5.to_s, :frozen?
    assert_predicate Float::INFINITY.to_s, :frozen?
    assert_predicate Float::NAN.to_s, :frozen?
    assert_equal "1.5", 1.5.to_s
  end

  def test_rational_to_s_is_frozen
    assert_predicate 1r.to_s, :frozen?
    assert_predicate Rational(-3, 4).to_s, :frozen?
    assert_equal "-3/4", Rational(-3, 4).to_s
  end

  def test_complex_to_s_is_frozen
    assert_predicate Complex(1, 2).to_s, :frozen?
    assert_predicate Complex(1.5, -0.0).to_s, :frozen?
    assert_equal "1+2i", Complex(1, 2).to_s
  end

  def test_to_s_result_can_be_dup_ed_to_mutate
    s = 12.to_s.dup
    s << "3"
    assert_equal "123", s
  end

  def test_mutating_raises
    assert_raise(FrozenError) { 1.to_s << "x" }
  end
end
