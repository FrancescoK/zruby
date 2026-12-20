# frozen_string_literal: true

require_relative "../../helper"
require "tmpdir"

class TestKernelWarnUplevel < ZRuby::TestCase
  def deprecated n = 1
    warn "use X instead", uplevel: n
  end

  def test_warn_uplevel_skips_internal_frames
    base = __LINE__ + 7
    assert_warning(
      "#{__FILE__}:#{base + 0}: warning: use X instead\n",
      "#{__FILE__}:#{base + 1}: warning: use X instead\n",
      "#{__FILE__}:#{base + 2}: warning: use X instead\n",
      "#{__FILE__}:#{base + 3}: warning: use X instead\n",
    ) do
      deprecated
      tap(&:deprecated)
      tap { deprecated(2) }
      eval "tap(&:deprecated)", nil, "<internal:should-be-skipped>"
    end
  end

  def test_warn_uplevel_skips_rubygems_require
    require "rubygems"
    Dir.mktmpdir do |dir|
      file = File.join(dir, "warner.rb")
      File.write file, "warn 'from-required', uplevel: 1\n"
      line = __LINE__ + 2
      assert_warning("#{__FILE__}:#{line}: warning: from-required\n") do
        require file
      end
    end
  end

  def test_builtin_warnings_report_caller_line
    base = __LINE__ + 5
    assert_warning(
      "#{__FILE__}:#{base + 0}: warning: flags ignored\n",
      "#{__FILE__}:#{base + 1}: warning: block supersedes default value argument\n",
    ) do
      Regexp.linear_time?(/x/, 1)
      ENV.fetch("ZRUBY_MISSING_KEY_FOR_WARN_TEST", "default") { "block" }
    end
  end
end
