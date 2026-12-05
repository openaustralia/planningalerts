# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: application_versions
#
#  id                  :bigint           not null, primary key
#  address             :text             not null
#  comment_authority   :string
#  comment_email       :string
#  comment_url         :string(1024)
#  current             :boolean          not null
#  date_received       :date
#  date_scraped        :datetime         not null
#  description         :text             not null
#  info_url            :string(1024)     default(""), not null
#  lat                 :float
#  lng                 :float
#  lonlat              :geography        point, 4326
#  on_notice_from      :date
#  on_notice_to        :date
#  postcode            :string(4)
#  state               :string(10)
#  suburb              :string(50)
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  application_id      :integer          not null
#  previous_version_id :bigint
#
# Indexes
#
#  index_application_versions_on_application_id                (application_id)
#  index_application_versions_on_date_scraped                  (date_scraped)
#  index_application_versions_on_lat_and_lng_and_date_scraped  (lat,lng,date_scraped)
#  index_application_versions_on_postcode                      (postcode)
#  index_application_versions_on_previous_version_id           (previous_version_id)
#  index_application_versions_on_state                         (state)
#  index_application_versions_on_suburb                        (suburb)
#
# Foreign Keys
#
#  fk_rails_...  (application_id => applications.id)
#  fk_rails_...  (previous_version_id => application_versions.id)
#
class ApplicationVersion < ApplicationRecord
  extend T::Sig

  belongs_to :application
  belongs_to :previous_version, class_name: "ApplicationVersion", optional: true

  validates :current, uniqueness: { scope: :application_id }, if: :current

  sig { returns(T::Hash[String, T.untyped]) }
  def data_attributes
    attributes.except(
      "id", "created_at", "updated_at", "application_id",
      "previous_version_id", "current"
    )
  end

  sig { returns(T::Hash[String, T.untyped]) }
  def changed_data_attributes
    v = previous_version
    if v
      changed = {}
      data_attributes.each_key do |a|
        changed[a] = data_attributes[a] unless data_attributes[a] == v.data_attributes[a]
      end
      changed
    else
      # If this is the first version it's all changed!
      data_attributes
    end
  end

  sig do
    params(
      application_id: Integer,
      previous_version: T.nilable(ApplicationVersion),
      attributes: T::Hash[String, T.untyped]
    ).returns(ApplicationVersion)
  end
  def self.build_version(application_id:, previous_version:, attributes:)
    new(
      (previous_version&.data_attributes || {})
        .merge(attributes)
        .merge(
          "application_id" => application_id,
          "previous_version_id" => previous_version&.id,
          "current" => true
        )
    )
  end
end
