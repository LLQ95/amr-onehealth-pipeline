# Sensitivity of alert performance and resource prioritisation to the
# percentile used to define an abnormal rise.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

ext_out <- file.path(dirname(out_dir), "r_output_extended")
dt <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
train <- dt[t <= 5]
test <- dt[t >= 6]

fit_ar <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
  data = train[!is.na(logit_lag1)], family = betabinomial(link = "logit"))

pred_list <- list()
for (tt in 6:7) {
  if (tt == 6) {
    lag <- dt[t == 5, .(country, logit_lag1 = logit_emp)]
  } else {
    prev <- pred_list[["6"]]
    lag <- prev[, .(country, logit_lag1 = link_fit)]
  }
  nd <- merge(dt[t == tt, .(country, t)], lag, by = "country")
  pr <- predict(fit_ar, newdata = nd, type = "link", se.fit = TRUE)
  nd[, link_fit := pr$fit]
  nd[, se_link := pr$se.fit]
  pred_list[[as.character(tt)]] <- nd
}
base_pred <- rbindlist(pred_list)
base_pred <- merge(base_pred,
                   test[, .(country, t, p_obs = p_emp)],
                   by = c("country", "t"))
base_pred[, baseline_p := 1 / (1 + exp(-logit_lag1))]

set.seed(20261214)
n_random <- 1000
rows <- list()
for (q in c(0.6, 0.75, 0.9)) {
  thr <- train[, .(threshold = as.numeric(quantile(p_emp, q))), by = country]
  pred <- merge(base_pred, thr, by = "country")
  pred[, event := as.integer(p_obs > threshold)]
  pred[, prob_event := 1 - pnorm((logit(threshold) - link_fit) / se_link)]
  pred[, alert := as.integer(prob_event >= 0.5)]

  tp <- sum(pred$alert == 1 & pred$event == 1)
  fp <- sum(pred$alert == 1 & pred$event == 0)
  fn <- sum(pred$alert == 0 & pred$event == 1)
  tn <- sum(pred$alert == 0 & pred$event == 0)

  # Resource-prioritisation AULC under this event definition.
  aulc_alert <- numeric(); aulc_rand <- numeric()
  for (yr in 6:7) {
    d <- pred[t == yr]
    n <- nrow(d)
    total <- sum(d$event)
    rk <- d[order(-prob_event), event]
    a <- cumsum(rk) / total
    rnd <- replicate(n_random, cumsum(sample(d$event)) / total)
    aulc_alert <- c(aulc_alert, mean(a))
    aulc_rand <- c(aulc_rand, mean(colMeans(rnd)))
  }

  rows[[length(rows) + 1]] <- data.table(
    percentile = q, events = sum(pred$event),
    sensitivity = tp / (tp + fn),
    specificity = tn / (tn + fp),
    alert_aulc = mean(aulc_alert),
    random_aulc = mean(aulc_rand))
}
sens <- rbindlist(rows)
fwrite(sens, file.path(ext_out, "event_definition_sensitivity.csv"))
print(sens)
