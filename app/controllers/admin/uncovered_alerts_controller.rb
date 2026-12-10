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

    # Which authorities, active or not, cover the uncovered alerts in one state and postcode. See #2412.
    sig { void }
    def lookup
      authorize :uncovered_alerts, :lookup?, policy_class: Admin::UncoveredAlertsPolicy
      state_and_postcode = params[:state_and_postcode].to_s
      report = UncoveredAlertsReport.new
      @state_and_postcode = T.let(state_and_postcode, T.nilable(String))
      @report = T.let(report, T.nilable(UncoveredAlertsReport))
      @number_uncovered = T.let(report.number_uncovered_in(state_and_postcode), T.nilable(Integer))
      @authorities_covering = T.let(report.authorities_covering(state_and_postcode), T.nilable(T::Array[[Authority, Integer]]))
      @number_outside_every_boundary = T.let(report.number_outside_every_boundary(state_and_postcode), T.nilable(Integer))
    end
  end
end
