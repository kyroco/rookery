import Config

if config_env() == :test do
  # Two registrations: this library's own app, which is loaded in its tests, and an app that
  # is not in the release, whose page module does not exist.
  config :rookery, :apps,
    rookery: [
      pages: [
        {:main, "/present", Rookery.Test.PresentLive},
        {:main, "/present/other", Rookery.Test.PresentLive, :other}
      ],
      routes: [
        {:main, :get, "/present-route", Rookery.Test.PresentController, :show},
        {:main, :post, "/present-route", Rookery.Test.PresentController, :create}
      ],
      links: [
        {:sidebar, "Present page", "/present"},
        {:footer, "Help", "/help"},
        {:footer, "Status", "/status", icon: "signal", blurb: "Is it up"}
      ],
      settings: [{:greeting, "Greeting the page shows", "hello"}],
      panels: [{:host_top, Rookery.Test.PresentPanel}],
      jobs: [
        {"0 3 * * *", Rookery.Test.NightlyWorker},
        {"*/5 * * * *", Rookery.Test.NightlyWorker, queue: :maintenance}
      ],
      migrations: [{Rookery.Test.Repo, "priv/repo/migrations"}],
      provides: [
        {:greeter, Rookery.Test.Greeter},
        {:missing_module, Rookery.Test.NoSuchModule},
        {:shared, Rookery.Test.Greeter},
        {:greetings, Rookery.Test.Greeter},
        {:greetings, Rookery.Test.OtherGreeter}
      ]
    ],
    not_in_release: [
      pages: [{:main, "/absent", Rookery.Test.AbsentLive}],
      routes: [{:main, :get, "/absent-route", Rookery.Test.AbsentController, :show}],
      links: [{:sidebar, "Absent page", "/absent"}],
      settings: [{:absent_setting, "A setting nobody sees", 1}],
      panels: [{:host_top, Rookery.Test.AbsentPanel}, {:host_bottom, Rookery.Test.AbsentPanel}],
      jobs: [{"* * * * *", Rookery.Test.AbsentWorker}],
      migrations: [{Rookery.Test.Repo, "priv/repo/migrations"}],
      provides: [
        {:absent_greeter, Rookery.Test.AbsentGreeter},
        {:shared, Rookery.Test.AbsentGreeter},
        {:greetings, Rookery.Test.AbsentGreeter}
      ]
    ]

  # The points the host of these tests declares: one an app fills, one only an absent app fills,
  # one several apps fill, and one that is required.
  config :rookery, :points,
    greeter: [behaviour: Rookery.Test.Greeting, stand_in: Rookery.Test.SilentGreeter],
    absent_greeter: [behaviour: Rookery.Test.Greeting, stand_in: Rookery.Test.SilentGreeter],
    greetings: [behaviour: Rookery.Test.Greeting, many: true],
    must_greet: [behaviour: Rookery.Test.Greeting, required: true]

  config :rookery, Rookery.Test.Endpoint,
    secret_key_base: String.duplicate("a", 64),
    live_view: [signing_salt: "rookery-test-salt"],
    server: false

  config :phoenix, :json_library, Jason
end

config :logger, level: :warning
