# Alert performance and decision-curve net benefit on the extended panel.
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

thr <- train[, .(threshold = as.numeric(quantile(p_emp, 0.75))), by = country]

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
pred <- rbindlist(pred_list)
pred <- merge(pred, thr, by = "country")
pred <- merge(pred, test[, .(country, t, p_obs = p_emp)], by = c("country", "t"))
pred[, event := as.integer(p_obs > threshold)]
pred[, prob_event := 1 - pnorm((logit(threshold) - link_fit) / se_link)]
pred[, alert := as.integer(prob_event >= 0.5)]

tp <- sum(pred$alert == 1 & pred$event == 1)
fp <- sum(pred$alert == 1 & pred$event == 0)
fn <- sum(pred$alert == 0 & pred$event == 1)
tn <- sum(pred$alert == 0 & pred$event == 0)
alert_metrics <- data.table(
  N = nrow(pred), events = sum(pred$event), alerts = sum(pred$alert),
  sensitivity = tp / (tp + fn), specificity = tn / (tn + fp),
  PPV = tp / (tp + fp), lead_time_years = 1)
print(alert_metrics)

dca <- rbindlist(lapply(seq(0.05, 0.95, 0.05), function(pt) {
  decide <- as.integer(pred$prob_event >= pt)
  n <- nrow(pred)
  nb_model <- sum(decide == 1 & pred$event == 1) / n -
    sum(decide == 1 & pred$event == 0) / n * pt / (1 - pt)
  nb_all <- mean(pred$event) - (1 - mean(pred$event)) * pt / (1 - pt)
  data.table(threshold = pt, model = nb_model, treat_all = nb_all, treat_none = 0)
}))

fwrite(alert_metrics, file.path(ext_out, "alert_metrics_extended.csv"))
fwrite(pred, file.path(ext_out, "alert_predictions_extended.csv"))
fwrite(dca, file.path(ext_out, "decision_curve_extended.csv"))
cat("decision-curve rows:", nrow(dca), "\n")
