require_relative "../../helper"

class TestRandomNumber < ZRuby::TestCase
  def test_random_number_belongs_to_formatter
    assert_equal Random::Formatter, Random.method(:random_number).owner
    assert_equal Random::Formatter, Random.instance_method(:random_number).owner
    assert_equal [:rand, :random_number], Random::Formatter.instance_methods(false).sort
  end

  def test_random_number_returns_float_for_nil_zero_negative_and_empty_range
    r = Random.new(1234)
    [nil, 0, -5, -1.5, 0.0, -0.0, 5..1, 1...1].each do |arg|
      v = r.random_number(arg)
      assert_instance_of Float, v
      assert v >= 0.0 && v < 1.0, "expected #{v.inspect} in 0.0...1.0 for #{arg.inspect}"
    end
  end

  def test_random_number_returns_same_sequence_as_rand_for_valid_args
    a = Random.new(42)
    b = Random.new(42)
    assert_equal a.rand, b.random_number
    assert_equal a.rand(100), b.random_number(100)
    assert_equal a.rand(1.5), b.random_number(1.5)
    assert_equal a.rand(10..20), b.random_number(10..20)
    assert_equal a.rand(10...20), b.random_number(10...20)
  end

  def test_random_number_raises_for_invalid_arguments
    assert_raise(ArgumentError) { Random.random_number(:foo) }
    assert_raise(ArgumentError) { Random.new.random_number("bar") }
    assert_raise(ArgumentError) { Random.random_number(1, 2) }
    assert_raise(Errno::EDOM) { Random.random_number(Float::NAN) }
    assert_raise(Errno::EDOM) { Random.random_number(Float::INFINITY) }
    assert_raise(Errno::EDOM) { Random.random_number(-Float::INFINITY) }
    assert_raise(Errno::EDOM) { Random.random_number(1..) }
    assert_raise(Errno::EDOM) { Random.random_number(..1) }

    assert_raise(TypeError) { Random.rand(:foo) }
    assert_raise(ArgumentError) { Random.rand(0) }
    assert_raise(ArgumentError) { Random.rand(-5) }
    assert_raise(ArgumentError) { Random.rand(-1.5) }
    assert_raise(ArgumentError) { Random.rand(nil) }
  end

  def test_formatter_works_with_custom_bytes_generator
    gen = Object.new
    gen.extend(Random::Formatter)
    gen.define_singleton_method(:bytes) do |n|
      (0...n).map { |i| ((i + 1) & 0xff).chr }.join.b
    end

    assert_equal 0.015670895810106167, gen.random_number
    assert_equal 0.015670895810106167, gen.rand
    assert_equal 0.01567089581660852, gen.random_number(0.0..1.0)
    assert_equal 1, gen.random_number(10)
    assert_equal 513, gen.random_number(1000)
    assert_equal 21542142465, gen.random_number(1 << 40)
    assert_equal 289077004534744581, gen.random_number(1 << 63)
    assert_equal 19025181769596602889, gen.random_number(1 << 70)
    assert_equal 81712533500872816521223540237, gen.random_number(1 << 100)
    assert_equal 0.015670895810106167, gen.rand(0)
    assert_equal 0.015670895810106167, gen.rand(-5)
    assert_raise(ArgumentError) { gen.rand(:foo) }
  end

  def test_formatter_validates_custom_bytes_return_value
    short = Object.new.extend(Random::Formatter)
    short.define_singleton_method(:bytes) { |_| "a" }
    assert_raise(RangeError) { short.random_number }

    long = Object.new.extend(Random::Formatter)
    long.define_singleton_method(:bytes) { |n| "a" * (n + 1) }
    assert_raise(RangeError) { long.random_number }

    wrong_type = Object.new.extend(Random::Formatter)
    wrong_type.define_singleton_method(:bytes) { |_| 123 }
    assert_raise(TypeError) { wrong_type.random_number }
  end

  def test_subclass_supports_random_number
    sub = Class.new(Random)
    v = sub.random_number
    assert_instance_of Float, v
    assert v >= 0.0 && v < 1.0

    inst = sub.new(42)
    assert_equal Random.new(42).random_number(100), inst.random_number(100)
  end
end
