# Profile of the high-risk ST131 lineage and the other dominant sequence
# types across sectors, including their ESBL genes and plasmid mobility.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(svglite)
})

proj <- normalizePath(Sys.getenv("AMR_PROJ_DIR",
  unset = "/shared/data-3_48T/lilanqi/amr-onehealth"), mustWork = FALSE)
out_dir <- file.path(proj, "results", "r_output_extended")
tab <- fread(file.path(proj, "results", "scale1200", "extended_table.tsv"))
sectors <- c("companion", "environment", "human", "livestock")

# Sector composition of the dominant sequence types.
top_st <- tab[st != "-", .(n = .N), by = st][order(-n)][1:8]$st
comp <- tab[st %in% top_st, .(n = .N), by = .(st, sector)]
comp[, fraction := n / sum(n), by = st]
fwrite(comp, file.path(out_dir, "top_st_sector_composition.csv"))

# ST131 detail: ESBL genes and mobility across sectors.
st131 <- tab[st == "131"]
detail <- st131[, .(n = .N,
                    esbl_pct = 100 * mean(esbl_marker == "yes"),
                    conjugative_pct = 100 *
                      mean(predicted_mobility == "conjugative")),
                by = sector]
fwrite(detail, file.path(out_dir, "st131_sector_detail.csv"))

# ESBL gene content within ST131.
gene_rows <- list()
for (i in seq_len(nrow(st131))) {
  genes <- strsplit(as.character(st131$esbl_genes[i]), ";")[[1]]
  genes <- genes[genes != ""]
  for (g in genes) {
    gene_rows[[length(gene_rows) + 1]] <- data.table(
      sector = st131$sector[i], gene = g)
  }
}
g131 <- if (length(gene_rows)) rbindlist(gene_rows)[, .(n = .N),
                                                    by = .(gene, sector)] else
  data.table(gene = character(), sector = character(), n = integer())
fwrite(g131, file.path(out_dir, "st131_esbl_genes.csv"))
print(detail)
print(g131)

# Stacked bar chart of sector composition for the dominant STs.
wide <- dcast(comp, st ~ sector, value.var = "fraction", fill = 0)
for (s in sectors) if (!s %in% names(wide)) wide[, (s) := 0]
mat <- as.matrix(wide[, ..sectors])
cols <- c(companion = "#3b82c4", environment = "#e54e21",
          human = "#2c3e50", livestock = "#7f8c8d")
svglite(file.path(out_dir, "fig9_st131_and_dominant_st.svg"),
        width = 7.2, height = 5.4)
par(mar = c(6, 5, 3, 2))
bp <- barplot(t(mat), col = cols, las = 2,
              names.arg = wide$st, ylim = c(0, 1.08),
              ylab = "Sector fraction",
              main = "Sector composition of dominant sequence types")
legend("top", names(cols), fill = cols, ncol = 4, bty = "n", cex = 0.9)
dev.off()
