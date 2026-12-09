# typed: strict
# frozen_string_literal: true

# Runs the nightly check of which authority covers each alert (see config/cron.yml).
#
# This is a job rather than a rake task invoked through InvokeRakeTaskJob
# because Sentry's sidekiq_cron patch creates one monitor per job class, so a
# shared runner class would merge this schedule's monitor with the others.
class UpdateAlertAuthoritiesJob
  extend T::Sig
  include Sidekiq::Job

  sig { void }
  def perform
    UpdateAlertAuthoritiesService.call
  end
end
