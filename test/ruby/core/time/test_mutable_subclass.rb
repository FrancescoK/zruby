require_relative "../../helper"

# A Time is always frozen, but a subclass can have state of its own.
class TestTimeMutableSubclass < ZRuby::TestCase
  class Stamp < Time
    attr_accessor :note

    def initialize(*)
      super
      @note = "new"
    end
  end

  # What tzinfo's TimeWithOffset does.
  class Zoned < Time
    attr_reader :cleared

    def localtime(*)
      super
      @cleared = :localtime
      self
    end

    def utc
      super
      @cleared = :utc
      self
    end

    def getlocal(*) = raise("localtime called getlocal")
    def getutc = raise("utc called getutc")
  end

  def test_every_constructor_leaves_a_subclass_unfrozen
    assert_equal "new", Stamp.new(2020, 1, 2).note
    assert_equal "new", Stamp.new("2020-01-02 03:04:05Z").note

    [Stamp.now, Stamp.at(0), Stamp.at(Time.at(0)), Stamp.at(0, in: "+01:00"), Stamp.utc(2020), Stamp.local(2020),
     Stamp.at(0).getutc, Stamp.at(0).getlocal(3600), Stamp.at(0).dup, Marshal.load(Marshal.dump(Stamp.at(0)))].each do |t|
      assert_instance_of Stamp, t
      assert_equal false, t.frozen?
      t.note = "changed"
      assert_equal "changed", t.note
    end
  end

  def test_now_does_not_call_initialize
    klass = Class.new(Time) { def initialize(name) = raise("called") }
    assert_instance_of klass, klass.now
    assert_equal 3600, klass.now(in: "+01:00").utc_offset
  end

  def test_localtime_and_utc_change_the_receiver
    t = Zoned.at(0, 123_456_789, :nsec)
    assert_same t, t.localtime(3600)
    assert_equal [3600, 1, :localtime], [t.utc_offset, t.hour, t.cleared]
    assert_same t, t.utc
    assert_equal [0, 0, true, :utc], [t.utc_offset, t.hour, t.utc?, t.cleared]
    assert_same t, t.localtime("-02:00")
    assert_equal [-7200, 22, false], [t.utc_offset, t.hour, t.utc?]
    assert_equal [0, 123_456_789], [t.to_i, t.nsec]
  end

  def test_gmtime_and_localtime_without_an_offset
    t = Stamp.new(2020, 1, 2, 3, 4, 5, "+05:00")
    assert_same t, t.gmtime
    assert_equal [2020, 1, 1, 22, 4, 5], [t.year, t.month, t.day, t.hour, t.min, t.sec]
    assert_same t, t.localtime
    assert_equal Time.at(t.to_i).to_s, t.to_s
    assert_equal "new", t.note
  end

  def test_a_bad_offset_changes_nothing
    t = Stamp.at(0, in: "+01:00")
    assert_raise(ArgumentError) { t.localtime("nonsense") }
    assert_equal 3600, t.utc_offset
  end

  def test_copies
    t = Stamp.at(0, in: "+01:00")
    t.note = "mine"
    copy = t.dup
    copy.localtime(7200)
    assert_equal ["mine", 3600, 7200], [copy.note, t.utc_offset, copy.utc_offset]
    t.freeze
    assert_equal [false, true], [t.dup.frozen?, t.clone.frozen?]
    assert_raise(FrozenError) { t.note = "other" }
  end

  # Names that ZRuby's own `Time` uses for private methods.
  class Clash < Time
    %i[freeze_unless_subclass new_in_utc new_in_zone].each { |name| define_method(name) { |*| raise "called" } }
  end

  def test_a_subclass_can_have_methods_named_like_private_ones
    t = Clash.at(0)
    [Clash.new, Clash.now, t.dup, t.getutc, t.getlocal(3600)].each { |x| assert_instance_of Clash, x }
    assert_equal 3600, t.localtime(3600).utc_offset
    assert_equal 0, t.utc.utc_offset
  end

  def test_arithmetic_gives_a_plain_time
    [Stamp.at(0) + 1, Stamp.at(1) - 1, Stamp.at(1.5).round].each do |t|
      assert_instance_of Time, t
    end
  end
end
