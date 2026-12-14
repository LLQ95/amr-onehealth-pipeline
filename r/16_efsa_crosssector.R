# Cross-sector ecological association between animal and human 3GC resistance.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")
human <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
human_2019 <- human[t == 7, .(country, human_p = p_emp)]
animal <- fread(file.path(data_dir, "efsa_animal_ctx.csv"))
animal[, animal_p := ctx_pct / 100]

# Country-level mean across animal categories, plus each category separately.
corr_rows <- list()
levels <- c("all animal categories", unique(animal$animal))
for (lvl in levels) {
  a <- if (lvl == "all animal categories") {
    animal[, .(animal_p = mean(animal_p)), by = country]
  } else {
    animal[animal == lvl, .(animal_p = mean(animal_p)), by = country]
  }
  m <- merge(a, human_2019, by = "country")
  corr_rows[[lvl]] <- data.table(
    stratum = lvl,
    n_countries = nrow(m),
    pearson_r = cor(m$animal_p, m$human_p, method = "pearson"),
    spearman_rho = cor(m$animal_p, m$human_p, method = "spearman"))
}
corr <- rbindlist(corr_rows)
fwrite(corr, file.path(ext_out, "crosssector_correlation.csv"))
print(corr)

merged <- merge(
  animal[, .(animal_p = mean(animal_p)), by = country],
  human_2019, by = "country")
fwrite(merged, file.path(ext_out, "crosssector_country_data.csv"))
cat("matched countries:", nrow(merged), "\n")
