Rails.application.routes.draw do
  # Declares :locale as a known option, so positional args (edit_room_path(code)) fill :id and
  # not the optional locale segment — also outside controllers (tests, channels, jobs).
  default_url_options locale: nil

  get "sitemap.xml", to: "home#sitemap", defaults: { format: :xml }, as: :sitemap
  get "robots.txt", to: "home#robots", defaults: { format: :text }, as: :robots
  # Plain-text summary of the site and its games for AI assistants (llmstxt.org).
  get "llms.txt", to: "home#llms", defaults: { format: :text }, as: :llms
  # Chrome's prefetch proxy asks here whether it may load pages ahead of time.
  get ".well-known/traffic-advice", to: "home#traffic_advice", as: :traffic_advice

  # Switches the language from the header picker and goes back to the same page in that language.
  get "language", to: "locales#update", as: :switch_locale

  get "up" => "rails/health#show", as: :rails_health_check

  # Playground for a game's scene while it's being built (open it on a phone on the same network).
  get "dev/character_hunt", to: "dev/character_hunt#show", as: :dev_character_hunt if Rails.env.development?

  # Hidden super admin. Its address is a secret kept in the encrypted credentials (admin_path), so
  # nothing in the code or on the site points to it; any other address is the normal 404.
  # Without the credential, production has no admin at all.
  if (admin_path = Rails.application.credentials.admin_path.presence || ("admin" unless Rails.env.production?))
    devise_for :admin_users, path: admin_path, path_names: { sign_in: "login", sign_out: "logout" },
                             controllers: { sessions: "admin/sessions" }
    namespace :admin, path: admin_path do
      root "dashboard#show"
      resources :rooms, only: %i[index show]
      resource :games, only: %i[show update], as: :games # every game at once: the catalog order and who's shown
      resource :settings, only: :update # site-wide switches (Christmas mode), on the Games page
      resources :challenges, only: %i[index show create] do # the weekly solo challenges
        resources :entries, only: :destroy, controller: "challenge_entries"
      end
      resources :posts # the blog
    end
  end

  # A finished solo run, sent to its weekly challenge (JSON from the solo game page).
  post "solo-games/challenges/:code/entries", to: "challenge_entries#create", as: :challenge_entries
  post "solo-games/:slug/played", to: "solo#played", as: :solo_played # a practice run, for the stats

  # English has no prefix; every other language gets one ("/es/games"). Room pages use the
  # room's own language whatever the prefix (see ApplicationController#room_locale).
  scope "(:locale)", locale: /es/ do
    root "home#index"
    get "games", to: "games#index", as: :games
    get "games/:slug", to: "games#show", as: :game

    get "privacy", to: "pages#privacy", as: :privacy
    get "about",   to: "pages#about",   as: :about
    get "contact", to: "pages#contact", as: :contact
    get "christmas-games", to: "pages#christmas", as: :christmas
    get "blog", to: "blog#index", as: :blog
    get "blog/:slug", to: "blog#show", as: :blog_post
    get "solo-games", to: "solo_games#index", as: :solo_games
    get "solo-games/challenges/:code", to: "solo_games#challenge", as: :solo_challenge
    get "solo-games/:slug", to: "solo#show", as: :solo_game # a game played alone, on one screen

    resources :rooms, only: [:create, :show, :edit, :update] do
      member do
        post "start"
        get "playing"
        post "change_game"
        get "players"
        delete "players/:player_id", action: :remove_player, as: :remove_player
        post "rating"
        patch "reactions"
        # Draw My Words routes
        post "draw-my-words/config", action: :config, controller: "games/draw_my_words_host"
        post "draw-my-words/tick", action: :tick, controller: "games/draw_my_words_host"
        post "draw-my-words/drawing", action: :drawing, controller: "games/draw_my_words_player"
        post "draw-my-words/vote", action: :vote, controller: "games/draw_my_words_player"
        post "draw-my-words/done", action: :done, controller: "games/draw_my_words_player"
      end
    end

    get "join", to: "join#show", as: :find_room
    get "join/:code", to: "rooms#join", as: :join_room
    post "join/:code", to: "rooms#player_join", as: :submit_join
  end
end
