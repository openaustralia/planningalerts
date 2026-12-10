# typed: strict
# frozen_string_literal: true

# Where active alerts are not covered by an active authority. Counts only, no addresses. See #2398.
class UncoveredAlertsReport
  extend T::Sig

  # State and postcode from the end of an address, e.g. "NSW 2110" or "VIC, 3225"
  STATE_AND_POSTCODE_SQL = T.let("substring(address from '([A-Z]{2,3},? [0-9]{4})\\s*$')", String)

  STATE_AND_POSTCODE_KEY_SQL = T.let("replace(#{STATE_AND_POSTCODE_SQL}, ',', '')".freeze, String)

  # The most state and postcode groups listed
  GROUP_LIMIT = 100

  CODE_FIELDS = T.let({ wikidata_id: "Wikidata ID", asgs_2021: "ASGS 2021" }.freeze, T::Hash[Symbol, String])

  sig { void }
  def initialize
    @authorities_by_code = T.let(nil, T.nilable(T::Hash[[Symbol, String], T::Array[[Integer, String]]]))
  end

  sig { returns(Integer) }
  def number_unchecked
    unchecked.count
  end

  sig { returns(Integer) }
  def number_active
    Alert.active.count
  end

  # Active alerts the geocoder could not place, so no authority can be matched
  sig { returns(Integer) }
  def number_without_location
    without_location.count
  end

  sig { returns(Float) }
  def percentage_without_location
    total = number_active
    total.zero? ? 0.0 : number_without_location * 100.0 / total
  end

  # State from the end of the address (nil when there isn't one) with how many alerts each has, most first
  sig { returns(T::Array[[T.nilable(String), Integer]]) }
  def without_location_by_state
    state = "substring(address from '([A-Z]{2,3}),? [0-9]{4}\\s*$')"
    without_location.group(Arel.sql(state)).order(Arel.sql("count(*) DESC, #{state}")).count.to_a
  end

  sig { returns(T.nilable(ActiveSupport::TimeWithZone)) }
  def oldest_unchecked_created_at
    unchecked.minimum(:created_at)
  end

  # Checked, placed on the map, and no active authority covers them
  sig { returns(Integer) }
  def number_uncovered
    uncovered.count
  end

  # Uncovered alerts with no state and postcode at the end of the address
  sig { returns(Integer) }
  def unparsed_count
    uncovered.where("#{STATE_AND_POSTCODE_SQL} IS NULL").count
  end

  # How many state and postcode groups there are, to say when the table below shows only the largest
  sig { returns(Integer) }
  def number_of_state_and_postcode_groups
    uncovered.where("#{STATE_AND_POSTCODE_SQL} IS NOT NULL").distinct.count(Arel.sql(STATE_AND_POSTCODE_KEY_SQL))
  end

  # State and postcode with how many uncovered alerts each has, most first
  sig { params(limit: Integer).returns(T::Array[[String, Integer]]) }
  def uncovered_by_state_and_postcode(limit: GROUP_LIMIT)
    key = STATE_AND_POSTCODE_KEY_SQL
    uncovered.where("#{STATE_AND_POSTCODE_SQL} IS NOT NULL")
             .group(Arel.sql(key))
             .order(Arel.sql("count(*) DESC, #{key}"))
             .limit(limit)
             .count
             .to_a
  end

  sig { params(state_and_postcode: String).returns(Integer) }
  def number_uncovered_in(state_and_postcode)
    uncovered_in(state_and_postcode).count
  end

  # Authorities, active or not, whose boundary covers any uncovered alert in this state and postcode,
  # with how many each covers, most first
  sig { params(state_and_postcode: String).returns(T::Array[[Authority, Integer]]) }
  def authorities_covering(state_and_postcode)
    # Compares the geometry cast so the index on authorities.boundary::geometry is used
    counts = Authority.joins("INNER JOIN alerts ON ST_Covers(authorities.boundary::geometry, alerts.lonlat::geometry)")
                      .where(alerts: { id: uncovered_in(state_and_postcode).select(:id) })
                      .group("authorities.id")
                      .count
    # Not the whole rows, which include the large boundary
    Authority.where(id: counts.keys)
             .select(:id, :full_name, :state, :disabled, :morph_name)
             .map { |authority| [authority, counts.fetch(authority.id)] }
             .sort_by { |authority, count| [-count, authority.full_name.to_s] }
  end

  # Uncovered alerts in this state and postcode outside every authority's boundary, usually because the
  # authority for that area has no boundary loaded
  sig { params(state_and_postcode: String).returns(Integer) }
  def number_outside_every_boundary(state_and_postcode)
    uncovered_in(state_and_postcode)
      .where("NOT EXISTS (SELECT 1 FROM authorities WHERE ST_Covers(authorities.boundary::geometry, alerts.lonlat::geometry))")
      .count
  end

  # Why an authority doesn't count as covering alerts, or "Active" when it does and the nightly check hasn't caught up
  sig { params(authority: Authority).returns(String) }
  def status(authority)
    if authority.disabled
      "Disabled"
    elsif authority.morph_name.blank?
      "No scraper"
    else
      "Active"
    end
  end

  # Alerts in an authority with no boundary always show as uncovered
  sig { returns(T::Array[Authority]) }
  def active_authorities_missing_data
    # Selects boundary_missing rather than the whole boundary, which is large
    Authority.active
             .where("boundary IS NULL OR population_2021 IS NULL " \
                    "OR (wikidata_id != '' AND wikidata_id !~ '^Q[0-9]+$') " \
                    "OR (asgs_2021 != '' AND asgs_2021 !~ '^LGA[0-9]{5}$') " \
                    "OR id IN (?)", duplicate_authority_ids)
             .select(:id, :full_name, :state, :wikidata_id, :asgs_2021, :population_2021, "boundary IS NULL AS boundary_missing")
             .order(:state, :full_name)
             .to_a
  end

  # Names of the fields the Wikidata and shapefile tasks fill in that are blank for this authority
  sig { params(authority: Authority).returns(T::Array[String]) }
  def blank_fields(authority)
    blank = []
    blank << "Wikidata ID" if authority.wikidata_id.blank?
    blank << "ASGS 2021" if authority.asgs_2021.blank?
    blank << "Population" if authority.population_2021.nil?
    blank << "Boundary" if authority[:boundary_missing]
    blank
  end

  # A Wikidata ID is Q and digits (an ABS code goes in ASGS 2021). An ASGS 2021 code is LGA and 5 digits.
  # Not model validations, so imports that already have bad values are not blocked.
  sig { params(authority: Authority).returns(T::Array[String]) }
  def invalid_values(authority)
    invalid = []
    invalid << "Wikidata ID: #{authority.wikidata_id}" if authority.wikidata_id.present? && !authority.wikidata_id.to_s.match?(/\AQ\d+\z/)
    invalid << "ASGS 2021: #{authority.asgs_2021}" if authority.asgs_2021.present? && !authority.asgs_2021.to_s.match?(/\ALGA\d{5}\z/)
    invalid
  end

  # Which other authorities, active or not, have the same code. The boundary task uses the first it finds.
  sig { params(authority: Authority).returns(T::Array[String]) }
  def duplicate_codes(authority)
    CODE_FIELDS.filter_map do |field, label|
      value = authority[field]
      next if value.blank?

      others = authorities_by_code.fetch([field, value], []).reject { |id, _| id == authority.id }.map(&:last)
      "#{label} #{value} is also used by #{others.to_sentence}" if others.any?
    end
  end

  private

  sig { returns(T::Array[Integer]) }
  def duplicate_authority_ids
    authorities_by_code.values.select { |list| list.size > 1 }.flatten(1).map(&:first)
  end

  sig { returns(T::Hash[[Symbol, String], T::Array[[Integer, String]]]) }
  def authorities_by_code
    @authorities_by_code ||= begin
      # pluck, not the whole rows, which include the large boundary
      rows = Authority.pluck(:id, :full_name, :wikidata_id, :asgs_2021)
      rows.each_with_object(Hash.new { |h, k| h[k] = [] }) do |(id, name, wikidata_id, asgs_2021), by_code|
        by_code[[:wikidata_id, wikidata_id]] << [id, name] if wikidata_id.present?
        by_code[[:asgs_2021, asgs_2021]] << [id, name] if asgs_2021.present?
      end
    end
  end

  sig { returns(ActiveRecord::Relation) }
  def unchecked
    Alert.active.where(authority_checked_at: nil)
  end

  sig { returns(ActiveRecord::Relation) }
  def without_location
    Alert.active.where(lonlat: nil)
  end

  # Placed on the map and checked, but no active authority covers them
  sig { returns(ActiveRecord::Relation) }
  def uncovered
    Alert.active.where(authority_id: nil).where.not(authority_checked_at: nil).where.not(lonlat: nil)
  end

  # state_and_postcode as listed by uncovered_by_state_and_postcode, e.g. "NSW 2110"
  sig { params(state_and_postcode: String).returns(ActiveRecord::Relation) }
  def uncovered_in(state_and_postcode)
    # A named bind, as the regular expression in the SQL has a "?" in it
    uncovered.where("#{STATE_AND_POSTCODE_KEY_SQL} = :state_and_postcode", state_and_postcode:)
  end
end
