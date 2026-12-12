# SPDX-License-Identifier: AGPL-3.0-only
if Application.compile_env(:bonfire_api_graphql, :modularity) != :disabled and
     Code.ensure_loaded?(Absinthe.Schema.Notation) do
  defmodule Bonfire.Geolocate.GraphQL do
    use Absinthe.Schema.Notation

    import Bonfire.Common.Config, only: [repo: 0]
    import Bonfire.Common.Utils

    alias Bonfire.API.GraphQL

    # ResolvePage,
    # ResolvePages,
    alias Bonfire.API.GraphQL.ResolveField
    alias Bonfire.API.GraphQL.ResolveFields

    # TODO: unused since the `spatialThingsPages` field was replaced by the `spatialThings` connection
    # alias Bonfire.API.GraphQL.ResolveRootPage
    # alias Bonfire.API.GraphQL.FetchPage
    alias Bonfire.API.GraphQL.FetchFields
    # FetchPages,
    # CommonResolver,
    alias Bonfire.API.GraphQL.Fields
    # TODO: unused, its only user is the commented-out `page/5`
    # alias Bonfire.API.GraphQL.Page

    # alias CommonsPub.Resources.Resource
    # alias Bonfire.Common.Enums

    alias Bonfire.Geolocate.Geolocation
    alias Bonfire.Geolocate.Geolocations
    alias Bonfire.Geolocate.Queries
    alias Organisation

    # import_types(Bonfire.API.GraphQL.JSON)

    # SDL schema import

    import_sdl(path: "lib/geolocation.gql")

    ## resolvers

    def fields(group_fn, filters \\ [])
        when is_function(group_fn, 1) do
      {:ok, fields} = Geolocations.many(filters)
      {:ok, Fields.new(fields, group_fn)}
    end

    # TODO: unused, no caller since the `spatialThingsPages` field was replaced by the `spatialThings` connection
    # def page(
    #       cursor_fn,
    #       page_opts,
    #       base_filters \\ [],
    #       data_filters \\ [],
    #       count_filters \\ []
    #     )
    #
    # def page(
    #       cursor_fn,
    #       %{} = page_opts,
    #       base_filters,
    #       data_filters,
    #       count_filters
    #     ) do
    #   base_q = Queries.query(Geolocation, base_filters)
    #   data_q = Queries.filter(base_q, data_filters)
    #   count_q = Queries.filter(base_q, count_filters)
    #
    #   with {:ok, [data, counts]} <-
    #          repo().transact_many(all: data_q, count: count_q) do
    #     {:ok, Page.new(data, counts, cursor_fn, page_opts)}
    #   end
    # end
    #
    # def pages(
    #       cursor_fn,
    #       group_fn,
    #       page_opts,
    #       base_filters \\ [],
    #       data_filters \\ [],
    #       count_filters \\ []
    #     )
    #
    # def pages(
    #       cursor_fn,
    #       group_fn,
    #       page_opts,
    #       base_filters,
    #       data_filters,
    #       count_filters
    #     ) do
    #   Bonfire.API.GraphQL.Pagination.pages(
    #     Queries,
    #     Geolocation,
    #     cursor_fn,
    #     group_fn,
    #     page_opts,
    #     base_filters,
    #     data_filters,
    #     count_filters
    #   )
    # end

    def geolocation(%{id: id}, info) do
      ResolveField.run(%ResolveField{
        module: __MODULE__,
        fetcher: :fetch_geolocation,
        context: id,
        info: info
      })
    end

    # TODO: unused since the `spatialThings(start, limit)` list was replaced by the `spatialThings` connection
    # def all_geolocations(_page_opts, _info) do
    #   Geolocations.many()
    # end

    # TODO: unused since the `spatialThingsPages` field was replaced by the `spatialThings` connection
    # def geolocations(page_opts, info) do
    #   ResolveRootPage.run(%ResolveRootPage{
    #     module: __MODULE__,
    #     fetcher: :fetch_geolocations,
    #     page_opts: page_opts,
    #     info: info,
    #     # popularity
    #     cursor_validators: [
    #       &(is_integer(&1) and &1 >= 0),
    #       &Needle.UID.cast/1
    #     ]
    #   })
    # end

    @doc "Resolves the `spatialThings` Relay connection: one query per page, plus a count only when `pageInfo.totalCount` is requested. Only the spatial things the user may see are listed and counted."
    def geolocations_connection(args, info) do
      query =
        Queries.query(Geolocation, [:default, user: GraphQL.current_user(info)])

      with {:ok, %{edges: edges} = connection} <-
             GraphQL.Pagination.connection_paginate_with_count(query, args, info) do
        {:ok,
         %{
           connection
           | edges: Enum.map(edges, &%{&1 | node: Geolocations.populate_coordinates(&1.node)})
         }}
      end
    end

    ## fetchers

    def fetch_geolocation(info, id) do
      with {:ok, geo} <-
             Geolocations.one([
               :default,
               user: GraphQL.current_user(info),
               id: id
             ]) do
        # {:ok, Geolocations.populate_coordinates(geo)}
        {:ok, geo}
      end
    end

    # TODO: unused since the `spatialThingsPages` field was replaced by the `spatialThings` connection
    # def fetch_geolocations(page_opts, info) do
    #   # FIXME once we re-integrate Character:
    #   # page_result =
    #   #   FetchPage.run(%FetchPage{
    #   #     queries: Queries,
    #   #     query: Geolocation,
    #   #     cursor_fn: Geolocations.cursor(:followers),
    #   #     page_opts: page_opts,
    #   #     base_filters: [user: GraphQL.current_user(info)],
    #   #     data_filters: [page: [desc: [followers: page_opts]]]
    #   #   })
    #
    #   page_result =
    #     FetchPage.run(%FetchPage{
    #       queries: Queries,
    #       query: Geolocation,
    #       page_opts: page_opts,
    #       base_filters: [user: GraphQL.current_user(info)]
    #     })
    #
    #   with {:ok, %{edges: edges} = page} <- page_result do
    #     edges = Enum.map(edges, &Geolocations.populate_coordinates/1)
    #     {:ok, %{page | edges: edges}}
    #     # {:ok, page}
    #   end
    # end

    ## `Decimal` in the API, floats in storage

    def lat_edge(%{lat: value}, _, _info), do: {:ok, float_to_decimal(value)}
    def lat_edge(_, _, _info), do: {:ok, nil}

    def long_edge(%{long: value}, _, _info), do: {:ok, float_to_decimal(value)}
    def long_edge(_, _, _info), do: {:ok, nil}

    def alt_edge(%{alt: value}, _, _info), do: {:ok, float_to_decimal(value)}
    def alt_edge(_, _, _info), do: {:ok, nil}

    # the `geom` column as GeoJSON, in a list of one
    def has_detailed_geometry_edge(%{geom: %{__struct__: _} = geom}, _, _info),
      do: {:ok, [Geo.JSON.encode!(geom)]}

    def has_detailed_geometry_edge(_, _, _info), do: {:ok, []}

    # `Decimal.from_float/1` gives the shortest form that reads back as the same float (51.5074, not its binary expansion)
    defp float_to_decimal(value) when is_float(value), do: Decimal.from_float(value)
    defp float_to_decimal(value) when is_integer(value), do: Decimal.new(value)
    defp float_to_decimal(value), do: value

    defp decimals_to_floats(attrs) when is_map(attrs) do
      Enum.reduce([:lat, :long, :alt], attrs, fn key, acc ->
        case acc do
          %{^key => %Decimal{} = value} -> Map.put(acc, key, Decimal.to_float(value))
          _ -> acc
        end
      end)
    end

    def last_activity_edge(_, _, _info) do
      {:ok, DateTime.utc_now()}
    end

    def geolocation_edge(%{spatial_thing_id: id}, _, info) do
      geolocation_edge(%{geolocation_id: id}, nil, info)
    end

    def geolocation_edge(%{geolocation_id: id}, _, info) do
      ResolveFields.run(%ResolveFields{
        module: __MODULE__,
        fetcher: :fetch_geolocation_edge,
        context: id,
        info: info
      })
    end

    def geolocation_edge(_, _, _) do
      {:ok, nil}
    end

    def fetch_geolocation_edge(_, ids) do
      FetchFields.run(%FetchFields{
        queries: Bonfire.Geolocate.Queries,
        query: Bonfire.Geolocate.Geolocation,
        group_fn: & &1.id,
        filters: [:default, id: ids]
      })
    end

    # defp default_outbox_query_contexts() do
    #   Bonfire.Common.Config.get!(Geolocations)
    #   |> Keyword.fetch!(:default_outbox_query_contexts)
    # end
    ## finally the mutations...

    def create_geolocation(
          %{spatial_thing: attrs, in_scope_of: context_id},
          info
        ) do
      repo().transact_with(fn ->
        with {:ok, user} <- GraphQL.current_user_or_not_logged_in(info),
             {:ok, context} <-
               Bonfire.Common.Needles.get(context_id, current_user: user),
             attrs = Map.merge(decimals_to_floats(attrs), %{is_public: true}),
             {:ok, g} <- Geolocations.create(user, context, attrs) do
          {:ok, %{spatial_thing: g}}
        end
      end)
    end

    def create_geolocation(%{spatial_thing: attrs}, info) do
      #
      repo().transact_with(fn ->
        with {:ok, user} <- GraphQL.current_user_or_not_logged_in(info),
             attrs = Map.merge(decimals_to_floats(attrs), %{is_public: true}),
             {:ok, g} <- Geolocations.create(user, attrs) do
          {:ok, %{spatial_thing: g}}
        end
      end)
    end

    def update_geolocation(%{spatial_thing: %{id: id} = changes}, info) do
      repo().transact_with(fn ->
        with {:ok, user} <- GraphQL.current_user_or_not_logged_in(info),
             {:ok, geolocation} <- geolocation(%{id: id}, info),
             :ok <- ensure_update_allowed(user, geolocation),
             {:ok, geo} <- Geolocations.update(user, geolocation, decimals_to_floats(changes)) do
          {:ok, %{spatial_thing: geo}}
        end
      end)
    end

    def ensure_update_allowed(user, geo) do
      if maybe_apply(Bonfire.Me.Accounts, :is_admin!, [user], fallback_return: nil) == true or
           geo.creator_id == user.id do
        :ok
      else
        GraphQL.not_permitted("to update this")
      end
    end

    def delete_geolocation(%{id: id}, info) do
      with {:ok, user} <- GraphQL.current_user_or_not_logged_in(info),
           {:ok, geo} <- geolocation(%{id: id}, info),
           :ok <- ensure_delete_allowed(user, geo),
           {:ok, _geo} <- Geolocations.soft_delete(geo, user) do
        {:ok, true}
      end
    end

    def ensure_delete_allowed(user, geo) do
      if maybe_apply(Bonfire.Me.Accounts, :is_admin!, [user], fallback_return: nil) == true or
           geo.creator_id == user.id do
        :ok
      else
        GraphQL.not_permitted("to delete this")
      end
    end
  end
else
  IO.warn("Skip GraphQL API")
end
