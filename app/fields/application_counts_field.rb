# typed: strict
# frozen_string_literal: true

require "administrate/field/base"

# How many applications there are, and how many of them are hidden
class ApplicationCountsField < Administrate::Field::Base
  extend T::Sig

  sig { returns(String) }
  def to_s
    applications = T.let(data, ActiveRecord::Relation)
    hidden = applications.where(hidden: true).count
    "#{applications.count.to_fs(:delimited)} (#{hidden.to_fs(:delimited)} hidden)"
  end
end
