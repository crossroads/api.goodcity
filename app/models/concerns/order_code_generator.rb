# frozen_string_literal: true

# Generate Order Code
module OrderCodeGenerator
  extend ActiveSupport::Concern

  included do
    def self.generate_next_code_for(detail_type)
      code = Generator.generate(detail_type)
      prefix = Generator.prefix_for(detail_type)
      "#{prefix}#{code.to_s.rjust(5, '0')}"
    end
  end

  class Generator

    def self.prefix_for(detail_type)
      return 'GC-' if detail_type == Order::DetailType::GOODCITY
      return 'S' if detail_type == Order::DetailType::SHIPMENT
      return 'S' if detail_type == Order::DetailType::REMOTESHIPMENT
      return 'C' if detail_type == Order::DetailType::CARRYOUT
      raise Goodcity::DetailTypeNotAllowed
    end

    def self.generate(detail_type)
      # SHIPMENT and REMOTESHIPMENT need to be considered together
      # this ensures generate_next_code returns the next incremental code for either
      order_type_filter = if [Order::DetailType::SHIPMENT, Order::DetailType::REMOTESHIPMENT].include?(detail_type)
        [Order::DetailType::SHIPMENT, Order::DetailType::REMOTESHIPMENT]
      else
        detail_type
      end
      # 1-based start of the numeric suffix. Interpolated, not bound: since Rails 7.2 a `?` placeholder reaches
      # PostgreSQL as an untyped bind parameter, and SUBSTRING(text, unknown) then resolves to the regex form
      # substring(text, pattern), so MAX() silently returned the wrong value and codes were reused.
      # Derived from fixed prefixes only, never user input. (Same fix as Ben Tillman's upgrade/rails-8.1.)
      start = Integer(self.prefix_for(detail_type).length + 1)
      result = Order.where(detail_type: order_type_filter).
        where(Arel.sql("SUBSTRING(orders.code, #{start}) ~ '^[0-9]+$'")).
        maximum(Arel.sql("CAST(SUBSTRING(orders.code, #{start}) AS INTEGER)"))
      (result || 0) + 1
    end

  end
end
