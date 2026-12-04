# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: reports
#
#  id         :integer          not null, primary key
#  details    :text
#  email      :string
#  name       :string
#  created_at :datetime
#  updated_at :datetime
#  comment_id :integer          not null
#  user_id    :integer
#
# Indexes
#
#  fk_rails_bc3addd41c  (comment_id)
#
# Foreign Keys
#
#  fk_rails_...  (comment_id => comments.id)
#
class Report < ApplicationRecord
  belongs_to :comment
  # Only newer reports have users attached to them and newer reports can also lack a user if the
  # user has been deleted.
  belongs_to :user, optional: true

  validates :email, presence: true
  validates :details, presence: true
  validates_email_format_of :email, on: :create
end
