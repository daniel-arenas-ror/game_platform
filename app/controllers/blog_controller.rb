# The public blog: posts written on the admin Blog page (Post), each in its own language.
class BlogController < ApplicationController
  include HtmlForAnyAccept
  prepend_before_action :serve_html_for_any_accept
  # A post lives in one language: /blog/<english-slug> stays English for every visitor.
  skip_before_action :redirect_to_preferred_locale, only: :show

  before_action { expires_in 10.minutes, public: true }

  def index
    @posts = Post.published.where(locale: I18n.locale.to_s).newest_first.limit(100).to_a
  end

  def show
    @post = Post.published.where(locale: I18n.locale.to_s, slug: params[:slug].to_s).first
    return redirect_from_other_language unless @post

    @translation = @post.translation if @post.translation&.published?
    @alternate_urls = [ @post, @translation ].compact.to_h { [ _1.locale.to_sym, helpers.blog_post_full_url(_1) ] }
    @games = Game.visible.where(:id.in => @post.game_ids.to_a, :slug.nin => [ nil, "" ]).to_a
    @more_posts = Post.published.where(locale: @post.locale, :id.ne => @post.id).newest_first.limit(3).to_a
  end

  private

  # A post opened in the other language (the header's language picker keeps the slug): its translation
  # when it has one, else that language's blog. A slug no post has is the normal 404.
  def redirect_from_other_language
    other = Post.published.where(slug: params[:slug].to_s).first
    raise Mongoid::Errors::DocumentNotFound.new(Post, slug: params[:slug]) unless other

    translation = other.translation if other.translation&.published? && other.translation.locale == I18n.locale.to_s
    redirect_to translation ? blog_post_path(slug: translation.slug) : blog_path
  end
end
