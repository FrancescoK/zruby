require_relative "../../helper"
require "tmpdir"

class TestKernelRequire < ZRuby::TestCase
  LOADED = []

  def test_kernel_singleton_require_load_and_require_relative
    LOADED.clear
    Dir.mktmpdir do |dir|
      file = File.join(dir, "loaded.rb")
      File.write file, "TestKernelRequire::LOADED << :file\n"

      assert_equal true, Kernel.require(file)
      assert_equal false, Kernel.require(file)
      assert_equal [:file], LOADED

      assert_equal true, Kernel.load(file)
      assert_equal [:file, :file], LOADED

      sibling = File.join(dir, "sibling.rb")
      caller_file = File.join(dir, "caller.rb")
      File.write sibling, "TestKernelRequire::LOADED << :sibling\n"
      File.write caller_file, "TestKernelRequire::LOADED << Kernel.require_relative('sibling') << Kernel.require_relative('sibling')\n"

      assert_equal true, Kernel.load(caller_file)
      assert_equal [:file, :file, :sibling, true, false], LOADED
    end
  end

  def test_require_load_and_require_relative_are_module_functions
    assert_equal "constant", defined?(Gem)
    obj = Object.new

    [:require, :require_relative, :load].each do |name|
      assert Kernel.public_methods(false).include?(name), name.to_s
      assert Kernel.private_method_defined?(name, false), name.to_s
      assert Kernel.respond_to?(name), name.to_s
      assert_equal Kernel.singleton_class, Kernel.method(name).owner
      refute obj.respond_to?(name), name.to_s
      assert obj.respond_to?(name, true), name.to_s
    end

    assert_raise(NoMethodError) { obj.require "set" }
    assert_raise(NoMethodError) { obj.require_relative "helper" }
    assert_raise(NoMethodError) { obj.load __FILE__ }
  end

  def test_disable_gems_skips_rubygems_at_boot
    out = IO.popen([RbConfig.ruby, "run", "--disable-gems", "-e", "p [defined?(Gem), Kernel.public_methods(false).include?(:require)]"], &:read)
    assert_equal "[nil, true]\n", out
  end

  def test_unicode_normalize_after_requiring_rubygems
    require "rubygems"
    refute defined?(::UnicodeNormalize::REGEXP_C)

    assert Kernel.public_methods(false).include?(:require)
    assert Kernel.respond_to?(:require)
    assert_equal "é", "e\u0301".unicode_normalize(:nfc)
    refute "e\u0301".unicode_normalized?(:nfc)
    assert "é".unicode_normalized?(:nfc)
  end
end
