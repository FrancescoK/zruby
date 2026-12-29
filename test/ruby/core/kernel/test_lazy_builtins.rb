# frozen_string_literal: true

require_relative "../../helper"
require "rbconfig"

BOOT_LOADED = $LOADED_FEATURES.dup.freeze

class TestLazyBuiltins < ZRuby::TestCase
  def test_internal_autoloads_are_not_exposed_and_cannot_be_required
    assert_nil Object.autoload?(:Pathname)
    assert_nil Object.autoload?(:Marshal)
    assert_nil Object.autoload?(:Socket)
    assert_nil Object.autoload?(:Fcntl)
    assert_nil ZRuby.autoload?(:JSON)
    assert_nil ZRuby.autoload?(:Zlib)
    assert_nil ZRuby.autoload?(:OpenSSL)

    refute BOOT_LOADED.any? { |f| f.start_with?("<internal:") }

    assert_raise(LoadError) { require "<internal:socket>" }
    assert_raise(LoadError) { require "<internal:pathname>" }
    assert_raise(LoadError) { require "<internal:zruby/json>" }
  end

  def test_kernel_pathname_triggers_pathname_load
    p = Pathname("/tmp/zruby_lazy_test")
    assert_equal Pathname, p.class
    assert_equal "/tmp/zruby_lazy_test", p.to_s
    refute $LOADED_FEATURES.include?("<internal:pathname>")
  end

  def test_require_socket_loads_once
    assert_equal true, require("socket")
    assert_equal false, require("socket")
    assert_equal false, require("socket.rb")
    assert_equal false, require("socket.so")
    refute $LOADED_FEATURES.include?("<internal:socket>")
    assert_equal "127.0.0.1", Socket.unpack_sockaddr_in(Socket.pack_sockaddr_in(80, "127.0.0.1")).last
  end

  def test_require_fcntl_loads_once
    assert_equal true, require("fcntl")
    assert_equal false, require("fcntl")
    assert_equal false, require("fcntl.rb")
    assert_equal false, require("fcntl.so")
    refute $LOADED_FEATURES.include?("<internal:fcntl>")
    assert_kind_of Integer, Fcntl::O_RDONLY
  end

  def test_constant_lookup_loads_lazy_zruby_and_marshal_builtins
    assert_equal [1, 2], Marshal.load(Marshal.dump([1, 2]))
    assert_equal({ "a" => 1 }, ZRuby::JSON.parse('{"a":1}'))
    refute $LOADED_FEATURES.any? { |f| f.start_with?("<internal:") }
  end

  def test_lazy_builtins_remain_sealed_in_strict_mode
    Pathname.new("/tmp")
    assert_raise(RuntimeError) do
      Pathname.class_eval do
        def to_s
          "patched"
        end
      end
    end
  end

  def test_lazy_builtins_link_original_builtins_despite_prior_monkeypatches
    cases = [
      [{ "ZRUBY_RELAXED" => "1" }, <<~RUBY],
        class Array
          def + other
            ["PATCHED"]
          end
        end
        puts Pathname.new("a/b").relative_path_from(Pathname.new("a/c")).to_s
      RUBY
      [{ "ZRUBY_RELAXED" => "1" }, <<~RUBY],
        module M
          def + other
            ["PREPENDED"]
          end
        end
        Array.prepend(M)
        puts Pathname.new("a/b").relative_path_from(Pathname.new("a/c")).to_s
      RUBY
      [{ "ZRUBY_RELAXED" => "1" }, <<~RUBY],
        class Array
          undef_method :+
        end
        $VERBOSE = nil
        Array = Class.new
        puts Pathname.new("a/b").relative_path_from(Pathname.new("a/c")).to_s
      RUBY
      [{ "ZRUBY_RELAXED" => "1" }, <<~RUBY],
        class Array
          remove_method :+
        end
        Object.send(:remove_const, :Array)
        puts Pathname.new("a/b").relative_path_from(Pathname.new("a/c")).to_s
      RUBY
    ]

    cases.each do |env, script|
      out = IO.popen(env, [RbConfig.ruby, "run", "-e", script], err: [:child, :out], &:read)
      assert $?.success?, "script failed: #{out}"
      assert_equal "../b\n", out
    end
  end
end
