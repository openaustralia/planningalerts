# typed: strict
# frozen_string_literal: true

class ApiController < ApplicationController
  extend T::Sig

  MAX_LOG_LINES = 1000

  before_action :check_api_parameters
  before_action :require_api_key
  before_action :authenticate_bulk_api, only: %i[all date_scraped]
  before_action :authenticate_authorities_api, only: :authorities
  before_action :authenticate_uncovered_alerts_api, only: :uncovered_alerts
  before_action :log_api_call
  before_action :update_api_usage

  # This is disabled because at least one commercial user of the API is doing
  # GET requests for JSONP instead of using XHR
  # TODO: #2161 Remove this line to re-enable CSRF protection on API actions
  skip_before_action :verify_authenticity_token,
                     only: %i[authorities authority suburb_postcode point area date_scraped all]

  # Show Authorities list
  sig { void }
  def authorities
    authorities = T.let(Authority.enabled.order(:state, :full_name), T.untyped)
    @stats = T.let(params[:stats] == "1", T.nilable(T::Boolean))
    @last_log_lines = T.let(last_log_lines, T.nilable(Integer))

    # Limit what we're loading to stop the boundary data from getting loaded
    columns = %i[id state short_name full_name population_2021 updated_at morph_name scraper_authority_label broken_after_days
                 wikidata_id asgs_2021 website_url]
    columns << :last_scraper_run_log if @last_log_lines
    authorities = authorities.select(*columns, "boundary IS NOT NULL AS has_boundary")
    authorities = authorities.select(Authority::ALERT_COUNT_SQL).includes(:github_issue) if @stats

    api_render_authorities(authorities, "Authorities")
  end

  # The admin uncovered alerts report, counts only
  sig { void }
  def uncovered_alerts
    @report = T.let(UncoveredAlertsReport.new, T.nilable(UncoveredAlertsReport))
    respond_to do |format|
      format.json { render "uncovered_alerts", formats: :json }
    end
  end

  # List applications for an authority
  sig { void }
  def authority
    params_authority_id = T.cast(params[:authority_id], String)

    # TODO: #2162 Handle the situation where the authority name isn't found
    authority = Authority.find_short_name_encoded!(params_authority_id)
    apps = authority.applications.visible.order(first_date_scraped: :desc)
    api_render_apps(apps, "Recent applications from #{authority.full_name_and_state}")
  end

  sig { void }
  def suburb_postcode
    apps = Application.visible.order(first_date_scraped: :desc)
    descriptions = []
    if params[:suburb]
      descriptions << params[:suburb]
      apps = apps.where(suburb: params[:suburb])
    end
    if params[:state]
      descriptions << params[:state]
      apps = apps.where(state: params[:state])
    end
    # TODO: #2162 Check that it's a valid postcode (i.e. numerical and four digits)
    if params[:postcode]
      descriptions << params[:postcode]
      apps = apps.where(postcode: params[:postcode])
    end
    api_render_apps(apps, "Recent applications in #{descriptions.join(', ')}")
  end

  sig { void }
  def point
    params_radius = T.cast(params[:radius], T.nilable(T.any(String, Numeric)))
    params_area_size = T.cast(params[:area_size], T.nilable(T.any(String, Numeric)))
    params_lat = T.cast(params[:lat], T.any(String, Numeric))
    params_lng = T.cast(params[:lng], T.any(String, Numeric))

    radius = if params_radius
               params_radius.to_f
             elsif params_area_size
               params_area_size.to_f
             else
               Alert::DEFAULT_RADIUS.to_f
             end
    location = Location.new(lat: params_lat.to_f, lng: params_lng.to_f)
    location_text = location.to_s
    point = RGeo::Geographic.spherical_factory.point(location.lng, location.lat)
    applications = Application.visible.where("ST_DWithin(lonlat, ?, ?)", point.to_s, radius)
    applications = applications.reorder(first_date_scraped: :desc)
    api_render_apps(
      applications,
      "Recent applications within #{help.meters_in_words(radius)} of #{location_text}"
    )
  end

  sig { void }
  def area
    lat0 = params[:bottom_left_lat]
    lng0 = params[:bottom_left_lng]
    lat1 = params[:top_right_lat]
    lng1 = params[:top_right_lng]
    api_render_apps(
      Application.visible.order(first_date_scraped: :desc).where(lat: lat0..lat1, lng: lng0..lng1),
      "Recent applications in the area (#{lat0},#{lng0}) (#{lat1},#{lng1})"
    )
  end

  sig { void }
  def date_scraped
    params_date_scraped = T.cast(params[:date_scraped], String)

    begin
      date = Date.parse(params_date_scraped)
    rescue ArgumentError => e
      raise e unless e.message == "invalid date"
    end

    if date
      api_render_apps(Application.visible.order(date_scraped: :desc).where(date_scraped: date.beginning_of_day...date.end_of_day), "All applications collected on #{date}")
    else
      render_error("invalid date_scraped", :bad_request)
    end
  end

  # Note that this returns results in a slightly different format than the
  # other API calls because the paging is done differently (via scrape time rather than page number)
  sig { void }
  def all
    # TODO: #2161 Check that params page and v aren't being used
    apps = Application.visible.includes(:authority).order(:id)
    apps = apps.where("id > ?", params[:since_id]) if params[:since_id]

    # Limiting number of records that are returned
    applications = apps.limit(Application.max_per_page_all_api).to_a
    # When there's nothing new to return we leave the cursor where the client
    # left it. Falling back to the last visible application would move the
    # cursor backwards whenever the most recent applications are hidden.
    # If there's no cursor at all (initial request with nothing visible)
    # return 0, which is equivalent to no since_id, so that clients always
    # get an integer they can feed back.
    max_id = applications.last&.id || params[:since_id]&.to_i || 0

    respond_to do |format|
      format.json do
        @applications = applications
        @max_id = T.let(max_id, T.nilable(Integer))
        render "all", formats: :json
      end
      # Use of the js extension is deprecated. See
      # https://github.com/openaustralia/planningalerts/issues/679
      # TODO: #2161 Remove when it's no longer used
      format.js do
        @applications = applications
        @max_id = T.let(max_id, T.nilable(Integer))
        render "all", formats: :json, content_type: Mime[:json]
      end
      # Doesn't make sense (I think) to support georss and geojson here
    end
  end

  private

  sig { void }
  def check_api_parameters
    valid_parameter_keys = %w[
      format action controller
      authority_id
      page
      postcode
      suburb state
      lat lng radius area_size
      bottom_left_lat bottom_left_lng top_right_lat top_right_lng
      count v key since_id date_scraped
      stats last_log_lines
    ]

    # Parameter error checking (only do it on the API calls)
    invalid_parameter_keys = params.keys - valid_parameter_keys
    return if invalid_parameter_keys.empty?

    render_error(
      "Bad request: Invalid parameter(s) used: #{invalid_parameter_keys.sort.join(', ')}",
      :bad_request
    )
  end

  sig { void }
  def require_api_key
    params_key = T.cast(params[:key], T.nilable(String))

    if params_key
      @current_api_key = T.let(ApiKey.find_valid(params_key), T.nilable(ApiKey))
      # return if everything is fine
      return if @current_api_key
    end

    # TODO: #2161 Refactor this
    key = ApiKey.find_by(value: params_key)

    reason = if key.nil?
               "use a valid api key"
             elsif key.expired?
               "api key has expired"
             elsif key.disabled?
               "api key is disabled"
             else
               raise "Unexpected"
             end
    render_error("not authorised - #{reason}", :unauthorized)
  end

  sig { void }
  def authenticate_bulk_api
    # This should only be called after require_api_key doesn't error so @current_api_key should always be non-nil
    return if T.must(@current_api_key).bulk?

    render_error("no bulk api access", :unauthorized)
  end

  # Flipper decides who gets the authorities list, and separately its costlier extra details
  sig { void }
  def authenticate_authorities_api
    user = T.must(@current_api_key).user
    if !Flipper.enabled?(:authorities_api, user)
      render_error("no authorities api access", :unauthorized)
    elsif (params.key?(:stats) || params.key?(:last_log_lines)) && !Flipper.enabled?(:authorities_api_stats, user)
      render_error("no authorities api stats access", :unauthorized)
    end
  end

  sig { void }
  def authenticate_uncovered_alerts_api
    return if Flipper.enabled?(:authorities_api_uncovered_alerts, T.must(@current_api_key).user)

    render_error("no uncovered alerts api access", :unauthorized)
  end

  # Positive whole numbers only, capped to limit memory and response size
  sig { returns(T.nilable(Integer)) }
  def last_log_lines
    lines = T.let(Integer(params[:last_log_lines].to_s, 10, exception: false), T.nilable(Integer))
    [lines, MAX_LOG_LINES].min if lines&.positive?
  end

  sig { void }
  def log_api_call
    LogApiCallJob.perform_async(
      request.query_parameters["key"],
      request.remote_ip,
      request.fullpath,
      permitted_params.merge(
        controller: params[:controller],
        action: params[:action],
        format: params[:format]
      ).to_hash,
      request.headers["User-Agent"],
      Time.zone.now.to_f
    )
  end

  sig { void }
  def update_api_usage
    # This is doing everything in UTC which means that the "daily" period does *not* start at midnight Australian time which is somewhat
    # confusing. It's not hugely important in the grand scheme of things as the daily usage is more used to see the order of magnitude
    # of usage. The detailed usage of users is capped via the rack middleware which is going to be accurate.
    # TODO: #2161 Switch over to using an Australian time zone
    UpdateApiUsageJob.perform_async(T.must(@current_api_key).id, Time.zone.today.to_s)
  end

  sig { params(error_text: String, status: Symbol).void }
  def render_error(error_text, status)
    respond_to do |format|
      format.json do
        render json: { error: error_text }, status:
      end
      # Use of the js extension is deprecated. See
      # https://github.com/openaustralia/planningalerts/issues/679
      # TODO: #2161 Remove when it's no longer used
      format.js do
        render json: { error: error_text }, status:, content_type: Mime[:json]
      end
      format.geojson do
        render json: { error: error_text }, status:
      end
      format.rss do
        render plain: error_text, status:
      end
    end
  end

  sig { returns(Integer) }
  def per_page
    params_count = T.cast(params[:count], T.nilable(T.any(String, Numeric)))

    # Allow to set number of returned applications up to a maximum
    count = params_count&.to_i
    if count && count <= Application.max_per_page
      count
    else
      Application.max_per_page
    end
  end

  # Render Applications matched by API call
  sig { params(apps: T.untyped, description: String).void }
  def api_render_apps(apps, description)
    # typed_params = TypedParams[ApiRenderParams].new.extract!(params)
    applications = apps.includes(:authority).page(params[:page]).per(per_page)
    @applications = T.let(applications, T.untyped)
    @description = T.let(description, T.nilable(String))

    # In Rails 6.0 variants seem to not be able to be a string
    variants = :v2 if params[:v] == "2"

    respond_to do |format|
      # TODO: #2161 Move the template over to using an xml builder
      format.rss do
        render "index", format: :rss,
                        layout: false,
                        content_type: Mime[:xml]
      end
      format.json do
        # TODO: #2161 Document use of v parameter
        render "index", formats: :json,
                        variants:
      end
      # Use of the js extension is deprecated. See
      # https://github.com/openaustralia/planningalerts/issues/679
      # TODO: #2161 Remove when it's no longer used
      format.js do
        # TODO: #2161 Document use of v parameter
        render "index", formats: :json,
                        content_type: Mime[:json],
                        variants:
      end
      format.geojson do
        render "index"
      end
    end
  end

  # Render Authorities matched by API call
  sig { params(auths: T.untyped, description: String).void }
  def api_render_authorities(auths, description)
    # typed_params = TypedParams[ApiRenderParams].new.extract!(params)
    authorities = auths.page(params[:page]).per(per_page)
    @authorities = T.let(authorities, T.untyped)
    @description = T.let(description, T.nilable(String))

    # In Rails 6.0 variants seem to not be able to be a string
    variants = :v2 if params[:v] == "2"

    respond_to do |format|
      format.json do
        # TODO: #2161 Document use of v parameter
        render "authorities", formats: :json,
                              variants:
      end
    end
  end

  sig { returns(ApiController::Helper) }
  def help
    Helper.instance
  end

  class Helper
    include Singleton
    include ApplicationHelper
    include ActionView::Helpers::TextHelper
  end

  sig { returns(T.untyped) }
  def permitted_params
    params.permit(
      :authority_id, :suburb, :state, :postcode, :radius, :area_size,
      :lat, :lng, :bottom_left_lat, :bottom_left_lng, :top_right_lat,
      :top_right_lng, :date_scraped, :since_id, :key, :count, :page, :v,
      :stats, :last_log_lines
    )
  end
end
