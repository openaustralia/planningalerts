# typed: strict
# frozen_string_literal: true

require "administrate/field/base"

# The part of the public authority page's address made from the short name, linked to that page
class AuthoritySlugField < Administrate::Field::Base
  extend T::Sig

  sig { returns(String) }
  def to_s
    T.let(data, String)
  end
end
