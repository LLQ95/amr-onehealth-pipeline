# Journal-style figures for the extended eight-year analysis.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(ggplot2)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")

pal <- c(observed = "#2c3e50", ar = "#e54e21", trend = "#3b82c4",
         naive = "#9aa5b1", treat_all = "#9aa5b1", model = "#e54e21")

full <- readRDS(file.path(ext_out, "analysis_dataset_extended.rds"))
rolling <- fread(file.path(ext_out, "rolling_predictions.csv"))
temporal <- fread(file.path(ext_out, "rolling_validation.csv"))
spatial <- fread(file.path(ext_out, "spatial_validation_extended.csv"))
dca <- fread(file.path(ext_out, "decision_curve_extended.csv"))
alert <- fread(file.path(ext_out, "alert_predictions_extended.csv"))
alert[, p_ar := inv_logit(link_fit)]

# Calibration on the held-out 2018-2019 forecasts.
cal <- glm(logit(p_obs) ~ logit(p_ar), data = alert)
cal_dt <- data.table(term = c("intercept", "slope"),
                     estimate = unname(coef(cal)))
fwrite(cal_dt, file.path(ext_out, "calibration_extended.csv"))

# Fig 1. Observed history and recursive 2018-2019 forecasts.
pick <- c("Norway", "France", "Germany", "Spain", "Italy", "Bulgaria")
hist <- full[country %in% pick, .(country, yr = year, p_emp)]
fc <- alert[country %in% pick, .(country, yr = t + 2012, p_ar)]
fig1 <- ggplot() +
  geom_line(data = hist, aes(yr, p_emp, colour = "observed")) +
  geom_point(data = hist, aes(yr, p_emp, colour = "observed"), size = 1.2) +
  geom_line(data = fc, aes(yr, p_ar, colour = "ar"), linetype = "dashed") +
  geom_point(data = fc, aes(yr, p_ar, colour = "ar"), size = 1.2) +
  facet_wrap(~ country, scales = "free_y", ncol = 3) +
  scale_colour_manual(values = pal) +
  labs(x = "Year", y = "3GC-resistant proportion", colour = NULL) +
  theme_bw(base_size = 10)

# Fig 2. Calibration scatter with identity line.
fig2 <- ggplot(alert, aes(p_ar, p_obs)) +
  geom_abline(slope = 1, intercept = 0, colour = "#9aa5b1") +
  geom_point(colour = pal["ar"], size = 1.6, alpha = 0.85) +
  labs(x = "Predicted proportion", y = "Observed proportion") +
  theme_bw(base_size = 10)

# Fig 3. Decision-curve net benefit.
fig3 <- ggplot(dca, aes(threshold)) +
  geom_line(aes(y = model, colour = "model")) +
  geom_line(aes(y = treat_all, colour = "treat_all"), linetype = "dashed") +
  geom_hline(yintercept = 0, colour = "#2c3e50") +
  scale_colour_manual(values = pal, labels = c("model", "treat all", "treat none")) +
  labs(x = "Decision probability", y = "Net benefit", colour = NULL) +
  theme_bw(base_size = 10)

# Fig 4. Rolling-origin error by forecast horizon and model.
fig4 <- ggplot(temporal, aes(model, MAE, fill = factor(step))) +
  geom_col(position = "dodge") +
  scale_fill_manual(values = c("#e54e21", "#3b82c4")) +
  labs(x = NULL, y = "Mean absolute error", fill = "steps ahead") +
  theme_bw(base_size = 10) +
  theme(axis.text.x = element_text(angle = 30, hjust = 1))

fig_files <- list(
  fig1_forecast_ext = fig1, fig2_calibration_ext = fig2,
  fig3_dca_ext = fig3, fig4_rolling_error_ext = fig4)
for (nm in names(fig_files)) {
  ggsave(file.path(ext_out, paste0(nm, ".svg")), fig_files[[nm]],
         width = 7, height = 4.5)
}
print(cal_dt)
cat("figures written to", ext_out, "\n")
