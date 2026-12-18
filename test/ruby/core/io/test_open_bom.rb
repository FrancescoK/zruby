require_relative "../../helper"
require "tmpdir"

class TestIOOpenBOM < ZRuby::TestCase
  def with_file(bytes)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "f")
      File.binwrite(path, bytes)
      yield path
    end
  end

  def test_text_mode_strips_a_utf8_bom
    with_file("\xEF\xBB\xBFa: 1\n".b) do |path|
      File.open(path, "r:bom|utf-8") do |f|
        assert_equal Encoding::UTF_8, f.external_encoding
        assert_equal "a: 1\n", f.read
      end
      assert_equal "a: 1\n", File.read(path, mode: "r:BOM|UTF-8")
    end
  end

  def test_text_mode_without_a_bom
    with_file("plain\n") do |path|
      assert_equal "plain\n", File.read(path, mode: "r:bom|utf-8")
    end
  end

  def test_text_mode_with_an_ascii_incompatible_bom_needs_binmode
    with_file("\xFF\xFEa\x00".b) do |path|
      e = assert_raise(ArgumentError) { File.open(path, "r:bom|utf-8") }
      assert_equal "ASCII incompatible encoding needs binmode", e.message
      File.open(path, "rb:bom|utf-8") do |f|
        assert_equal Encoding::UTF_16LE, f.external_encoding
      end
    end
  end
end
