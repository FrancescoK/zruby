# -*- ruby -*-

# Used by tool/stale_tags/main.rb, which runs one spec file, `fails` examples
# included, and reads back the `fails` tags that no longer apply.
load File.expand_path('zruby.mspec', __dir__)

class StaleTagAction
  EVENTS = [:load, :before, :passed, :exception, :after, :unload, :finish]

  def register
    EVENTS.each { |event| MSpec.register event, self }
  end

  def load
    # A tag with a comment, `fails(reason):`, is there on purpose.
    @tagged = MSpec.read_tags(['fails']).reject(&:comment).map(&:description)
    @results = Hash.new { |h, k| h[k] = [] }
  end

  def before state
    @passed = false
    @raised = false
  end

  # Skipped examples never get here, so they don't count as passing.
  def passed state, block
    @passed = true
  end

  def exception state
    @raised = true
  end

  def after state
    return unless @tagged.include?(state.description)
    @results[state.description] << (@passed && !@raised)
  end

  # Examples can share a description, and then they share the tag too.
  def unload
    @results.each do |description, results|
      puts "STALE #{SpecTag.new.escape(description)}" if results.all?
    end
  end

  def finish
    puts "FINISHED"
  end
end

class MSpecScript
  set :formatter, false

  def custom_register
    StaleTagAction.new.register
  end
end
