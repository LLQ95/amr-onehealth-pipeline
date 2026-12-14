# Dynamic intervention scenarios. A discrete-time, two-strain colonisation model
# separates human-to-human acquisition from food- and environment-derived
# acquisition and adds antibiotic selection. Each scenario starts from the
# baseline equilibrium of its parameter draw, so the modelled change is the
# intervention effect rather than drift toward an inconsistent steady state.
# Parameters are drawn from plausible literature ranges in a Monte Carlo run.
# Absolute counts are illustrative; the defensible output is the relative
# ordering and relative reduction across scenarios.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(svglite)
})

scen_dir <- file.path(dirname(out_dir), "r_output_atlas", "intervention")
if (!dir.exists(scen_dir)) dir.create(scen_dir, recursive = TRUE)

set.seed(20261215)
n_sim <- 2000
horizon <- 10
intervention_year <- 3

# Annual-rate ranges calibrated so the baseline steady state stays within the
# observed intestinal ESBL colonisation range rather than rising to an implausible
# high endemic fraction.
draw_params <- function(n) {
  data.table(
    beta_h = runif(n, 0.10, 0.30),     # human-to-human acquisition coefficient
    gamma = runif(n, 0.60, 1.20),      # spontaneous clearance rate / year
    food0 = runif(n, 0.03, 0.08),      # food-derived acquisition rate / year
    env0 = runif(n, 0.015, 0.045),     # environment-derived rate / year
    select = runif(n, 0.5, 1.2),       # antibiotic selection increment
    abx_use = runif(n, 0.25, 0.40),    # fraction receiving a course / year
    attack = runif(n, 0.05, 0.15))     # clinical infection risk / colonised / year
}

# Proportional changes after the intervention year: antibiotic use, food and
# environmental source signals, and the human transmission coefficient.
scenarios <- list(
  baseline = list(abx = 0, food = 0, env = 0, hh = 0),
  reduce_human_abx = list(abx = 0.50, food = 0, env = 0, hh = 0),
  reduce_livestock_abx = list(abx = 0, food = 0.50, env = 0, hh = 0),
  hygiene_infection_control = list(abx = 0, food = 0, env = 0.25, hh = 0.50),
  wastewater_treatment = list(abx = 0, food = 0, env = 0.50, hh = 0),
  combined = list(abx = 0.50, food = 0.50, env = 0.50, hh = 0.50))

step <- function(ccol, p, spec, active) {
  d <- if (active) spec else list(abx = 0, food = 0, env = 0, hh = 0)
  use <- p$abx_use * (1 - d$abx)
  food_rate <- p$food0 * (1 - d$food)
  env_rate <- p$env0 * (1 - d$env)
  beta <- p$beta_h * (1 - d$hh)
  lambda <- beta * ccol + food_rate + env_rate
  acquire_prob <- 1 - exp(-lambda * (1 + p$select * use))
  clear_prob <- 1 - exp(-p$gamma)
  new_acq <- (1 - ccol) * acquire_prob
  cleared <- ccol * clear_prob
  min(max(ccol + new_acq - cleared, 0), 1)
}

find_equilibrium <- function(p) {
  ccol <- 0.1
  base <- list(abx = 0, food = 0, env = 0, hh = 0)
  for (i in seq_len(500)) {
    nxt <- step(ccol, p, base, active = TRUE)
    if (abs(nxt - ccol) < 1e-7) return(nxt)
    ccol <- nxt
  }
  ccol
}

simulate <- function(p, spec, start) {
  ccol <- numeric(horizon + 1)
  cases <- numeric(horizon)
  ccol[1] <- start
  for (yr in seq_len(horizon)) {
    if (yr > 1) {
      ccol[yr] <- step(ccol[yr - 1], p, spec, yr >= intervention_year)
    }
    cases[yr] <- ccol[yr] * p$attack
  }
  ccol[horizon + 1] <- step(ccol[horizon], p, spec, TRUE)
  list(colonisation = ccol, cases = cases,
       cumulative_cases = sum(cases))
}

base_params <- draw_params(n_sim)
trajectories <- list()
summaries <- list()
for (i in seq_len(n_sim)) {
  p <- as.list(base_params[i, ])
  start_eq <- find_equilibrium(p)
  for (sc in names(scenarios)) {
    res <- simulate(p, scenarios[[sc]], start_eq)
    trajectories[[sc]] <- if (is.null(trajectories[[sc]])) {
      matrix(NA_real_, n_sim, horizon + 1)
    } else trajectories[[sc]]
    trajectories[[sc]][i, ] <- res$colonisation
    if (is.null(summaries[[sc]])) summaries[[sc]] <- list()
    summaries[[sc]][[i]] <- res$cumulative_cases
  }
}

for (sc in names(scenarios)) {
  col_mat <- trajectories[[sc]]
  qcol <- apply(col_mat, 2, quantile, probs = c(0.025, 0.5, 0.975))
  cum <- unlist(summaries[[sc]])
  summaries[[sc]] <- data.table(
    scenario = sc, year = 0:horizon,
    q025 = qcol[1, ], median = qcol[2, ], q975 = qcol[3, ],
    cumulative_cases_median = median(cum))
}
traj <- rbindlist(summaries)
fwrite(traj, file.path(scen_dir, "colonisation_trajectories.csv"))

end_tab <- traj[year == horizon]
base_end <- end_tab[scenario == "baseline", median]
base_cum <- end_tab[scenario == "baseline", cumulative_cases_median]
impact <- end_tab[, .(
  scenario,
  colonisation_reduction_pct = 100 * (base_end - median) / base_end,
  avoidable_cases_per_100k = 100000 * (base_cum - cumulative_cases_median))]
setorder(impact, -colonisation_reduction_pct)
fwrite(impact, file.path(scen_dir, "intervention_impact.csv"))

combined_end <- trajectories$combined[, horizon + 1]
base_end_draw <- trajectories$baseline[, horizon + 1]
reduction_draw <- (base_end_draw - combined_end) / base_end_draw
sens <- rbindlist(lapply(names(base_params), function(pn) {
  data.table(parameter = pn,
             correlation = cor(base_params[[pn]], reduction_draw))
}))
sens[, abs_correlation := abs(correlation)]
setorder(sens, -abs_correlation)
fwrite(sens, file.path(scen_dir, "sensitivity.csv"))

cat("Baseline equilibrium colonisation (median):",
    round(median(trajectories$baseline[, 1]), 4), "\n")
cat("Intervention impact at horizon (median across", n_sim, "simulations):\n")
print(impact)
cat("\nSensitivity ranking for the combined intervention:\n")
print(sens)
