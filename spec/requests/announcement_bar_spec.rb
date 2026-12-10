# frozen_string_literal: true

require "spec_helper"

describe "Announcement bar" do
  include ActiveSupport::Testing::TimeHelpers

  it "shows the current announcement to a logged-out visitor" do
    create(:announcement, body: "We are updating the planning data tonight.")
    get about_path
    expect(response.body).to include("We are updating the planning data tonight.")
    expect(response).to have_site_layout
    expect(response).to have_no_broken_internal_links
    expect(response).to have_no_missing_assets
  end

  it "shows nothing when no announcement is live" do
    create(:announcement, published: false)
    get about_path
    expect(response.body).not_to include("site-announcement")
  end

  it "shows only the newest live announcement" do
    create(:announcement, body: "An older notice", created_at: 2.days.ago)
    create(:announcement, body: "The newer notice", created_at: 1.day.ago)
    get about_path
    expect(response.body).to include("The newer notice")
    expect(response.body).not_to include("An older notice")
  end

  it "does not show an announcement that has ended or not started" do
    create(:announcement, body: "Ended notice", ends_at: 1.hour.ago)
    create(:announcement, body: "Future notice", starts_at: 1.hour.from_now)
    get about_path
    expect(response.body).not_to include("Ended notice")
    expect(response.body).not_to include("Future notice")
  end

  it "keeps links and removes scripts from the body" do
    create(:announcement, body: %(See <a href="https://example.org/news">the news</a>.<script>alert(1)</script>))
    get about_path
    expect(response.body).to include(%(<a href="https://example.org/news">the news</a>))
    expect(response.body).not_to include("<script>alert(1)</script>")
  end

  # A browser shows the content of a textarea as plain text. If the cleaner reads
  # the markup differently from a browser it can turn that text into live
  # formatting, which is how markup gets past cleaners. The cleaner must read it
  # as a browser does, so people see the text the author wrote.
  it "shows text a browser treats as plain text as plain text" do
    create(:announcement, body: "Down <textarea><b>tonight</b></textarea> for maintenance")
    get about_path
    bar = Nokogiri::HTML5(response.body).at_css("#site-announcement")
    expect(bar.css("b")).to be_empty
    expect(bar.text).to include("Down <b>tonight</b> for maintenance")
  end

  it "removes images and headings, which do not belong in a one-line bar" do
    create(:announcement, body: %(<h1>Big</h1><img src="https://example.org/pixel.png">Notice text))
    get about_path
    expect(response.body).to include("Notice text")
    expect(response.body).not_to include("example.org/pixel.png")
    expect(response.body).not_to include("<h1>Big</h1>")
  end

  it "still renders the page when the announcement cannot be loaded" do
    allow(Announcement).to receive(:current).and_raise(ActiveRecord::ConnectionNotEstablished)
    allow(Sentry).to receive(:capture_exception)
    get about_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("site-announcement")
  end

  it "reports to Sentry when the announcement cannot be loaded, so a missing bar is noticed" do
    error = ActiveRecord::StatementInvalid.new("relation announcements does not exist")
    allow(Announcement).to receive(:current).and_raise(error)
    allow(Sentry).to receive(:capture_exception)
    get about_path
    expect(Sentry).to have_received(:capture_exception).with(error)
  end

  # The bar is part of the page HTML. If a shared cache such as Cloudflare stored pages, an unpublished or ended
  # announcement would keep showing until the cache expired. Pages go out as private today, and Cloudflare reports
  # them as DYNAMIC, so nothing stores them. Change this deliberately, and purge the cache on publish if you do.
  it "sends pages as private, so shared caches do not keep an old announcement" do
    create(:announcement)
    get about_path
    expect(response.headers["Cache-Control"]).to include("private")
  end

  describe "dismissing" do
    let(:dismissal_key_pattern) { /data-dismissal-key=["']([^"']+)["']/ }

    it "gives the bar a key and a close button that scripts reveal" do
      announcement = create(:announcement)
      get about_path
      expect(response.body[dismissal_key_pattern, 1]).to eq announcement.dismissal_key
      expect(response.body).to include("site-announcement-close")
    end

    it "gives the bar a new key after the announcement is edited" do
      announcement = create(:announcement)
      get about_path
      original = response.body[dismissal_key_pattern, 1]
      travel 1.minute
      announcement.update!(body: "Edited")
      get about_path
      expect(response.body[dismissal_key_pattern, 1]).not_to eq original
    end
  end

  describe "layouts" do
    include Devise::Test::IntegrationHelpers

    before { create(:announcement, body: "Layout check notice") }

    it "shows on an ordinary page, which uses the main layout" do
      get about_path
      expect(response.body).to include("Layout check notice")
    end

    # The profile layout renders the main layout inside itself, so the bar comes with it
    it "shows on the profile pages, which use the profile layout" do
      sign_in create(:confirmed_user)
      get alerts_path
      expect(response.body).to include("Your account")
      expect(response.body).to include("Layout check notice")
      expect(response).to have_site_layout
      expect(response).to have_no_broken_internal_links
      expect(response).to have_no_missing_assets
    end

    it "does not appear in API responses" do
      # Disable the logging of the API call to elasticsearch, as the API specs do
      allow(LogApiCallService).to receive(:call).and_return(nil)
      Flipper.enable(:authorities_api)
      host! "api.planningalerts.org.au"
      get "/authorities.json", params: { key: create(:api_key).value }
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("Layout check notice")
      expect(response.media_type).to eq "application/json"
    end
  end
end
