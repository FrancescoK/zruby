require_relative "../../helper"

# nil, true and false each return one shared frozen string. true and false alias
# inspect to to_s; nil.inspect stays a fresh one.
class TestSpecialConstToS < ZRuby::TestCase
  def test_values
    assert_equal "", nil.to_s
    assert_equal "true", true.to_s
    assert_equal "false", false.to_s
  end

  def test_frozen_and_shared
    [nil, true, false].each do |v|
      assert_predicate v.to_s, :frozen?
      assert_same v.to_s, v.to_s
    end
  end

  def test_interned
    assert_same(-"true", true.to_s)
    assert_raise(TypeError) { nil.to_s.singleton_class }
  end

  def test_nil_inspect_is_fresh
    refute_predicate nil.inspect, :frozen?
    refute_same nil.inspect, nil.inspect
  end

  def test_true_and_false_inspect_is_to_s
    [true, false].each do |v|
      assert_same v.to_s, v.inspect
    end
  end

  def test_dup_is_mutable
    s = true.to_s.dup
    s << "!"
    assert_equal "true!", s
    assert_equal "true", true.to_s
  end
end
