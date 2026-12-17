# frozen_string_literal: true

require_relative "../../helper"
require "tmpdir"

script_binding = binding

class TestMain < ZRuby::TestCase
  class MyModule < Module; end

  def with_file code
    Dir.mktmpdir "zruby-main-test" do |dir|
      path = File.join(dir, "fixture.rb")
      File.write path, code
      yield path, dir
    end
  end

  def test_main_singleton_methods
    main = TOPLEVEL_BINDING.receiver
    assert_equal "main", main.to_s
    assert_equal "main", main.inspect
    assert main.public_methods(false).include?(:to_s)
    assert main.public_methods(false).include?(:inspect)
    %i[define_method include private public ruby2_keywords using].each do |m|
      assert main.private_methods(false).include?(m)
    end
    assert_equal(-1, main.method(:define_method).arity)
    assert_equal [[:rest]], main.method(:define_method).parameters
    assert_nil main.method(:define_method).source_location
  end

  def test_define_method_in_toplevel_and_script_binding
    begin
      ret = eval("define_method(:zruby_main_dm_top) { :top }", TOPLEVEL_BINDING)
      assert_equal :zruby_main_dm_top, ret
      assert Object.public_method_defined?(:zruby_main_dm_top)
      assert_equal :top, Object.new.zruby_main_dm_top

      ret2 = eval("define_method('zruby_main_dm_script') { :script }", SCRIPT_BINDING)
      assert_equal :zruby_main_dm_script, ret2
      assert Object.public_method_defined?(:zruby_main_dm_script)
      assert_equal :script, Object.new.zruby_main_dm_script
    ensure
      Object.send :remove_method, :zruby_main_dm_top if Object.method_defined?(:zruby_main_dm_top) || Object.private_method_defined?(:zruby_main_dm_top)
      Object.send :remove_method, :zruby_main_dm_script if Object.method_defined?(:zruby_main_dm_script) || Object.private_method_defined?(:zruby_main_dm_script)
    end
  end

  def test_define_method_captures_outer_locals_and_accepts_callables
    main = TOPLEVEL_BINDING.receiver
    src_mod = Module.new { def helper_fn = :from_method }
    um = src_mod.instance_method(:helper_fn)
    to_str_name = Object.new
    def to_str_name.to_str = "zruby_main_dm_tostr"
    captured = :captured_local

    begin
      assert_equal :zruby_main_dm_cap, main.send(:define_method, :zruby_main_dm_cap) { captured }
      assert_equal :captured_local, Object.new.zruby_main_dm_cap

      p_body = proc { :from_proc }
      assert_equal :zruby_main_dm_proc, main.send(:define_method, :zruby_main_dm_proc, p_body) { :from_block }
      assert_equal :from_proc, Object.new.zruby_main_dm_proc

      assert_equal :zruby_main_dm_um, main.send(:define_method, :zruby_main_dm_um, um)
      assert_equal :from_method, Object.new.zruby_main_dm_um

      assert_equal :zruby_main_dm_tostr, main.send(:define_method, to_str_name) { :from_tostr }
      assert_equal :from_tostr, Object.new.zruby_main_dm_tostr
    ensure
      %i[zruby_main_dm_cap zruby_main_dm_proc zruby_main_dm_um zruby_main_dm_tostr].each do |m|
        Object.send :remove_method, m if Object.method_defined?(m) || Object.private_method_defined?(m)
      end
    end
  end

  def test_define_method_errors
    main = TOPLEVEL_BINDING.receiver
    assert_raise(ArgumentError) { main.send :define_method }
    assert_raise(ArgumentError) { main.send :define_method, :zruby_unused_a, proc {}, :extra }
    assert_raise(ArgumentError) { main.send :define_method, :zruby_unused_b }
    assert_raise(TypeError) { main.send :define_method, :zruby_unused_c, nil }
    assert_raise(TypeError) { main.send :define_method, :zruby_unused_d, 123 }
  end

  def test_define_method_in_child_ractor
    with_file "define_method(:zruby_ractor_dm) { :from_ractor }\nraise 'bad' unless zruby_ractor_dm == :from_ractor" do |path, _|
      assert_equal true, Ractor.new(path) { |p| load p, true }.value
    end
  end

  def test_ruby2_keywords
    main = TOPLEVEL_BINDING.receiver
    assert_raise(ArgumentError) { main.send :ruby2_keywords }
    begin
      eval "def zruby_main_r2k(*args) = args", TOPLEVEL_BINDING
      assert_nil main.send(:ruby2_keywords, :zruby_main_r2k)
    ensure
      Object.send :remove_method, :zruby_main_r2k if Object.method_defined?(:zruby_main_r2k) || Object.private_method_defined?(:zruby_main_r2k)
    end
  end

  def test_include_returns_target_module
    main = TOPLEVEL_BINDING.receiver
    mod = Module.new
    assert_same Object, main.send(:include, mod)
    assert Object.ancestors.include?(mod)
  end

  def test_wrapped_load_with_true_and_truthy_non_module
    main = TOPLEVEL_BINDING.receiver
    code = <<~RUBY
      $zruby_wrap_res = [String, Module.nesting, self]
      WRAP_ONLY_CONST = 42
      def wrap_only_method = :wrapped
    RUBY

    [true, 123, Class.new].each do |wrap_arg|
      with_file code do |path, _|
        $zruby_wrap_res = nil
        assert_equal true, load(path, wrap_arg)
        str_cls, nesting, top = $zruby_wrap_res
        assert_same String, str_cls
        assert_equal 1, nesting.size
        wrapper = nesting[0]
        assert_instance_of Module, wrapper
        assert_nil wrapper.name
        refute Object.const_defined?(:WRAP_ONLY_CONST, false)
        assert wrapper.const_defined?(:WRAP_ONLY_CONST, false)
        assert_equal 42, wrapper.const_get(:WRAP_ONLY_CONST)
        assert wrapper.private_method_defined?(:wrap_only_method)
        refute Object.private_method_defined?(:wrap_only_method)

        assert_equal "main", top.to_s
        assert_equal "main", top.inspect
        assert_instance_of Object, top
        refute_same main, top
        assert_same top.singleton_class, top.method(:to_s).owner
        assert_same wrapper, top.singleton_class.ancestors[1]
      end
    end
  ensure
    $zruby_wrap_res = nil
  end

  def test_wrapped_load_with_module_and_module_subclass
    inc_mod = Module.new { def from_wrapped_inc = :inc_ok }
    Object.const_set :ZRUBY_TEST_INC_MOD, inc_mod

    code = <<~RUBY
      $zruby_inc_ret = include Object::ZRUBY_TEST_INC_MOD
      $zruby_dm_ret = define_method(:wrapped_dm_pub) { :dm_pub }
      private
      define_method(:wrapped_dm_after_priv) { :dm_after_priv }
      def wrapped_def_priv = :def_priv
      def wrapped_def_pub = :def_pub
      public :wrapped_def_pub
      def wrapped_r2k(*args) = args
      ruby2_keywords :wrapped_r2k
      WRAPPED_CONST = :hello
    RUBY

    [Module.new, MyModule.new].each do |mod|
      with_file code do |path, _|
        assert_equal true, load(path, mod)
        assert_same mod, $zruby_inc_ret
        assert_equal :wrapped_dm_pub, $zruby_dm_ret
        assert mod.ancestors.include?(inc_mod)
        refute Object.ancestors.include?(inc_mod)

        assert mod.public_method_defined?(:wrapped_dm_pub)
        assert mod.public_method_defined?(:wrapped_dm_after_priv)
        refute Object.method_defined?(:wrapped_dm_pub)
        refute Object.method_defined?(:wrapped_dm_after_priv)

        assert mod.private_method_defined?(:wrapped_def_priv)
        assert mod.public_method_defined?(:wrapped_def_pub)
        refute Object.private_method_defined?(:wrapped_def_priv)
        refute Object.method_defined?(:wrapped_def_pub)

        assert_equal :hello, mod::WRAPPED_CONST
        refute Object.const_defined?(:WRAPPED_CONST, false)

        obj = Object.new
        obj.extend mod
        assert_equal :inc_ok, obj.from_wrapped_inc
        assert_equal :dm_pub, obj.wrapped_dm_pub
        assert_equal :dm_after_priv, obj.wrapped_dm_after_priv
        assert_equal :def_pub, obj.wrapped_def_pub
        assert_equal :def_priv, obj.send(:wrapped_def_priv)
      end
    end
  ensure
    Object.send :remove_const, :ZRUBY_TEST_INC_MOD if Object.const_defined?(:ZRUBY_TEST_INC_MOD, false)
    $zruby_inc_ret = nil
    $zruby_dm_ret = nil
  end

  def test_wrapped_load_rejects_refinement_module_before_compile
    ref = nil
    Module.new { ref = refine(String) {} }
    with_file "X = 1" do |path, _|
      assert_raise(ArgumentError) { load path, ref }
    end
    with_file "def (broken syntax" do |path, _|
      assert_raise(ArgumentError) { load path, ref }
    end
    assert_raise(LoadError) { load "/nonexistent_zruby_test_ext.bundle", ref }
    assert_raise(LoadError) { load "/nonexistent_zruby_test_ext.so", ref }
  end

  def test_wrapped_load_ignores_overridden_main_clone
    main = TOPLEVEL_BINDING.receiver
    main.define_singleton_method(:clone) { raise "hijacked clone" }
    with_file "$zruby_clone_test = self.to_s" do |path, _|
      assert_equal true, load(path, true)
      assert_equal "main", $zruby_clone_test
    end
  ensure
    main.singleton_class.send :remove_method, :clone if main.singleton_class.method_defined?(:clone, false)
    $zruby_clone_test = nil
  end

  def test_nested_wrapped_load_unwrapped_load_and_require
    Dir.mktmpdir "zruby-main-nested" do |dir|
      req_path = File.join(dir, "req.rb")
      unw_path = File.join(dir, "unw.rb")
      inw_path = File.join(dir, "inw.rb")
      out_path = File.join(dir, "out.rb")

      File.write req_path, "ZRUBY_REQ_IN_WRAP = :req; $zruby_req_nest = Module.nesting"
      File.write unw_path, "UNW_IN_WRAP = :unw; $zruby_unw_nest = Module.nesting; $zruby_unw_self = self"
      File.write inw_path, "INW_CONST = :inw; $zruby_inw_nest = Module.nesting"
      File.write out_path, <<~RUBY
        $zruby_out_self = self
        require #{req_path.inspect}
        load #{unw_path.inspect}
        load #{inw_path.inspect}, Object::ZRUBY_MOD_IN
        AFTER_NESTED = :after
      RUBY

      mod_out = Module.new
      mod_in = Module.new
      Object.const_set :ZRUBY_MOD_IN, mod_in
      begin
        assert_equal true, load(out_path, mod_out)

        assert_equal [], $zruby_req_nest
        assert Object.const_defined?(:ZRUBY_REQ_IN_WRAP, false)
        refute mod_out.const_defined?(:ZRUBY_REQ_IN_WRAP, false)

        assert_equal [mod_out], $zruby_unw_nest
        assert_same $zruby_out_self, $zruby_unw_self
        assert mod_out.const_defined?(:UNW_IN_WRAP, false)
        refute Object.const_defined?(:UNW_IN_WRAP, false)

        assert_equal [mod_in], $zruby_inw_nest
        assert mod_in.const_defined?(:INW_CONST, false)
        refute mod_out.const_defined?(:INW_CONST, false)

        assert mod_out.const_defined?(:AFTER_NESTED, false)
      ensure
        Object.send :remove_const, :ZRUBY_MOD_IN if Object.const_defined?(:ZRUBY_MOD_IN, false)
        Object.send :remove_const, :ZRUBY_REQ_IN_WRAP if Object.const_defined?(:ZRUBY_REQ_IN_WRAP, false)
        $LOADED_FEATURES.delete File.realpath(req_path)
        $zruby_req_nest = $zruby_unw_nest = $zruby_unw_self = $zruby_inw_nest = $zruby_out_self = nil
      end
    end
  end

  def test_wrapped_load_restores_state_on_exception
    mod = Module.new
    with_file "raise 'boom inside wrap'" do |path, _|
      err = assert_raise(RuntimeError) { load path, mod }
      assert_equal "boom inside wrap", err.message
    end
    # Wrapper state must be cleared after unwind.
    begin
      TOPLEVEL_BINDING.receiver.send(:define_method, :zruby_after_wrap_exc) { :restored }
      assert Object.public_method_defined?(:zruby_after_wrap_exc)
      refute mod.method_defined?(:zruby_after_wrap_exc)
    ensure
      Object.send :remove_method, :zruby_after_wrap_exc if Object.method_defined?(:zruby_after_wrap_exc)
    end
  end

  def test_wrapped_load_with_using
    # Use an empty module so this exercises main.using's scope checks without
    # triggering the pre-existing refinement-table GC iterator bug (#204) under -Dgc-stress.
    ref_mod = Module.new
    Object.const_set :ZRUBY_WRAP_REF, ref_mod
    with_file "$zruby_ref_out = using(Object::ZRUBY_WRAP_REF).to_s" do |path, _|
      assert_equal true, load(path, true)
      assert_equal "main", $zruby_ref_out
    end
    with_file "class Inner; TOPLEVEL_BINDING.receiver.send(:using, Object::ZRUBY_WRAP_REF); end" do |path, _|
      assert_raise(RuntimeError) { load path, true }
    end
    wrap_mod = Module.new
    Object.const_set :ZRUBY_WRAP_USING_MOD, wrap_mod
    with_file "eval('Object::ZRUBY_WRAP_USING_MOD.module_eval { TOPLEVEL_BINDING.receiver.send(:using, Object::ZRUBY_WRAP_REF) }', TOPLEVEL_BINDING)" do |path, _|
      assert_raise(RuntimeError) { load path, wrap_mod }
    end
  ensure
    Object.send :remove_const, :ZRUBY_WRAP_REF if Object.const_defined?(:ZRUBY_WRAP_REF, false)
    Object.send :remove_const, :ZRUBY_WRAP_USING_MOD if Object.const_defined?(:ZRUBY_WRAP_USING_MOD, false)
    $zruby_ref_out = nil
  end

  def test_method_owner_after_clone_and_dup
    prep = Module.new do
      def prep_fn = [:prep, super]
    end
    base = Class.new { def gone = :gone }
    c = Class.new(base) do
      prepend prep

      def foo = 1
      alias_method :foo_alias, :foo
      def prep_fn = :base
      undef_method :gone
    end
    c2 = c.dup
    assert_same c, c.instance_method(:foo).owner
    assert_same c2, c2.instance_method(:foo).owner
    assert_same c2, c2.instance_method(:foo_alias).owner
    assert_same prep, c2.instance_method(:prep_fn).owner
    assert_equal [:prep, :base], c2.new.prep_fn
    refute c2.method_defined?(:gone)

    m = Module.new { def bar = 2 }
    m2 = m.dup
    assert_same m, m.instance_method(:bar).owner
    assert_same m2, m2.instance_method(:bar).owner

    o = Object.new
    def o.baz = 3
    o2 = o.clone
    assert_same o.singleton_class, o.method(:baz).owner
    assert_same o2.singleton_class, o2.method(:baz).owner

    # Duplicating a builtin module allows undefining copied methods on the copy
    # (as stdlib Delegator does with Kernel.dup) without affecting the original.
    k = Kernel.dup
    assert_same k, k.instance_method(:to_s).owner
    k.send :undef_method, :to_s
    refute k.method_defined?(:to_s)
    assert Kernel.method_defined?(:to_s)
  end
end

TestMain::SCRIPT_BINDING = script_binding
