require "test_helper"

class AdminPostsTest < ActionDispatch::IntegrationTest
  PASSWORD = "correct horse battery".freeze

  setup do
    Admin::SessionsController::RATE_LIMIT_STORE.clear
    @admin = AdminUser.create!(email: "admin-#{SecureRandom.hex(4)}@example.com", password: PASSWORD)
    @game  = Game.create!(name: "Test Game #{SecureRandom.hex(3)}", code: "test_#{SecureRandom.hex(3)}", description: "x")
    @tag   = SecureRandom.hex(4) # tests share one DB in parallel: each deletes only its own posts
    @post  = Post.create!(title: "Test Night #{@tag}", body: "## Tips\n\n**Fun**", active: true)
  end

  teardown do
    Post.where(title: /#{@tag}/).delete_all
    @game.delete
    @admin.delete
  end

  def log_in
    post admin_user_session_path, params: { admin_user: { email: @admin.email, password: PASSWORD } }
  end

  test "the blog pages need a login" do
    get admin_posts_path
    assert_redirected_to new_admin_user_session_path
    post admin_posts_path, params: { post: { title: "x" } }
    assert_redirected_to new_admin_user_session_path
    assert_not Post.where(title: "x").exists?
  end

  test "lists the posts and is in the menu" do
    log_in
    get admin_posts_path
    assert_response :success
    assert_select "nav[aria-label=Admin] a[aria-current=page]", "Blog"
    assert_select "td a[href=?]", admin_post_path(@post), @post.title
    assert_select "td", "live"
  end

  test "creates a post with its games and shows the preview" do
    log_in
    get new_admin_post_path(post_locale: "es")
    assert_response :success
    assert_select "select#post_locale option[selected][value=es]"

    title = "Test Juegos #{@tag}"
    assert_difference -> { Post.where(title:).count } do
      post admin_posts_path, params: { post: {
        title:, subtitle: "Para todos", body: "# Hola\n\n<script>x</script>Texto", locale: "es", active: "1",
        meta_description: "Ideas", youtube_url: "https://youtu.be/dQw4w9WgXcQ",
        translation_id: @post.id.to_s, game_ids: [ "", @game.id.to_s ], tag_list: "Icebreakers, Reuniones online"
      } }
    end
    created = Post.find_by(title:)
    assert_redirected_to admin_post_path(created)
    assert_equal [ @game.id ], created.game_ids
    assert_equal %w[icebreakers reuniones-online], created.tags
    assert_equal created.id, @post.reload.translation_id
    assert created.published_at

    follow_redirect!
    assert_select "article h1", title
    assert_select "article .blog-body h2", "Hola"
    assert_select "article script", false
    assert_select "article .chip", @game.name
  end

  test "shows the errors and keeps the form" do
    log_in
    post admin_posts_path, params: { post: { title: "Test Bad #{@tag}", body: "", slug: "Bad Slug" } }
    assert_response :unprocessable_entity
    assert_select "[role=alert] li", minimum: 1
  end

  test "edits and deletes a post" do
    log_in
    patch admin_post_path(@post), params: { post: { title: "Test Edited #{@tag}", active: "0" } }
    assert_redirected_to admin_post_path(@post)
    assert_equal "draft", @post.reload.status

    delete admin_post_path(@post)
    assert_redirected_to admin_posts_path
    assert_not Post.where(id: @post.id).exists?
  end
end
