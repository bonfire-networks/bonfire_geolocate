if Code.ensure_loaded?(Bonfire.API.GraphQL.Schema) do
  # SPDX-License-Identifier: AGPL-3.0-only
  defmodule Bonfire.Geolocate.GraphQLDecimalTest do
    use Bonfire.Geolocate.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"

    import Bonfire.Geolocate.Test.Faking
    import Bonfire.Geolocate.Simulate

    describe "GeolocationPoint" do
      # no query takes the filter that holds it at the moment, so the API's type is read from the schema
      test "lat and long are Decimal, as in SpatialThing" do
        user = fake_user!()

        assert %{"__type" => %{"inputFields" => fields}} =
                 gql_post_data(user_conn(user), %{
                   query:
                     ~s|{ __type(name: "GeolocationPoint") { inputFields { name type { name } } } }|
                 })

        assert Enum.map(fields, &{&1["name"], &1["type"]["name"]}) |> Enum.sort() ==
                 [{"lat", "Decimal"}, {"long", "Decimal"}]
      end
    end

    describe "lat, long and alt are Decimal in the API" do
      test "a spatial thing created with decimal strings is read back as the same strings" do
        user = fake_user!()
        conn = user_conn(user)

        vars = %{
          spatial_thing:
            geolocation_input(%{"lat" => "51.5074", "long" => "-0.1278", "alt" => "10.5"})
        }

        assert created =
                 grumble_post_key(
                   create_geolocation_mutation(),
                   conn,
                   :create_spatial_thing,
                   vars
                 )["spatialThing"]

        assert created["lat"] == "51.5074"
        assert created["long"] == "-0.1278"
        assert created["alt"] == "10.5"

        assert fetched =
                 grumble_post_key(geolocation_query(), conn, :spatial_thing, %{id: created["id"]})

        assert fetched["lat"] == "51.5074"
        assert fetched["long"] == "-0.1278"
        assert fetched["alt"] == "10.5"
      end

      test "an update with decimal strings changes the stored coordinates" do
        user = fake_user!()
        geo = fake_geolocation!(user)
        conn = user_conn(user)

        vars = %{
          spatial_thing: %{"id" => geo.id, "lat" => "48.8566", "long" => "2.3522"}
        }

        assert updated =
                 grumble_post_key(
                   update_geolocation_mutation(),
                   conn,
                   :update_spatial_thing,
                   vars
                 )["spatialThing"]

        assert updated["lat"] == "48.8566"
        assert updated["long"] == "2.3522"
      end
    end
  end
end
