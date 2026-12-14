# Leave-region external validation. Two designs test whether information learned
# in other countries transfers to a country with no local history. The first
# leaves one country out entirely (cold start) and predicts it from a global
# time trend, benchmarked against the cross-country mean for each year. The
# second holds out a whole geographic group to test transfer across regions.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(glmmTMB)
})

ext_dir <- file.path(dirname(out_dir), "r_output_atlas", "external_validation")
if (!dir.exists(ext_dir)) dir.create(ext_dir, recursive = TRUE)

panel <- fread(file.path(data_dir, "ecdc_atlas_ecoli3gc_2000_2023.csv"))
panel <- panel[!is.na(n_tested) & n_tested > 0]
panel[, year := as.integer(year)]
panel[, p_emp := n_resistant / n_tested]
panel[, p_smooth := (n_resistant + 0.5) / (n_tested + 1)]
panel[, year_c := year - 2000]

# Broad geographic groups used for the group-hold-out design.
groups <- list(
  northern = c("DK", "EE", "FI", "IS", "LV", "LT", "NO", "SE"),
  western = c("AT", "BE", "FR", "DE", "IE", "LU", "NL", "UK"),
  southern = c("HR", "CY", "EL", "IT", "MT", "PT", "SI", "ES"),
  eastern = c("BG", "CZ", "HU", "PL", "RO", "SK"))
country_group <- rbindlist(lapply(names(groups), function(g) {
  data.table(country = groups[[g]], group = g)
}))
panel <- merge(panel, country_group, by = "country", all.x = TRUE)
panel <- panel[!is.na(group)]

cold_start <- function(target) {
  train <- panel[country != target]
  fit <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ year_c + I(year_c^2) +
      (1 | country),
    data = train, family = betabinomial(link = "logit"))
  test <- panel[country == target]
  test[, p_model := predict(fit, newdata = test, re.form = ~0,
                            type = "response")]
  yearly_mean <- train[, .(p_grand = mean(p_emp)), by = year]
  test <- merge(test, yearly_mean, by = "year")
  data.table(
    target = target,
    n = nrow(test),
    mae_model = mean(abs(test$p_emp - test$p_model)),
    mae_grand_mean = mean(abs(test$p_emp - test$p_grand)),
    bias_model = mean(test$p_model - test$p_emp))
}

cs <- rbindlist(lapply(sort(unique(panel$country)), cold_start))
cs <- merge(cs, country_group, by.x = "target", by.y = "country")
fwrite(cs, file.path(ext_dir, "cold_start_by_country.csv"))

group_holdout <- function(held_group) {
  train <- panel[group != held_group]
  fit <- glmmTMB(
    cbind(n_resistant, n_tested - n_resistant) ~ year_c + I(year_c^2) +
      (1 | country),
    data = train, family = betabinomial(link = "logit"))
  test <- panel[group == held_group]
  test[, p_model := predict(fit, newdata = test, re.form = ~0,
                            type = "response")]
  yearly_mean <- train[, .(p_grand = mean(p_emp)), by = year]
  test <- merge(test, yearly_mean, by = "year")
  data.table(held_group = held_group, n = nrow(test),
             mae_model = mean(abs(test$p_emp - test$p_model)),
             mae_grand_mean = mean(abs(test$p_emp - test$p_grand)),
             bias_model = mean(test$p_model - test$p_emp))
}

gh <- rbindlist(lapply(names(groups), group_holdout))
fwrite(gh, file.path(ext_dir, "group_holdout.csv"))

cat("Cold-start summary across countries (median MAE):\n")
print(cs[, .(mae_model = median(mae_model),
             mae_grand_mean = median(mae_grand_mean),
             model_wins = sum(mae_model < mae_grand_mean),
             n_countries = .N)])
cat("\nGeographic group hold-out:\n")
print(gh)
