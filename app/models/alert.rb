# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: alerts
#
#  id                                                                                       :integer          not null, primary key
#  address                                                                                  :string(120)      default(""), not null
#  last_delivered_at                                                                        :datetime
#  last_delivered_successfully                                                              :boolean
#  last_processed                                                                           :datetime
#  last_sent                                                                                :datetime
#  lat                                                                                      :float            not null
#  lng                                                                                      :float            not null
#  lonlat                                                                                   :geography        point, 4326
#  radius_meters                                                                            :integer          not null
#  signup_ip(IP the alert was created from. Nulled out by ExpireSignupIpsJob after 90 days) :string
#  unsubscribed                                                                             :boolean          default(FALSE), not null
#  unsubscribed_at                                                                          :datetime
#  unsubscribed_by                                                                          :string
#  created_at                                                                               :datetime
#  updated_at                                                                               :datetime
#  confirm_id                                                                               :string(20)
#  user_id                                                                                  :integer          not null
#
# Indexes
#
#  fk_rails_d4053234e7                         (user_id)
#  index_alerts_on_lonlat                      (lonlat) USING gist
#  index_alerts_on_user_id_and_address_active  (user_id,address) UNIQUE WHERE (unsubscribed = false)
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
class Alert < ApplicationRecord
  extend T::Sig

  belongs_to :user

  DEFAULT_RADIUS = 2000

  # This sets the allowable alert radii as well as human readable names for them
  # The default alert radius is the largest size
  RADIUS_DESCRIPTIONS = T.let(
    { 200 => "street", 800 => "neighbourhood", DEFAULT_RADIUS => "suburb" }.freeze,
    T::Hash[Integer, String]
  )

  VALID_RADIUS_METERS_VALUES = T.let(RADIUS_DESCRIPTIONS.keys.freeze, T::Array[Integer])

  validates :radius_meters, numericality: { greater_than: 0 }
  validates :radius_meters, inclusion: { in: VALID_RADIUS_METERS_VALUES }
  validate :validate_address
  # We want to make sure that a certain user can't have multiple alerts for the same address.
  # We also need to allow there to be multiple unsubscribed alerts with the
  # same address to allow people to do multiple rounds of subscribing and unsubscribing.
  # The partial unique index on the alerts table is what actually guarantees this. This
  # validation is here to give a friendly error message when someone signs up again, so it
  # only needs to run on create. Running it on every save meant that updating something
  # unrelated, like a delivery timestamp, failed whenever a duplicate already existed.
  validates :address, uniqueness: { scope: %i[user_id unsubscribed] }, unless: :unsubscribed?, on: :create
  validates :address, presence: true

  before_validation :geocode_from_address, unless: :geocoded?
  before_create :set_confirm_info

  # An active authority whose boundary covers the alert's point, set by UpdateAlertAuthoritiesService.
  # Null with no authority_checked_at means not looked up yet, null with a time means none covers it.
  belongs_to :authority, optional: true

  scope(:active, -> { where(unsubscribed: false) })
  scope(:in_past_week, -> { where("created_at > ?", 7.days.ago) })

  # Never looked up, or not since the area an authority covers changed
  scope(:needing_authority_check, lambda {
    active.where(<<~SQL.squish)
      authority_checked_at IS NULL
      OR (authority_id IS NULL
          AND authority_checked_at < (SELECT MAX(coverage_changed_at) FROM authorities))
      OR (authority_id IS NOT NULL
          AND authority_checked_at < (SELECT coverage_changed_at FROM authorities WHERE authorities.id = alerts.authority_id))
    SQL
  })

  delegate :email, to: :user

  # lat and lng are only populated on save (where they are stored as not null).
  # so they start off being nil. We're just overriding the type signature here.
  # TODO: #2164 Move geocoding to a service so that these never have to be nil
  sig { returns(T.nilable(Float)) }
  def lat
    self[:lat]
  end

  sig { returns(T.nilable(Float)) }
  def lng
    self [:lng]
  end

  sig { params(loc: T.nilable(Location)).void }
  def location=(loc)
    return unless loc

    self.lat = loc.lat
    self.lng = loc.lng
    # TODO: #2164 Can we get the factory from the database info instead?
    factory = RGeo::Geographic.spherical_factory(srid: 4326)
    self.lonlat = factory.point(loc.lng, loc.lat)
  end

  sig { returns(T::Boolean) }
  def geocoded?
    location.present?
  end

  # Saves the alert, turning a duplicate rejected by the database into the same
  # friendly error the uniqueness validation gives. Needed because two requests
  # creating the same alert at the same moment can both get past the validation.
  sig { returns(T::Boolean) }
  def save_unless_duplicate
    save
  rescue ActiveRecord::RecordNotUnique
    errors.add(:address, :taken)
    false
  end

  sig { void }
  def unsubscribe!
    unsubscribe_with_reason!(nil)
  end

  sig { void }
  def unsubscribe_by_bounce!
    unsubscribe_with_reason!("bounce")
  end

  sig { params(reason: T.nilable(String)).void }
  def unsubscribe_with_reason!(reason)
    update!(unsubscribed: true, unsubscribed_at: Time.zone.now, unsubscribed_by: reason)
  end

  sig { returns(T.nilable(Location)) }
  def location
    Location.build(lat:, lng:)
  end

  # Applications that have been initially scraped since the last time the user was sent an alert
  # If the application is updated (with a more recent date_scraped) it will not
  # be included with the results.
  sig { returns(T.untyped) }
  def recent_new_applications
    point = RGeo::Geographic.spherical_factory.point(lng, lat)
    result = Application.visible.where("ST_DWithin(lonlat, ?, ?)", point.to_s, radius_meters)
    result.where("first_date_scraped > ?", cutoff_time)
          .reorder("first_date_scraped DESC")
  end

  # Applications in the area of interest which have new comments made since we were last alerted
  sig { returns(T.untyped) }
  def applications_with_new_comments
    point = RGeo::Geographic.spherical_factory.point(lng, lat)
    result = Application.visible.where("ST_DWithin(lonlat, ?, ?)", point.to_s, radius_meters)
    result.reorder(first_date_scraped: :desc)
          .joins(:comments)
          .where("comments.published_at > ?", cutoff_time)
          .where("comments.hidden" => false)
          .distinct
  end

  sig { returns(T::Array[Comment]) }
  def new_comments
    comments = T.let([], T::Array[Comment])
    # Doing this in this roundabout way because I'm not sure how to use "near" together with joins
    applications_with_new_comments.each do |application|
      comments += application.comments.visible.where("comments.published_at > ?", cutoff_time)
    end
    comments
  end

  sig { returns(T.any(ActiveSupport::TimeWithZone, Date)) }
  def cutoff_time
    last_sent || Date.yesterday
  end

  sig { returns(Float) }
  def radius_km
    radius_meters / 1000.0
  end

  sig { void }
  def geocode_from_address
    geocode_result = GoogleGeocodeService.call(address:, key: Rails.configuration.x.google_maps.server_key)
    @geocode_result = T.let(geocode_result, T.nilable(GeocoderResults))

    r = T.must(@geocode_result)
    top = r.top
    # rubocop:disable Rails/RedundantActiveRecordAllMethod
    return if top.nil? || r.all.many?
    # rubocop:enable Rails/RedundantActiveRecordAllMethod

    self.location = top
    self.address = top.full_address
  end

  private

  sig { void }
  def validate_address
    # Only validate the street address if we used the geocoder
    return unless @geocode_result

    top = @geocode_result.top
    error = @geocode_result.error
    if top.nil?
      errors.add(:address, error) if error
    # rubocop:disable Rails/RedundantActiveRecordAllMethod
    elsif @geocode_result.all.many?
      # rubocop:enable Rails/RedundantActiveRecordAllMethod
      errors.add(:address, "isn't complete. Please enter a full street address, including suburb and state, e.g. #{top.full_address}")
    end
  end

  sig { void }
  def set_confirm_info
    # TODO: #2162 Should check that this is unique across all objects and if not try again
    self.confirm_id = Digest::MD5.hexdigest(Kernel.rand.to_s + Time.zone.now.to_s)[0...20]
  end
end
