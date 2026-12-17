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

  def test_duplicate_names_take_the_last_group_that_matched
    m = /\A(?<a>.)(?<b>.)(?<b>.)(?<a>.)?\z/.match("012")
    assert_equal({ "a" => "0", "b" => "2" }, m.named_captures)
    assert_equal({ a: "0", b: "2" }, m.named_captures(symbolize_names: true))
  end
end
