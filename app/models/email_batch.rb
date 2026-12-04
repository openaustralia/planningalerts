# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: email_batches
#
#  id              :integer          not null, primary key
#  no_applications :integer          not null
#  no_comments     :integer          not null
#  no_emails       :integer          not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_email_batches_on_created_at  (created_at)
#
class EmailBatch < ApplicationRecord
  extend T::Sig

  scope(:in_past_week, -> { where("created_at > ?", 7.days.ago) })

  sig { returns(Numeric) }
  def self.total_sent_in_past_week
    in_past_week.sum(:no_emails)
  end
end
