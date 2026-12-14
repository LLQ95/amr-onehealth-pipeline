# Extended analysis on the full ECDC Surveillance Atlas panel (2000-2023).
# This script uses the raw isolate counts (numerator and denominator) rather
# than modelled percentages, fits beta-binomial count models on an unbalanced
# panel, and tests whether the model ranking changes around the post-2020
# decline, when a naive carry-forward forecast is expected to lag.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

atlas_path <- file.path(
  data_dir, "ecdc_atlas_ecoli3gc_2000_2023.csv")
atlas_out <- file.path(dirname(out_dir), "r_output_atlas")
if (!dir.exists(atlas_out)) dir.create(atlas_out, recursive = TRUE)

dt <- fread(atlas_path)
dt <- dt[!is.na(n_tested) & n_tested > 0]
dt[, year := as.integer(year)]
dt[, t := year - min(year) + 1L]
dt[, p_emp := n_resistant / n_tested]
# A shrunk proportion keeps the logit finite at the 0/1 boundaries. It is used
# only as the AR covariate; the raw counts still drive the beta-binomial model.
dt[, p_smooth := (n_resistant + 0.5) / (n_tested + 1)]
dt[, logit_smooth := logit(p_smooth)]
setorder(dt, country, year)
dt[, p_lag1 := shift(p_emp), by = country]
dt[, logit_lag1 := shift(logit_smooth), by = country]
dt <- dt[!is.na(logit_lag1)]

error_metrics <- function(obs, pred) {
  ok <- is.finite(obs) & is.finite(pred)
  list(n = sum(ok),
       MAE = mean(abs(obs[ok] - pred[ok])),
       RMSE = sqrt(mean((obs[ok] - pred[ok])^2)),
       bias = mean(pred[ok] - obs[ok]))
}

# One-step rolling-origin forecasts. Origins are expressed as calendar years so
# that the post-2020 turning point is covered explicitly.
origins <- c(2010, 2012, 2014, 2016, 2018, 2019, 2020, 2021)
pred_rows <- list()
for (origin in origins) {
  train <- dt[year <= origin]
  target_year <- origin + 1L
  test <- dt[year == target_year]
  if (!nrow(test)) next

  fit_trend <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ t + (1 | country),
    data = train, family = betabinomial(link = "logit"))
  fit_ar <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
    data = train[!is.na(logit_lag1)],
    family = betabinomial(link = "logit"))

  base <- train[year == origin, .(country, p_base = p_emp)]
  test <- merge(test, base, by = "country", all.x = TRUE)
  test[, p_naive := p_base]
  test[, p_trend := predict(fit_trend, newdata = test, type = "response")]
  ar_nd <- data.frame(logit_lag1 = test$logit_lag1, t = test$t,
                      country = test$country)
  test[, p_ar := predict(fit_ar, newdata = ar_nd, type = "response")]
  test[, `:=`(origin_year = origin,
              phase = ifelse(target_year >= 2020, "decline", "stable"))]
  pred_rows[[as.character(origin)]] <- test
}

pred <- rbindlist(pred_rows)
pred[, p_naive := p_base]

# Overall and phase-specific model accuracy.
model_cols <- c("p_naive", "p_trend", "p_ar")
accuracy <- rbindlist(lapply(model_cols, function(m) {
  rbindlist(lapply(c("all", "stable", "decline"), function(ph) {
    sub <- if (ph == "all") pred else pred[phase == ph]
    em <- error_metrics(sub$p_emp, sub[[m]])
    data.table(phase = ph, model = sub("p_", "", m), as.data.table(em))
  }))
}))
setorder(accuracy, phase, MAE)

# Per-origin bias to expose the naive lag during the decline.
origin_bias <- rbindlist(lapply(origins, function(o) {
  sub <- pred[origin_year == o]
  rbindlist(lapply(model_cols, function(m) {
    data.table(origin_year = o, target_year = o + 1L,
               model = sub("p_", "", m),
               bias = mean(sub[[m]] - sub$p_emp),
               MAE = mean(abs(sub[[m]] - sub$p_emp)))
  }))
}))

# Turning-point detection. A decline event is an absolute year-on-year drop of
# at least one percentage point. A forecast is counted as an early warning only
# when it predicts a drop of the same magnitude. A carry-forward forecast has a
# predicted change of zero and therefore cannot anticipate a turning point.
events <- pred[phase == "decline" & is.finite(p_base)]
events[, true_drop := (p_base - p_emp) >= 0.01]
detection <- rbindlist(lapply(model_cols, function(m) {
  pred_change <- events[[m]] - events$p_base
  pred_drop <- pred_change <= -0.01
  tp <- sum(events$true_drop & pred_drop)
  fn <- sum(events$true_drop & !pred_drop)
  data.table(model = sub("p_", "", m),
             true_events = sum(events$true_drop),
             mean_pred_change = mean(pred_change),
             detected = tp, missed = fn,
             sensitivity = tp / max(tp + fn, 1))
}))

fwrite(accuracy, file.path(atlas_out, "atlas_accuracy.csv"))
fwrite(origin_bias, file.path(atlas_out, "atlas_origin_bias.csv"))
fwrite(detection, file.path(atlas_out, "atlas_turning_point.csv"))
fwrite(pred, file.path(atlas_out, "atlas_predictions.csv"))

cat("Effective country-year records used:", nrow(dt), "\n")
cat("Countries:", uniqueN(dt$country), "years:", min(dt$year),
    "-", max(dt$year), "\n\n")
cat("Accuracy by phase (lower MAE is better):\n"); print(accuracy)
cat("\nBias by origin (positive means over-prediction):\n")
print(origin_bias)
cat("\nTurning-point detection:\n"); print(detection)
