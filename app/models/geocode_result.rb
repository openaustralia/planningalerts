# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: geocode_results
#
#  id               :bigint           not null, primary key
#  full_address     :string
#  geocoder         :string           default(""), not null
#  lat              :float
#  lng              :float
#  postcode         :string
#  state            :string
#  suburb           :string
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  geocode_query_id :bigint           not null
#
# Indexes
#
#  index_geocode_results_on_geocode_query_id  (geocode_query_id)
#
# Foreign Keys
#
#  fk_rails_...  (geocode_query_id => geocode_queries.id)
#
class GeocodeResult < ApplicationRecord
  extend T::Sig

  belongs_to :geocode_query

  sig { returns(T.nilable(Location)) }
  def location
    Location.build(lat:, lng:)
  end
end
