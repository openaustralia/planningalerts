# frozen_string_literal: true

# Development data only. Safe to run again: anything already there, found by name, is left as it is.
abort "db/seeds.rb is development data and must not be loaded in production" if Rails.env.production?

User.find_or_create_by!(email: "admin@example.com") { |user| user.password = "password" }
jane = User.find_or_create_by!(email: "jane@example.com") { |user| user.password = "password" }

geo = RGeo::Geographic.spherical_factory(srid: 4326)

# The suburb of Marrickville in 13 points, traced from a map, so alerts there are covered. Only roughly the
# former council area, which was larger. Clockwise from the north, as [longitude, latitude].
marrickville_corners = [
  [151.1600, -33.8989], # Newington Road, north
  [151.1699, -33.9024], # Enmore Road
  [151.1707, -33.9015], # Enmore Road
  [151.1753, -33.9090], # Railway at Sydenham
  [151.1588, -33.9198], # Railway near Carrington Road
  [151.1570, -33.9234], # Tempe station
  [151.1427, -33.9202], # Cooks River at Steel Park
  [151.1410, -33.9129], # Wardell Road
  [151.1434, -33.9111], # Dulwich Hill station
  [151.1486, -33.9110], # Light rail line
  [151.1458, -33.9088], # Challis Avenue
  [151.1521, -33.9015], # Marrickville Park
  [151.1572, -33.9019]  # Park Road
]
marrickville_ring = geo.linear_ring((marrickville_corners + [marrickville_corners.first]).map { |lng, lat| geo.point(lng, lat) })

authority = Authority.find_or_create_by!(short_name: "Marrickville") do |a|
  a.assign_attributes full_name: "Marrickville Council",
                      state: "NSW",
                      email: "council@marrickville.nsw.gov.au",
                      population_2021: "81489",
                      morph_name: "planningalerts-scrapers/marrickville",
                      website_url: "http://www.marrickville.nsw.gov.au",
                      boundary: geo.multi_polygon([geo.polygon(marrickville_ring)]),
                      disabled: false
end

unless authority.applications.exists?(council_reference: "DA21/0642")
  CreateOrUpdateApplicationService.call(
    authority:,
    council_reference: "DA21/0642",
    attributes: {
      address: "28 Grey Street, Emu Plains NSW 2750",
      description: "Demolition of swimming pool",
      date_scraped: Time.zone.now,
      info_url: "http://bizsearch.penrithcity.nsw.gov.au/ePlanning/Pages/XC.Track/SearchApplication.aspx?id=489056",
      # Values that would normally be the result of geocoding
      suburb: "Emu Plains",
      state: "NSW",
      postcode: "2750",
      lat: -33.7543286,
      lng: 150.6486731
    }
  )
end

# A second authority whose scraper is still working, so a real import can be tried in development
logan = Authority.find_or_create_by!(short_name: "Logan") do |a|
  a.assign_attributes full_name: "Logan City Council",
                      state: "QLD",
                      email: "council@logan.qld.gov.au",
                      population_2021: "345098",
                      morph_name: "planningalerts-scrapers/logan",
                      website_url: "http://www.logan.qld.gov.au/",
                      wikidata_id: "Q1782552",
                      asgs_2021: "LGA34590",
                      disabled: false
end

unless logan.applications.exists?(council_reference: "SP/240/2026")
  CreateOrUpdateApplicationService.call(
    authority: logan,
    council_reference: "SP/240/2026",
    attributes: {
      address: "69 Fedrick Street, Boronia Heights QLD 4124",
      description: "SP354090 Building Format Plan (1 into 2 Lots) + Common Property + 69 Fedrick Street Community Titles Scheme",
      date_scraped: Time.zone.now,
      info_url: "https://devet.loganhub.com.au/#/applications/SP-240-2026",
      # Values that would normally be the result of geocoding
      suburb: "Boronia Heights",
      state: "QLD",
      postcode: "4124",
      lat: -27.686616,
      lng: 153.0238234
    }
  )
end

# Alerts at public landmarks, not anyone's home. Locations are approximate, set here so seeding needs no geocoder.
# Marrickville Town Hall is inside Marrickville's boundary above. The Dog on the Tuckerbox, near Gundagai, is not
# inside any authority's boundary, so it shows on the "Alerts not covered by an authority" admin page.
[
  ["Marrickville Town Hall, 303 Marrickville Road, Marrickville NSW 2204", -33.9095, 151.1563],
  ["The Dog on the Tuckerbox, 37 Annie Pyers Drive, Gundagai NSW 2722", -35.0270, 148.1230]
].each do |address, lat, lng|
  jane.alerts.find_or_create_by!(address:) do |alert|
    alert.assign_attributes lat:, lng:, lonlat: geo.point(lng, lat), radius_meters: Alert::DEFAULT_RADIUS
  end
end
# Normally run nightly. Records which authority covers each alert.
UpdateAlertAuthoritiesService.call

# Give admins the authorities API, its extra details, the uncovered alerts report and their documentation
Flipper.enable_group(:authorities_api, :admins)
Flipper.enable_group(:authorities_api_stats, :admins)
Flipper.enable_group(:authorities_api_uncovered_alerts, :admins)
