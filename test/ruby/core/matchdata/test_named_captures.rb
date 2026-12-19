require_relative "../../helper"

class TestMatchDataNamedCaptures < ZRuby::TestCase
  # The specs compare Hashes, so they don't check that names keep their source order.
  def test_names_in_source_order
    re = /this (?<is>is) [aA] (?<pat>pate?rn)/
    assert_equal ["is", "pat"], re.names
    m = re.match("this is a patern")
    assert_equal ["is", "pat"], m.names
    assert_equal [["is", "is"], ["pat", "patern"]], m.named_captures.to_a
  end

end
