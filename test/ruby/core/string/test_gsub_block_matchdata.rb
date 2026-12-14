require_relative "../../helper"

# With a block, gsub and scan match a long string against one frozen snapshot that
# every MatchData shares. Copying the string for each match made them quadratic.
class TestGsubBlockMatchData < ZRuby::TestCase
  def test_frozen_subject_is_not_copied
    s = "abcabc".freeze
    assert_same s, s.match(/c/).string
  end

  def test_unfrozen_subject_is_copied
    s = +"abc"
    m = s.match(/b/)
    s << "d"
    assert_equal "abc", m.string
  end

  def test_matches_share_one_subject
    s = "ab" * 1000
    subjects = []
    assert_equal "aB" * 1000, s.gsub(/b/) { subjects << $~.string; "B" }
    subjects.each { |x| assert_same subjects[0], x }
    subjects.clear
    s.scan(/b/) { subjects << $~.string }
    assert_equal 1000, subjects.size
    subjects.each { |x| assert_same subjects[0], x }
  end

  def test_short_string_changed_in_place
    s = +"abcabc"
    assert_equal "aBcazc", s.gsub(/b/) { s.setbyte(4, 122); "B" }
  end

  def test_long_string_changed_in_place
    s = "abc" * 1000
    e = assert_raise(RuntimeError) { s.gsub(/b/) { s.setbyte(0, 90); "B" } }
    assert_equal "string modified", e.message
    s = "abc" * 1000
    assert_raise(RuntimeError) { s.scan(/b/) { s.setbyte(0, 90) } }
  end
end
