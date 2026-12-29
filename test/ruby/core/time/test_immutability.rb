require_relative "../../helper"

# Time objects in ZRuby are frozen (and Ractor-shareable by default), and zone
# conversion methods return new instances rather than mutating the receiver.
class TestTimeImmutability < ZRuby::TestCase
  def test_constructors_return_frozen_shareable_times
    times = [
      Time.now,
      Time.new,
      Time.new(2020, 1, 2, 3, 4, 5),
      Time.new(2020, 1, 2, 3, 4, 5, "+05:00"),
      Time.new("2020-01-02T03:04:05Z"),
      Time.at(1_700_000_000),
      Time.at(1_700_000_000, 123_456),
      Time.utc(2020, 1, 2),
      Time.gm(2020, 1, 2),
      Time.local(2020, 1, 2),
      Time.mktime(2020, 1, 2),
      Time.at(0) + 1,
      Time.at(1) - 1,
      Time.at(1.25).round,
      Time.at(1.25).floor,
      Time.at(1.25).ceil,
      Time.at(0).dup,
      Marshal.load(Marshal.dump(Time.utc(2020, 1, 2))),
      File.mtime(__FILE__),
    ]

    times.each do |t|
      assert_predicate t, :frozen?
      assert Ractor.shareable?(t), "expected #{t.inspect} to be Ractor-shareable"
    end
  end

  def test_cannot_mutate_with_ivars_or_singleton_methods
    t = Time.utc(2020, 1, 2)
    assert_raise(FrozenError) { t.instance_variable_set(:@foo, 1) }
    assert_raise(FrozenError) { def t.foo; 1; end }
  end

  def test_utc_and_gmtime_do_not_mutate_receiver
    t = Time.new(2020, 1, 2, 12, 0, 0, "+05:00")
    u = t.utc
    g = t.gmtime

    refute_same t, u
    refute_same t, g
    refute_predicate t, :utc?
    assert_equal 18_000, t.utc_offset
    assert_predicate u, :utc?
    assert_predicate g, :utc?
    assert_predicate u, :frozen?
    assert_same u, u.utc
    assert_same u, u.gmtime
  end

  def test_localtime_does_not_mutate_receiver
    u = Time.utc(2020, 1, 2, 12, 0, 0)
    l = u.localtime
    off = u.localtime("+09:00")

    refute_same u, l
    refute_same u, off
    assert_predicate u, :utc?
    refute_predicate l, :utc?
    assert_equal 32_400, off.utc_offset
    assert_predicate l, :frozen?
    assert_predicate off, :frozen?
    assert_same l, l.localtime
    refute_same off, off.localtime("+09:00")
  end

  def test_a_frozen_subclass_instance_is_converted_into_a_new_one
    t = Class.new(Time).at(0, in: "+01:00").freeze
    local = t.localtime(7200)
    refute_same t, local
    assert_equal [3600, 7200, t.class], [t.utc_offset, local.utc_offset, local.class]
    assert_predicate t.utc, :utc?
    refute_predicate t, :utc?
  end

  def test_shareable_across_ractors
    t = Time.utc(2024, 2, 29, 12, 34, 56)
    res = Ractor.new(t) { |x| [x.frozen?, x.strftime("%Y-%m-%d %A %B"), Time.local(3000, 1, 1).year] }.value
    assert_equal [true, "2024-02-29 Thursday February", 3000], res
  end

  def test_precision_keyword_ignored_outside_string_parsing
    assert_instance_of Time, Time.new(precision: 3)
    assert_equal 2000, Time.new(2000, precision: 3).year
    assert_raise(ArgumentError) { Time.now(precision: 3) }
  end
end
