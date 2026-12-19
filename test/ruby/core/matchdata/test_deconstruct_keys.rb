require_relative "../../helper"

class TestMatchDataDeconstructKeys < ZRuby::TestCase
  def test_hash_pattern
    case /(?<year>\d+)-(?<month>\d+)/.match("2024-02")
    in {year:, month:} then assert_equal ["2024", "02"], [year, month]
    end
  end

  def test_unknown_key_does_not_match
    # Two keys for two groups, so it gets past the key count to the unknown name.
    matched = case /(?<year>\d+)-(?<month>\d+)/.match("2024-02")
              in {year:, day:} then true
              else false
              end
    refute matched
  end
end
