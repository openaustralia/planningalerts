# frozen_string_literal: true

require "spec_helper"

describe UpdateAlertAuthoritiesService do
  include ActiveSupport::Testing::TimeHelpers

  let(:factory) { RGeo::Geographic.spherical_factory(srid: 4326) }
  # The point used by the alert factory is 151.155503, -33.911105
  let!(:alert) { create(:alert) }

  def square_around_alert(size: 0.1)
    lng = 151.155503
    lat = -33.911105
    ring = factory.linear_ring([
                                 factory.point(lng - size, lat - size), factory.point(lng + size, lat - size),
                                 factory.point(lng + size, lat + size), factory.point(lng - size, lat + size),
                                 factory.point(lng - size, lat - size)
                               ])
    factory.multi_polygon([factory.polygon(ring)])
  end

  def create_authority(**attributes)
    create(:authority, morph_name: "a_scraper", boundary: square_around_alert, **attributes)
  end

  it "links an unchecked alert to the active authority covering it" do
    authority = create_authority

    expect(described_class.call).to eq 1

    expect(alert.reload).to have_attributes(authority_id: authority.id, authority_checked_at: be_present)
  end

  it "records a check with no authority when none covers the alert" do
    create(:authority, morph_name: "a_scraper", boundary: nil)

    described_class.call

    expect(alert.reload).to have_attributes(authority_id: nil, authority_checked_at: be_present)
  end

  it "ignores disabled authorities and ones with no scraper" do
    create_authority(disabled: true)
    create_authority(morph_name: "")

    described_class.call

    expect(alert.reload.authority_id).to be_nil
  end

  it "uses the newest authority when several cover the alert" do
    create_authority
    newest = create_authority

    described_class.call

    expect(alert.reload.authority_id).to eq newest.id
  end

  it "skips unsubscribed alerts" do
    unsubscribed = create(:unsubscribed_alert)
    create_authority

    expect(described_class.call).to eq 1
    expect(unsubscribed.reload.authority_checked_at).to be_nil
  end

  it "does not check an alert again when nothing has changed" do
    create_authority
    described_class.call

    expect(described_class.call).to eq 0
  end

  it "checks a matched alert again when its authority's coverage changes" do
    authority = create_authority
    described_class.call

    travel(1.minute) { authority.update!(disabled: true) }

    expect(described_class.call).to eq 1
    expect(alert.reload.authority_id).to be_nil
  end

  it "checks an alert with no authority again when any authority's coverage changes" do
    described_class.call
    expect(alert.reload.authority_id).to be_nil

    travel(1.minute) { create_authority }

    expect(described_class.call).to eq 1
    expect(alert.reload.authority_id).to be_present
  end

  it "works through more alerts than fit in one batch" do
    stub_const("#{described_class}::BATCH_SIZE", 2)
    create_authority
    create_list(:alert, 5)

    expect(described_class.call).to eq 6
    expect(Alert.where(authority_id: nil)).to be_empty
  end
end
