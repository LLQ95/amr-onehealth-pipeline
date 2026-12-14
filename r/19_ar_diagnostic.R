# Diagnose whether the naive edge is driven by AR model specification.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")
dt <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
setorder(dt, country, t)

specs <- list(
  "AR pooled" = "logit_lag1",
  "AR plus intercept" = "logit_lag1 + (1 | country)",
  "AR plus trend" = "logit_lag1 + t",
  "AR plus trend and intercept" = "logit_lag1 + t + (1 | country)")

pred_rows <- list()
for (origin in 3:6) {
  train <- dt[t <= origin & !is.na(logit_lag1)]
  target <- origin + 1
  nd <- dt[t == target]
  prev <- dt[t == origin]
  nd[, logit_lag1 := prev$logit_emp[match(country, prev$country)]]
  nd[, p_naive := prev$p_emp[match(country, prev$country)]]

  for (label in names(specs)) {
    f <- as.formula(paste(
      "cbind(n_resistant, n_tested - n_resistant) ~", specs[[label]]))
    m <- glmmTMB(f, data = train, family = betabinomial(link = "logit"))
    nd[, (label) := predict(m, newdata = nd, type = "response",
                            allow.new.levels = TRUE)]
  }
  pred_rows[[as.character(origin)]] <- nd
}
pred <- rbindlist(pred_rows)

models <- c("p_naive", names(specs))
metrics <- rbindlist(lapply(models, function(m) {
  col <- if (m == "p_naive") m else m
  data.table(model = m,
             MAE = pred[, mean(abs(get(col) - p_obs))],
             RMSE = pred[, sqrt(mean((get(col) - p_obs)^2))],
             bias = pred[, mean(get(col) - p_obs)])
}))
fwrite(metrics, file.path(ext_out, "ar_specification_diagnostic.csv"))
print(metrics)
