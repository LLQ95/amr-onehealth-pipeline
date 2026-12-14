# Figures for the full Atlas panel (2001-2023). The plots show the long-run
# trajectory of third-generation cephalosporin resistance, the accuracy ranking
# in stable versus declining periods, and the failure to anticipate the
# post-2020 turning point.
source("r/00_paths.R")
suppressPackageStartupMessages({
  library(data.table)
  library(ggplot2)
})

atlas_out <- file.path(dirname(out_dir), "r_output_atlas")
fig_dir <- file.path(atlas_out, "figures")
if (!dir.exists(fig_dir)) dir.create(fig_dir, recursive = TRUE)

raw <- fread(file.path(data_dir, "ecdc_atlas_ecoli3gc_2000_2023.csv"))
raw <- raw[!is.na(n_tested) & n_tested > 0]
raw[, `:=`(year = as.integer(year), p_emp = n_resistant / n_tested)]
pred <- fread(file.path(atlas_out, "atlas_predictions.csv"))
acc <- fread(file.path(atlas_out, "atlas_accuracy.csv"))[phase != "all"]

navy <- "#2c3e50"; blue <- "#3b82c4"; red <- "#e54e21"; grey <- "#95a5a6"

# Long-run trajectories for a set of large reporting countries.
focus <- c("DE", "FR", "IT", "ES", "PL")
tr <- ggplot(raw[country %in% focus],
             aes(year, p_emp * 100, colour = country)) +
  geom_line(linewidth = 0.8) +
  geom_vline(xintercept = 2019.5, linetype = "dashed", colour = grey) +
  annotate("text", x = 2019.6, y = 2, label = "2020", colour = grey,
           hjust = 0, size = 3.5) +
  scale_colour_manual(values = c(navy, blue, red, "#27ae60", "#8e44ad")) +
  labs(x = "Year", y = "3GC-resistant E. coli (%)", colour = "Country") +
  theme_bw(base_size = 12) +
  theme(panel.grid.minor = element_blank())

# MAE by phase and model.
acc[, model := factor(model, levels = c("naive", "ar", "trend"))]
ma <- ggplot(acc, aes(model, MAE, fill = phase)) +
  geom_col(position = position_dodge(0.8), width = 0.7) +
  scale_fill_manual(values = c(decline = red, stable = blue)) +
  labs(x = "Model", y = "One-step MAE (proportion)", fill = "Period") +
  theme_bw(base_size = 12)

# Predicted versus observed change during the decline. A model that anticipates
# the decline lies below the zero line; points cluster on or above it.
decl <- pred[phase == "decline" & is.finite(p_base)]
long <- rbindlist(lapply(c("p_naive", "p_ar", "p_trend"), function(m) {
  data.table(model = sub("p_", "", m),
             observed = decl$p_emp - decl$p_base,
             predicted = decl[[m]] - decl$p_base)
}))
long[, model := factor(model, levels = c("naive", "ar", "trend"))]
ch <- ggplot(long, aes(model, predicted * 100, fill = model)) +
  geom_hline(yintercept = 0, colour = grey) +
  geom_boxplot(width = 0.6, outlier.size = 0.8) +
  geom_point(aes(y = observed * 100), shape = 4, colour = red,
             position = position_nudge(x = 0.32), size = 1.1) +
  scale_fill_manual(values = c(naive = grey, ar = blue, trend = navy)) +
  labs(x = "Model", y = "Predicted year-on-year change (percentage points)") +
  theme_bw(base_size = 12) +
  theme(legend.position = "none")

ggsave(file.path(fig_dir, "fig10_trajectory.svg"), tr,
       width = 7, height = 4.2)
ggsave(file.path(fig_dir, "fig11_mae_phase.svg"), ma,
       width = 6, height = 4)
ggsave(file.path(fig_dir, "fig12_change_turningpoint.svg"), ch,
       width = 6, height = 4)
cat("Saved figures to", fig_dir, "\n")
print(list.files(fig_dir))
