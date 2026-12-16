# frozen_string_literal: true

require_relative "../../helper"
require "prime"

class TestPrime < ZRuby::TestCase
  def test_version_and_singleton
    assert_equal "0.1.4", Prime::VERSION
    assert_kind_of Prime, Prime.instance
    assert_same Prime.instance, Prime.instance
    assert_raise(NoMethodError) { Prime.new }
    assert_raise(ArgumentError) { Prime.instance 1 }
  end

  def test_integer_prime_small_medium_and_large
    refute(-7.prime?)
    refute(-2.prime?)
    refute(-1.prime?)
    refute 0.prime?
    refute 1.prime?
    assert 2.prime?
    assert 3.prime?
    refute 4.prime?
    assert 5.prime?
    refute 6.prime?
    assert 7.prime?
    refute 9.prime?
    refute 25.prime?
    refute 49.prime?
    assert 97.prime?
    assert 65521.prime? # largest prime < 0xffff (trial division path)
    refute 65535.prime?
    assert 65537.prime? # Miller-Rabin path
    # Known strong pseudoprimes / Carmichael numbers across Miller-Rabin ranges
    refute 561.prime?
    refute 1105.prime?
    refute 1729.prime?
    refute 2047.prime?
    refute 1_373_653.prime?
    refute 25_326_001.prime?
    refute 3_215_031_751.prime?
    assert((2**31 - 1).prime?)
    refute((2**32 - 1).prime?)
    refute(((2**17 - 1) * (2**19 - 1)).prime?)
    assert((2**61 - 1).prime?)
    assert((2**80 - 65).prime?) # > 64-bit, exercises 13-base Bignum Miller-Rabin
    refute(((2**31 - 1) * (2**50 - 27)).prime?)
  end

  def test_prime_prime_predicate_and_errors
    assert Prime.prime?(2)
    assert Prime.prime?(3)
    assert Prime.prime?(104_729)
    refute Prime.prime?(-5)
    refute Prime.prime?(0)
    refute Prime.prime?(1)
    refute Prime.prime?(4)
    refute Prime.prime?(91)

    assert Prime.prime?(97, Prime::EratosthenesGenerator.new)
    assert Prime.prime?(97, Prime::TrialDivisionGenerator.new)
    refute Prime.prime?(91, Prime::TrialDivisionGenerator.new)

    assert_raise(ArgumentError) { Prime.prime? 3.5 }
    assert_raise(ArgumentError) { Prime.prime? "7" }
    assert_raise(ArgumentError) { Prime.prime? Rational(3, 1) }
    assert_raise(ArgumentError) { Prime.prime? Complex(3, 0) }
    assert_raise(ArgumentError) { Prime.prime? 7, Object.new }

    # Duck-typed value implementing #integer?
    duck_prime = Object.new
    def duck_prime.integer?
      true
    end

    def duck_prime.< other
      7 < other
    end

    def duck_prime.divmod other
      7.divmod other
    end
    assert Prime.prime?(duck_prime)

    duck_non_integer = Object.new
    def duck_non_integer.integer?
      false
    end
    assert_raise(ArgumentError) { Prime.prime? duck_non_integer }

    # Exhausted custom generator returns whatever generator#each returns
    assert_equal [], Prime.prime?(7, [])
  end

  def test_include
    assert Prime.include?(2)
    assert Prime.include?(97)
    refute Prime.include?(4)
    refute Prime.include?(-2)
    assert Prime.include?(Enumerable)
    assert Prime.include?(Singleton)
    refute Prime.include?(Comparable)
    refute Prime.include?("2")
    assert_raise(TypeError) { Prime.include? Prime }
    assert Prime.instance.include?(2)
    assert Prime.instance.include?(Enumerable)
  end

  def test_prime_division_and_int_from_prime_division
    assert_equal [], Prime.prime_division(1)
    assert_equal [[-1, 1]], Prime.prime_division(-1)
    assert_equal [[2, 1]], Prime.prime_division(2)
    assert_equal [[-1, 1], [2, 1], [5, 1]], Prime.prime_division(-10)
    assert_equal [[2, 3], [3, 2], [5, 1]], Prime.prime_division(360)
    assert_equal [[2, 1], [3, 1], [5, 1], [7, 1], [11, 1], [13, 1], [17, 1]], (2 * 3 * 5 * 7 * 11 * 13 * 17).prime_division
    assert_equal [[2, 3], [3, 2], [5, 1]], 360.prime_division(Prime::EratosthenesGenerator.new)
    assert_equal [[2, 3], [3, 2], [5, 1]], 360.prime_division(Prime::TrialDivisionGenerator.new)

    assert_raise(ZeroDivisionError) { Prime.prime_division 0 }
    assert_raise(ZeroDivisionError) { 0.prime_division }
    assert_raise(ZeroDivisionError) { Prime.prime_division 0.0 }
    assert_raise(ZeroDivisionError) { Prime.prime_division Rational(0, 1) }
    assert_raise(ZeroDivisionError) { Prime.prime_division Complex(0, 0) }

    # Short and empty custom generators leave unfactored remainder > 1
    assert_equal [[2, 1], [15, 1]], Prime.prime_division(30, [2])
    assert_equal [[15, 1]], Prime.prime_division(15, [2])
    assert_equal [[15, 1]], Prime.prime_division(15, [])
    assert_equal [], Prime.prime_division(1, [])

    assert_equal 1, Prime.int_from_prime_division([])
    assert_equal 1, Integer.from_prime_division([])
    assert_equal 360, Prime.int_from_prime_division([[2, 3], [3, 2], [5, 1]])
    assert_equal(-360, Integer.from_prime_division([[-1, 1], [2, 3], [3, 2], [5, 1]]))
    assert_equal Rational(9, 2), Prime.int_from_prime_division([[2, -1], [3, 2]])
  end

  def test_each_and_enumerable_methods
    assert_equal [2, 3, 5, 7, 11], Prime.first(5)
    assert_equal [2, 3, 5, 7, 11], Prime.instance.first(5)
    assert_equal [2, 3, 5, 7, 11, 13, 17, 19, 23, 29], Prime.each(30).to_a

    # Exceeds initial cached primes (> 101) to exercise EratosthenesSieve#compute_primes
    primes_to_500 = Prime.each(500).to_a
    assert_equal 95, primes_to_500.length
    assert_equal 499, primes_to_500.last
    assert primes_to_500.all?(&:prime?)

    # Integer.each_prime
    list = []
    Integer.each_prime(20) { |p| list << p }
    assert_equal [2, 3, 5, 7, 11, 13, 17, 19], list
    assert_equal [2, 3, 5, 7], Integer.each_prime(10).to_a

    # Empty upper bound and return values (normal + break)
    assert_nil Prime.each(1) { :never }
    assert_equal [], Prime.each(1).to_a
    assert_equal 70, Prime.each(10) { |p| p * 10 }
    assert_equal :early, Prime.each(10) { |p|
      break :early if p == 5
      p * 10
    }
  end

  def test_generators
    # EratosthenesGenerator
    eg = Prime::EratosthenesGenerator.new
    assert_equal [2, 3, 5, 7], [eg.next, eg.succ, eg.next, eg.succ]
    eg.upper_bound = 10
    assert_equal 10, eg.upper_bound
    eg.rewind
    assert_nil eg.upper_bound
    assert_equal 2, eg.next
    assert_equal Float::INFINITY, eg.size

    # TrialDivisionGenerator (also exceeds initial cached 101 to exercise TrialDivision#[])
    td = Prime::TrialDivisionGenerator.new
    td_primes = Prime.each(500, td).to_a
    assert_equal Prime.each(500).to_a, td_primes
    td.rewind
    assert_equal 2, td.next

    # Generator23
    g23 = Prime::Generator23.new
    seq = 10.times.map { g23.succ }
    assert_equal [2, 3, 5, 7, 11, 13, 17, 19, 23, 25], seq
    g23.rewind
    assert_equal 2, g23.next
    assert_nil Prime::Generator23.allocate.succ

    # Abstract PseudoPrimeGenerator raises NotImplementedError and honors ubound arg
    base = Prime::PseudoPrimeGenerator.new
    assert_nil base.upper_bound
    assert_equal 10, Prime::PseudoPrimeGenerator.new(10).upper_bound
    assert_raise(NotImplementedError) { base.succ }
    assert_raise(NotImplementedError) { base.next }
    assert_raise(NotImplementedError) { base.rewind }

    # Custom PseudoPrimeGenerator terminating via StopIteration (unbounded and bounded)
    finite_gen_class = Class.new(Prime::PseudoPrimeGenerator) do
      def initialize ubound = nil
        @values = [2, 3, 5]
        super
      end

      def succ
        @values.shift or raise StopIteration
      end
    end

    seen = []
    assert_nil finite_gen_class.new.each { |p|
      seen << p
      p * 10
    }
    assert_equal [2, 3, 5], seen

    seen_bounded = []
    assert_nil finite_gen_class.new(100).each { |p|
      seen_bounded << p
      p * 10
    }
    assert_equal [2, 3, 5], seen_bounded

    # Blockless PseudoPrimeGenerator#each returns an independent dup at current position
    g = Prime::EratosthenesGenerator.new
    assert_equal 2, g.next
    dup_g = g.each
    assert_equal 3, dup_g.next
    assert_equal 5, dup_g.next
    assert_equal 3, g.next

    # Out-of-bounds negative and Float indices on internal tables match CRuby
    assert_nil Prime::TrialDivision.instance[-999]
    assert_equal 3, Prime::TrialDivision.instance[1.5]
    assert_nil Prime::EratosthenesSieve.instance.get_nth_prime(-999)
    assert_equal 3, Prime::EratosthenesSieve.instance.get_nth_prime(1.5)
  end

  def test_with_index_and_with_object
    assert_equal [[2, 0], [3, 1], [5, 2], [7, 3]], Prime.each(7).with_index.to_a
    assert_equal [[2, 1], [3, 2], [5, 3], [7, 4]], Prime.each(7).with_index(1).to_a
    assert_equal [[2, 1.5], [3, 2.5], [5, 3.5]], Prime.each(5).with_index(1.5).to_a
    assert_kind_of Enumerator, Prime.each(10).with_index(nil)
    assert_equal Float::INFINITY, Prime.each(7).with_index.size

    collected = []
    Prime.each(7).with_index(10) { |p, i| collected << [p, i] }
    assert_equal [[2, 10], [3, 11], [5, 12], [7, 13]], collected

    assert_equal [2, 3, 5, 7], Prime.each(7).with_object([]) { |p, a| a << p }
    assert_equal Float::INFINITY, Prime.each(7).with_object([]).size
    assert_equal [[2, :tag], [3, :tag]], Prime.each(3).with_object(:tag).to_a
  end
end
