# frozen_string_literal: true

require_relative "../../helper"

class TestRefine < ZRuby::TestCase
  module Halves
    def / _
      :refined
    end
  end

  module Shout
    def shout = upcase + "!"
    def shout_twice = shout + shout
  end

  module Refs
    refine String do
      def whisper = "#{downcase}..."
      import_methods Shout
    end
  end

  using Refs

  def assert_cannot_refine klass, &body
    e = assert_raise(RuntimeError) { Module.new { refine(klass, &body) } }
    assert_match(/can't (redefine frozen|shadow builtin) method/, e.message)
  end

  def test_overriding_a_frozen_method_raises
    assert_cannot_refine(Integer) { def / _; :refined; end }
    assert_cannot_refine(Integer) { define_method(:/) { |_| :refined } }
    assert_cannot_refine(Integer) { alias_method :/, :+ }
    assert_cannot_refine(Integer) { import_methods Halves }
  end

  def test_overriding_an_inherited_frozen_method_raises
    assert_cannot_refine(String) { def frozen? = :refined }
  end

  def test_adding_methods_to_a_builtin_class
    assert_equal "hi...", "HI".whisper
    assert_equal "HI!HI!", "hi".shout_twice
  end
end
