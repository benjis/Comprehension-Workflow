# frozen_string_literal: true

module WalkthroughFixture
  module StockReservation
    def self.reserve(available_units:, requested_units:)
      raise ArgumentError, 'Request at least one unit' unless requested_units.positive?

      if requested_units <= available_units
        { status: :reserved, available_units: available_units - requested_units }
      else
        { status: :insufficient_stock, available_units: available_units }
      end
    end
  end
end
