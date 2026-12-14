# Cross-sector genomic links from pairwise Mash distances.
# Close pairs indicate recent shared ancestry, not a direction of transmission.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(svglite)
})

proj <- normalizePath(Sys.getenv("AMR_PROJ_DIR",
  unset = "/shared/data-3_48T/lilanqi/amr-onehealth"), mustWork = FALSE)
scale_dir <- file.path(proj, "results", "scale1200")
out_dir <- file.path(proj, "results", "r_output_extended")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

clean_acc <- function(x) sub("\\.fna$", "", basename(x))
mash <- read.delim(file.path(scale_dir, "mash_dist.tsv"),
                   check.names = FALSE, row.names = 1)
rownames(mash) <- clean_acc(rownames(mash))
colnames(mash) <- clean_acc(colnames(mash))
M <- as.matrix(mash)

tab <- fread(file.path(scale_dir, "extended_table.tsv"))
sector_of <- setNames(tab$sector, tab$accession)
acc <- rownames(M)
sector <- sector_of[acc]

iu <- which(upper.tri(M), arr.ind = TRUE)
pairs <- data.table(
  d = M[iu],
  ra = sector[iu[, 1]],
  rb = sector[iu[, 2]])
pairs[, s1 := pmin(ra, rb)]
pairs[, s2 := pmax(ra, rb)]
pairs[, pair_type := paste(s1, s2, sep = "-")]
pairs[, cross := s1 != s2]

thresholds <- c(0.005, 0.01, 0.02)
rate_rows <- list()
for (th in thresholds) {
  close <- pairs[d <= th]
  denom <- pairs[, .(n_pairs = .N), by = pair_type]
  num <- close[, .(n_close = .N), by = pair_type]
  r <- merge(denom, num, by = "pair_type", all.x = TRUE)
  r[is.na(n_close), n_close := 0]
  r[, close_rate := n_close / n_pairs]
  r[, threshold := th]
  rate_rows[[length(rate_rows) + 1]] <- r
}
rate_tab <- rbindlist(rate_rows)
fwrite(rate_tab, file.path(out_dir, "crosssector_link_rates.csv"))

# Permutation test: re-shuffle sector labels while keeping the distance matrix.
set.seed(20261214)
n_perm <- 1000
perm_rows <- list()
for (th in thresholds) {
  observed_cross <- pairs[d <= th, sum(cross)]
  perm_cross <- numeric(n_perm)
  for (k in seq_len(n_perm)) {
    lab <- sample(sector)
    perm_cross[k] <- sum(M[iu] <= th &
                         lab[iu[, 1]] != lab[iu[, 2]])
  }
  perm_rows[[length(perm_rows) + 1]] <- data.table(
    threshold = th,
    observed_cross_pairs = observed_cross,
    perm_mean = mean(perm_cross),
    perm_p = (1 + sum(perm_cross >= observed_cross)) / (n_perm + 1))
}
perm_tab <- rbindlist(perm_rows)
fwrite(perm_tab, file.path(out_dir, "crosssector_link_permutation.csv"))
print(rate_tab)
print(perm_tab)

# Heat map of close-pair rates at the 0.01 threshold.
sectors <- sort(unique(sector))
hm <- rate_tab[threshold == 0.01]
mat <- matrix(NA_real_, nrow = length(sectors), ncol = length(sectors),
              dimnames = list(sectors, sectors))
for (i in seq_len(nrow(hm))) {
  parts <- strsplit(hm$pair_type[i], "-")[[1]]
  val <- hm$close_rate[i]
  mat[parts[1], parts[2]] <- val
  mat[parts[2], parts[1]] <- val
}
pal <- colorRampPalette(c("#ffffff", "#3b82c4", "#2c3e50"))(20)
svglite(file.path(out_dir, "fig6_crosssector_links.svg"),
        width = 6.8, height = 5.6)
layout(matrix(c(1, 2), nrow = 1), widths = c(5, 1))
par(mar = c(6, 6, 4, 1))
image(seq_along(sectors), seq_along(sectors), mat,
      col = pal, axes = FALSE, xlab = "", ylab = "",
      main = "Close-pair rate (Mash distance <= 0.01)")
axis(1, seq_along(sectors), sectors, las = 2)
axis(2, seq_along(sectors), sectors, las = 1)
par(mar = c(6, 1, 4, 3))
rng <- range(mat, na.rm = TRUE)
zb <- seq(rng[1], rng[2], length.out = 21)
image(1, head(zb, -1), t(matrix(head(zb, -1))), col = pal,
      axes = FALSE, xlab = "", ylab = "")
axis(4, zb[seq(1, 21, by = 5)], las = 1,
     labels = round(zb[seq(1, 21, by = 5)], 3))
dev.off()
