require_relative "../../helper"

class TestMarshalException < ZRuby::TestCase
  def test_dump_and_load_rescued_exception_without_reading_backtrace
    e = begin
      raise "boom"
    rescue => ex
      ex
    end

    loaded = Marshal.load(Marshal.dump(e))
    assert_instance_of RuntimeError, loaded
    assert_equal "boom", loaded.message
    assert_instance_of Array, loaded.backtrace
    refute_predicate loaded.backtrace, :empty?
    assert_equal e.backtrace, loaded.backtrace
  end

  def test_dump_and_load_fresh_exception
    e = RuntimeError.new("fresh")
    loaded = Marshal.load(Marshal.dump(e))
    assert_instance_of RuntimeError, loaded
    assert_equal "fresh", loaded.message
    assert_nil loaded.backtrace
  end

  def test_dump_and_load_frozen_rescued_exception
    e = begin
      raise "frozen boom"
    rescue => ex
      ex.freeze
    end

    loaded = Marshal.load(Marshal.dump(e))
    assert_equal "frozen boom", loaded.message
    assert_instance_of Array, loaded.backtrace
    refute_predicate loaded.backtrace, :empty?
  end
end
