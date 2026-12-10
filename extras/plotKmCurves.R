# Plot Kaplan-Meier curves from the core time-to-event output (kmTable.csv).
#
# One PNG per outcome (x type): x = time since index (months), y = cumulative
# incidence (1 - surv) with 95% CI ribbon, one line per target cohort.
# Rows with suppressed small cells (n_event < 0) are dropped from the curves.

# ---- parameters --------------------------------------------------------------
tteFolder    <- "/Users/andreikiselev/Documents/Research_Questions/RQ2_BPA/output/v0.3/MarketScan_combined_2026_BPA_refactored 2/timeToEvent"
outputFolder <- file.path(tteFolder, "kmPlots")
maxDays      <- 1095        # 3-year horizon, matching km3YearEstimates.csv
targetIds    <- NULL        # NULL = all targets in kmTable (90100, 90200, 90210, ...)
outcomeIds   <- NULL        # NULL = all outcomes (1775-1779, 1810, 1812, 1813)

# ---- read --------------------------------------------------------------------
library(readr)
km <- read_csv(file.path(tteFolder, "kmTable.csv"), show_col_types = FALSE)

km <- km[km$n_event >= 0, ]                       # drop small-cell-suppressed rows
km <- km[km$time <= maxDays, ]
if (!is.null(targetIds))  km <- km[km$targetId %in% targetIds, ]
if (!is.null(outcomeIds)) km <- km[km$outcomeId %in% outcomeIds, ]

km$cumInc   <- 1 - km$surv
km$ciLower  <- 1 - km$ci_upper                   # CI for 1 - surv flips the bounds
km$ciUpper  <- 1 - km$ci_lower
km$months   <- km$time / 30.4375
km$target   <- paste0(km$targetId, " ", km$target)

if (!dir.exists(outputFolder)) dir.create(outputFolder, recursive = TRUE)

# ---- plot: one PNG per outcomeId x type --------------------------------------
library(ggplot2)

combos <- unique(km[, c("outcomeId", "outcome", "type")])
for (i in seq_len(nrow(combos))) {
  oid  <- combos$outcomeId[i]
  onm  <- combos$outcome[i]
  typ  <- combos$type[i]
  d <- km[km$outcomeId == oid & km$type == typ, ]

  p <- ggplot(d, aes(x = months, y = cumInc, color = target, fill = target)) +
    geom_ribbon(aes(ymin = ciLower, ymax = ciUpper), alpha = 0.15, color = NA) +
    geom_step(linewidth = 0.7) +
    scale_y_continuous(labels = scales::percent_format(accuracy = 1)) +
    labs(
      title    = paste0("KM cumulative incidence: ", onm, " (", typ, ", outcome ", oid, ")"),
      subtitle = paste0("database: ", unique(d$databaseId), "; horizon ", maxDays, " days"),
      x = "Months since cohort index", y = "Cumulative incidence (1 - survival)",
      color = "Target cohort", fill = "Target cohort"
    ) +
    theme_minimal(base_size = 11) +
    theme(legend.position = "right")

  f <- file.path(outputFolder, sprintf("km_outcome%s_%s.png", oid, typ))
  ggsave(f, p, width = 10, height = 6, dpi = 150)
  cat("Wrote", f, "\n")
}
cat("Done:", nrow(combos), "plots in", outputFolder, "\n")
