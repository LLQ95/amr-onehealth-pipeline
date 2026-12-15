# Animal-source food trade network from UN Comtrade. The Python tools produce
# the edge and node tables; this script builds a directed weighted graph with
# igraph, reports centrality measures that identify import exposure and supplier
# hubs, and renders an SVG figure for the AMR association analysis.
suppressPackageStartupMessages({
  library(data.table)
  library(igraph)
  library(ggplot2)
  library(ggraph)
})

trade_dir <- Sys.getenv("TRADE_DIR", unset = "results/trade")
fig_dir <- file.path(trade_dir, "r_analysis")
if (!dir.exists(fig_dir)) dir.create(fig_dir, recursive = TRUE)

edges <- fread(file.path(trade_dir, "trade_edges.tsv"))
nodes <- fread(file.path(trade_dir, "trade_nodes.tsv"))

# Aggregate to one weighted directed edge per country pair across years and
# commodities. Zero and missing values are dropped before summing.
agg <- edges[is.finite(primary_value) & primary_value > 0,
             .(trade_value = sum(primary_value)),
             by = .(source, target)]

graph <- graph_from_data_frame(agg, directed = TRUE,
                               vertices = nodes$iso3)
E(graph)$weight <- agg$trade_value
E(graph)$log_weight <- log10(agg$trade_value)

# PageRank is used instead of directed eigenvector centrality because many
# partner nodes have only outgoing edges, which collapses the directed
# eigenvector to zero. PageRank remains well defined on such a graph.
page_rank_vector <- page_rank(graph, directed = TRUE,
                              weights = E(graph)$weight)$vector

centrality <- data.table(
  iso3 = V(graph)$name,
  import_value = strength(graph, mode = "in", weights = E(graph)$weight),
  export_value = strength(graph, mode = "out", weights = E(graph)$weight),
  in_degree = degree(graph, mode = "in"),
  out_degree = degree(graph, mode = "out"),
  betweenness = betweenness(graph, weights = 1 / E(graph)$weight,
                            directed = TRUE),
  page_rank = page_rank_vector
)
centrality[, `:=`(
  import_share = import_value / sum(import_value),
  export_share = export_value / sum(export_value)
)]
setorder(centrality, -import_value)
fwrite(centrality, file.path(fig_dir, "trade_centrality.csv"))

# Commodity composition of import exposure, used to describe which food
# categories dominate each country's incoming trade.
cmd_labels <- c(
  "0103" = "live_swine", "0105" = "live_poultry",
  "0201" = "beef_fresh_chilled", "0202" = "beef_frozen",
  "0203" = "pork", "0207" = "poultry_meat"
)
commodity <- edges[is.finite(primary_value) & primary_value > 0,
                   .(value = sum(primary_value)),
                   by = .(target, cmd_code)]
commodity[, commodity := cmd_labels[cmd_code]]
fwrite(commodity, file.path(fig_dir, "import_by_commodity.csv"))

# Only the queried reporters act as edge targets, so they define the focus
# countries. The core network keeps edges between these countries and gives a
# readable view of trade among the locations that carry AMR observations.
focus <- sort(unique(edges$target))
core_agg <- agg[source %in% focus & target %in% focus]
core_graph <- graph_from_data_frame(core_agg, directed = TRUE, vertices = focus)
E(core_graph)$log_weight <- log10(core_agg$trade_value)
core_centrality <- centrality[match(focus, iso3)]

core_fig <- ggraph(core_graph, layout = "stress") +
  geom_edge_link(
    aes(edge_width = log_weight),
    arrow = arrow(length = unit(2.4, "mm"), type = "closed"),
    end_cap = circle(4, "mm"), alpha = 0.4, colour = "grey35") +
  geom_node_point(
    aes(size = core_centrality$import_value[match(name, core_centrality$iso3)]),
    colour = "#2166ac", alpha = 0.9) +
  geom_node_text(aes(label = name), repel = TRUE, size = 3.2,
                 max.overlaps = 25) +
  scale_edge_width(range = c(0.3, 2.2), name = "log10(trade USD)") +
  scale_size_continuous(name = "Import value (USD)",
                        labels = scales::label_number(
                          scale_cut = scales::cut_short_scale())) +
  theme_void()
ggsave(file.path(fig_dir, "trade_core_network.svg"), core_fig,
       width = 9, height = 8)
ggsave(file.path(fig_dir, "trade_core_network.png"), core_fig,
       width = 9, height = 8, dpi = 300)

# The full network retains every partner country and uses a stress layout,
# which separates the hub-and-spoke structure more evenly than the FR layout.
full_fig <- ggraph(graph, layout = "stress") +
  geom_edge_link(
    aes(edge_width = log_weight),
    arrow = arrow(length = unit(1.6, "mm"), type = "closed"),
    end_cap = circle(2.6, "mm"), alpha = 0.25, colour = "grey40") +
  geom_node_point(
    aes(size = centrality$import_value[match(name, centrality$iso3)]),
    colour = "#2166ac", alpha = 0.85) +
  geom_node_text(aes(label = name), repel = TRUE, size = 2.2,
                 max.overlaps = 15) +
  scale_edge_width(range = c(0.15, 1.4), name = "log10(trade USD)") +
  scale_size_continuous(name = "Import value (USD)",
                        labels = scales::label_number(
                          scale_cut = scales::cut_short_scale())) +
  theme_void()
ggsave(file.path(fig_dir, "trade_network.svg"), full_fig,
       width = 11, height = 9)
ggsave(file.path(fig_dir, "trade_network.png"), full_fig,
       width = 11, height = 9, dpi = 300)

cat("Full network:", vcount(graph), "nodes,", ecount(graph),
    "directed edges\n")
cat("Core network among focus reporters:", vcount(core_graph), "nodes,",
    ecount(core_graph), "directed edges\n")
cat("Top import exposure:\n")
print(centrality[seq_len(min(8, .N)), .(iso3, import_value, import_share)])
