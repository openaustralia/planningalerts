# typed: strict
# frozen_string_literal: true

# A message staff publish to show as a bar across the top of the site. The body is HTML, which is sanitised when shown.
# == Schema Information
#
# Table name: announcements
#
#  id         :bigint           not null, primary key
#  body       :text             not null
#  ends_at    :datetime
#  published  :boolean          default(FALSE), not null
#  starts_at  :datetime
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
class Announcement < ApplicationRecord
  extend T::Sig

  has_paper_trail

  validates :body, presence: true
  validate :ends_after_it_starts

  # Published, and inside its optional start and end times
  scope :live, lambda { |at = Time.current|
    where(published: true)
      .where("starts_at IS NULL OR starts_at <= ?", at)
      .where("ends_at IS NULL OR ends_at > ?", at)
  }

  # Only one announcement shows at a time: the one that started most recently. An announcement with no start counts
  # from when it was created, and editing one does not change that.
  sig { returns(T.nilable(Announcement)) }
  def self.current
    live.order(Arel.sql("COALESCE(starts_at, created_at) DESC"), id: :desc).first
  end

  # Remembered in a cookie when someone dismisses the bar. It changes when the announcement is edited, so an edited
  # announcement shows again to people who dismissed the old text.
  sig { returns(String) }
  def dismissal_key
    "#{id}-#{updated_at.strftime('%s%6N')}"
  end

  private

  sig { void }
  def ends_after_it_starts
    starts = starts_at
    ends = ends_at
    return if starts.blank? || ends.blank? || ends > starts

    errors.add(:ends_at, "must be after the start")
  end
end
