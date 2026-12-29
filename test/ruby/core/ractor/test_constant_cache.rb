# frozen_string_literal: true

require_relative "../../helper"

Warning[:experimental] = false

class TestRactorConstantCache < ZRuby::TestCase
  class Reader
    def self.from_main(mod) = mod::LIST
    def self.from_ractor(mod) = mod::LIST
    def self.shareable(mod) = mod::NAME
  end

  def test_main_cannot_read_what_another_ractor_cached
    ractor = Ractor.new(Ractor.current) do |main|
      mod = Module.new
      mod.const_set(:LIST, [])
      2.times { Reader.from_ractor(mod) }
      main.send(mod)
      Ractor.receive
      Reader.from_ractor(mod)
    end
    mod = Ractor.receive
    assert_raise(Ractor::IsolationError) { Reader.from_ractor(mod) }
    ractor.send(nil)
    assert_equal [], ractor.value
  end

  def test_another_ractor_cannot_read_what_main_cached
    mod = Module.new
    mod.const_set(:LIST, [])
    2.times { Reader.from_main(mod) }
    raised = Ractor.new(mod) do |m|
      Reader.from_main(m)
      false
    rescue Ractor::IsolationError
      true
    end.value
    assert raised
    assert_equal [], Reader.from_main(mod)
  end

  def test_a_shareable_constant_cached_by_another_ractor
    mod = Ractor.new do
      m = Module.new
      m.const_set(:NAME, "name")
      2.times { Reader.shareable(m) }
      m
    end.value
    assert_equal "name", Reader.shareable(mod)
  end
end
