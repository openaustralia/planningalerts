# typed: strict
# frozen_string_literal: true

module Admin
  class UncoveredAlertsController < Admin::ApplicationController
    extend T::Sig

    sig { void }
    def index
      authorize :uncovered_alerts, :index?, policy_class: Admin::UncoveredAlertsPolicy
      @report = T.let(UncoveredAlertsReport.new, T.nilable(UncoveredAlertsReport))
      @authorities_missing_data = T.let(T.must(@report).active_authorities_missing_data, T.nilable(T::Array[Authority]))
    end
  end
end
