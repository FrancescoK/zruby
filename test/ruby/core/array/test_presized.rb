require_relative "../../helper"

class TestArrayPresized < ZRuby::TestCase
  def test_map_returns_mapped_elements_and_handles_mutation
    a = (0...200).to_a
    assert_equal (1..200).to_a, a.map { |x| x + 1 }
    assert_equal [], [].map { |x| x }

    growing = [1, 2, 3]
    out = growing.map do |x|
      growing << 4 if x == 2
      x * 10
    end
    assert_equal [10, 20, 30, 40], out

    shrinking = [1, 2, 3, 4]
    out2 = shrinking.map do |x|
      shrinking.pop if x == 1
      x * 10
    end
    assert_equal [10, 20, 30], out2
  end

  def test_multiply_returns_repeated_elements_and_checks_overflow
    assert_equal [], [] * 0
    assert_equal [], [] * (1 << 60)
    assert_equal [], [1, 2] * 0
    assert_equal [1, 2, 1, 2, 1, 2], [1, 2] * 3
    err = assert_raise(ArgumentError) { [1, 2] * (1 << 60) }
    assert_equal "argument too big", err.message
  end

  def test_zip_and_transpose_return_expected_rows
    assert_equal [[1, 4, 7], [2, 5, 8], [3, 6, 9]], [1, 2, 3].zip([4, 5, 6], [7, 8, 9])
    assert_equal [[1, 10], [2, 20]], [1, 2].zip((10..30).step(10))
    assert_equal [], [].zip([1, 2])
    assert_equal [[1, 4], [2, 5], [3, 6]], [[1, 2, 3], [4, 5, 6]].transpose
    assert_equal [], [].transpose
    assert_equal [], [[], []].transpose
  end

  def test_reverse_rotate_plus_first_last_fetch_values_product_sample_and_aseq
    a = (0...50).to_a
    assert_equal a.reverse_each.to_a, a.reverse
    assert_equal [], [].reverse
    assert_equal [3, 4, 0, 1, 2], [0, 1, 2, 3, 4].rotate(3)
    assert_equal [], [].rotate(3)
    assert_equal (0...100).to_a, (0...50).to_a + (50...100).to_a
    assert_equal [0, 1, 2], a.first(3)
    assert_equal [], a.first(0)
    assert_equal [47, 48, 49], a.last(3)
    assert_equal [], a.last(0)
    assert_equal [10, 20, 30], a.fetch_values(10, 20, 30)
    assert_equal [[1, 3], [1, 4], [2, 3], [2, 4]], [1, 2].product([3, 4])
    assert_equal [], [1, 2].product([])
    assert_equal [0, 3, 6, 9], (0...10).to_a[(0..9).step(3)]
    assert_equal [9, 6, 3, 0], (0...10).to_a[(9..0).step(-3)]

    rng1 = Random.new(42)
    rng2 = Random.new(42)
    sampled = a.sample(8, random: rng1)
    assert_equal 8, sampled.length
    assert_equal sampled, a.sample(8, random: rng2)
  end

  def test_hash_range_struct_and_data_presized_arrays
    h = { a: 1, b: 2, c: 3 }
    assert_equal [1, 2, 3], h.values
    assert_equal [3, 1, nil], h.values_at(:c, :a, :missing)
    assert_equal [2, 3], h.fetch_values(:b, :c)

    assert_equal [1, 2, 3, 4, 5], (1..5).to_a
    assert_equal [1, 2, 3, 4], (1...5).to_a
    assert_equal [], (5..1).to_a
    assert_equal [4, 5], (1..5).last(2)
    assert_equal [1, 2], (1..5).min(2)
    assert_equal [5, 4], (1..5).max(2)

    s = Struct.new(:x, :y, :z).new(10, 20, 30)
    assert_equal [10, 20, 30], s.to_a

    d = Data.define(:x, :y, :z).new(10, 20, 30)
    assert_equal [10, 20, 30], d.deconstruct
  end
end
