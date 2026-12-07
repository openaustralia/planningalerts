# typed: strict
# frozen_string_literal: true

# Where active alerts are not covered by an active authority. Counts only, no addresses. See #2398.
class UncoveredAlertsReport
  extend T::Sig

  # State and postcode from the end of an address, e.g. "NSW 2110" or "VIC, 3225"
  STATE_AND_POSTCODE_SQL = T.let("substring(address from '([A-Z]{2,3},? [0-9]{4})\\s*$')", String)

  sig { returns(Integer) }
  def number_unchecked
    unchecked.count
  end

  sig { returns(T.nilable(ActiveSupport::TimeWithZone)) }
  def oldest_unchecked_created_at
    unchecked.minimum(:created_at)
  end

  # Checked, and no active authority covers them
  sig { returns(Integer) }
  def number_uncovered
    uncovered.count
  end

  # Uncovered alerts with no state and postcode at the end of the address
  sig { returns(Integer) }
  def unparsed_count
    uncovered.where("#{STATE_AND_POSTCODE_SQL} IS NULL").count
  end

  # State and postcode with how many uncovered alerts each has, most first
  sig { params(limit: Integer).returns(T::Array[[String, Integer]]) }
  def uncovered_by_state_and_postcode(limit: 100)
    key = "replace(#{STATE_AND_POSTCODE_SQL}, ',', '')"
    uncovered.where("#{STATE_AND_POSTCODE_SQL} IS NOT NULL")
             .group(Arel.sql(key))
             .order(Arel.sql("count(*) DESC, #{key}"))
             .limit(limit)
             .count
             .to_a
  end

  # Their alerts always show as uncovered until a boundary is loaded
  sig { returns(T::Array[Authority]) }
  def active_authorities_without_boundary
    # Not the whole row, which includes the large boundary
    Authority.active.where(boundary: nil).select(:id, :full_name, :state).order(:state, :full_name).to_a
  end

  private

  sig { returns(ActiveRecord::Relation) }
  def unchecked
    Alert.active.where(authority_checked_at: nil)
  end

  sig { returns(ActiveRecord::Relation) }
  def uncovered
    Alert.active.where(authority_id: nil).where.not(authority_checked_at: nil)
  end
end
