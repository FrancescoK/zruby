require_relative "../../helper"
require "stringio"
require "zlib"

class TestIOCopyStream < ZRuby::TestCase
  # A source that reads like an IO but whose to_io isn't one, as with
  # Zlib::GzipReader over a StringIO.
  class Reader
    def initialize(data)
      @data = data
    end

    def read(len = nil, buf = nil)
      return nil if @data.empty?
      chunk = @data.slice!(0, len || @data.size)
      buf ? buf.replace(chunk) : chunk
    end

    def to_io = raise("to_io was called")
  end

  class Writer
    attr_reader :written

    def initialize
      @written = +""
    end

    def write(str)
      @written << str
      str.bytesize
    end

    def to_io = raise("to_io was called")
  end

  def test_src_that_is_not_an_io_is_read_without_to_io
    out = StringIO.new
    assert_equal 7, IO.copy_stream(Reader.new(+"payload"), out)
    assert_equal "payload", out.string
  end

  def test_dst_that_is_not_an_io_is_written_without_to_io
    dst = Writer.new
    assert_equal 9, IO.copy_stream(StringIO.new("to custom"), dst)
    assert_equal "to custom", dst.written
  end

  def test_gzip_reader
    gz = StringIO.new
    Zlib::GzipWriter.wrap(gz) { |w| w.write "gzipped" }
    reader = Zlib::GzipReader.new(StringIO.new(gz.string))
    out = StringIO.new
    assert_equal 7, IO.copy_stream(reader, out)
    assert_equal "gzipped", out.string
  end
end
