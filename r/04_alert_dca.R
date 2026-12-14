# Alert performance and decision-curve net benefit.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

dt <- readRDS(file.path(out_dir, "analysis_dataset.rds"))
train <- dt[t <= 3]
test <- dt[t >= 4]

fit_ar <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
  data = train[!is.na(logit_lag1)], family = betabinomial(link = "logit"))

# Country-specific alert threshold from the training window (no future data).
thr <- train[, .(threshold = as.numeric(quantile(p_emp, 0.75))), by = country]

# Recursive one- and two-step predictions on the link scale with standard errors.
pred_list <- list()
for (tt in 4:5) {
  if (tt == 4) {
    lag <- dt[t == 3, .(country, logit_lag1 = logit_emp)]
  } else {
    prev <- pred_list[["4"]]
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
pred <- merge(pred, test[, .(country, t, p_obs = p_emp)],
              by = c("country", "t"))
pred[, event := as.integer(p_obs > threshold)]
pred[, prob_event := 1 - pnorm((logit(threshold) - link_fit) / se_link)]

# Binary alert at a 0.5 operating probability and confusion-matrix metrics.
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

# Decision-curve analysis across decision probabilities.
dca <- rbindlist(lapply(seq(0.05, 0.95, 0.05), function(pt) {
  decide <- as.integer(pred$prob_event >= pt)
  n <- nrow(pred)
  nb_model <- sum(decide == 1 & pred$event == 1) / n -
    sum(decide == 1 & pred$event == 0) / n * pt / (1 - pt)
  nb_all <- mean(pred$event) - (1 - mean(pred$event)) * pt / (1 - pt)
  data.table(threshold = pt, model = nb_model, treat_all = nb_all,
             treat_none = 0)
}))

fwrite(alert_metrics, file.path(out_dir, "alert_metrics.csv"))
fwrite(pred, file.path(out_dir, "alert_predictions.csv"))
fwrite(dca, file.path(out_dir, "decision_curve.csv"))
cat("decision-curve rows:", nrow(dca), "\n")
