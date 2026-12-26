defmodule Bonfire.Geolocate.WithoutPostGISTest do
  @moduledoc """
  An instance whose Postgres has no PostGIS: places are off, and everything else works.

  Only runs with `just test-without-postgis`, which starts a plain Postgres where the app's user isn't a superuser, as on most managed hosts.
  """
  use Bonfire.Geolocate.ConnCase, async: false
  @moduletag :without_postgis

  import Bonfire.Common.Config, only: [repo: 0]
  import Bonfire.Common.Extend, only: [extension_enabled?: 1, module_enabled?: 1]
  import Bonfire.UI.Common.Testing.Helpers, only: [conn: 1, wait_async: 1]

  import PhoenixTest,
    only: [visit: 2, click_button: 3, assert_has: 2, assert_has: 3, refute_has: 2]

  alias Bonfire.Common.Repo.MissingTables
  alias Bonfire.Me.Users
  alias Bonfire.Posts
  alias Bonfire.Social.FeedLoader

  setup do
    account = fake_account!()
    me = fake_user!(account)

    {:ok, conn: conn(user: me, account: account), me: me}
  end

  test "the database has the extensions Bonfire needs, and not PostGIS" do
    %{rows: rows} = repo().query!("SELECT extname FROM pg_extension")
    extensions = List.flatten(rows)

    assert "citext" in extensions
    assert "pg_trgm" in extensions
    refute "postgis" in extensions
  end

  test "only the tables of places are missing, and only geolocate is disabled" do
    assert Enum.sort(MissingTables.missing_schemas()) == [
             Bonfire.Geolocate.Geolocation,
             Bonfire.Geolocate.PrimaryGeolocation
           ]

    refute extension_enabled?(:bonfire_geolocate)
    refute module_enabled?(Bonfire.Geolocate.Geolocations)
    refute module_enabled?(Bonfire.Geolocate.PrimaryGeolocations)
    assert module_enabled?(Bonfire.Me.Users)
    assert module_enabled?(Bonfire.Posts)
  end

  test "a post is published, and shows in the feed and on its author's profile", %{
    conn: conn,
    me: me
  } do
    text = "no postgis here #{System.unique_integer([:positive])}"

    assert {:ok, _post} =
             Posts.publish(
               current_user: me,
               post_attrs: %{post_content: %{html_body: text}},
               boundary: "public"
             )

    conn |> visit("/feed/local") |> assert_has("[data-id=feed] article", text: text)
    conn |> visit("/@#{me.character.username}") |> assert_has("article", text: text)
  end

  test "a profile with a location is saved, and its page opens", %{conn: conn, me: me} do
    assert {:ok, _} = Users.update(me, %{"profile" => %{"location" => "Lisbon"}})

    assert {:ok, %{profile: %{location: "Lisbon"}}} =
             Users.by_username(me.character.username)

    conn
    |> visit("/@#{me.character.username}")
    |> wait_async()
    |> assert_has("#profile_name_section", text: me.profile.name)
  end

  test "the feed filters leave out Nearby, and keep the others", %{conn: conn} do
    conn
    |> visit("/feed/local")
    |> wait_async()
    |> click_button("[data-role=open_modal]", "Filters")
    |> assert_has("[data-row=happening]")
    |> refute_has("[data-row=nearby]")
  end

  test "a feed with a nearby filter saved earlier still loads, without that filter", %{me: me} do
    assert {:ok, post} =
             Posts.publish(
               current_user: me,
               post_attrs: %{post_content: %{html_body: "a post with no place"}},
               boundary: "public"
             )

    nearby = %{lat: 50.432, long: -3.684, km: 50, include_no_place: false}

    feed = FeedLoader.feed(:local, %{nearby: nearby}, current_user: me)

    assert FeedLoader.feed_contains?(feed, post, current_user: me)
  end

  test "the map page says that the feature is disabled", %{conn: conn} do
    conn |> visit("/map") |> assert_has("main", text: "is disabled")
  end
end
