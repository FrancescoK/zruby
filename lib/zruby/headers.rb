# frozen_string_literal: true

module ZRuby
  module Headers
    def self.cache_roots
      roots = []
      if (xdg = ENV["XDG_CACHE_HOME"]) && !xdg.empty?
        roots << File.join(xdg, "zruby")
      elsif (home = ENV["HOME"]) && !home.empty?
        roots << File.join(home, ".cache", "zruby")
      end
      require "tmpdir"
      roots << File.join(Dir.tmpdir, "zruby-#{Process.uid}")
      roots.uniq
    end

    def self.safe_dir? path
      st = File.lstat(path)
      st.directory? && st.owned? && (st.mode & 0o022) == 0
    rescue Errno::ENOENT
      false
    end

    def self.extract_into root
      require "zruby/headers_data"
      dir = File.join(root, "include-#{RUBY_REVISION}-#{DIGEST}")
      sentinel = File.join(dir, "ruby/ruby.h")
      if File.symlink?(root) || File.exist?(root)
        raise Errno::EACCES, "unsafe cache directory: #{root}" unless safe_dir?(root)
      end
      if File.exist?(sentinel) && safe_dir?(dir)
        return dir
      end

      require "fileutils"
      FileUtils.mkdir_p(root, mode: 0o700)
      raise Errno::EACCES, "unsafe cache directory: #{root}" unless safe_dir?(root)
      staging = "#{dir}.tmp.#{Process.pid}"
      FileUtils.rm_rf(staging)
      begin
        FILES.each do |rel, content|
          dst = File.join(staging, rel)
          FileUtils.mkdir_p(File.dirname(dst), mode: 0o700)
          File.binwrite(dst, content)
        end
        File.chmod(0o700, staging)
        begin
          File.rename(staging, dir)
        rescue Errno::EEXIST, Errno::ENOTEMPTY, Errno::EACCES
          raise unless File.exist?(sentinel) && safe_dir?(dir)
        end
      ensure
        FileUtils.rm_rf(staging) if File.exist?(staging)
      end
      dir
    end

    def self.ensure_extracted
      last_err = nil
      cache_roots.each do |root|
        return extract_into(root)
      rescue Errno::EACCES, Errno::EROFS, Errno::ENOENT => e
        last_err = e
      end
      raise last_err
    end

    def self.configure_rbconfig
      hdrdir = RbConfig::CONFIG["rubyhdrdir"]
      return hdrdir if hdrdir && File.exist?(File.join(hdrdir, "ruby/ruby.h"))

      dir = ensure_extracted
      %w[rubyhdrdir rubyarchhdrdir hdrdir].each do |key|
        RbConfig::CONFIG[key] = dir.dup
        RbConfig::MAKEFILE_CONFIG[key] = dir.dup
      end
      dir
    end
  end
end
