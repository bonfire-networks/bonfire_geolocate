if Code.ensure_loaded?(Bonfire.API.GraphQL.Schema) do
  # SPDX-License-Identifier: AGPL-3.0-only
  defmodule Bonfire.Geolocate.GraphQLConnectionTest do
    use Bonfire.Geolocate.ConnCase, async: System.get_env("TEST_UI_ASYNC") != "no"

    import Bonfire.Common.Simulation
    import Bonfire.Geolocate.Simulate

    describe "spatialThings connection" do
      test "first: 2 gives 2 edges, and after: endCursor gives the following ones" do
        user = fake_user!()
        mine = some(5, fn -> fake_geolocation!(user).id end)
        conn = user_conn(user)

        all_ids = node_ids(fetch_connection(conn, %{first: 100}))
        assert Enum.all?(mine, &(&1 in all_ids)), "control: all 5 are listed"

        page1 = fetch_connection(conn, %{first: 2})
        assert [%{"cursor" => cursor}, _] = page1["edges"]
        assert is_binary(cursor)
        assert %{"hasNextPage" => true, "endCursor" => end_cursor} = page1["pageInfo"]
        assert node_ids(page1) == Enum.take(all_ids, 2)

        page2 = fetch_connection(conn, %{first: 2, after: end_cursor})
        assert node_ids(page2) == Enum.slice(all_ids, 2, 2)
        assert page2["pageInfo"]["hasPreviousPage"] == true
      end

      test "totalCount counts only the spatial things the user may see" do
        user = fake_user!()
        conn = user_conn(user)
        before_count = fetch_connection(conn, %{first: 1})["pageInfo"]["totalCount"]

        _listed = some(3, fn -> fake_geolocation!(user) end)
        _unpublished = unpublish!(fake_geolocation!(user))

        page = fetch_connection(conn, %{first: 100})
        assert page["pageInfo"]["totalCount"] == before_count + 3
        assert length(page["edges"]) == before_count + 3
      end

      test "the spatialThingsPages field is gone" do
        user = fake_user!()

        assert %{"data" => %{"__schema" => %{"queryType" => %{"fields" => fields}}}} =
                 gql_post_200(user_conn(user), %{
                   query: "{ __schema { queryType { fields { name } } } }"
                 })

        names = Enum.map(fields, & &1["name"])
        assert "spatialThings" in names, "control: the connection field is there"
        assert "spatialThing" in names, "control: other fields are listed"
        refute "spatialThingsPages" in names
      end
    end

    defp fetch_connection(conn, vars) do
      query = """
      query test($first: Int, $after: String, $last: Int, $before: String) {
        spatialThings(first: $first, after: $after, last: $last, before: $before) {
          edges { cursor node { id } }
          pageInfo { startCursor endCursor hasPreviousPage hasNextPage totalCount }
        }
      }
      """

      assert %{"data" => %{"spatialThings" => connection}} =
               gql_post_200(conn, %{query: query, variables: vars})

      connection
    end

    # creating always publishes, so a thing the user may not see is made by clearing `published_at`
    defp unpublish!(thing),
      do: Bonfire.Common.Config.repo().update!(Ecto.Changeset.change(thing, published_at: nil))

    defp node_ids(%{"edges" => edges}), do: Enum.map(edges, & &1["node"]["id"])
  end
end
