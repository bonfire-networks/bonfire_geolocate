if Code.ensure_loaded?(Bonfire.API.GraphQL.Schema) do
  # SPDX-License-Identifier: AGPL-3.0-only
  defmodule Bonfire.Geolocate.GraphQLGeometryTest do
    use Bonfire.Geolocate.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"

    import Bonfire.Geolocate.Simulate

    defp read(conn, id, fields) do
      gql_post_data(conn, %{query: ~s|{ spatialThing(id: "#{id}") { #{fields} } }|})
    end

    describe "SpatialThing.hasDetailedGeometry" do
      test "a point is read as a list of one GeoJSON object" do
        user = fake_user!()

        geo =
          fake_geolocation!(user, nil, %{
            geom: %Geo.Point{coordinates: {-3.6837, 50.4319}, srid: 4326}
          })

        assert %{"spatialThing" => %{"hasDetailedGeometry" => [point]}} =
                 read(user_conn(user), geo.id, "hasDetailedGeometry")

        assert point["type"] == "Point"
        assert point["coordinates"] == [-3.6837, 50.4319]
      end

      test "a polygon is read as GeoJSON, not a struct" do
        user = fake_user!()
        ring = [{0.0, 0.0}, {1.0, 0.0}, {1.0, 1.0}, {0.0, 1.0}, {0.0, 0.0}]

        geo =
          fake_geolocation!(user, nil, %{
            geom: %Geo.Polygon{coordinates: [ring], srid: 4326}
          })

        assert %{"spatialThing" => %{"hasDetailedGeometry" => [polygon]}} =
                 read(user_conn(user), geo.id, "hasDetailedGeometry")

        assert polygon["type"] == "Polygon"

        assert polygon["coordinates"] == [
                 [[0.0, 0.0], [1.0, 0.0], [1.0, 1.0], [0.0, 1.0], [0.0, 0.0]]
               ]
      end

      test "geom is no longer a field of SpatialThing" do
        user = fake_user!()
        geo = fake_geolocation!(user)

        assert %{"errors" => [%{"message" => message} | _]} =
                 gql_post_200(user_conn(user), %{
                   query: ~s|{ spatialThing(id: "#{geo.id}") { geom } }|
                 })

        assert message =~ ~s|Cannot query field "geom"|
      end
    end
  end
end
