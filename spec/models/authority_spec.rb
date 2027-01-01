# frozen_string_literal: true

require "spec_helper"

describe Authority do
  describe "version history" do
    it "records a new version when its details change" do
      authority = create(:authority)

      expect { authority.update!(email: "planning@example.com") }.to change { authority.versions.count }.by(1)
    end
  end

  describe "validations" do
    let!(:existing_authority) { create(:authority, short_name: "Existing Council") }

    it "ensures a unique short_name" do
      new_authority = build(:authority, short_name: "Existing Council")

      expect(existing_authority).to be_valid

      expect(new_authority).not_to be_valid
      expect(new_authority.errors.messages[:short_name]).to eq(["is not unique when encoded"])
    end

    it "unique short name should be case insensitive" do
      new_authority = build(:authority, short_name: "existing council")

      expect(new_authority).not_to be_valid
      expect(new_authority.errors.messages[:short_name]).to eq(["is not unique when encoded"])
    end

    it "allows a different short_name" do
      new_authority = build(:authority, short_name: "Different Council")
      expect(new_authority).to be_valid
    end

    it "does not allow a name that encodes to the same string" do
      new_authority = build(:authority, short_name: "existing_council")
      expect(new_authority).not_to be_valid
      expect(new_authority.errors.messages[:short_name]).to eq(["is not unique when encoded"])
    end
  end

  describe "detecting authorities with old applications" do
    let(:a1) { create(:authority) }
    let(:a2) { create(:authority) }

    before do
      create(:geocoded_application, authority: a1, date_scraped: 3.weeks.ago)
      create(:geocoded_application, authority: a2)
    end

    it "reports that a scraper is broken if it hasn't received a DA in over two weeks" do
      expect(a1.broken?).to be true
    end

    it "does not report that a scraper is broken if it has received a DA in less than two weeks" do
      expect(a2.broken?).to be false
    end
  end

  describe "how many days without a new application make an authority broken" do
    let(:authority) { create(:authority) }

    def scraped_days_ago(days)
      create(:geocoded_application, authority:, date_scraped: days.days.ago)
    end

    it "uses 14 days when broken_after_days is nil" do
      expect(build(:authority, broken_after_days: nil).broken_after_days_or_default).to eq 14
    end

    it "uses broken_after_days when it is set" do
      expect(build(:authority, broken_after_days: 33).broken_after_days_or_default).to eq 33
    end

    it "is broken with the default limit when the newest application is 20 days old" do
      scraped_days_ago(20)
      expect(authority.broken?).to be true
    end

    it "is not broken when the newest application is 20 days old and the limit is 33" do
      authority.update!(broken_after_days: 33)
      scraped_days_ago(20)
      expect(authority.broken?).to be false
    end

    it "is broken when the newest application is older than a raised limit" do
      authority.update!(broken_after_days: 33)
      scraped_days_ago(35)
      expect(authority.broken?).to be true
    end

    it "is broken when the newest application is older than a lowered limit" do
      authority.update!(broken_after_days: 7)
      scraped_days_ago(10)
      expect(authority.broken?).to be true
    end

    it "is not broken just inside the limit" do
      scraped_days_ago(13)
      expect(authority.broken?).to be false
    end

    it "is broken just outside the limit" do
      scraped_days_ago(15)
      expect(authority.broken?).to be true
    end

    it "is broken with no applications" do
      expect(authority.broken?).to be true
    end
  end

  # The same rule as #broken?, worked out in the database, for active authorities only
  describe ".broken and .working" do
    let(:authority) { create(:authority, morph_name: "planningalerts-scrapers/example") }

    def scraped_days_ago(days)
      create(:geocoded_application, authority:, council_reference: "DA-#{days}", date_scraped: days.days.ago)
    end

    def expect_broken(broken)
      expect(described_class.broken.include?(authority)).to be broken
      expect(described_class.working.include?(authority)).to be !broken
      expect(authority.broken?).to be broken
    end

    it("is broken with no applications") { expect_broken(true) }

    it "is broken just outside the default limit" do
      scraped_days_ago(15)
      expect_broken(true)
    end

    it "is working just inside the default limit" do
      scraped_days_ago(13)
      expect_broken(false)
    end

    it "is working when the newest application is inside a raised limit" do
      authority.update!(broken_after_days: 33)
      scraped_days_ago(20)
      expect_broken(false)
    end

    it "is broken when the newest application is older than a lowered limit" do
      authority.update!(broken_after_days: 7)
      scraped_days_ago(10)
      expect_broken(true)
    end

    it "uses the newest application" do
      scraped_days_ago(40)
      scraped_days_ago(2)
      expect_broken(false)
    end

    it "leaves out disabled authorities" do
      authority.update!(disabled: true)
      expect(described_class.broken).not_to include(authority)
      expect(described_class.working).not_to include(authority)
    end

    it "leaves out authorities with no scraper" do
      authority.update!(morph_name: nil)
      expect(described_class.broken).not_to include(authority)
      expect(described_class.working).not_to include(authority)
    end
  end

  describe ".with_alert_count_and_last_new_application" do
    let(:authority) { create(:authority) }

    def loaded
      described_class.with_alert_count_and_last_new_application.find(authority.id)
    end

    it "counts the active alerts linked to the authority" do
      create_list(:alert, 2, authority:)
      create(:unsubscribed_alert, authority:)
      create(:alert, authority: create(:authority))
      expect(loaded.alert_count).to eq 2
    end

    it "counts no alerts as zero" do
      expect(loaded.alert_count).to eq 0
    end

    it "gives when the newest application was first scraped" do
      create(:geocoded_application, authority:, council_reference: "DA-1", date_scraped: Time.utc(2026, 3, 1))
      create(:geocoded_application, authority:, council_reference: "DA-2", date_scraped: Time.utc(2026, 5, 1))
      expect(loaded.last_new_application_at).to eq Time.utc(2026, 5, 1)
    end

    it "gives no date with no applications" do
      expect(loaded.last_new_application_at).to be_nil
    end
  end

  describe "validating broken_after_days" do
    it "allows nil" do
      expect(build(:authority, broken_after_days: nil)).to be_valid
    end

    it "allows a positive whole number" do
      expect(build(:authority, broken_after_days: 1)).to be_valid
    end

    it "allows 3650 days, the longest limit" do
      expect(build(:authority, broken_after_days: 3650)).to be_valid
    end

    [0, -3, 2.5, 3651, 3_000_000].each do |value|
      it "does not allow #{value}" do
        authority = build(:authority, broken_after_days: value)
        expect(authority).not_to be_valid
        expect(authority.errors[:broken_after_days]).to be_present
      end
    end
  end

  describe "short name encoded" do
    let!(:a1) { create(:authority, short_name: "Blue Mountains", full_name: "Blue Mountains City Council") }
    let!(:a2) { create(:authority, short_name: "Blue Mountains (new one)", full_name: "Blue Mountains City Council (fictional new one)") }

    it "is constructed by replacing space by underscores and making it all lowercase" do
      expect(a1.short_name_encoded).to eq "blue_mountains"
    end

    it "removes any non-word characters (except for underscore)" do
      expect(a2.short_name_encoded).to eq "blue_mountains_new_one"
    end

    it "finds a authority by the encoded name" do
      expect(described_class.find_short_name_encoded("blue_mountains")).to eq a1
      expect(described_class.find_short_name_encoded("blue_mountains_new_one")).to eq a2
    end
  end

  describe "coverage_changed_at" do
    include ActiveSupport::Testing::TimeHelpers

    let(:authority) { create(:authority, morph_name: "an_authority") }

    # Not a travel_to the same second, so a later save is visibly later
    def changes_coverage_stamp?(&block)
      before = authority.reload.coverage_changed_at
      travel(1.minute, &block)
      authority.reload.coverage_changed_at != before
    end

    it "is set when the authority is created" do
      expect(authority.coverage_changed_at).to be_present
    end

    it "is set when the boundary changes" do
      boundary = RGeo::Geographic.spherical_factory(srid: 4326).then do |f|
        ring = f.linear_ring([f.point(0, 0), f.point(1, 0), f.point(1, 1), f.point(0, 0)])
        f.multi_polygon([f.polygon(ring)])
      end

      expect(changes_coverage_stamp? { authority.update!(boundary:) }).to be true
    end

    it "is set when the authority becomes inactive" do
      expect(changes_coverage_stamp? { authority.update!(disabled: true) }).to be true
    end

    it "is set when the scraper is removed" do
      expect(changes_coverage_stamp? { authority.update!(morph_name: "") }).to be true
    end

    it "is set when an inactive authority becomes active" do
      authority.update!(morph_name: nil)

      expect(changes_coverage_stamp? { authority.update!(morph_name: "an_authority") }).to be true
    end

    it "is not set when the scraper changes to another" do
      expect(changes_coverage_stamp? { authority.update!(morph_name: "another_scraper") }).to be false
    end

    it "is not set by an unrelated change" do
      expect(changes_coverage_stamp? { authority.update!(full_name: "A new name") }).to be false
    end
  end

  describe "#comments_per_week" do
    let(:authority) { create(:authority) }

    before do
      Timecop.freeze(Time.zone.local(2016, 1, 5))
    end

    after do
      Timecop.return
    end

    context "when the authority has no applications" do
      it { expect(authority.comments_per_week).to eq [] }
    end

    context "when the authority has applications" do
      before do
        create(
          :geocoded_application,
          authority:,
          date_scraped: Date.new(2015, 12, 24),
          id: 1
        )
      end

      context "when no comments" do
        it {
          expect(authority.comments_per_week).to eq [
            [Date.new(2015, 12, 20), 0],
            [Date.new(2015, 12, 27), 0],
            [Date.new(2016, 1, 3), 0]
          ]
        }
      end

      it "doesn't count hidden or unpublished comments" do
        create(:comment, application_id: 1, created_at: Date.new(2015, 12, 26))
        create(:comment, application_id: 1, created_at: Date.new(2015, 12, 26))
        create(:comment, application_id: 1, created_at: Date.new(2015, 12, 26))
        create(:comment, application_id: 1, created_at: Date.new(2016, 1, 4))
        create(:published_comment, hidden: true, application_id: 1, published_at: Date.new(2016, 1, 4))

        expect(authority.comments_per_week).to eq [
          [Date.new(2015, 12, 20), 0],
          [Date.new(2015, 12, 27), 0],
          [Date.new(2016, 1, 3), 0]
        ]
      end

      it "returns count of visible comments for each week since the first application was scraped" do
        create(:published_comment, application_id: 1, published_at: Date.new(2015, 12, 26))
        create(:published_comment, application_id: 1, published_at: Date.new(2015, 12, 26))
        create(:published_comment, application_id: 1, published_at: Date.new(2015, 12, 26))
        create(:published_comment, application_id: 1, published_at: Date.new(2016, 1, 4))

        expect(authority.comments_per_week).to eq [
          [Date.new(2015, 12, 20), 3],
          [Date.new(2015, 12, 27), 0],
          [Date.new(2016, 1, 3), 1]
        ]
      end
    end
  end
end
