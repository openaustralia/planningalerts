# frozen_string_literal: true

require "spec_helper"

describe "Admin sets how many days before an authority is possibly broken" do
  let!(:authority) { create(:authority, full_name: "Wombat District Council", short_name: "Wombat") }

  it "shows the default of 14 on the show page when no limit is set" do
    sign_in_as_admin

    visit admin_authority_path(authority)

    expect(page).to have_content("Broken after days 14 (default)")
  end

  it "shows the limit itself on the show page when one is set" do
    authority.update!(broken_after_days: 33)
    sign_in_as_admin

    visit admin_authority_path(authority)

    expect(page).to have_content("Broken after days 33")
    expect(page).to have_no_content("(default)")
  end

  it "shows 14 as the placeholder when no limit is set" do
    sign_in_as_admin

    visit edit_admin_authority_path(authority)

    expect(page).to have_field("Broken after days", placeholder: "14")
    expect(find_field("Broken after days").value).to be_blank
  end

  it "explains the default and the maximum in a hint, shown once" do
    sign_in_as_admin

    visit edit_admin_authority_path(authority)

    expect(page).to have_css(".field-unit__hint", text: "default of 14. Accepts 1 through 3650.", count: 1)
  end

  it "takes the default in the hint from Authority::DEFAULT_BROKEN_AFTER_DAYS" do
    stub_const("Authority::DEFAULT_BROKEN_AFTER_DAYS", 21)
    sign_in_as_admin

    visit edit_admin_authority_path(authority)

    expect(page).to have_css(".field-unit__hint", text: "default of 21")
  end

  it "allows a limit shorter than the default" do
    sign_in_as_admin

    visit edit_admin_authority_path(authority)
    fill_in "Broken after days", with: "1"
    click_on "Update Authority"

    expect(page).to have_content("Authority was successfully updated")
    expect(authority.reload.broken_after_days).to eq 1
  end

  it "saves a longer limit" do
    sign_in_as_admin

    visit edit_admin_authority_path(authority)
    fill_in "Broken after days", with: "33"
    click_on "Update Authority"

    expect(page).to have_content("Authority was successfully updated")
    expect(authority.reload.broken_after_days).to eq 33
  end

  it "goes back to the default of 14 days when the field is cleared" do
    authority.update!(broken_after_days: 33)
    sign_in_as_admin

    visit edit_admin_authority_path(authority)
    fill_in "Broken after days", with: ""
    click_on "Update Authority"

    expect(page).to have_content("Authority was successfully updated")
    expect(authority.reload.broken_after_days).to be_nil
    expect(authority.broken_after_days_or_default).to eq 14
  end

  it "does not accept 0" do
    authority.update!(broken_after_days: 33)
    sign_in_as_admin

    visit edit_admin_authority_path(authority)
    fill_in "Broken after days", with: "0"
    click_on "Update Authority"

    expect(page).to have_content("must be greater than 0")
    expect(authority.reload.broken_after_days).to eq 33
  end
end
