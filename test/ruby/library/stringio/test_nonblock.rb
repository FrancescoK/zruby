# frozen_string_literal: true

require_relative "../../helper"
require "stringio"

class TestStringIONonblock < ZRuby::TestCase
  def test_read_nonblock_returns_bytes
    io = StringIO.new("hello world")
    assert_equal "hello", io.read_nonblock(5)
    assert_equal " world", io.read_nonblock(10)
  end

  def test_read_nonblock_populates_outbuf
    io = StringIO.new("example")
    buf = +""
    ret = io.read_nonblock(3, buf)
    assert_same buf, ret
    assert_equal "exa", buf
  end

  def test_read_nonblock_raises_eof_at_end_by_default
    io = StringIO.new("hi")
    assert_equal "hi", io.read_nonblock(2)
    assert_raise(EOFError) { io.read_nonblock(2) }
    assert_raise(EOFError) { io.read_nonblock(2, exception: true) }
    assert_raise(EOFError) { io.read_nonblock(2, exception: nil) }
  end

  def test_read_nonblock_returns_nil_at_end_when_exception_false
    io = StringIO.new("hi")
    buf = +"old"
    assert_equal "hi", io.read_nonblock(2, buf, exception: false)
    assert_nil io.read_nonblock(2, buf, exception: false)
    assert_equal "", buf
  end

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

  def test_write_nonblock_writes_and_returns_byte_count
    io = StringIO.new(+"")
    assert_equal 5, io.write_nonblock("hello")
    assert_equal 6, io.write_nonblock(" world", exception: false)
    assert_equal "hello world", io.string
    assert_equal 11, io.pos
  end

  def test_write_nonblock_converts_argument_with_to_s
    io = StringIO.new(+"")
    assert_equal 3, io.write_nonblock(123, exception: true)
    assert_equal "123", io.string
  end

  def test_write_nonblock_raises_io_error_when_not_writable
    io = StringIO.new("abc", "r")
    assert_raise(IOError) { io.write_nonblock("x") }
    assert_raise(IOError) { io.write_nonblock("x", exception: false) }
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
