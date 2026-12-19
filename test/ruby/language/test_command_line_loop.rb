# frozen_string_literal: true

require_relative "../helper"
require "rbconfig"

class TestCommandLineLoop < ZRuby::TestCase
  def run_ruby *args
    out = IO.popen([RbConfig.ruby, *args], "r+", err: [:child, :out]) do |io|
      io.write "a\nb\nc\n"
      io.close_write
      io.read
    end
    [out, $?.success?]
  end

  def assert_prints expected, *args
    out, ok = run_ruby(*args)
    assert ok, "subprocess failed: #{out.inspect}"
    assert_equal expected, out
  end

  def test_n_runs_the_program_once_per_line
    assert_prints "A\nB\nC\n", "-n", "-e", "print $_.upcase"
  end

  def test_p_prints_each_line_after_the_program
    assert_prints "A\nB\nC\n", "-p", "-e", "$_ = $_.upcase"
  end

  def test_p_skips_the_print_on_next
    assert_prints "a\nc\n", "-p", "-e", "next if /b/"
  end

  def test_bare_print_and_regexp_condition_read_the_line
    assert_prints "b\n", "-n", "-e", "print if /b/"
    assert_prints "a\nb\n", "-n", "-e", "print if /a/../b/"
  end

  def test_blocks_share_the_line_and_methods_have_their_own
    assert_prints "A\nnil\nB\nnil\nC\nnil\n", "-n", "-e", "def f = $_.inspect; [1].each { print $_.upcase }; puts f"
  end

  def test_gets_in_the_program_replaces_the_line
    assert_prints "b\n", "-n", "-e", "gets; print"
    assert_prints "b\n", "-n", "-e", "gets {}; print"
  end

  def test_line_number_follows_the_loop
    assert_prints "1:a\n2:b\n3:c\n", "-n", "-e", 'puts "#{$.}:#{$_}"'
  end

  def test_the_line_is_not_a_visible_local
    assert_prints "[]\n[]\n[]\n", "-n", "-e", "p local_variables"
  end

  def test_dollar_underscore_needs_n_or_p
    ["p $_", "$_ = 1", "print if /x/"].each do |code|
      out, ok = run_ruby("-e", code)
      refute ok
      assert_match(/\$_ is only available with -n or -p/, out)
    end
  end
end
