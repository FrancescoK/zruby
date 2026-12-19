# frozen_string_literal: true

require_relative "../../helper"

# A match only records `$~` for a frame that can read it, so each of these
# reads has to keep it.
class TestBackrefReaders < ZRuby::TestCase
  def test_numbered_and_named_globals
    "abc" =~ /(b)/
    assert_equal "b", $1
    "abc" =~ /(c)/
    assert_equal "c", $~[0]
    assert_equal "ab", $`
  end

  def test_a_block_reads_its_methods_match
    [1].each { "xyz" =~ /(y)/ }
    assert_equal "y", $1
  end

  def test_a_proc_called_later_reads_the_match
    pr = proc { $1 }
    "k" =~ /(k)/
    assert_equal "k", pr.call
  end

  def test_regexp_last_match
    "abc" =~ /(c)/
    assert_equal "c", Regexp.last_match(1)
  end

  def test_eval_and_binding
    "abc" =~ /(a)/
    assert_equal "a", eval("$1")
    assert_equal "a", binding.eval("$~[1]")
  end

  def test_case_when_and_named_captures
    assert_equal "9", (case "q9" when /q(\d)/ then $1 end)
    if /(?<word>\w+)/ =~ "hi there"
      assert_equal "hi", word
    end
  end

  def test_matches_made_inside_builtins
    assert_equal "b", ("abc".start_with?(/a(b)/) ? $1 : nil)
    "abc".index(/c/)
    assert_equal "c", $~[0]
    "abc".rindex(/b/)
    assert_equal "b", $~[0]
    "foo bar".scan(/(\w)\w+/) { }
    assert_equal "b", $1
  end

  def test_builtins_that_read_the_match_themselves
    assert_equal "a<1>b<2>", "a1b2".gsub(/(\d)/) { "<#{$1}>" }
    s = +"abc"
    assert_equal "aBc", s.sub!(/b/, "B")
    assert_nil s.sub!(/z/, "Z")
    assert_equal "ax", (+"a1").gsub!(/\d/, "x")
    assert_equal ["a", "-", "b"], "a-b".partition(/-/)
    assert_equal ["a-b", "-", "c"], "a-b-c".rpartition(/-/)
  end

  def test_a_callee_match_leaves_the_callers_alone
    "zz" =~ /(z)/
    match_y
    assert_equal "z", $1
  end

  def test_match_results_do_not_depend_on_backref
    assert_equal 2, no_backref_index
    assert_equal [true, false, true], no_backref_bools
  end

  private

  def match_y
    "yy" =~ /(y)/
  end

  def no_backref_index
    "héllo" =~ /llo/
  end

  def no_backref_bools
    [/b/ === "abc", /z/ === "abc", "abc".start_with?(/a/)]
  end
end
