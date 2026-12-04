# typed: strict
# frozen_string_literal: true

# == Schema Information
#
# Table name: application_redirects
#
#  id                      :integer          not null, primary key
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  application_id          :integer          not null
#  redirect_application_id :integer          not null
#
# Indexes
#
#  fk_rails_24f1a5992a                            (redirect_application_id)
#  index_application_redirects_on_application_id  (application_id)
#
# Foreign Keys
#
#  fk_rails_...  (redirect_application_id => applications.id)
#
class ApplicationRedirect < ApplicationRecord
  belongs_to :redirect_application, class_name: "Application"
end
