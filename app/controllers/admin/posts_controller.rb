module Admin
  # The blog: every post in both languages, newest first; write, preview, turn on/off and delete.
  class PostsController < BaseController
    before_action :load_post, only: %i[show edit update destroy]

    def index
      @locale = params[:locale_filter].presence_in(Post::LOCALES)
      scope = Post.newest_first
      scope = scope.where(locale: @locale) if @locale
      @posts = scope.limit(500).to_a
    end

    # The preview: the post as the public page will show it.
    def show; end

    def new
      @post = Post.new(locale: params[:post_locale].presence_in(Post::LOCALES) || "en")
      load_form
    end

    def create
      @post = Post.new(post_params)
      if @post.save
        redirect_to admin_post_path(@post), notice: "Post saved."
      else
        load_form
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      load_form
    end

    def update
      if @post.update(post_params)
        redirect_to admin_post_path(@post), notice: "Post saved."
      else
        load_form
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @post.destroy
      redirect_to admin_posts_path, notice: "“#{@post.title}” deleted."
    end

    private

    def load_post
      @post = Post.where(id: params[:id]).first
      redirect_to(admin_posts_path, alert: "That post doesn't exist.") unless @post
    end

    def load_form
      @games = Game.order_by(name: :asc).to_a
      @translations = Post.where(:id.ne => @post.id).newest_first.to_a
      @all_tags = Post.all_tags
    end

    def post_params
      params.require(:post).permit(:title, :subtitle, :body, :slug, :meta_title, :meta_description, :youtube_url,
                                   :active, :locale, :published_at, :translation_id, :tag_list, game_ids: [])
            .tap { |p| p[:game_ids] = Array(p[:game_ids]).compact_blank if p.key?(:game_ids) }
    end
  end
end
