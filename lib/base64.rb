# frozen_string_literal: true

module Base64
  VERSION = "0.3.0"

  module_function

  #: (untyped) -> String
  def encode64 bin
    [bin].pack("m")
  end

  #: (untyped) -> String
  def decode64 str
    str.unpack1("m")
  end

  #: (untyped) -> String
  def strict_encode64 bin
    [bin].pack("m0")
  end

  #: (untyped) -> String
  def strict_decode64 str
    str.unpack1("m0")
  end

  #: (untyped, ?padding: boolish) -> String
  def urlsafe_encode64 bin, padding: true
    str = strict_encode64(bin)
    str.chomp!("==") or str.chomp!("=") unless padding
    str.tr!("+/", "-_")
    str
  end

  #: (untyped) -> String
  def urlsafe_decode64 str
    if !str.end_with?("=") && str.length % 4 != 0
      str = str.ljust((str.length + 3) & ~3, "=")
      str.tr!("-_", "+/")
    else
      str = str.tr("-_", "+/")
    end
    strict_decode64(str)
  end
end
