defmodule Bonfire.Geolocate.API.GraphQLMasto.LocationsAdapter do
  @moduledoc """
  Mastodon-compatible Locations API adapter using GraphQL.

  Implements:
  - GET /api/v1/locations
  - GET /api/v1/locations/:id
  """

  use AbsintheClient,
    schema: Bonfire.API.GraphQL.Schema,
    action: [mode: :internal]

  import Untangle

  @location_fields "
  id
  uri: canonicalUrl
  name
  note
  address: mappableAddress
  # lat
  # long
  # alt
  geom: hasDetailedGeometry
  "

  # the public JSON keeps a single `geom` object
  defp unwrap_geom(%{geom: [geom | _]} = loc), do: %{loc | geom: geom}
  defp unwrap_geom(%{geom: []} = loc), do: %{loc | geom: nil}
  defp unwrap_geom(loc), do: loc

  @doc """
  List locations for Mastodon API.
  """
  @graphql """
  query($limit: Int) {
    spatialThings(first: $limit) {
      edges {
        node {
          #{@location_fields}
        }
      }
    }
  }
  """
  def list_locations(params, conn) do
    limit = params["limit"] || 10

    case graphql(conn, :list_locations, %{"limit" => limit}) do
      %{data: %{spatialThings: %{edges: edges} = connection}} when is_list(edges) ->
        connection
        |> Bonfire.API.GraphQL.connection_nodes()
        |> Enum.map(&unwrap_geom/1)

      other ->
        err(other, "Unexpected response")
        []
    end
  end

  @doc """
  Get a single location for Mastodon API.
  """
  @graphql """
  query($id: ID!) {
    spatialThing(id: $id) {
      #{@location_fields}
    }
  }
  """
  def get_location(id, conn) do
    case graphql(conn, :get_location, %{"id" => id}) do
      %{data: %{spatialThing: loc}} when is_map(loc) ->
        unwrap_geom(loc)

      other ->
        err(other, "Unexpected response")
        nil
    end
  end
end
