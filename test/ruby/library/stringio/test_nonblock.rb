# frozen_string_literal: true

require_relative "../../helper"
require "stringio"

class TestStringIONonblock < ZRuby::TestCase
  def test_read_nonblock_accepts_nil_and_zero_length
    io = StringIO.new("abc")
    assert_equal "", io.read_nonblock(0)
    assert_equal "abc", io.read_nonblock(nil)
    assert_equal "", io.read_nonblock(nil)
    assert_equal "", io.read_nonblock(0)
  end

  def test_read_nonblock_ignores_extra_keyword_options
    io = StringIO.new("abc")
    assert_equal "ab", io.read_nonblock(2, foo: 1)
  end

  def test_write_nonblock_appends_after_seek_in_append_mode
    io = StringIO.new(+"abc", "a+")
    io.seek(1)
    assert_equal 0, io.write_nonblock("")
    assert_equal 1, io.pos
    assert_equal 2, io.write_nonblock("xy")
    assert_equal "abcxy", io.string
    assert_equal 5, io.pos
  end
end
