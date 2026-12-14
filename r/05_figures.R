# Journal-style figures: calibration, forecast, error comparison and DCA.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(ggplot2)
})

pal <- c(observed = "#2c3e50", ar = "#e54e21", trend = "#3b82c4",
         naive = "#9aa5b1", treat_all = "#9aa5b1", model = "#e54e21")

forecast <- fread(file.path(out_dir, "forecast_predictions.csv"))
full <- readRDS(file.path(out_dir, "analysis_dataset.rds"))
temporal <- fread(file.path(out_dir, "validation_temporal.csv"))
spatial <- fread(file.path(out_dir, "validation_spatial.csv"))
dca <- fread(file.path(out_dir, "decision_curve.csv"))

# Calibration on the logit scale; ideal intercept 0 and slope 1.
cal <- glm(logit(p_obs) ~ logit(p_ar), data = forecast)
cal_dt <- data.table(term = c("intercept", "slope"),
                     estimate = unname(coef(cal)))
fwrite(cal_dt, file.path(out_dir, "calibration.csv"))

# Fig 1. Observed versus forecast proportions for representative countries.
pick <- c("Norway", "France", "Germany", "Spain", "Italy", "Bulgaria")
hist <- full[country %in% pick, .(country, yr = year, p_emp)]
fc <- forecast[country %in% pick, .(country, yr = t + 2014, p_ar)]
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
fig2 <- ggplot(forecast, aes(p_ar, p_obs)) +
  geom_abline(slope = 1, intercept = 0, colour = "#9aa5b1") +
  geom_point(colour = pal["ar"], size = 1.4, alpha = 0.8) +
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

# Fig 4. External-validation error across models.
err <- rbind(cbind(temporal, design = "temporal"),
             cbind(spatial, design = "spatial"))
fig4 <- ggplot(err, aes(model, MAE, fill = design)) +
  geom_col(position = "dodge") +
  scale_fill_manual(values = c("#e54e21", "#3b82c4")) +
  labs(x = NULL, y = "Mean absolute error", fill = NULL) +
  theme_bw(base_size = 10) +
  theme(axis.text.x = element_text(angle = 30, hjust = 1))

fig_files <- list(
  fig1_forecast = fig1, fig2_calibration = fig2,
  fig3_dca = fig3, fig4_error = fig4)
for (nm in names(fig_files)) {
  ggsave(file.path(out_dir, paste0(nm, ".svg")), fig_files[[nm]],
         width = 7, height = 4.5)
}
print(cal_dt)
cat("figures written to", out_dir, "\n")
