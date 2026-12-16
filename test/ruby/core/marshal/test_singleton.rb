require_relative "../../helper"

class TestMarshalSingleton < ZRuby::TestCase
  module Extension; end

  def test_dump_raises_for_singleton_methods
    obj = Object.new
    def obj.foo
    end
    e = assert_raise(TypeError) { Marshal.dump(obj) }
    assert_equal "singleton can't be dumped", e.message
  end

  def test_dump_raises_for_singleton_instance_variables
    obj = Object.new
    class << obj
      @v = 1
    end
    e = assert_raise(TypeError) { Marshal.dump(obj) }
    assert_equal "singleton can't be dumped", e.message
  end

  def test_dump_ignores_empty_singleton_class
    obj = Object.new
    obj.singleton_class
    assert_equal "\x04\bo:\vObject\x00".b, Marshal.dump(obj)
  end

  def test_dump_ignores_removed_singleton_method
    obj = Object.new
    def obj.foo
    end
    obj.singleton_class.send(:remove_method, :foo)
    assert_equal "\x04\bo:\vObject\x00".b, Marshal.dump(obj)
  end

  def test_dump_writes_extended_modules
    obj = Object.new
    obj.extend(Extension)
    loaded = Marshal.load(Marshal.dump(obj))
    assert_kind_of Extension, loaded
  end

  def test_restore_is_load
    assert_equal Marshal.method(:load), Marshal.method(:restore)
    assert_equal [1, "a"], Marshal.restore(Marshal.dump([1, "a"]))
  end
end
