require_relative "../../helper"
require "socket"

class TestIOHiddenState < ZRuby::TestCase
  def test_file_state_is_not_an_instance_variable
    File.open(__FILE__) do |f|
      f.sync = true
      f.timeout = 1.5
      copy = f.dup
      begin
        assert_equal [], f.instance_variables
        assert_equal [], copy.instance_variables
        assert_equal [f.path, true, 1.5], [copy.path, copy.sync, copy.timeout]
      ensure
        copy.close
      end
    end
  end

  def test_socket_state_is_not_an_instance_variable
    a, b = UNIXSocket.pair
    a.do_not_reverse_lookup = false
    assert_equal false, a.do_not_reverse_lookup
    assert_equal [], a.instance_variables
  ensure
    a&.close
    b&.close
  end
end
