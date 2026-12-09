# typed: strict
# frozen_string_literal: true

# Records, for each active alert that needs it, which active authority covers its point.
# Where several cover it, the newest (highest id) is used. An alert already linked to an authority is only
# checked again when that authority's coverage changes, so a later authority does not take it over. Council
# areas do not normally overlap, so this is not expected to matter. See #2398.
class UpdateAlertAuthoritiesService
  extend T::Sig

  BATCH_SIZE = 1000

  # Compares the geometry cast so the index on authorities.boundary::geometry is used.
  # The geography version of this query is far too slow.
  UPDATE_SQL = T.let(<<~SQL.squish.freeze, String)
    UPDATE alerts
    SET authority_id = matches.authority_id, authority_checked_at = :now
    FROM (
      SELECT a.id,
        (SELECT au.id FROM authorities au
         WHERE au.disabled = false AND au.morph_name != '' AND au.morph_name IS NOT NULL
           AND ST_Covers(au.boundary::geometry, a.lonlat::geometry)
         ORDER BY au.id DESC LIMIT 1) AS authority_id
      FROM alerts a
      WHERE a.id IN (:ids)
    ) matches
    WHERE alerts.id = matches.id
  SQL

  sig { returns(Integer) }
  def self.call
    new.call
  end

  # Returns the number of alerts checked
  sig { returns(Integer) }
  def call
    checked = 0
    last_id = T.let(0, Integer)
    loop do
      # Taken before the authorities are read, so a coverage change saved while this batch runs is later than the check
      checked_at = Time.current
      # Paging by id means a batch can't be picked up twice, even if some alerts stay due
      ids = T.cast(
        Alert.needing_authority_check.where("alerts.id > ?", last_id).order(:id).limit(BATCH_SIZE).pluck(:id),
        T::Array[Integer]
      )
      break if ids.empty?

      Alert.connection.update(Alert.sanitize_sql([UPDATE_SQL, { ids:, now: checked_at }]))
      checked += ids.size
      last_id = T.must(ids.last)
    end
    checked
  end
end
