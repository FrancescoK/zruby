# frozen_string_literal: true

require_relative "../../helper"
require "rbconfig"

class TestPatchedMethods < ZRuby::TestCase
  {
    "push" => ["<< _", "self"],
    "length" => ["length", "99"],
    "index" => ["[] *_", "nil"]
  }.each do |label, (signature, body)|
    define_method :"test_builtins_ignore_a_patched_#{label}" do
      script = <<~RUBY
        class Array
          def #{signature}
            #{body}
          end
        end
        a = [1, 2, 3]
        p a.map { |x| x * 2 }, a.select(&:odd?), a.partition(&:odd?), a.each_slice(2).to_a
      RUBY
      out = IO.popen({ "ZRUBY_RELAXED" => "1" }, [RbConfig.ruby, "-e", script], err: [:child, :out], &:read)
      assert $?.success?, "script failed: #{out}"
      assert_equal <<~OUT, out
        [2, 4, 6]
        [1, 3]
        [[1, 3], [2]]
        [[1, 2], [3]]
      OUT
    end
  end

  def test_user_code_calls_a_patched_push
    script = "class Array; def << _; :patched; end; end; a = []; p a << 1"
    out = IO.popen({ "ZRUBY_RELAXED" => "1" }, [RbConfig.ruby, "-e", script], &:read)
    assert_equal ":patched\n", out
  end
end
