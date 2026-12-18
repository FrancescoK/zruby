# frozen_string_literal: true

require_relative "../../helper"
require "socket"

class TestSocketConstants < ZRuby::TestCase
  def test_somaxconn_matches_libc
    expected = RUBY_PLATFORM.include?("linux") ? 4096 : 128
    assert_equal expected, Socket::SOMAXCONN
  end
end
