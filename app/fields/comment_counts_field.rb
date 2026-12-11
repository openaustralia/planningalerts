# typed: strict
# frozen_string_literal: true

require "administrate/field/base"

# How many comments there are (drafts included), how many are published, and how many of those are hidden
class CommentCountsField < Administrate::Field::Base
  extend T::Sig

  sig { returns(String) }
  def to_s
    comments = T.let(data, ActiveRecord::Relation)
    published = comments.where(published: true)
    "#{comments.count.to_fs(:delimited)} " \
      "(#{published.where(hidden: true).count.to_fs(:delimited)} hidden out of #{published.count.to_fs(:delimited)} published)"
  end
end
