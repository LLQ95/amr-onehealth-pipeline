# Resource-constrained prioritisation: with a fixed number of investigations
# per year, compare alert-based ranking against ranking by the previous
# resistance level and random selection.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(svglite)
})

proj <- normalizePath(Sys.getenv("AMR_PROJ_DIR",
  unset = "/shared/data-3_48T/lilanqi/amr-onehealth"), mustWork = FALSE)
out_dir <- file.path(proj, "results", "r_output_extended")
al <- fread(file.path(out_dir, "alert_predictions_extended.csv"))
al[, baseline_p := 1 / (1 + exp(-logit_lag1))]

set.seed(20261214)
n_random <- 2000
years <- sort(unique(al$t))

curve_rows <- list()
for (yr in years) {
  d <- al[t == yr]
  n <- nrow(d)
  total_events <- sum(d$event)
  rank_alert <- d[order(-prob_event), event]
  rank_base <- d[order(-baseline_p), event]
  for (k in seq_len(n)) {
    rand_hit <- replicate(n_random, sum(sample(d$event, k)))
    curve_rows[[length(curve_rows) + 1]] <- data.table(
      t = yr, budget = k,
      alert_recall = sum(rank_alert[seq_len(k)]) / total_events,
      baseline_recall = sum(rank_base[seq_len(k)]) / total_events,
      random_recall = mean(rand_hit) / total_events,
      alert_precision = sum(rank_alert[seq_len(k)]) / k)
  }
}
curve <- rbindlist(curve_rows)
fwrite(curve, file.path(out_dir, "resource_prioritization_curve.csv"))

# Average across the two test years, then summarise area under the recall curve.
avg <- curve[, .(alert_recall = mean(alert_recall),
                 baseline_recall = mean(baseline_recall),
                 random_recall = mean(random_recall)),
             by = budget]
aulc <- avg[, .(alert_aulc = mean(alert_recall),
                baseline_aulc = mean(baseline_recall),
                random_aulc = mean(random_recall))]
fwrite(aulc, file.path(out_dir, "resource_prioritization_aulc.csv"))
print(aulc)

# Budget needed to capture 80% of true rises.
b80 <- avg[alert_recall >= 0.8, .(budget_alert = min(budget))]
b80_base <- avg[baseline_recall >= 0.8, .(budget_base = min(budget))]
print(c(b80, b80_base))

svglite(file.path(out_dir, "fig8_resource_prioritization.svg"),
        width = 6.6, height = 5.2)
par(mar = c(5, 5, 3, 2))
n <- max(avg$budget)
plot(avg$budget / n, avg$alert_recall, type = "l", lwd = 2.2,
     col = "#e54e21", xlab = "Fraction of countries investigated",
     ylab = "Fraction of true rises detected", ylim = c(0, 1),
     main = "Resource-constrained prioritisation")
lines(avg$budget / n, avg$baseline_recall, lwd = 2, col = "#2c3e50")
lines(avg$budget / n, avg$random_recall, lwd = 2, lty = 2, col = "#3b82c4")
legend("bottomright", c("alert probability", "previous level", "random"),
       col = c("#e54e21", "#2c3e50", "#3b82c4"), lwd = 2,
       lty = c(1, 1, 2), bty = "n")
dev.off()
