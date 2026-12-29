require_relative "../helper"

class TestUnlockedBuiltins < ZRuby::TestCase
  # The compiler knows the receiver is a Range, and compiles this before the patch.
  def range_sum = (1..5).sum

  def test_range_sum
    assert_equal [15, 10, 17, 0, 2], [range_sum, (1...5).sum, (1..5).sum(2), (5..1).sum, (5..1).sum(2)]
    assert_equal [15.5, 30, 6, 3r / 2], [(1..5).sum(0.5), (1..5).sum { |x| x * 2 }, (1..3.5).sum, (1..1).sum(1r / 2)]
    assert_equal 2**69 * (2**70 + 1), (1..2**70).sum
    assert_equal "abc", ("a".."c").sum("")

    Range.class_eval { def sum(initial = 0) = block_given? ? super : [:patched, initial] }
    assert_equal [:patched, 0], range_sum
    assert_equal 30, (1..5).sum { |x| x * 2 }
  end

  def test_builtins_stay_locked
    { Array => %i[+ - & | * min max sum values_at], String => %i[* []= < <= > >= append_as_bytes bytesplice], Comparable => %i[< <= > >=], NilClass => %i[^] }.each do |klass, names|
      names.each do |name|
        assert_raise(RuntimeError) { klass.define_method(name) { |o| :patched } }
      end
    end
    klass = Class.new { include Comparable; def <(o) = :mine }
    assert_equal :mine, klass.new < 1
  end

  def test_subclasses
    base = Class.new
    sub = Class.new(base)
    Class.prepend(Module.new { def subclasses = super.map { |k| [k] } })
    assert_equal [[sub]], base.subclasses
  end
end
