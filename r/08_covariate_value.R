# Test whether ESAC consumption adds predictive value beyond the AR process.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

dt <- readRDS(file.path(out_dir, "analysis_dataset_enh.rds"))
setorder(dt, country, t)

# Impute missing lagged consumption using the training-window median only.
train_med <- dt[t <= 3, median(did_lag1, na.rm = TRUE)]
dt[is.na(did_lag1), did_lag1 := train_med]
sd_did <- dt[, sd(did_lag1)]
dt[, did_z := (did_lag1 - mean(did_lag1)) / sd_did]

train <- dt[t <= 3]
m_base <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
  data = train, family = betabinomial(link = "logit"))
m_cov <- glmmTMB(
  cbind(n_resistant, n_tested - n_resistant) ~
    logit_lag1 + t + did_z + (1 | country),
  data = train, family = betabinomial(link = "logit"))

# Recursive forecasts for 2018 and 2019.
roll <- function(model, use_cov) {
  preds <- list()
  for (tt in 4:5) {
    nd <- dt[t == tt, .(country, t, did_z)]
    if (tt == 4) {
      nd[, logit_lag1 := dt[t == 3]$logit_emp]
    } else {
      nd[, logit_lag1 := logit(preds[["4"]]$p)]
    }
    if (!use_cov) nd[, did_z := NULL]
    nd[, p := predict(model, newdata = nd, type = "response")]
    preds[[as.character(tt)]] <- nd
  }
  rbindlist(preds)
}

pr_base <- roll(m_base, FALSE)
pr_cov <- roll(m_cov, TRUE)
obs <- dt[t >= 4, .(country, t, p_obs = p_emp)]
pr_base <- merge(pr_base, obs, by = c("country", "t"))
pr_cov <- merge(pr_cov, obs, by = c("country", "t"))

metrics <- data.table(
  specification = c("AR only", "AR plus consumption"),
  MAE = c(pr_base[, mean(abs(p - p_obs))], pr_cov[, mean(abs(p - p_obs))]),
  RMSE = c(pr_base[, sqrt(mean((p - p_obs)^2))],
           pr_cov[, sqrt(mean((p - p_obs)^2))]))
print(metrics)
cat("standardised consumption coefficient:",
    round(unname(fixef(m_cov)$cond["did_z"]), 4), "\n")
fwrite(metrics, file.path(out_dir, "covariate_value.csv"))
