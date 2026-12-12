# Minimal stand-in for the unmaintained rake-progressbar gem (0.0.5 calls File.exists?, removed in Ruby 3.2).
# Provides the subset used by lib/tasks: new(total), #inc, #finished.
class RakeProgressbar
  def initialize(total, io: $stdout)
    @total   = total.to_i
    @count   = 0
    @percent = -1
    @started = Time.now
    @io      = io
  end

  def inc
    @count += 1
    percent = @total.positive? ? (@count * 100 / @total) : 100
    return if percent == @percent

    @percent = percent
    @io.print("\r#{percent}% (#{@count}/#{@total})")
    @io.flush
  end

  def finished(*)
    @io.print("\nFinished in #{(Time.now - @started).round(1)}s\n")
    @io.flush
  end
end
