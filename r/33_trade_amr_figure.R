# Visualize the trade-genomic association. The left panel compares the mean
# pairwise Mash distance between country pairs that trade and pairs that do
# not; the right panel shows the dose-response within trading pairs.
suppressPackageStartupMessages({
  library(data.table)
  library(ggplot2)
  library(patchwork)
})

trade_dir <- Sys.getenv("TRADE_DIR", unset = "results/trade_amr")
data <- fread(file.path(trade_dir, "country_pair_link.tsv"))
data[, group := ifelse(total_trade > 0, "Trading pair", "No trade")]

left <- ggplot(data, aes(x = group, y = mean_mash, colour = group)) +
  geom_jitter(width = 0.14, alpha = 0.3, size = 0.9) +
  stat_summary(fun.data = mean_cl_normal, geom = "pointrange",
               linewidth = 1, size = 0.9, colour = "black") +
  scale_colour_manual(values = c("#2166ac", "#b2182b")) +
  scale_y_continuous(limits = c(0, NA)) +
  labs(x = NULL, y = "Mean pairwise Mash distance") +
  theme_bw(base_size = 12) +
  theme(legend.position = "none",
        panel.grid.minor = element_blank())

traded <- data[total_trade > 0]
right <- ggplot(traded, aes(x = log_trade, y = mean_mash)) +
  geom_point(alpha = 0.55, size = 1.4, colour = "#2166ac") +
  geom_smooth(method = "lm", se = TRUE, colour = "#b2182b",
              linewidth = 0.8) +
  labs(x = "log10(total bilateral trade, USD)",
       y = "Mean pairwise Mash distance") +
  theme_bw(base_size = 12) +
  theme(panel.grid.minor = element_blank())

figure <- left + right + plot_layout(widths = c(1, 1.35))
ggsave(file.path(trade_dir, "trade_amr_figure.svg"), figure,
       width = 11, height = 5)
ggsave(file.path(trade_dir, "trade_amr_figure.png"), figure,
       width = 11, height = 5, dpi = 300)
cat("saved trade-genomic figure\n")
