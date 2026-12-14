# Figures for the intervention scenario analysis: colonisation trajectories,
# end-of-horizon reductions, and the parameter sensitivity ranking.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(svglite)
})

scen_dir <- file.path(dirname(out_dir), "r_output_atlas", "intervention")
traj <- fread(file.path(scen_dir, "colonisation_trajectories.csv"))
impact <- fread(file.path(scen_dir, "intervention_impact.csv"))
sens <- fread(file.path(scen_dir, "sensitivity.csv"))
intervention_year <- 3

palette <- c(baseline = "#95a5a6", reduce_human_abx = "#3b82c4",
             reduce_livestock_abx = "#27ae60",
             hygiene_infection_control = "#e54e21",
             wastewater_treatment = "#8e44ad", combined = "#2c3e50")
pretty <- c(baseline = "baseline", reduce_human_abx = "reduce human antibiotics",
            reduce_livestock_abx = "reduce livestock antibiotics",
            hygiene_infection_control = "hygiene and infection control",
            wastewater_treatment = "wastewater treatment",
            combined = "combined")

svglite(file.path(scen_dir, "fig13_colonisation_trajectories.svg"),
        width = 7.2, height = 5.2)
par(mar = c(4.5, 5, 3, 1))
plot(NA, xlim = c(0, max(traj$year)), ylim = c(0, max(traj$q975)),
     xlab = "year", ylab = "resistant colonisation fraction",
     main = "Resistant colonisation under intervention scenarios")
abline(v = intervention_year - 1, lty = 3, col = "#7f8c8d")
for (sc in names(palette)) {
  d <- traj[scenario == sc]
  lines(d$year, d$median, lwd = 2.2, col = palette[[sc]])
  polygon(c(d$year, rev(d$year)), c(d$q025, rev(d$q975)),
          border = NA, col = adjustcolor(palette[[sc]], 0.12))
}
legend("topright", pretty[names(palette)], col = palette, lwd = 2,
       bty = "n", cex = 0.85)
dev.off()

svglite(file.path(scen_dir, "fig14_intervention_reduction.svg"),
        width = 8.4, height = 4.8)
par(mar = c(4, 16, 3, 1))
d <- impact[scenario != "baseline"]
d <- d[order(d$colonisation_reduction_pct)]
cols <- palette[d$scenario]
barplot(d$colonisation_reduction_pct, horiz = TRUE, names.arg = pretty[d$scenario],
        col = cols, xlab = "reduction in colonisation at 10 years (%)",
        las = 1, main = "Intervention effectiveness")
dev.off()

svglite(file.path(scen_dir, "fig15_sensitivity.svg"),
        width = 7.2, height = 4.8)
par(mar = c(4, 6, 3, 1))
s <- sens[order(abs_correlation)]
bar_cols <- ifelse(s$correlation >= 0, "#3b82c4", "#e54e21")
barplot(s$correlation, horiz = TRUE, names.arg = s$parameter, col = bar_cols,
        xlab = "correlation with combined-scenario reduction", las = 1,
        xlim = c(-0.6, 0.8), main = "Parameter sensitivity")
dev.off()

cat("Wrote fig13-fig15 to", scen_dir, "\n")
