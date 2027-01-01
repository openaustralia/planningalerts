# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: authorities
#
#  id                                                                                                                    :integer          not null, primary key
#  asgs_2021                                                                                                             :string
#  boundary                                                                                                              :geography        multipolygon, 4326
#  broken_after_days(Days without a new application before the authority counts as broken. NULL means the application default) :integer
#  disabled                                                                                                              :boolean          not null
#  email                                                                                                                 :string
#  full_name                                                                                                             :string(200)      default(""), not null
#  last_scraper_run_log                                                                                                  :text
#  morph_name                                                                                                            :string
#  population_2021                                                                                                       :integer
#  scraper_authority_label(For scrapers for multiple authorities filter by this label)                                   :string
#  short_name                                                                                                            :string(100)      default(""), not null
#  state                                                                                                                 :string(20)       not null
#  website_url                                                                                                           :string
#  created_at                                                                                                            :datetime
#  updated_at                                                                                                            :datetime
#  wikidata_id                                                                                                           :string
#
# Indexes
#
#  short_name_unique  (short_name) UNIQUE
#
class Authority < ApplicationRecord
  extend T::Sig

  has_many :applications, dependent: :restrict_with_exception
  has_many :comments, through: :applications
  has_one :github_issue, dependent: :destroy
  # Leaves out :touch, which every saved application triggers. A touch only changes updated_at, but its version
  # would store the whole record, including boundary and last_scraper_run_log. So a new import log only reaches
  # version history along with some other change.
  has_paper_trail on: %i[create update destroy], ignore: %i[last_scraper_run_log boundary]

  DEFAULT_BROKEN_AFTER_DAYS = T.let(14, Integer)
  MAX_BROKEN_AFTER_DAYS = T.let(3650, Integer)

  validate :short_name_encoded_is_unique

  validates :state, inclusion: { in: %w[NSW VIC QLD SA WA TAS NT ACT] }
  # The upper limit (ten years) only stops a typo from breaking the date maths, it is not a judgement about gaps
  validates :broken_after_days, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_BROKEN_AFTER_DAYS }, allow_nil: true

  scope(:enabled, -> { where(disabled: false) })
  scope(:active, -> { where(disabled: false).where("morph_name != '' AND morph_name IS NOT NULL") })
  # Active authorities split by the same rule as #broken?
  scope(:broken, -> { active.where.not(recent_application_condition) })
  scope(:working, -> { active.where(recent_application_condition) })
  # Active alerts linked to the authority, for a select
  ALERT_COUNT_SQL = "(SELECT COUNT(*) FROM alerts WHERE alerts.authority_id = authorities.id AND NOT alerts.unsubscribed) AS alert_count"

  # Adds alert_count and last_new_application_at
  scope(:with_alert_count_and_last_new_application, lambda {
    select(
      "authorities.*",
      ALERT_COUNT_SQL,
      "(SELECT MAX(first_date_scraped) FROM applications WHERE applications.authority_id = authorities.id) AS last_new_application_at"
    )
  })

  sig { returns(T::Array[T.untyped]) }
  def self.recent_application_condition
    [
      "EXISTS (SELECT 1 FROM applications WHERE applications.authority_id = authorities.id " \
      "AND applications.first_date_scraped >= CAST(? AS timestamp) - make_interval(days => COALESCE(authorities.broken_after_days, ?)))",
      Time.current,
      DEFAULT_BROKEN_AFTER_DAYS
    ]
  end

  # Alerts checked before this time need checking again (see UpdateAlertAuthoritiesService).
  # Only a change to the boundary or to whether the authority is active moves the area it covers.
  before_save :stamp_coverage_changed_at, if: :coverage_changing?

  sig { void }
  def short_name_encoded_is_unique
    other = Authority.find_short_name_encoded(short_name_encoded)
    return if other.nil? || other.id == id

    errors.add(:short_name, "is not unique when encoded")
  end

  sig { returns(String) }
  def full_name_and_state
    "#{full_name}, #{state}"
  end

  sig { returns(T::Boolean) }
  def covered?
    morph_name.present?
  end

  # Total population of Australia based on the 2021 Census
  # https://www.abs.gov.au/statistics/people/population/population-census/2021
  sig { returns(Integer) }
  def self.total_population_2021
    25422788
  end

  sig { returns(Numeric) }
  def self.total_population_2021_covered_by_all_active_authorities
    Authority.active.sum(:population_2021)
  end

  sig { returns(Float) }
  def self.percentage_population_covered_by_all_active_authorities
    (total_population_2021_covered_by_all_active_authorities.to_f / total_population_2021) * 100
  end

  sig { returns(T.nilable(Integer)) }
  def median_new_applications_per_week
    v = new_applications_per_week.select { |a| a[1].positive? }.pluck(1).sort
    v[v.count / 2]
  end

  sig { returns(T::Array[[Date, Integer]]) }
  def new_applications_per_week
    # Sunday is the beginning of the week (and the date returned here)
    h = applications.group("DATE(first_date_scraped) - CAST(EXTRACT(DOW FROM first_date_scraped) AS INT)").count
    min = h.keys.min
    max = Time.zone.today - Time.zone.today.wday
    (min..max).step(7) do |date|
      h[date] = 0 unless h.key?(date)
    end
    h.sort
  end

  # TODO: #2164 More strict type checking on contents of array
  sig { returns(T::Array[[Date, Integer]]) }
  def comments_per_week
    # Sunday is the beginning of the week to match new_applications_per_week
    Date.beginning_of_week = :sunday

    results = []

    e = earliest_date
    if e
      results = comments.visible.group("DATE(published_at) - CAST(EXTRACT(DOW FROM published_at) AS INT)").count

      earliest_week_with_applications = e.at_beginning_of_week.to_date
      latest_week = Time.zone.today.at_beginning_of_week

      (earliest_week_with_applications..latest_week).step(7) do |date|
        results[date] = 0 unless results.key?(date)
      end
    end

    results.sort
  end

  # When this authority started on PlanningAlerts. Just the date of the earliest scraped application
  sig { returns(T.nilable(Time)) }
  def earliest_date
    applications.minimum(:first_date_scraped)
  end

  # So that the encoding function can be used elsewhere
  sig { params(short_name: String).returns(String) }
  def self.short_name_encoded(short_name)
    short_name.downcase.tr(" ", "_").gsub(/\W/, "")
  end

  sig { returns(String) }
  def short_name_encoded
    Authority.short_name_encoded(short_name)
  end

  sig { params(name: String).returns(T.nilable(Integer)) }
  def self.find_id_short_name_encoded(name)
    # TODO: #2164 Inefficiently this does a full table scan for every /authorities/<name>/... or /api/authorities/<name>/... call!
    # Create a slug column and use DB indexing!
    select(:id, :short_name).to_a.find { |a| a.short_name_encoded == name }&.id
  end

  # TODO: #2164 Replace this with using friendly_id gem
  # TODO: #2019 Also loads the whole boundary into memory. Do we want this?
  sig { params(name: String).returns(T.nilable(Authority)) }
  def self.find_short_name_encoded(name)
    id = find_id_short_name_encoded(name)
    find(id) if id
  end

  sig { params(name: String).returns(Authority) }
  def self.find_short_name_encoded!(name)
    r = find_short_name_encoded(name)
    # In production environment raising RecordNotFound will produce an error code 404
    raise ActiveRecord::RecordNotFound if r.nil?

    r
  end

  # When the last entirely new application was scraped. Applications being updated is ignored.
  sig { returns(T.nilable(Time)) }
  def date_last_new_application_scraped
    applications.maximum(:first_date_scraped)
  end

  sig { returns(Integer) }
  def broken_after_days_or_default
    broken_after_days || DEFAULT_BROKEN_AFTER_DAYS
  end

  # Broken when no new application has been scraped within this authority's limit
  # (14 days unless an admin has set another)
  sig { returns(T::Boolean) }
  def broken?
    applications.recent(broken_after_days_or_default).empty?
  end

  sig { returns(ActiveRecord::Relation) }
  def alerts
    # Doing this as a sub-query so we don't send a long boundary string to the database
    Alert.active.where("ST_Covers((?), lonlat)", Authority.where(id:).limit(1).select(:boundary))
  end

  private

  sig { void }
  def stamp_coverage_changed_at
    self.coverage_changed_at = Time.current
  end

  sig { returns(T::Boolean) }
  def coverage_changing?
    new_record? || will_save_change_to_boundary? || active_status_changing?
  end

  # Same test as the active scope: not disabled, and has a scraper
  sig { returns(T::Boolean) }
  def active_status_changing?
    return false unless will_save_change_to_disabled? || will_save_change_to_morph_name?

    was_active = !disabled_in_database && morph_name_in_database.present?
    is_active = !disabled && morph_name.present?
    was_active != is_active
  end
end
