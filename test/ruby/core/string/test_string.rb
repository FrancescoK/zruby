# frozen_string_literal: false
require_relative "../../helper"

class TestStringCore < ZRuby::TestCase
  def test_each_line_and_lines_ignore_mutations_during_iteration
    str = +"hello\nworld."
    out = []
    res = str.each_line do |line|
      out << line
      str[-1] = "!"
    end
    assert_same str, res
    assert_equal "hello\nworld!", str
    assert_equal ["hello\n", "world."], out

    str2 = +"hello\nworld."
    out2 = []
    res2 = str2.lines do |line|
      out2 << line
      str2[-1] = "!"
    end
    assert_same str2, res2
    assert_equal "hello\nworld!", str2
    assert_equal ["hello\n", "world."], out2
  end

  def test_index_with_regexp_clears_backref_when_offset_out_of_range
    "a".index(/a/)
    refute_nil $~
    assert_nil "blablabla".index(/bla/, 100)
    assert_nil $~

    "a".index(/a/)
    refute_nil $~
    assert_nil "blablabla".index(/bla/, -100)
    assert_nil $~

    assert_equal 5, "helloYOU.".index(/\GYOU/, 5)
    assert_equal "hello", $~.pre_match
    assert_equal 5, $~.begin(0)
  end

  def test_scan_sets_backref_to_last_match_or_nil
    "hello.".scan(/.(.)/)
    assert_equal "o.", $~[0]
    assert_equal ".", $~[1]

    "hello.".scan(/not/)
    assert_nil $~

    "hello.".scan("l")
    assert_equal 3, $~.begin(0)
    assert_equal "l", $~[0]

    "hello.".scan("not")
    assert_nil $~

    assert_equal ["b"], "ab".scan(/a\Kb/)
    assert_equal "b", $~[0]
    assert_equal 1, $~.begin(0)
    assert_equal "a", $~.pre_match

    assert_equal "aX", "ab".gsub(/a\Kb/, "X")
    assert_equal "b", $~[0]
    assert_equal 1, $~.begin(0)
  end

  def test_lstrip_and_rstrip_raise_on_invalid_utf8_bytes
    assert_raise(ArgumentError) { "\xDFabc".force_encoding(Encoding::UTF_8).lstrip! }
    assert_raise(ArgumentError) { "   \xDFabc".force_encoding(Encoding::UTF_8).lstrip! }
    assert_raise(ArgumentError) { "   \xDFabc".force_encoding(Encoding::UTF_8).lstrip }
    assert_equal "abc\xDF".force_encoding(Encoding::UTF_8), "  abc\xDF".force_encoding(Encoding::UTF_8).lstrip

    assert_raise(Encoding::CompatibilityError) { "abc\xDF".force_encoding(Encoding::UTF_8).rstrip! }
    assert_raise(Encoding::CompatibilityError) { "abc\xDF   ".force_encoding(Encoding::UTF_8).rstrip! }
    assert_raise(Encoding::CompatibilityError) { "abc\xDF   ".force_encoding(Encoding::UTF_8).rstrip }
    assert_raise(Encoding::CompatibilityError) { "  abc\xDF  ".force_encoding(Encoding::UTF_8).strip! }
    assert_raise(ArgumentError) { "  \xDFabc  ".force_encoding(Encoding::UTF_8).strip! }
  end

  def test_to_sym_raises_encoding_error_for_invalid_utf8
    bad = "\xC3".force_encoding(Encoding::UTF_8)
    err = assert_raise(EncodingError) { bad.to_sym }
    assert_equal 'invalid symbol in encoding UTF-8 :"\xC3"', err.message
  end
end
