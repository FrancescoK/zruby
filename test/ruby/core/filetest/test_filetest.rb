# frozen_string_literal: true

require_relative "../../helper"
require "tmpdir"

class TestFileTest < ZRuby::TestCase
  EXPECTED_METHODS = %i[
    blockdev? chardev? directory? empty? executable? executable_real?
    exist? file? grpowned? identical? owned? pipe? readable? readable_real?
    setgid? setuid? size size? socket? sticky? symlink? world_readable?
    world_writable? writable? writable_real? zero?
  ].freeze

  def test_module_interface_and_aliases
    assert_equal EXPECTED_METHODS, FileTest.methods(false).sort
    assert_equal [], FileTest.instance_methods(false)
    assert_equal EXPECTED_METHODS, FileTest.private_instance_methods(false).sort
    refute FileTest.respond_to?(:exists?)
    refute File.include?(FileTest)
    refute File.singleton_class.include?(FileTest)

    assert_equal FileTest.method(:empty?), FileTest.method(:zero?)
    assert_equal File.method(:empty?), File.method(:zero?)

    klass = Class.new { include FileTest }
    obj = klass.new
    assert obj.send(:directory?, Dir.tmpdir)
    refute obj.respond_to?(:directory?)
  end

  def test_predicates_on_files_dirs_symlinks_and_permissions
    Dir.mktmpdir("zruby-filetest") do |dir|
      empty_path = File.join(dir, "empty")
      File.write(empty_path, "")
      File.chmod(0o644, empty_path)

      data_path = File.join(dir, "data")
      File.write(data_path, "hello")
      File.chmod(0o755, data_path)

      link_path = File.join(dir, "link")
      File.symlink(data_path, link_path)

      dangling_path = File.join(dir, "dangling")
      File.symlink(File.join(dir, "missing"), dangling_path)

      hard_path = File.join(dir, "hard")
      File.link(data_path, hard_path)

      assert FileTest.directory?(dir)
      refute FileTest.file?(dir)

      assert FileTest.exist?(empty_path)
      assert FileTest.file?(empty_path)
      assert FileTest.zero?(empty_path)
      assert FileTest.empty?(empty_path)
      assert_equal 0, FileTest.size(empty_path)
      assert_nil FileTest.size?(empty_path)
      assert FileTest.owned?(empty_path)
      assert FileTest.grpowned?(empty_path)
      assert FileTest.readable?(empty_path)
      assert FileTest.readable_real?(empty_path)
      assert FileTest.writable?(empty_path)
      assert FileTest.writable_real?(empty_path)
      assert_equal 0o644, FileTest.world_readable?(empty_path)
      assert_nil FileTest.world_writable?(empty_path)
      refute FileTest.blockdev?(empty_path)
      refute FileTest.chardev?(empty_path)
      refute FileTest.pipe?(empty_path)
      refute FileTest.socket?(empty_path)
      refute FileTest.setuid?(empty_path)
      refute FileTest.setgid?(empty_path)
      refute FileTest.sticky?(empty_path)

      assert_equal 5, FileTest.size(data_path)
      assert_equal 5, FileTest.size?(data_path)
      refute FileTest.zero?(data_path)
      refute FileTest.empty?(data_path)
      assert FileTest.executable?(data_path)
      assert FileTest.executable_real?(data_path)

      assert FileTest.symlink?(link_path)
      assert FileTest.exist?(link_path)
      assert FileTest.identical?(data_path, link_path)
      assert FileTest.identical?(data_path, hard_path)
      refute FileTest.identical?(data_path, empty_path)

      assert FileTest.symlink?(dangling_path)
      refute FileTest.exist?(dangling_path)

      File.chmod(0o600, empty_path)
      assert_nil FileTest.world_readable?(empty_path)
      File.chmod(0o666, empty_path)
      assert_equal 0o666, FileTest.world_readable?(empty_path)
      assert_equal 0o666, FileTest.world_writable?(empty_path)

      sticky_dir = File.join(dir, "sticky")
      Dir.mkdir(sticky_dir)
      File.chmod(0o1777, sticky_dir)
      assert FileTest.sticky?(sticky_dir)
      assert_equal 0o777, FileTest.world_readable?(sticky_dir)
      assert_equal 0o777, FileTest.world_writable?(sticky_dir)

      assert FileTest.chardev?("/dev/null")
    end
  end

  def test_io_to_io_to_path_and_closed_io
    Dir.mktmpdir("zruby-filetest-io") do |dir|
      path = File.join(dir, "sample")
      File.write(path, "abc")

      File.open(path) do |f|
        assert FileTest.exist?(f)
        assert FileTest.file?(f)
        assert_equal 3, FileTest.size(f)
        assert_equal 3, FileTest.size?(f)
        refute FileTest.zero?(f)
        refute FileTest.empty?(f)
        assert FileTest.owned?(f)
        assert FileTest.grpowned?(f)
        assert FileTest.identical?(f, path)
        assert FileTest.identical?(path, f)

        to_io_obj = Object.new
        to_io_obj.define_singleton_method(:to_io) { f }
        assert FileTest.exist?(to_io_obj)
        assert_equal 3, FileTest.size(to_io_obj)
        assert FileTest.identical?(to_io_obj, path)
        assert_equal File.atime(path), File.atime(to_io_obj)
        assert_equal File.mtime(path), File.mtime(to_io_obj)
        assert_equal File.ctime(path), File.ctime(to_io_obj)
        assert_raise(TypeError) { FileTest.readable?(to_io_obj) }
        assert_raise(TypeError) { FileTest.symlink?(to_io_obj) }
        assert_raise(TypeError) { test("e", to_io_obj) }

        # Private #to_io and #to_path are honored like CRuby's rb_check_convert_type
        priv_to_io = Class.new do
          define_method(:to_io) { f }
          private :to_io
        end.new
        assert FileTest.exist?(priv_to_io)
        assert_equal 3, FileTest.size(priv_to_io)

        priv_to_path = Class.new do
          define_method(:to_path) { path }
          private :to_path
        end.new
        assert FileTest.exist?(priv_to_path)
        assert FileTest.readable?(priv_to_path)
        refute FileTest.symlink?(priv_to_path)

        # String and String subclass short-circuit before #to_path
        str_with_to_path = +path
        str_with_to_path.define_singleton_method(:to_path) { File.join(dir, "nope") }
        assert_equal path, File.path(str_with_to_path)
        assert FileTest.exist?(str_with_to_path)
        assert FileTest.readable?(str_with_to_path)

        sub_str_cls = Class.new(String) do
          define_method(:to_path) { File.join(dir, "nope") }
        end
        sub_str = sub_str_cls.new(path)
        assert_equal path, File.path(sub_str)
        assert FileTest.exist?(sub_str)

        # Kernel#test must not call #to_io even on a String carrying singleton #to_io
        str_with_to_io = +File.join(dir, "nope")
        str_with_to_io.define_singleton_method(:to_io) { f }
        assert FileTest.exist?(str_with_to_io)
        refute test("e", str_with_to_io)
        refute test("=", str_with_to_io, str_with_to_io)

        # Lying respond_to?(:to_io) / respond_to?(:to_str) raise TypeError, not NoMethodError
        lying = Object.new
        lying.define_singleton_method(:respond_to?) { |m, _ = false| m == :to_io || m == :to_str || super(m) }
        assert_raise(TypeError) { FileTest.exist?(lying) }

        # BasicObject with valid / invalid / missing to_io
        bo_ok = Class.new(BasicObject) { define_method(:to_io) { f } }.new
        assert FileTest.exist?(bo_ok)
        assert_equal 3, FileTest.size(bo_ok)
        bo_bad = Class.new(BasicObject) { define_method(:to_io) { "nope" } }.new
        assert_raise(TypeError) { FileTest.exist?(bo_bad) }
        assert_raise(TypeError) { FileTest.exist?(BasicObject.new) }

        # SystemCallError raised during #to_io / #to_path must propagate, not be swallowed
        raising_io = Object.new
        raising_io.define_singleton_method(:to_io) { raise Errno::EACCES, "from to_io" }
        %i[exist? zero? empty? size? owned? grpowned?].each do |m|
          assert_raise(Errno::EACCES) { FileTest.send(m, raising_io) }
        end
        assert_raise(Errno::EACCES) { FileTest.identical?(raising_io, path) }

        # to_io takes precedence over to_path when non-nil
        both = Object.new
        both.define_singleton_method(:to_io) { f }
        both.define_singleton_method(:to_path) { File.join(dir, "nope") }
        assert FileTest.exist?(both)

        # to_io returning nil falls back to to_path
        nil_to_io = Object.new
        nil_to_io.define_singleton_method(:to_io) { nil }
        nil_to_io.define_singleton_method(:to_path) { path }
        assert FileTest.exist?(nil_to_io)

        # to_io returning non-IO raises TypeError
        bad_to_io = Object.new
        bad_to_io.define_singleton_method(:to_io) { "not an io" }
        assert_raise(TypeError) { FileTest.exist?(bad_to_io) }
      end

      closed = File.open(path)
      closed.close
      %i[
        blockdev? chardev? directory? empty? exist? file? grpowned?
        owned? pipe? setgid? setuid? size size? socket? sticky?
        world_readable? world_writable? zero?
      ].each do |m|
        assert_raise(IOError) { FileTest.send(m, closed) }
      end
      assert_raise(IOError) { FileTest.identical?(closed, path) }
      # Path-only predicates and File::Stat.new use File#to_path even when closed
      assert FileTest.readable?(closed)
      refute FileTest.symlink?(closed)
      assert_equal 3, File::Stat.new(closed).size

      r, w = IO.pipe
      begin
        assert FileTest.pipe?(r)
        assert FileTest.zero?(r)
        assert FileTest.empty?(r)
        assert_equal 0, FileTest.size(r)
        assert_nil FileTest.size?(r)
        assert_raise(TypeError) { FileTest.readable?(r) }
        assert_raise(TypeError) { File::Stat.new(r) }
      ensure
        r.close
        w.close
      end
    end
  end

  def test_filetest_constant_shadowing
    shadow = Module.new { def self.exist?(_); :shadowed; end }
    FileTest.const_set(:File, shadow)
    begin
      assert_equal true, FileTest.exist?(Dir.tmpdir)
    ensure
      FileTest.send(:remove_const, :File)
    end
  end

  def test_missing_null_bytes_overlong_paths_and_kernel_test
    missing = File.join(Dir.tmpdir, "zruby-filetest-missing-#{$$}")
    refute FileTest.exist?(missing)
    refute FileTest.zero?(missing)
    refute FileTest.empty?(missing)
    assert_nil FileTest.size?(missing)
    refute FileTest.owned?(missing)
    refute FileTest.grpowned?(missing)
    refute FileTest.identical?(missing, 123)
    assert_raise(TypeError) { FileTest.identical?(123, missing) }
    assert_raise(Errno::ENOENT) { FileTest.size(missing) }

    %i[exist? zero? owned? readable? symlink?].each do |m|
      assert_raise(ArgumentError) { FileTest.send(m, "a\0b") }
    end

    long_path = "a" * 5000
    refute FileTest.exist?(long_path)
    refute FileTest.zero?(long_path)
    assert_nil FileTest.size?(long_path)
    refute FileTest.owned?(long_path)
    refute FileTest.readable?(long_path)
    assert_raise(Errno::ENAMETOOLONG) { FileTest.size(long_path) }

    r, w = IO.pipe
    begin
      assert test("p", r)
      refute test("b", r)
      refute test("c", r)
      refute test("u", r)
      refute test("g", r)
      refute test("k", r)
      assert test("z", r)
      assert_nil test("s", r)
      assert test("O", r)
      assert test("-", r, r)
      refute test("O", missing)
      refute test("-", missing, missing)
      refute test("=", missing, missing)
      refute test("<", missing, missing)
      refute test(">", missing, missing)
      assert_raise(TypeError) { test("-", missing, 123) }
      assert_raise(TypeError) { test("=", missing, 123) }
    ensure
      r.close
      w.close
    end
  end
end
