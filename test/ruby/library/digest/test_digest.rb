require_relative "../../helper"
require "digest"
require "digest/bubblebabble"
require "openssl"
require "rbconfig"
require "tmpdir"

class TestDigest < ZRuby::TestCase
  class CustomDigest
    include Digest::Instance

    def initialize
      @buf = +""
    end

    def initialize_copy(orig)
      super
      @buf = orig.instance_variable_get(:@buf).dup
    end

    def update(str)
      @buf << str
      self
    end
    alias_method :<<, :update

    def reset
      @buf.clear
      self
    end

    private

    def finish
      @buf.dup
    end
  end

  def test_digest_instance_defaults_custom_subclass_and_clone_new
    cls = Class.new { include Digest::Instance }
    assert_equal Digest::Instance.instance_method(:<<), Digest::Instance.instance_method(:update)
    assert_raise(RuntimeError) { cls.new << "x" }
    assert_raise(RuntimeError) { cls.new.update("x") }
    assert_raise(RuntimeError) { cls.new.reset }
    assert_raise(RuntimeError) { cls.new.block_length }
    assert_raise(RuntimeError) { cls.new.send(:finish) }

    c = CustomDigest.new
    c << "ab"
    assert_equal "ab", c.digest
    assert_equal "6162", c.hexdigest
    assert_equal "6162", c.to_s
    assert_equal 2, c.digest_length
    assert_equal "#<TestDigest::CustomDigest: 6162>", c.inspect
    assert_equal "ab", c.digest!
    assert_equal "", c.digest
    assert_equal "6364", c.hexdigest("cd")
    assert_equal "", c.digest

    d = Digest::MD5.new
    d << "hello"
    def d.tag
      :kept
    end

    duped = d.dup
    assert_equal d.hexdigest, duped.hexdigest
    refute duped.respond_to?(:tag)
    duped << " world"
    assert_equal Digest::MD5.hexdigest("hello"), d.hexdigest
    assert_equal Digest::MD5.hexdigest("hello world"), duped.hexdigest

    cloned = d.clone
    assert_equal d.hexdigest, cloned.hexdigest
    assert_equal :kept, cloned.tag

    fresh = d.new
    assert_equal Digest::MD5.hexdigest(""), fresh.hexdigest
    assert_equal :kept, fresh.tag
    assert_equal Digest::MD5.hexdigest("hello"), d.hexdigest

    frozen_clone = d.clone(freeze: true)
    assert frozen_clone.frozen?
    refute frozen_clone.dup.frozen?
    refute frozen_clone.clone(freeze: false).frozen?
    assert_raise(ArgumentError) { d.clone(freeze: :bad) }
    assert_raise(FrozenError) { frozen_clone.send(:initialize_copy, Digest::MD5.new) }
    assert_raise(TypeError) { Digest::MD5.new.send(:initialize_copy, Digest::SHA256.new) }
  end

  def test_sha2_class_methods_equality_nil_and_bubblebabble
    assert_equal Digest::SHA256.hexdigest("abc"), Digest::SHA2.hexdigest("abc")
    assert_equal Digest::SHA384.hexdigest("abc"), Digest::SHA2.hexdigest("abc", 384)
    assert_equal Digest::SHA512.digest("abc"), Digest::SHA2.digest("abc", 512)
    assert_equal Digest::SHA256.base64digest("abc"), Digest::SHA2.base64digest("abc")
    assert_equal Digest.bubblebabble(Digest::SHA256.digest("abc")), Digest::SHA2.bubblebabble("abc")
    assert_equal Digest.bubblebabble(Digest::MD5.digest("abc")), Digest::MD5.bubblebabble("abc")
    assert_equal Digest.bubblebabble(Digest::MD5.digest("")), Digest::MD5.new.bubblebabble
    assert_equal Digest.bubblebabble(OpenSSL::Digest.digest("SHA256", "abc")), OpenSSL::Digest.bubblebabble("SHA256", "abc")
    assert_equal Encoding::BINARY, Digest.bubblebabble("").encoding

    assert_raise(TypeError) { Digest::SHA2.digest(nil) }
    assert_raise(TypeError) { Digest::SHA2.hexdigest(nil) }
    assert_raise(TypeError) { Digest::SHA2.new.digest(nil) }
    assert_raise(TypeError) { Digest::MD5.digest(nil) }
    assert_raise(TypeError) { Digest::MD5.new.digest(nil) }
    assert_raise(TypeError) { OpenSSL::Digest.digest("SHA256", nil) }

    s = Digest::SHA2.new(384)
    s << "abc"
    s2 = s.new
    assert_equal 48, s2.digest_length
    assert_equal Digest::SHA384.hexdigest(""), s2.hexdigest
    assert_equal Digest::SHA384.hexdigest("abc"), s.hexdigest

    assert_equal Digest::SHA2.new, Digest::SHA256.new
    assert_equal Digest::SHA256.new, Digest::SHA2.new
    assert_equal Digest::SHA2.new, Digest::SHA256.hexdigest("")
    assert_equal "#<Digest::SHA2:256 #{Digest::SHA256.hexdigest("")}>", Digest::SHA2.new.inspect
  end

  def test_file_digest_and_directory_eisdir
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample.bin")
      File.binwrite(path, "digest me")
      assert_equal Digest::SHA256.hexdigest("digest me"), Digest::SHA256.file(path).hexdigest
      assert_equal Digest::SHA384.hexdigest("digest me"), Digest::SHA2.file(path, 384).hexdigest
      assert_equal Digest::SHA256.hexdigest("digest me"), OpenSSL::Digest.file(path, "SHA256").hexdigest
      assert_raise(Errno::EISDIR) { Digest::MD5.file(dir) }
      assert_raise(Errno::EISDIR) { File.read(dir) }
    end
  end

  def test_cli_enable_disable_ordering_and_bubblebabble_loading
    run_ruby = lambda do |*args|
      cmd = (RUBY_ENGINE == "zruby") ? [RbConfig.ruby, "run", *args] : [RbConfig.ruby, *args]
      IO.popen(cmd, &:read).strip
    end

    assert_equal "false", run_ruby.call("-rdigest", "-e", "p Digest.respond_to?(:bubblebabble)")
    assert_equal "true", run_ruby.call("--enable=frozen-string-literal", "-e", "p 'a'.frozen?")
    assert_equal "false", run_ruby.call("--disable=frozen-string-literal", "-e", "p 'a'.frozen?")
    assert_equal "true", run_ruby.call("--disable=frozen-string-literal", "--enable=frozen-string-literal", "-e", "p 'a'.frozen?")
    assert_equal "false", run_ruby.call("--enable=frozen-string-literal", "--disable-frozen-string-literal", "-e", "p 'a'.frozen?")
    assert_equal "true", run_ruby.call("--enable=gems,frozen_string_literal", "-e", "p 'a'.frozen?")
  end
end
