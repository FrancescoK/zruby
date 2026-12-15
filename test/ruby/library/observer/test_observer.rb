# frozen_string_literal: true

require_relative "../../helper"
require "observer"

class TestObserver < ZRuby::TestCase
  class Publisher
    include Observable
  end

  class Recorder
    attr_reader :events

    def initialize
      @events = []
    end

    def update *args
      @events << [:update, args]
    end

    def custom *args
      @events << [:custom, args]
    end
  end

  def test_version
    assert_equal "0.1.2", Observable::VERSION
    assert_predicate Observable::VERSION, :frozen?
  end

  def test_initial_state
    pub = Publisher.new
    assert_equal false, pub.changed?
    assert_equal 0, pub.count_observers
    assert_nil pub.delete_observer(Object.new)
    assert_nil pub.delete_observers
    assert_nil pub.notify_observers("ignored")
    assert_equal false, pub.changed?
  end

  def test_add_and_notify_default_update
    pub = Publisher.new
    obs = Recorder.new

    assert_equal :update, pub.add_observer(obs)
    assert_equal 1, pub.count_observers

    # Not notified until changed is set
    assert_nil pub.notify_observers(1, 2)
    assert_equal [], obs.events

    assert_equal true, pub.changed
    assert_equal true, pub.changed?
    assert_equal false, pub.notify_observers(1, 2)
    assert_equal false, pub.changed?
    assert_equal [[:update, [1, 2]]], obs.events

    # Second notify without changed does nothing
    assert_nil pub.notify_observers(3)
    assert_equal [[:update, [1, 2]]], obs.events
  end

  def test_custom_callback_symbol_string_and_proc
    pub = Publisher.new
    obs1 = Recorder.new
    obs2 = Recorder.new
    called = []
    fn = ->(*args) { called << args }

    assert_equal :custom, pub.add_observer(obs1, :custom)
    assert_equal "custom", pub.add_observer(obs2, "custom")
    assert_equal :call, pub.add_observer(fn, :call)
    assert_equal 3, pub.count_observers

    pub.changed
    pub.notify_observers("a", "b")

    assert_equal [[:custom, ["a", "b"]]], obs1.events
    assert_equal [[:custom, ["a", "b"]]], obs2.events
    assert_equal [["a", "b"]], called
  end

  def test_duplicate_observer_replaces_callback
    pub = Publisher.new
    obs = Recorder.new

    pub.add_observer(obs, :update)
    pub.add_observer(obs, :custom)
    assert_equal 1, pub.count_observers

    pub.changed
    pub.notify_observers(:x)
    assert_equal [[:custom, [:x]]], obs.events
  end

  def test_add_observer_missing_or_private_method_raises
    pub = Publisher.new
    obj = Object.new
    err = assert_raise(NoMethodError) { pub.add_observer(obj) }
    assert_equal "observer does not respond to `update'", err.message

    err2 = assert_raise(NoMethodError) { pub.add_observer(obj, :missing) }
    assert_equal "observer does not respond to `missing'", err2.message

    priv = Class.new do
      private

      def update(*) = nil
    end.new
    assert_raise(NoMethodError) { pub.add_observer(priv) }

    prot = Class.new do
      protected

      def update(*) = nil
    end.new
    assert_raise(NoMethodError) { pub.add_observer(prot) }
    assert_equal 0, pub.count_observers
    # Failed add_observer still initializes @observer_peers (matching CRuby)
    assert_equal({}, pub.delete_observers)

    assert_raise(TypeError) { pub.add_observer(obj, 123) }
    assert_raise(TypeError) { pub.add_observer(obj, nil) }
  end

  def test_to_str_callback_name
    pub = Publisher.new
    obs = Recorder.new
    name = Object.new
    def name.to_str = "custom"

    assert_equal name, pub.add_observer(obs, name)
    pub.changed
    pub.notify_observers(:via_to_str)
    assert_equal [[:custom, [:via_to_str]]], obs.events
  end

  def test_notify_observers_with_keyword_args
    pub = Publisher.new
    obs = Recorder.new
    pub.add_observer(obs)

    pub.changed
    pub.notify_observers(a: 1)
    pub.changed
    pub.notify_observers(1, b: 2)
    assert_equal [[:update, [{ a: 1 }]], [:update, [1, { b: 2 }]]], obs.events
  end

  def test_frozen_uninitialized_observable_read_only_methods
    pub = Publisher.new.freeze
    assert_equal false, pub.changed?
    assert_equal 0, pub.count_observers
    assert_nil pub.delete_observer(Object.new)
    assert_nil pub.delete_observers
    assert_nil pub.notify_observers(:ignored)
  end

  def test_respond_to_missing_and_self_deleting_observer
    pub = Publisher.new
    dynamic_events = []
    dyn = Class.new do
      define_method(:respond_to_missing?) { |name, _| name == :on_event }
      define_method(:method_missing) { |name, *args| dynamic_events << [name, args] }
    end.new

    self_del_calls = 0
    self_del = Class.new do
      define_method(:update) do |v|
        self_del_calls += 1
        pub.delete_observer(self) if v == :drop
      end
    end.new

    pub.add_observer(dyn, :on_event)
    pub.add_observer(self_del)

    pub.changed
    pub.notify_observers(:drop)
    pub.changed
    pub.notify_observers(:again)

    assert_equal [[:on_event, [:drop]], [:on_event, [:again]]], dynamic_events
    assert_equal 1, self_del_calls
    assert_equal 1, pub.count_observers
  end

  def test_delete_observer_and_delete_observers
    pub = Publisher.new
    obs1 = Recorder.new
    obs2 = Recorder.new

    pub.add_observer(obs1, :update)
    pub.add_observer(obs2, :custom)
    assert_equal :update, pub.delete_observer(obs1)
    assert_nil pub.delete_observer(obs1)
    assert_equal 1, pub.count_observers

    pub.changed
    pub.notify_observers(:only_obs2)
    assert_equal [], obs1.events
    assert_equal [[:custom, [:only_obs2]]], obs2.events

    assert_equal({}, pub.delete_observers)
    assert_equal 0, pub.count_observers
    pub.changed
    assert_equal false, pub.notify_observers(:nobody)
    assert_equal false, pub.changed?
  end

  def test_changed_state_values
    pub = Publisher.new
    obs = Recorder.new
    pub.add_observer(obs)

    assert_equal 42, pub.changed(42)
    assert_equal true, pub.changed?

    assert_equal false, pub.changed(false)
    assert_equal false, pub.changed?
    assert_nil pub.notify_observers(:skipped)
    assert_equal [], obs.events

    assert_nil pub.changed(nil)
    assert_equal false, pub.changed?

    pub.changed
    assert_equal false, pub.notify_observers
    assert_equal [[:update, []]], obs.events
  end

  def test_notify_without_observers_resets_changed
    pub = Publisher.new
    pub.changed
    assert_equal true, pub.changed?
    assert_equal false, pub.notify_observers(:arg)
    assert_equal false, pub.changed?
  end

  def test_observer_overriding_send_uses_dunder_send
    pub = Publisher.new
    received = nil
    obs = Class.new do
      define_method(:send) { |*| raise "should not call send" }
      define_method(:update) { |v| received = v }
    end.new

    pub.add_observer(obs)
    pub.changed
    pub.notify_observers(:ok)
    assert_equal :ok, received
  end

  def test_exception_in_observer_preserves_changed_state
    pub = Publisher.new
    boom = Class.new do
      def update(*) = raise "boom"
    end.new
    pub.add_observer(boom)
    pub.changed

    assert_raise(RuntimeError) { pub.notify_observers(:x) }
    assert_equal true, pub.changed?
  end

  def test_extend_on_singleton
    obj = Object.new
    obj.extend(Observable)
    obs = Recorder.new
    obj.add_observer(obs)
    obj.changed
    obj.notify_observers(:extended)
    assert_equal [[:update, [:extended]]], obs.events
  end
end
