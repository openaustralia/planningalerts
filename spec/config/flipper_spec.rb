# frozen_string_literal: true

require "spec_helper"

describe Flipper do
  { admins: :admin, api_editors: :api_editor, scraper_editors: :scraper_editor }.each do |group, role|
    describe "the #{group} group" do
      subject(:flipper_group) { described_class.group(group) }

      it "includes a person with the #{role} role" do
        user = create(:confirmed_user)
        user.add_role(role)

        expect(flipper_group.match?(user, {})).to be true
      end

      it "leaves out a person without it" do
        expect(flipper_group.match?(create(:confirmed_user), {})).to be false
      end

      it "leaves out a visitor who is not signed in" do
        expect(flipper_group.match?(Visitor.new("visitor-id"), {})).to be false
      end
    end
  end
end
