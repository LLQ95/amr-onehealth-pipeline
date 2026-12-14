# Consolidated one-step model benchmark across rolling origins.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(ggplot2)
})
ext_out <- file.path(dirname(out_dir), "r_output_extended")

roll <- fread(file.path(ext_out, "rolling_validation.csv"))[step == 1]
esv <- fread(file.path(ext_out, "esvac_incremental_value.csv"))
sp <- fread(file.path(ext_out, "spatial_incremental_value.csv"))

bench <- rbindlist(list(
  roll[model == "naive", .(model = "Naive (prior year)", MAE, RMSE)],
  roll[model == "ar", .(model = "Autoregressive", MAE, RMSE)],
  esv[model == "esv", .(model = "AR + ESVAC sales", MAE, RMSE)],
  roll[model == "trend", .(model = "Linear trend", MAE, RMSE)],
  sp[model == "sp", .(model = "AR + spatial lag", MAE, RMSE)]))
bench[, model := factor(model, levels = model[order(MAE)])]
fwrite(bench, file.path(ext_out, "model_benchmark_summary.csv"))
print(bench)

pal <- c("#e54e21", rep("#3b82c4", nrow(bench) - 1))
fig <- ggplot(bench, aes(x = MAE, y = model, fill = model)) +
  geom_col(width = 0.62) +
  geom_text(aes(label = sprintf("%.4f", MAE)),
            hjust = -0.12, size = 3.4) +
  scale_fill_manual(values = pal, guide = "none") +
  labs(x = "One-year mean absolute error",
       y = NULL,
       title = "Rolling-origin one-step prediction benchmark") +
  scale_x_continuous(limits = c(0, max(bench$MAE) * 1.18),
                     expand = c(0, 0)) +
  theme_classic(base_size = 12) +
  theme(plot.title = element_text(face = "plain", size = 13),
        axis.text.y = element_text(color = "#2c3e50"),
        axis.line.y = element_blank(),
        axis.ticks.y = element_blank())
ggsave(file.path(ext_out, "fig5_model_benchmark.svg"), fig,
       width = 8.2, height = 4.6)
cat("saved fig5_model_benchmark.svg\n")
