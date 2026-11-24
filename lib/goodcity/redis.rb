require 'redis'

module Goodcity
  class Redis < ::Redis
    def initialize(options = {})
      # protocol: 2 keeps RESP2 replies (redis-rb 6 defaults to RESP3 via HELLO 3, which also needs Redis >= 6)
      opts = { url: ENV['REDIS_URL'] || 'redis://localhost:6379', protocol: 2 }
      super(opts.merge(options))
    end
  end
end
