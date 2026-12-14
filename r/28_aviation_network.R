# Real mobility network from Eurostat bilateral air passenger flows. The script
# builds a symmetric, row-standardised flow-weight matrix for the reporting
# countries, constructs a mobility-weighted lag of other countries' resistance,
# and tests whether it improves on the naive and AR baselines in rolling-origin
# validation. It replaces the earlier inverse-distance network, which had no
# empirical basis in actual contacts.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

atlas_out <- file.path(dirname(out_dir), "r_output_atlas")
flow_out <- file.path(atlas_out, "aviation_network")
if (!dir.exists(flow_out)) dir.create(flow_out, recursive = TRUE)

panel <- fread(file.path(data_dir, "ecdc_atlas_ecoli3gc_2000_2023.csv"))
panel <- panel[!is.na(n_tested) & n_tested > 0]
panel[, year := as.integer(year)]
panel[, p_emp := n_resistant / n_tested]
panel[, p_smooth := (n_resistant + 0.5) / (n_tested + 1)]
panel[, logit_smooth := logit(p_smooth)]
countries <- sort(unique(panel$country))

flows <- fread(file.path(data_dir, "avia_paocc_bilateral_2015_2023.csv"))
flows <- flows[geo %in% countries & partner %in% countries & geo != partner]
# Symmetrise: total contact between a pair combines both reported directions.
flows[, `:=`(a = pmin(geo, partner), b = pmax(geo, partner))]
pairs <- flows[, .(passengers = sum(passengers, na.rm = TRUE)),
               by = .(year, a, b)]

# Row-standardised weights per year, then mobility-weighted lag of the prior
# year's logit resistance in other countries.
build_lag <- function(target_year) {
  wy <- pairs[year == target_year - 1L]
  if (!nrow(wy)) return(NULL)
  denom <- wy[, .(tot = sum(passengers)), by = .(i = a)]
  denom2 <- wy[, .(tot = sum(passengers)), by = .(i = b)]
  denom <- rbind(denom, denom2)[, .(tot = sum(tot)), by = i]
  prev <- panel[year == target_year - 1L,
                .(country, logit_other = logit_smooth)]
  out1 <- merge(wy, prev, by.x = "b", by.y = "country")
  out1 <- merge(out1, denom, by.x = "a", by.y = "i")
  out1 <- out1[, .(country = a,
                   term = (passengers / tot) * logit_other)]
  out2 <- merge(wy, prev, by.x = "a", by.y = "country")
  out2 <- merge(out2, denom, by.x = "b", by.y = "i")
  out2 <- out2[, .(country = b,
                   term = (passengers / tot) * logit_other)]
  rbind(out1, out2)[, .(flow_lag = sum(term)), by = country]
}

lag_tables <- list()
for (yr in 2016:2023) {
  lag_tables[[as.character(yr)]] <- build_lag(yr)
}
flow_lag <- rbindlist(lag_tables, idcol = "year")
flow_lag[, year := as.integer(year)]
dt <- merge(panel, flow_lag, by = c("country", "year"), all.x = TRUE)
setorder(dt, country, year)
dt[, logit_lag1 := shift(logit_smooth), by = country]
dt <- dt[!is.na(logit_lag1) & !is.na(flow_lag)]

error_metrics <- function(obs, pred) {
  ok <- is.finite(obs) & is.finite(pred)
  list(n = sum(ok), MAE = mean(abs(obs[ok] - pred[ok])),
       bias = mean(pred[ok] - obs[ok]))
}

origins <- 2016:2022
pred_rows <- list()
coef_rows <- list()
for (origin in origins) {
  train <- dt[year <= origin]
  test <- dt[year == origin + 1L]
  base <- train[year == origin, .(country, p_base = p_emp)]
  fit_ar <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ logit_lag1 + (1 | country),
    data = train, family = betabinomial(link = "logit"))
  fit_flow <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~
      logit_lag1 + flow_lag + (1 | country),
    data = train, family = betabinomial(link = "logit"))
  test <- merge(test, base, by = "country")
  test[, p_naive := p_base]
  test[, p_ar := predict(fit_ar, newdata = test, type = "response")]
  test[, p_flow := predict(fit_flow, newdata = test, type = "response")]
  pred_rows[[as.character(origin)]] <- test
  cf <- fixef(fit_flow)$cond
  coef_rows[[as.character(origin)]] <-
    data.table(origin_year = origin,
               flow_coef = cf[["flow_lag"]])
}
pred <- rbindlist(pred_rows)
coef_tab <- rbindlist(coef_rows)

accuracy <- rbindlist(lapply(c("p_naive", "p_ar", "p_flow"), function(m) {
  em <- error_metrics(pred$p_emp, pred[[m]])
  data.table(model = sub("p_", "", m), as.data.table(em))
}))
setorder(accuracy, MAE)

fwrite(pred, file.path(flow_out, "predictions.csv"))
fwrite(accuracy, file.path(flow_out, "accuracy.csv"))
fwrite(coef_tab, file.path(flow_out, "flow_coefficients.csv"))

cat("Country-year records with mobility data:", nrow(dt), "\n")
cat("Rolling-origin accuracy (2016-2023 origins):\n"); print(accuracy)
cat("\nMobility-lag coefficients by origin:\n"); print(coef_tab)
