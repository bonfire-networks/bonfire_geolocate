defmodule Bonfire.Geolocate.MapLiveBrowserTest do
  @moduledoc "A map with one place is drawn, and the place's popup shows its name as text. The map is drawn by JS, so this runs in a browser, with the built bundle (`just js-ext-build`) and the network (for the map style). Run with HOSTNAME=localhost and matching SERVER_PORT/PUBLIC_PORT values so the browser URL and socket origin use the test server."
  use ExUnit.Case, async: false

  alias Wallaby.{Browser, Query}
  require Browser
  import Wallaby.Browser, only: [execute_query: 2]
  alias Bonfire.Common.Repo

  @moduletag :ui
  @moduletag :browser
  if System.get_env("PHX_SERVER") not in ~w(yes true 1),
    do: @moduletag(skip: "Run with just test-ui-browser and a free SERVER_PORT")

  @endpoint Application.compile_env!(:bonfire, :endpoint_module)

  @password "map-browser-password"

  @name ~s(<img src=x onerror="window.__xss=1">Fish & Chips)

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(Repo)
    :ok = Ecto.Adapters.SQL.Sandbox.mode(Repo, {:shared, self()})
    {:ok, _} = Application.ensure_all_started(:wallaby)
    {:ok, session} = Wallaby.start_session()
    on_exit(fn -> Wallaby.end_session(session) end)

    account = Bonfire.Me.Fake.fake_account!(%{credential: %{password: @password}})
    user = Bonfire.Me.Fake.fake_user!(account)

    %{session: Browser.resize_window(session, 1440, 1000), user: user}
  end

  test "a map with one place shows its marker, whose popup has the place's name as text",
       %{session: session, user: user} do
    Bonfire.Geolocate.Simulate.fake_geolocation!(nil, nil, %{name: @name, lat: 50.5, long: -3.5})

    session
    |> sign_in(user)
    |> Browser.visit(@endpoint.url() <> "/map")
    |> Browser.assert_has(Query.css(".phx-connected leaflet-map"))
    |> assert_in_map("return map.querySelectorAll('.leaflet-marker-icon').length", 1)
    |> Browser.execute_script("""
    document.querySelector('leaflet-map').shadowRoot.querySelector('.leaflet-marker-icon')
      .dispatchEvent(new MouseEvent('click', {bubbles: true}));
    """)
    |> assert_in_map(
      "return map.querySelector('.leaflet-popup-content')?.textContent",
      "Fish & Chips"
    )
    |> assert_in_map("return map.querySelectorAll('.leaflet-popup-content img').length", 0)
    # `false` rather than nil, which a script that failed would give too
    |> assert_in_map("return '__xss' in window", false)
  end

  defp sign_in(session, user) do
    session
    |> Browser.visit(@endpoint.url() <> "/login")
    |> Browser.fill_in(Query.fillable_field("login_fields[email_or_username]"),
      with: user.character.username
    )
    |> Browser.fill_in(Query.fillable_field("login_fields[password]"), with: @password)
    |> Browser.click(Query.css("#login_submit_btn"))
    |> Browser.assert_has(Query.css(".phx-connected #sidebar-feeds-link"))
  end

  # what `script` returns, given `map` (the map's shadow root, which CSS queries on the page do not reach), polled for up to 10 seconds as the bundle loads
  defp assert_in_map(session, script, expected, tries \\ 50) do
    result = in_map(session, script)

    cond do
      result == expected ->
        session

      tries > 1 ->
        Process.sleep(200)
        assert_in_map(session, script, expected, tries - 1)

      true ->
        flunk("#{script}: expected #{inspect(expected)}, got #{inspect(result)}")
    end
  end

  defp in_map(session, script) do
    Browser.execute_script(
      session,
      """
      const map = document.querySelector('leaflet-map')?.shadowRoot;
      if (!map) return null;
      #{script}
      """,
      fn result -> send(self(), {:in_map, result}) end
    )

    receive do
      {:in_map, result} -> result
    end
  end
end
