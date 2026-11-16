# Public pages are HTML only. Rails answers 406 when the Accept header names only types it can't
# render (text/plain, application/json), and a site checker that sends one sees an error page.
# These pages ignore Accept and always send the HTML; a format in the URL (.json) still 404s.
# Prepended, so it runs before the locale redirect reads request.format.
module HtmlForAnyAccept
  extend ActiveSupport::Concern

  private

  def serve_html_for_any_accept
    request.format = :html if params[:format].blank? && !request.format.html?
  end
end
