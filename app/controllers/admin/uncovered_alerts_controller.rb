# typed: strict
# frozen_string_literal: true

module Admin
  class UncoveredAlertsController < Admin::ApplicationController
    extend T::Sig

    sig { void }
    def index
      @report = T.let(UncoveredAlertsReport.new, T.nilable(UncoveredAlertsReport))
      @authorities_without_boundary = T.let(T.must(@report).active_authorities_without_boundary, T.nilable(T::Array[Authority]))
    end
  end
end
