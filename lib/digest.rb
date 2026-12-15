# frozen_string_literal: true

module Digest
  module Instance
    def update(str)
      raise "#{self.class} does not implement update()"
    end
    alias_method :<<, :update

    def reset
      raise "#{self.class} does not implement reset()"
    end

    def block_length
      raise "#{self.class} does not implement block_length()"
    end

    def new
      clone.reset
    end

    def digest(str = (no_str = true
                      nil))
      if no_str
        clone.send(:finish)
      else
        reset
        update(str)
        res = finish
        reset
        res
      end
    end

    def digest!
      res = finish
      reset
      res
    end

    def hexdigest(str = (no_str = true
                         nil))
      Digest.hexencode(no_str ? digest : digest(str))
    end
    alias_method :to_s, :hexdigest

    def hexdigest!
      Digest.hexencode(digest!)
    end

    def digest_length
      digest.bytesize
    end
    alias_method :size, :digest_length
    alias_method :length, :digest_length

    def file(name)
      File.open(name, "rb") do |f|
        buf = +""
        while f.read(16384, buf)
          update(buf)
        end
      end
      self
    end

    def base64digest(str = nil)
      ZRuby::OpenSSL.__base64_encode(str ? digest(str) : digest)
    end

    def base64digest!
      ZRuby::OpenSSL.__base64_encode(digest!)
    end

    def ==(other)
      if other.is_a?(Digest::Instance)
        digest == other.digest
      else
        s = String.try_convert(other)
        return false unless s
        hexdigest == s
      end
    end

    def inspect
      "#<#{self.class}: #{hexdigest}>"
    end

    private

    def finish
      raise "#{self.class} does not implement finish()"
    end
  end

  class Class
    include Instance

    def self.digest(str, *args)
      raise TypeError, "no implicit conversion of nil into String" if nil.equal?(str)
      new(*args).digest(str)
    end

    def self.hexdigest(str, *args)
      Digest.hexencode(digest(str, *args))
    end

    def self.file(name, *args)
      new(*args).file(name)
    end

    def self.base64digest(str, *args)
      ZRuby::OpenSSL.__base64_encode(digest(str, *args))
    end
  end

  ZRuby::OpenSSL::Digest.include(Instance)
  ZRuby::OpenSSL::Digest.singleton_class.class_eval do
    def file(name, *args)
      new(*args).file(name)
    end
  end

  MD5 = ZRuby::OpenSSL::Digest::MD5
  SHA1 = ZRuby::OpenSSL::Digest::SHA1
  SHA224 = ZRuby::OpenSSL::Digest::SHA224
  SHA256 = ZRuby::OpenSSL::Digest::SHA256
  SHA384 = ZRuby::OpenSSL::Digest::SHA384
  SHA512 = ZRuby::OpenSSL::Digest::SHA512

  class SHA2 < Class
    def initialize(bitlen = 256)
      @sha2 = case bitlen
      when 256 then SHA256.new
      when 384 then SHA384.new
      when 512 then SHA512.new
      else raise ArgumentError, "unsupported bit length: #{bitlen.inspect}"
      end
      @bitlen = bitlen
    end

    def initialize_copy(orig)
      super
      @sha2 = orig.instance_variable_get(:@sha2).clone
    end

    def reset
      @sha2.reset
      self
    end

    def update(str)
      @sha2.update(str)
      self
    end
    alias_method :<<, :update

    def digest(data = (no_data = true
                       nil))
      no_data ? @sha2.digest : @sha2.digest(data)
    end

    def digest!
      @sha2.digest!
    end

    def hexdigest(data = (no_data = true
                          nil))
      no_data ? @sha2.hexdigest : @sha2.hexdigest(data)
    end
    alias_method :to_s, :hexdigest

    def hexdigest!
      @sha2.hexdigest!
    end

    def block_length
      @sha2.block_length
    end

    def digest_length
      @sha2.digest_length
    end
    alias_method :size, :digest_length
    alias_method :length, :digest_length

    def inspect
      "#<#{self.class}:#{@bitlen} #{hexdigest}>"
    end

    private

    def finish
      @sha2.send(:finish)
    end
  end

  def self.hexencode(str)
    ZRuby::OpenSSL.__hex_encode(ZRuby::OpenSSL.__coerce_str(str))
  end
end

def Digest(name)
  Digest.const_get(name)
end
