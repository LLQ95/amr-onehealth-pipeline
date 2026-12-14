# Sector distribution of ESBL genes, plasmid replicons and mobility,
# compared with sequence types to separate clonal spread from horizontal
# transfer of resistance elements.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(svglite)
})

proj <- normalizePath(Sys.getenv("AMR_PROJ_DIR",
  unset = "/shared/data-3_48T/lilanqi/amr-onehealth"), mustWork = FALSE)
scale_dir <- file.path(proj, "results", "scale1200")
out_dir <- file.path(proj, "results", "r_output_extended")
tab <- fread(file.path(scale_dir, "extended_table.tsv"))
sectors <- sort(unique(tab$sector))

split_items <- function(x) {
  x <- as.character(x)
  out <- lapply(x, function(z) {
    if (is.na(z) || z == "") return(character(0))
    unique(trimws(strsplit(z, ",")[[1]]))
  })
  out
}

# Long tables of element presence per strain.
build_long <- function(col, name) {
  items <- split_items(tab[[col]])
  data.table(accession = rep(tab$accession, lengths(items)),
             sector = rep(tab$sector, lengths(items)),
             element = unlist(items), kind = name)
}
esbl_long <- build_long("esbl_genes", "esbl_gene")
plas_long <- build_long("plasmid_rep_types", "plasmid_replicon")
st_long <- data.table(accession = tab$accession, sector = tab$sector,
                      element = tab$st, kind = "sequence_type")
long <- rbindlist(list(st_long, esbl_long, plas_long), fill = TRUE)

# Number of sectors each distinct element spans.
span <- long[, .(n_sectors = uniqueN(sector),
                 n_strains = uniqueN(accession)),
             by = .(kind, element)]
fwrite(span, file.path(out_dir, "element_sector_span.csv"))

share_summary <- span[n_strains >= 5,
  .(n_elements = .N,
    pct_all_four = 100 * mean(n_sectors == 4),
    mean_sectors = mean(n_sectors)),
  by = kind]
fwrite(share_summary, file.path(out_dir, "element_share_summary.csv"))
print(share_summary)

# Per-sector prevalence of the most common elements.
prev <- long[, .(n = uniqueN(accession)), by = .(kind, element, sector)]
den <- tab[, .(den = .N), by = sector]
prev <- merge(prev, den, by = "sector")
prev[, prevalence := n / den]
fwrite(prev, file.path(out_dir, "element_sector_prevalence.csv"))

# Mobility composition by sector.
mob <- tab[, .(n = .N), by = .(sector, predicted_mobility)]
mob[, fraction := n / sum(n), by = sector]
fwrite(mob, file.path(out_dir, "mobility_by_sector.csv"))

# Bar chart of mean sectors spanned, by element kind.
agg <- share_summary
svglite(file.path(out_dir, "fig7_element_sharing.svg"),
        width = 6.4, height = 5.0)
par(mar = c(5, 5, 3, 2))
bp <- barplot(agg$mean_sectors, col = c("#2c3e50", "#e54e21", "#3b82c4"),
              ylim = c(0, 4), ylab = "Mean number of sectors spanned",
              main = "Cross-sector sharing of clones and resistance elements")
text(bp, agg$mean_sectors + 0.12, labels = round(agg$mean_sectors, 2))
axis(1, bp, sub("_", " ", agg$kind), tick = FALSE, line = 1)
dev.off()
