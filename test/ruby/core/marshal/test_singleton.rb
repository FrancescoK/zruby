require_relative "../../helper"

class TestMarshalSingleton < ZRuby::TestCase
  module Extension; end

  def test_dump_ignores_removed_singleton_method
    obj = Object.new
    def obj.foo
    end
    obj.singleton_class.send(:remove_method, :foo)
    assert_equal "\x04\bo:\vObject\x00".b, Marshal.dump(obj)
  end

end
