# frozen_string_literal: true

require_relative "../../helper"
require "abbrev"

class TestAbbrev < ZRuby::TestCase
  def test_version
    assert_equal "0.1.2", Abbrev::VERSION
    assert_predicate Abbrev::VERSION, :frozen?
  end

  def test_single_word
    expected = {
      "ruby" => "ruby",
      "rub" => "ruby",
      "ru" => "ruby",
      "r" => "ruby"
    }
    assert_equal expected, Abbrev.abbrev(["ruby"])
    assert_equal expected, ["ruby"].abbrev
  end

  def test_shared_prefix_words
    expected = {
      "ruby" => "ruby",
      "rub" => "ruby",
      "rules" => "rules",
      "rule" => "rules",
      "rul" => "rules"
    }
    assert_equal expected, Abbrev.abbrev(%w[ruby rules])
    assert_equal expected, %w[ruby rules].abbrev
  end

  def test_word_that_is_prefix_of_another
    expected = {
      "a" => "a",
      "ab" => "ab",
      "abc" => "abc"
    }
    assert_equal expected, Abbrev.abbrev(%w[a ab abc])
  end

  def test_duplicate_words
    # Duplicate words make all proper prefixes ambiguous, keeping only full words
    assert_equal({"ruby" => "ruby"}, Abbrev.abbrev(%w[ruby ruby]))
    assert_equal({"ruby" => "ruby", "rules" => "rules", "rule" => "rules", "rul" => "rules"}, Abbrev.abbrev(%w[ruby ruby rules]))
  end

  def test_empty_input_and_empty_string
    assert_equal({}, Abbrev.abbrev([]))
    assert_equal({}, [].abbrev)
    assert_equal({"" => ""}, Abbrev.abbrev([""]))
    assert_equal({"" => "", "a" => "a"}, Abbrev.abbrev(["", "a"]))
  end

  def test_regexp_pattern
    assert_equal(
      {"box" => "box", "bo" => "box", "b" => "box", "crab" => "crab"},
      Abbrev.abbrev(%w[car box cone crab], /b/)
    )
    assert_equal(
      {"fast" => "fast", "fas" => "fast", "fa" => "fast", "day" => "day", "da" => "day"},
      %w[fast boat day].abbrev(/^.a/)
    )
  end

  def test_string_pattern_and_metacharacters
    assert_equal(
      {"car" => "car", "ca" => "car"},
      Abbrev.abbrev(%w[car box cone], "ca")
    )
    assert_equal(
      {"car" => "car", "ca" => "car"},
      %w[car box cone].abbrev("ca")
    )
    # Metacharacters in String pattern are escaped (literal prefix, not regex)
    assert_equal(
      {"a.b" => "a.b", "a." => "a.b"},
      Abbrev.abbrev(%w[a.b axb], "a.")
    )
    # Empty string pattern matches everything including ""
    assert_equal({"" => "", "a" => "a"}, Abbrev.abbrev(["", "a"], ""))
  end

  def test_utf8_multibyte_words
    expected = {
      "日本語" => "日本語",
      "日本" => "日本語",
      "日" => "日本語"
    }
    assert_equal expected, Abbrev.abbrev(["日本語"])
    assert_equal({"日本語" => "日本語", "日本橋" => "日本橋"}, Abbrev.abbrev(%w[日本語 日本橋]))
    assert_equal(
      {"\xFF\xFE".b => "\xFF\xFE".b, "\xFF\xFD".b => "\xFF\xFD".b},
      Abbrev.abbrev(["\xFF\xFE".b, "\xFF\xFD".b], "\xFF".b)
    )
  end

  def test_non_array_enumerable_and_module_function
    enum = Enumerator.new do |y|
      y << "cat"
      y << "car"
    end
    assert_equal({"cat" => "cat", "car" => "car"}, Abbrev.abbrev(enum))

    klass = Class.new do
      include Abbrev

      def run(list) = abbrev list
    end
    assert_equal({"x" => "x"}, klass.new.run(["x"]))
    refute klass.new.respond_to?(:abbrev)
    assert klass.new.respond_to?(:abbrev, true)
  end

  def test_pattern_edge_cases_and_three_way_collision
    # "abc", "abd", "abe" all share "ab" and "a" (seen reaches 3);
    # trailing "xyz" verifies `break` exits only the inner prefix loop
    assert_equal(
      {"abc" => "abc", "abd" => "abd", "abe" => "abe", "xyz" => "xyz", "xy" => "xyz", "x" => "xyz"},
      Abbrev.abbrev(%w[abc abd abe xyz])
    )
    assert_equal(
      {"abc" => "abc", "abd" => "abd", "abe" => "abe"},
      Abbrev.abbrev(%w[abc abd abe], /b/)
    )
    assert_equal({}, Abbrev.abbrev(%w[abc abd abe], /\Aa\z|\Aab\z/))
    assert_equal({}, Abbrev.abbrev([""], /a/))
    assert_equal({"a" => "a"}, Abbrev.abbrev(["a"], false))

    matcher = Object.new
    def matcher.!~(str) = !str.start_with?("b")
    assert_equal({"box" => "box", "bo" => "box", "b" => "box"}, Abbrev.abbrev(%w[car box cone], matcher))
  end
end
