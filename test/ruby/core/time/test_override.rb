require_relative "../../helper"

class TestTimeOverride < ZRuby::TestCase
  def test_at
    Time.singleton_class.class_eval do
      def at_with_epoch(t, *args, **opts)
        t == :epoch ? at_without_epoch(0) : at_without_epoch(t, *args, **opts)
      end
      alias_method :at_without_epoch, :at
      alias_method :at, :at_with_epoch
    end
    assert_equal 0, Time.at(:epoch).to_i
    assert_equal [5, 7000, 3600], Time.at(5, 7, :millisecond, in: "+01:00").then { |t| [t.to_i, t.usec, t.utc_offset] }
  end

  def test_eql
    Time.class_eval do
      def eql_with_integer(other) = eql_without_integer(other.is_a?(::Integer) ? Time.at(other) : other)
      alias_method :eql_without_integer, :eql?
      alias_method :eql?, :eql_with_integer
    end
    assert_equal [true, false], [Time.at(3).eql?(3), Time.at(3).eql?(4)]
  end
end
