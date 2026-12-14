# Test whether cross-border spatial structure adds one-step predictive value.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")
dt <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
setorder(dt, country, t)

# Capital coordinates (latitude, longitude), approximate WGS84 degrees.
coords <- data.table(
  country = c("Austria", "Belgium", "Bulgaria", "Croatia", "Cyprus",
    "Czechia", "Denmark", "Estonia", "Finland", "France", "Germany",
    "Greece", "Hungary", "Iceland", "Ireland", "Italy", "Latvia",
    "Lithuania", "Luxembourg", "Malta", "Netherlands", "Norway", "Poland",
    "Portugal", "Romania", "Slovakia", "Slovenia", "Spain", "Sweden",
    "United Kingdom"),
  lat = c(48.21, 50.85, 42.70, 45.81, 35.17, 50.08, 55.68, 59.44, 60.17,
    48.86, 52.52, 37.98, 47.50, 64.15, 53.35, 41.90, 56.95, 54.69, 49.61,
    35.90, 52.37, 59.91, 52.23, 38.72, 44.43, 48.15, 46.06, 40.42, 59.33,
    51.51),
  lon = c(16.37, 4.35, 23.32, 15.98, 33.37, 14.44, 12.57, 24.75, 24.94,
    2.35, 13.40, 23.73, 19.04, -21.94, -6.26, 12.50, 24.11, 25.28, 6.13,
    14.51, 4.90, 10.75, 21.01, -9.14, 26.10, 17.11, 14.51, -3.70, 18.07,
    -0.13))

# Haversine great-circle distance in kilometres.
haversine <- function(lat1, lon1, lat2, lon2) {
  r <- 6371
  p1 <- lat1 * pi / 180
  p2 <- lat2 * pi / 180
  dp <- (lat2 - lat1) * pi / 180
  dl <- (lon2 - lon1) * pi / 180
  a <- sin(dp / 2)^2 + cos(p1) * cos(p2) * sin(dl / 2)^2
  2 * r * asin(sqrt(a))
}

countries <- coords$country
n <- length(countries)
W <- matrix(0, n, n)
for (i in seq_len(n)) {
  for (j in seq_len(n)) {
    if (i != j) {
      d <- haversine(coords$lat[i], coords$lon[i],
                     coords$lat[j], coords$lon[j])
      W[i, j] <- 1 / d
    }
  }
  W[i, ] <- W[i, ] / sum(W[i, ])
}
rownames(W) <- countries
colnames(W) <- countries

# Row-standardised spatial lag of the prior-year observed proportion.
lag_dt <- dt[, .(country, t, p_emp)]
wide <- dcast(lag_dt, country ~ t, value.var = "p_emp")
spat_rows <- list()
for (tt in sort(unique(dt$t))) {
  prev <- tt - 1
  if (prev < min(dt$t)) next
  pv <- setNames(wide[[as.character(prev)]], wide$country)
  for (ct in countries) {
    sl <- sum(W[ct, ] * pv[countries], na.rm = TRUE)
    spat_rows[[length(spat_rows) + 1]] <-
      data.table(country = ct, t = tt, spatial_lag = sl)
  }
}
spat <- rbindlist(spat_rows)
dt <- merge(dt, spat, by = c("country", "t"), all.x = TRUE)
dt[, logit_spatial := logit(spatial_lag)]
setorder(dt, country, t)

pred_rows <- list()
coef_rows <- list()
for (origin in 3:6) {
  train <- dt[t <= origin & !is.na(logit_lag1) & !is.na(logit_spatial)]
  m_ar <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + t + (1 | country),
    data = train, family = betabinomial(link = "logit"))
  m_sp <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~
      logit_lag1 + t + logit_spatial + (1 | country),
    data = train, family = betabinomial(link = "logit"))

  target <- origin + 1
  nd <- dt[t == target]
  prev <- dt[t == origin]
  nd[, logit_lag1 := prev$logit_emp[match(country, prev$country)]]
  nd[, p_ar := predict(m_ar, newdata = nd, type = "response")]
  nd[, p_sp := predict(m_sp, newdata = nd, type = "response")]
  nd[, p_naive := prev$p_emp[match(country, prev$country)]]
  pred_rows[[as.character(origin)]] <- nd
  coef_rows[[as.character(origin)]] <-
    data.table(origin = origin,
               spatial_coef = unname(fixef(m_sp)$cond["logit_spatial"]))
}

pred <- rbindlist(pred_rows)
coefs <- rbindlist(coef_rows)
metrics <- rbindlist(lapply(c("p_naive", "p_ar", "p_sp"), function(m) {
  data.table(model = sub("p_", "", m),
             MAE = pred[, mean(abs(get(m) - p_obs))],
             RMSE = pred[, sqrt(mean((get(m) - p_obs)^2))])
}))
fwrite(metrics, file.path(ext_out, "spatial_incremental_value.csv"))
fwrite(coefs, file.path(ext_out, "spatial_coefficients.csv"))
print(metrics)
print(coefs)
