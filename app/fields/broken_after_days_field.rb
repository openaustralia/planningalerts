# typed: strict
# frozen_string_literal: true

require "administrate/field/number"

# Shows the default when no limit is set, so it is clear what blank means
class BrokenAfterDaysField < Administrate::Field::Number
  extend T::Sig

  sig { returns(String) }
  def to_s
    data.nil? ? "#{Authority::DEFAULT_BROKEN_AFTER_DAYS} (default)" : data.to_s
  end

  sig { returns(Integer) }
  def default_days
    Authority::DEFAULT_BROKEN_AFTER_DAYS
  end

  sig { returns(Integer) }
  def max_days
    Authority::MAX_BROKEN_AFTER_DAYS
  end
end
