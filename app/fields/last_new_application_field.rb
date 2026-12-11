# typed: strict
# frozen_string_literal: true

require "administrate/field/base"

# The date an authority's newest application was first scraped, and how many whole months ago that was
class LastNewApplicationField < Administrate::Field::Base
  extend T::Sig

  sig { returns(String) }
  def to_s
    return "never" if data.nil?

    time = T.let(data.in_time_zone, ActiveSupport::TimeWithZone)

    "#{time.strftime('%-d %b %Y')} (#{months_ago_in_words(time)})"
  end

  private

  sig { params(time: ActiveSupport::TimeWithZone).returns(String) }
  def months_ago_in_words(time)
    now = Time.current
    months = ((now.year * 12) + now.month) - ((time.year * 12) + time.month)
    months -= 1 if now.day < time.day
    months.zero? ? "less than a month ago" : "#{months} #{'month'.pluralize(months)} ago"
  end
end
