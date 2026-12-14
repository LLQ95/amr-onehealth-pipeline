# Rolling-origin temporal validation and leave-one-country-out validation.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")
dt <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
setorder(dt, country, t)
max_t <- max(dt$t)

error_metrics <- function(obs, pred) {
  list(MAE = mean(abs(obs - pred)),
       RMSE = sqrt(mean((obs - pred)^2)),
       bias = mean(pred - obs))
}

# For each origin, fit on t <= origin and evaluate one- and two-step forecasts.
roll_rows <- list()
for (origin in 3:6) {
  train <- dt[t <= origin]
  fit_trend <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ (1 + t | country),
    data = train, family = betabinomial(link = "logit"))
  fit_ar <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
    data = train[!is.na(logit_lag1)], family = betabinomial(link = "logit"))

  base <- dt[t == origin, .(country, p_base = p_emp, logit_base = logit_emp)]
  for (step in 1:2) {
    target <- origin + step
    if (target > max_t) next
    nd <- dt[t == target, .(country, t)]
    nd[, p_trend := predict(fit_trend, newdata = nd, type = "response")]
    if (step == 1) {
      lag_logit <- base$logit_base[match(nd$country, base$country)]
      nd[, p_naive := base$p_base[match(nd$country, base$country)]]
    } else {
      prev <- roll_rows[[paste(origin, step - 1, sep = "_")]]
      lag_logit <- logit(prev$p_ar[match(nd$country, prev$country)])
      nd[, p_naive := base$p_base[match(nd$country, base$country)]]
    }
    ar_nd <- data.frame(logit_lag1 = lag_logit, t = nd$t, country = nd$country)
    nd[, p_ar := predict(fit_ar, newdata = ar_nd, type = "response")]
    nd[, `:=`(origin = origin, step = step)]
    roll_rows[[paste(origin, step, sep = "_")]] <- nd
  }
}

roll <- rbindlist(roll_rows)
roll <- merge(roll, dt[, .(country, t, p_obs = p_emp)], by = c("country", "t"))

temporal <- rbindlist(lapply(1:2, function(s) {
  sub <- roll[step == s]
  rbindlist(lapply(c("p_naive", "p_trend", "p_ar"), function(m) {
    em <- error_metrics(sub$p_obs, sub[[m]])
    data.table(step = s, model = sub("p_", "", m), as.data.table(em))
  }))
}))

# Leave-one-country-out spatial validation on the full panel.
loco <- rbindlist(lapply(unique(dt$country), function(held) {
  tr <- dt[country != held]
  te <- dt[country == held]
  fit <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ (1 + t | country),
    data = tr, family = betabinomial(link = "logit"))
  te[, p_pred := predict(fit, newdata = te,
                         type = "response", allow.new.levels = TRUE)]
  te[, p_naive := mean(tr$p_emp)]
  te
}))
spatial <- rbindlist(lapply(c("p_naive", "p_pred"), function(m) {
  em <- error_metrics(loco$p_emp, loco[[m]])
  data.table(model = if (m == "p_pred") "trend_loco" else "global_mean",
             as.data.table(em))
}))

fwrite(temporal, file.path(ext_out, "rolling_validation.csv"))
fwrite(spatial, file.path(ext_out, "spatial_validation_extended.csv"))
fwrite(roll, file.path(ext_out, "rolling_predictions.csv"))
cat("Rolling-origin temporal validation:\n"); print(temporal)
cat("Spatial external validation:\n"); print(spatial)
