# typed: strict
# frozen_string_literal: true

module Admin
  class UncoveredAlertsPolicy < ApplicationPolicy
    extend T::Sig

    sig { returns(T::Boolean) }
    def index?
      user.has_role?(:admin)
    end

    sig { returns(T::Boolean) }
    def lookup?
      index?
    end
  end
end
