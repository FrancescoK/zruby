# frozen_string_literal: true

# What psych's C extension defines, loaded when psych requires `psych.so`. The
# private methods of Parser and Emitter are in `src/psych.zig`.
module Psych
  BACKEND = "libyaml"

  class Handler
  end

  class Emitter < Handler
  end

  # The numbers in `psych_parser.h`.
  class Parser
    ANY = 0
    UTF8 = 1
    UTF16LE = 2
    UTF16BE = 3

    INPUT_UNSUPPORTED = 0
    INPUT_ACCEPTED = 1

    EVENT_SYNTAX_ERROR = -1
    EVENT_STREAM_START = 1
    EVENT_STREAM_END = 2
    EVENT_DOCUMENT_START = 3
    EVENT_DOCUMENT_END = 4
    EVENT_ALIAS = 5
    EVENT_SCALAR = 6
    EVENT_SEQUENCE_START = 7
    EVENT_SEQUENCE_END = 8
    EVENT_MAPPING_START = 9
    EVENT_MAPPING_END = 10
  end

  class ClassLoader
    private

    # Raises ArgumentError for a name that is not defined, as `rb_path_to_class`
    # does.
    #: (String) -> Module
    def path2class path
      mod = Object
      seen = 0
      path.split("::", -1).each do |name|
        seen += name.length
        seen += 2 if seen < path.length
        defined = begin
          mod.const_defined?(name, false)
        rescue NameError
          false
        end
        ::Kernel.raise ArgumentError, "undefined class/module #{path[0, seen]}" unless defined
        mod = mod.const_get(name, false)
        ::Kernel.raise TypeError, "#{path} does not refer to class/module" unless Module === mod
      end
      mod
    end
  end

  module Visitors
    class Visitor
    end

    class ToRuby < Visitor
      private

      # An exception of class `klass` carrying `message`, without running
      # `klass`'s own initialize.
      #: (Class, untyped) -> Exception
      def build_exception klass, message
        exception = klass.allocate
        Exception.instance_method(:initialize).bind_call(exception, message)
        exception
      end
    end

    class YAMLTree < Visitor
    end
  end

  Primitive.rb_psych_init(self, Parser, Emitter)
end
