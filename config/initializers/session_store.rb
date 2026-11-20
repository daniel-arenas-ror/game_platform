# The session cookie gets an expiry date, so phones keep it on disk. A cookie without one lives
# only in memory, and iPhones lose it when iOS closes Safari in the background (player on WhatsApp
# or with the phone locked): back in the room, the phone had no player and got the host's screen.
# Same key as Rails' default, so sessions from before this change carry on. Renewed on every
# request, so it only runs out after a week without a visit.
Rails.application.config.session_store :cookie_store, key: "_game_platform_session", expire_after: 1.week
