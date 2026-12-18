# frozen_string_literal: true

module Observable
  VERSION = "0.1.2"

  #: (untyped, ?untyped) -> untyped
  def add_observer observer, func = :update
    @observer_peers = {} unless defined? @observer_peers
    unless observer.respond_to? func
      raise NoMethodError, "observer does not respond to `#{func}'"
    end
    @observer_peers[observer] = func
  end

  #: (untyped) -> untyped
  def delete_observer observer
    @observer_peers.delete observer if defined? @observer_peers
  end

  #: () -> untyped
  def delete_observers
    @observer_peers.clear if defined? @observer_peers
  end

  #: () -> Integer
  def count_observers
    if defined? @observer_peers
      @observer_peers.size
    else
      0
    end
  end

  #: (?untyped) -> untyped
  def changed state = true
    @observer_state = state
  end

  #: () -> bool
  def changed?
    if defined?(@observer_state) && @observer_state
      true
    else
      false
    end
  end

  #: (*untyped) -> false?
  def notify_observers *arg
    if defined?(@observer_state) && @observer_state
      if defined? @observer_peers
        @observer_peers.each do |k, v|
          k.__send__ v, *arg
        end
      end
      @observer_state = false
    end
  end
end
