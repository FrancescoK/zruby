# frozen_string_literal: true

class OpenStruct
  VERSION = "0.6.3"
  InspectKey = :__inspect_key__

  #: (?untyped) -> void
  def initialize hash = nil
    @table = {}
    update_to_values!(hash) if hash
  end

  #: (untyped) -> void
  def initialize_dup orig
    super
    if @table
      @table = @table.dup
      @table.each_key { |k| new_ostruct_member!(k) }
    end
  end
  private :initialize_dup

  #: (untyped, ?freeze: bool?) -> void
  def initialize_clone orig, freeze: nil
    super
    if @table
      @table = @table.dup
      @table.freeze if freeze == true || (freeze.nil? && orig.send!(:frozen!))
    end
  end
  private :initialize_clone

  #: () -> Hash[Symbol, untyped]?
  def table
    @table
  end
  alias table! table
  protected :table!

  #: () ?{ (Symbol, untyped) -> untyped } -> Hash[untyped, untyped]?
  def to_h &block
    return nil unless @table
    if block
      @table.to_h(&block)
    else
      @table.dup
    end
  end

  #: () ?{ (Symbol, untyped) -> untyped } -> untyped
  def each_pair &block
    return to_enum!(:each_pair) { @table.size } unless block
    @table.each_pair(&block)
    self
  end

  #: (untyped) -> untyped
  def [] name
    @table[name.to_sym]
  end

  #: (untyped, untyped) -> untyped
  def []= name, value
    set_ostruct_member_value!(name, value)
  end

  #: (untyped, *untyped) -> untyped
  def dig name, *names
    begin
      name = name.to_sym
    rescue NoMethodError
      raise! TypeError, "#{name} is not a symbol nor a string"
    end
    @table.dig(name, *names)
  end

  #: (untyped) ?{ () -> untyped } -> untyped
  def delete_field name, &block
    sym = name.to_sym
    raise! FrozenError, "can't modify frozen #{class!}: #{to_s!}" if frozen!
    unless @table.key?(sym)
      return block.call if block
      raise! NameError, "no field '#{sym}' in #{to_s!}"
    end
    sc = singleton_class!
    sc.send(:remove_method, sym) if sc.method_defined?(sym, false)
    setter = :"#{sym}="
    sc.send(:remove_method, setter) if sc.method_defined?(setter, false)
    @table.delete(sym)
  end

  #: () -> self
  def freeze
    @table.freeze if @table
    super
  end

  #: (untyped) -> bool
  def == other
    return false unless OpenStruct === other
    @table == other.table!
  end

  #: (untyped) -> bool
  def eql? other
    return false unless OpenStruct === other
    @table.eql?(other.table!)
  end

  #: () -> Integer
  def hash
    @table.hash
  end

  #: () -> Hash[Symbol, untyped]?
  def marshal_dump
    @table
  end

  #: (untyped) -> void
  def encode_with coder
    @table.each_pair { |k, v| coder[k.to_s] = v }
    coder["legacy_support!"] = true if @table.size == 1 && @table.key?(:table)
  end

  #: (untyped) -> void
  def init_with coder
    @table = {}
    map = coder.map
    map = map["table"] if map.size == 1 && map["table"].is_a?(Hash)
    update_to_values!(map)
  end

  #: () -> String
  def inspect
    klass = class!
    ids = (Thread.current[InspectKey] ||= [])
    oid = object_id!
    return "#<#{klass} ...>" if ids.include?(oid)
    ids.push(oid)
    begin
      str = +"#<#{klass}"
      first = true
      @table.each_pair do |k, v|
        str << "," unless first
        first = false
        str << " #{k}=#{v.inspect}"
      end
      str << ">"
    ensure
      ids.pop
    end
  end
  alias to_s inspect

  %i[
    __id__ __send__ class clone define_singleton_method delete_field dig
    display dup each_pair encode_with enum_for extend freeze hash init_with
    inspect instance_eval instance_exec instance_variable_get
    instance_variable_set instance_variables itself marshal_dump method
    methods object_id private_methods protected_methods public_method
    public_methods public_send remove_instance_variable send singleton_class
    singleton_method singleton_methods tap then to_enum to_h to_s yield_self
  ].each do |m|
    alias_method :"#{m}!", m if method_defined?(m)
  end

  private

  alias_method :block_given!, :block_given?
  alias_method :frozen!, :frozen?
  alias_method :raise!, :raise

  #: (untyped) -> void
  def update_to_values! hash
    @table ||= {}
    hash.each_pair do |k, v|
      k = k.to_sym
      @table[k] = v
      new_ostruct_member!(k)
    end
  end

  #: (untyped) -> void
  def marshal_load x
    @table = {}
    update_to_values!(x)
  end

  #: (Symbol) -> bool
  def is_method_protected! name
    sc = singleton_class!
    return true if sc.method_defined?(name, false) || sc.private_method_defined?(name, false)
    sc.ancestors.each do |mod|
      next if mod.equal?(sc)
      if mod.equal?(OpenStruct)
        return name.end_with?("!") && (OpenStruct.method_defined?(name, false) || OpenStruct.private_method_defined?(name, false))
      end
      return true if mod.method_defined?(name, false) || mod.private_method_defined?(name, false)
    end
    false
  end

  #: (untyped) -> Symbol
  def new_ostruct_member! name
    sym = name.to_sym
    unless is_method_protected!(sym)
      getter = Ractor.shareable_proc { @table[sym] }
      setter = Ractor.shareable_proc do |x|
        raise! FrozenError, "can't modify frozen #{class!}: #{to_s!}" if frozen!
        @table[sym] = x
      end
      sc = singleton_class!
      sc.define_method(sym, &getter)
      sc.define_method(:"#{sym}=", &setter)
    end
    sym
  end

  #: (untyped, untyped) -> untyped
  def set_ostruct_member_value! name, value
    name = name.to_sym
    unless @table.key?(name)
      raise! FrozenError, "can't modify frozen #{class!}: #{to_s!}" if frozen!
      new_ostruct_member!(name)
    end
    @table[name] = value
  end

  #: (Symbol, *untyped) -> untyped
  def method_missing mid, *args
    len = args.length
    if mid.name.end_with?("=")
      if len != 1
        raise! ArgumentError, "wrong number of arguments (given #{len}, expected 1)", caller(1)
      end
      set_ostruct_member_value!(mid.name.chop, args[0])
    elsif len == 0
      @table[mid]
    else
      begin
        super
      rescue NoMethodError => err
        if (bt = err.backtrace)
          bt.shift
          err.set_backtrace(bt)
        end
        raise! err
      end
    end
  end
end
