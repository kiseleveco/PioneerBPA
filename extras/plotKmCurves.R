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

# ---- plot: one PNG per target cohort, outcomes as facets ---------------------
library(ggplot2)

for (tid in sort(unique(km$targetId))) {
  d <- km[km$targetId == tid, ]
  tnm <- unique(d$target)

  p <- ggplot(d, aes(x = months, y = cumInc)) +
    geom_ribbon(aes(ymin = ciLower, ymax = ciUpper), fill = "steelblue", alpha = 0.2) +
    geom_step(color = "steelblue", linewidth = 0.7) +
    facet_wrap(~ paste0(outcome, " (", outcomeId, ", ", type, ")"), ncol = 4) +
    scale_y_continuous(labels = scales::percent_format(accuracy = 1)) +
    labs(
      title    = paste0("KM curves: ", tnm),
      subtitle = paste0("database: ", unique(d$databaseId), "; horizon ", maxDays, " days"),
      x = "Months since cohort index", y = "Cumulative incidence (1 - survival)"
    ) +
    theme_minimal(base_size = 10) +
    theme(strip.text = element_text(size = 8))

  f <- file.path(outputFolder, sprintf("km_target%d_%s.png", tid,
                                       gsub("[^A-Za-z0-9]+", "_", tnm)))
  ggsave(f, p, width = 12, height = 8, dpi = 150)
  cat("Wrote", f, "\n")
}
cat("Done:", length(unique(km$targetId)), "per-cohort plots in", outputFolder, "\n")
