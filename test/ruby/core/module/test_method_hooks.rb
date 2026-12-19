require_relative "../../helper"

class TestMethodHooks < ZRuby::TestCase
  def recorder
    Module.new do
      def self.log = @log ||= []
      def self.method_added(name) = log << [:added, name]
      def self.method_removed(name) = log << [:removed, name]
      def self.method_undefined(name) = log << [:undefined, name]
    end
  end

  def test_instance_method_hooks
    m = recorder
    m.module_eval do
      def foo; end
      define_method(:bar) {}
      attr_accessor :baz
      alias_method :qux, :foo
      remove_method :foo
      undef_method :bar
    end
    assert_equal [[:added, :foo], [:added, :bar], [:added, :baz], [:added, :baz=], [:added, :qux],
      [:removed, :foo], [:undefined, :bar]], m.log
  end

  def test_singleton_method_hooks
    o = Object.new
    log = []
    o.define_singleton_method(:singleton_method_added) { |n| log << [:added, n] }
    o.define_singleton_method(:singleton_method_removed) { |n| log << [:removed, n] }
    o.define_singleton_method(:singleton_method_undefined) { |n| log << [:undefined, n] }
    def o.foo; end
    def o.bar; end
    o.singleton_class.send(:remove_method, :foo)
    o.singleton_class.send(:undef_method, :bar)
    assert_equal [[:added, :singleton_method_added], [:added, :singleton_method_removed], [:added, :singleton_method_undefined],
      [:added, :foo], [:added, :bar], [:removed, :foo], [:undefined, :bar]], log
  end

  def test_default_hooks_are_private_and_return_nil
    assert Module.private_instance_methods.include?(:method_added)
    assert BasicObject.private_instance_methods.include?(:singleton_method_added)
    assert_nil Module.new.send(:method_added, :x)
    assert_nil Object.new.send(:singleton_method_removed, :x)
  end

  def test_hooks_report_the_defining_line
    lines = []
    Class.new do
      define_singleton_method(:method_added) { |_| lines << caller_locations(1, 1).first.lineno }
      define_singleton_method(:inherited) { |_| lines << caller_locations(1, 1).first.lineno }
      def foo; end
      Class.new(self)
    end
    assert_equal [__LINE__ - 3, __LINE__ - 2], lines
  end

  def test_a_raise_in_a_hook_carries_the_defining_line
    e = assert_raise(RuntimeError) do
      Class.new do
        def self.method_added(_) = raise "boom"
        def foo; end
      end
    end
    assert e.backtrace.any? { |l| l.include?(":#{__LINE__ - 4}:") }
  end
end
