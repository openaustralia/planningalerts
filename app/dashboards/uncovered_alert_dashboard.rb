# typed: strict
# frozen_string_literal: true

require "administrate/custom_dashboard"

class UncoveredAlertDashboard < Administrate::CustomDashboard
  resource "UncoveredAlert"
end
