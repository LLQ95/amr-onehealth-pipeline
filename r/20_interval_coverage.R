# Empirical coverage of conditional beta-binomial prediction intervals.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")
dt <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
setorder(dt, country, t)
B <- 1000
set.seed(20261214)
levels <- c(0.5, 0.8, 0.9, 0.95)

rbb <- function(n, p, phi) {
  alpha <- p * phi
  beta <- (1 - p) * phi
  pi <- rbeta(length(p), alpha, beta)
  rbinom(length(p), n, pi)
}

cover_rows <- list()
for (origin in 3:6) {
  train <- dt[t <= origin & !is.na(logit_lag1)]
  m <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
    data = train, family = betabinomial(link = "logit"))
  phi <- sigma(m)

  target <- origin + 1
  nd <- dt[t == target]
  prev <- dt[t == origin]
  nd[, logit_lag1 := prev$logit_emp[match(country, prev$country)]]
  p_cond <- predict(m, newdata = nd, type = "response")

  # These countries are already observed in training, so use their conditional
  # random effect rather than re-drawing from the population distribution.
  cond_re <- ranef(m)$cond$country
  b_cond <- setNames(cond_re[[1]], rownames(cond_re))
  b_eff <- b_cond[nd$country]

  sim <- matrix(0, nrow = B, ncol = nrow(nd))
  for (b in seq_len(B)) {
    p_adj <- plogis(qlogis(p_cond) + b_eff)
    sim[b, ] <- rbb(nd$n_tested, p_adj, phi) / nd$n_tested
  }

  for (lv in levels) {
    a <- (1 - lv) / 2
    lo <- apply(sim, 2, quantile, probs = a)
    hi <- apply(sim, 2, quantile, probs = 1 - a)
    cover_rows[[length(cover_rows) + 1]] <- data.table(
      origin = origin, nominal = lv,
      coverage = mean(nd$p_obs >= lo & nd$p_obs <= hi),
      mean_width = mean(hi - lo))
  }
}
covtab <- rbindlist(cover_rows)
summary_tab <- covtab[, .(empirical_coverage = mean(coverage),
                          mean_width = mean(mean_width)),
                     by = nominal]
fwrite(summary_tab, file.path(ext_out, "interval_coverage_summary.csv"))
fwrite(covtab, file.path(ext_out, "interval_coverage_by_origin.csv"))
print(summary_tab)
