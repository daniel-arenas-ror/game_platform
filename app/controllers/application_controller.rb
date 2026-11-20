class ApplicationController < ActionController::Base
  LOCALE_COOKIE = :locale

  helper_method :current_player, :host_of?

  # Rooms this browser created (ids, newest last): its host screens. A few, so the cookie stays small.
  HOSTED_ROOMS_KEPT = 10

  around_action :switch_locale
  before_action :redirect_to_preferred_locale

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  def current_player
    return unless session[:player_id]

    @current_player ||= Player.where(id: session[:player_id]).first
    session[:player_id] = nil unless @current_player
    @current_player
  end

  # The host is the browser that created the room, never just a screen without a player: a phone
  # that lost its session (or anyone with the room code) would otherwise get the host's screen.
  def host_of?(room)
    return false unless room
    return current_player.nil? unless room.hosted # rooms from before the host mark

    Array(session[:hosted_rooms]).include?(room.id.to_s)
  end

  def mark_host!(room)
    session[:hosted_rooms] = (Array(session[:hosted_rooms]) - [ room.id.to_s ] + [ room.id.to_s ]).last(HOSTED_ROOMS_KEPT)
  end

  # English URLs have no prefix ("/games"), Spanish ones do ("/es/games").
  # Full URLs always name the canonical host (production), even on a page served at www.
  def default_url_options
    options = { locale: (I18n.locale == I18n.default_locale ? nil : I18n.locale) }
    host = Rails.configuration.x.canonical_host.presence
    host ? options.merge(host: host, protocol: "https") : options
  end

  private

  # A Google Analytics event for the next page this browser shows (AnalyticsHelper), for actions
  # that end in a redirect.
  def track_analytics(name, **params)
    flash[:analytics_events] = Array(flash[:analytics_events]) + [ { "name" => name, "params" => params.stringify_keys } ]
  end

  # The URL decides the language. Controllers that work inside a room override #room_locale,
  # so everyone in that room gets the room's language whatever link they came from.
  def switch_locale(&action)
    locale = room_locale.presence || params[:locale].presence || I18n.default_locale
    locale = I18n.default_locale unless I18n.available_locales.map(&:to_s).include?(locale.to_s)
    I18n.with_locale(locale, &action)
  end

  def room_locale
    nil
  end

  # Public pages without a prefix send visitors who prefer Spanish (picked in the header, or
  # their browser's language on a first visit) to the Spanish page. Crawlers have neither, so
  # they index both versions.
  def redirect_to_preferred_locale
    return unless request.get? && request.format.html? && params[:locale].blank? && room_locale.blank?
    return unless helpers.site_header?

    preferred = cookies[LOCALE_COOKIE].presence || browser_locale
    return if preferred.blank? || preferred.to_s == I18n.default_locale.to_s

    cookies.permanent[LOCALE_COOKIE] = preferred
    redirect_to url_for(request.path_parameters.merge(locale: preferred, params: request.query_parameters))
  end

  # A browser language we have ("es-CO" → "es") when it comes before English, else nil.
  def browser_locale
    request.headers["Accept-Language"].to_s.split(",").each do |entry|
      lang = entry.split(";").first.to_s.strip.first(2).downcase
      return nil if lang == I18n.default_locale.to_s
      return lang if I18n.available_locales.map(&:to_s).include?(lang)
    end
    nil
  end
end
