# frozen_string_literal: true

require "spec_helper"

describe ApplicationHelper do
  describe "#meters_in_words" do
    it "converts a distance in metres to simple concise text" do
      expect(helper.meters_in_words(2000.0)).to eq("2 km")
      expect(helper.meters_in_words(500.0)).to eq("500 m")
    end

    it "rounds distances in km to the nearest 100m" do
      expect(helper.meters_in_words(2345.0)).to eq("2.3 km")
    end

    it "rounds distances in metres to nearest 10m" do
      expect(helper.meters_in_words(923.45)).to eq("920 m")
    end

    it "rounds distances less than 100 metres to nearest metre" do
      expect(helper.meters_in_words(84.23)).to eq("84 m")
    end

    it "uses the singular when appropriate" do
      expect(helper.meters_in_words(1000.0)).to eq("1 km")
      expect(helper.meters_in_words(1.0)).to eq("1 m")
    end
  end

  describe "#significant_figure" do
    it "rounds to two significant figures" do
      expect(helper.significant_figure(0.164, 2)).to eq(0.16)
      expect(helper.significant_figure(1.64, 2)).to eq(1.6)
      expect(helper.significant_figure(16.4, 2)).to eq(16)
      expect(helper.significant_figure(164.0, 2)).to eq(160)
      expect(helper.significant_figure(1640.0, 2)).to eq(1600)
    end

    it "rounds to one significant figure" do
      expect(helper.significant_figure(0.164, 1)).to eq(0.2)
      expect(helper.significant_figure(1.64, 1)).to eq(2)
      expect(helper.significant_figure(16.4, 1)).to eq(20)
      expect(helper.significant_figure(164.0, 1)).to eq(200)
      expect(helper.significant_figure(1640.0, 1)).to eq(2000)
    end

    it "rounds zero without freaking out" do
      expect(helper.significant_figure(0.0, 1)).to eq(0)
    end

    it "rounds negative numbers" do
      expect(helper.significant_figure(-2.34, 2)).to eq(-2.3)
    end
  end

  describe "#years_collecting_data" do
    it "counts complete years since the first application was scraped" do
      Timecop.freeze(Date.new(2026, 8, 3)) do
        expect(helper.years_collecting_data).to eq(16)
      end
    end

    it "doesn't count the current year until the anniversary" do
      Timecop.freeze(Date.new(2025, 12, 12)) { expect(helper.years_collecting_data).to eq(15) }
      Timecop.freeze(Date.new(2025, 12, 13)) { expect(helper.years_collecting_data).to eq(16) }
    end
  end

  describe "#crawler?" do
    it "spots the crawlers that dominated our first day of browser monitoring" do
      expect(helper.crawler?("Mozilla/5.0 (compatible; Baiduspider-render/2.0; +http://www.baidu.com/search/spider.html)")).to be true
      expect(helper.crawler?("Mozilla/5.0 (compatible; bingbot/2.0; +http://www.bing.com/bingbot.htm)")).to be true
      expect(helper.crawler?("Mozilla/5.0 (compatible; Bytespider; spider-feedback@bytedance.com)")).to be true
      expect(helper.crawler?("Sogou web spider/4.0")).to be true
      expect(helper.crawler?("Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)")).to be true
      expect(helper.crawler?("facebookexternalhit/1.1")).to be true
    end

    it "treats real people as real people, including in-app browsers" do
      expect(helper.crawler?("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1")).to be false
      expect(helper.crawler?("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Safari/537.36")).to be false
      # The Facebook in-app browser, as opposed to facebookexternalhit
      expect(helper.crawler?("Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Mobile Safari/537.36 [FBAN/FB4A;FBAV/470.0.0.30.109;]")).to be false
    end

    it "assumes a request with no user agent is a person" do
      expect(helper.crawler?(nil)).to be false
      expect(helper.crawler?("")).to be false
    end
  end

  describe "#our_sanitize" do
    it "removes style attributes" do
      expect(helper.our_sanitize(%(<p style="background:url(javascript:alert(1))">Hi</p>))).to eql "<p>Hi</p>"
    end
  end
end
