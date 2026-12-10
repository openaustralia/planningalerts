# typed: strict
# frozen_string_literal: true

module Admin
  # Google links for a state and postcode, e.g. "NSW 2110". Only the state and postcode are sent. See #2412.
  module UncoveredAlertsHelper
    extend T::Sig

    # "postcode" makes Google outline the postcode area. "postcode region" shows only the main suburb.
    sig { params(state_and_postcode: String).returns(String) }
    def google_maps_postcode_url(state_and_postcode)
      "https://www.google.com/maps/search/?#{{ api: 1, query: "#{state_and_postcode} postcode, Australia" }.to_query}"
    end

    # "local council" finds which council it is. "development applications" finds DA listings, ours included.
    sig { params(state_and_postcode: String).returns(String) }
    def google_council_search_url(state_and_postcode)
      "https://www.google.com/search?#{{ q: "#{state_and_postcode} postcode local council" }.to_query}"
    end
  end
end
