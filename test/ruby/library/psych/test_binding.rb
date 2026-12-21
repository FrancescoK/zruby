# frozen_string_literal: true

require_relative "../../helper"
require "yaml"
require "stringio"

class TestPsychBinding < ZRuby::TestCase
  class ReadError < StandardError; end
  class WriteError < StandardError; end

  class FailingReader
    def external_encoding = Encoding::UTF_8
    def read(_size) = raise(ReadError, "read failed")
  end

  class FailingWriter
    def write(_str) = raise(WriteError, "write failed")
  end

  def test_parses_from_an_io_across_many_reads
    doc = (1..2000).to_h { |i| ["キー#{i}", "値" * (i % 7)] }
    assert_equal doc, YAML.load(StringIO.new(YAML.dump(doc)))
  end

  def test_an_exception_from_read_propagates_and_the_parser_can_parse_again
    parser = Psych::Parser.new(Psych::TreeBuilder.new)
    e = assert_raise(ReadError) { parser.parse(FailingReader.new) }
    assert_equal "read failed", e.message

    parser.handler = Psych::TreeBuilder.new
    parser.parse("--- a")
    assert_equal "a", parser.handler.root.to_ruby.first
  end

  def test_an_exception_from_write_propagates
    e = assert_raise(WriteError) { YAML.dump({"a" => [1, 2]}, FailingWriter.new) }
    assert_equal "write failed", e.message
  end

  def test_an_emitter_without_output_raises
    assert_raise(TypeError) { Psych::Emitter.allocate.start_stream(Psych::Parser::UTF8) }
    assert_raise(TypeError) { Psych::Emitter.new(StringIO.new).dup.start_stream(Psych::Parser::UTF8) }
    emitter = Psych::Emitter.new(StringIO.new)
    assert_raise(TypeError) { emitter.send(:initialize, StringIO.new) }
    assert_raise(TypeError) { emitter.alias(nil) }
  end

  def test_an_undefined_or_invalid_class_name_raises_argument_error
    e = assert_raise(ArgumentError) { YAML.unsafe_load("!ruby/object:foo {}") }
    assert_equal "undefined class/module foo", e.message
    e = assert_raise(ArgumentError) { YAML.unsafe_load("!ruby/object:Nope::Bar {}") }
    assert_equal "undefined class/module Nope::", e.message
  end

  def test_mark_is_zero_before_parsing
    mark = Psych::Parser.new.mark
    assert_equal [0, 0, 0], [mark.index, mark.line, mark.column]
  end

  def test_strings_are_read_after_the_style_is_converted
    out = StringIO.new
    emitter = Psych::Emitter.new(out)
    tag = +"!a"
    style = Object.new
    style.define_singleton_method(:to_int) do
      tag.replace("!b")
      GC.start
      1
    end

    emitter.start_stream Psych::Parser::UTF8
    emitter.start_document [], [], true
    emitter.start_sequence nil, tag, false, style
    emitter.end_sequence
    emitter.end_document true
    emitter.end_stream
    assert out.string.include?("!b"), out.string
  end
end
