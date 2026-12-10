# Extract a variables-x-cohorts table from a CohortDiagnostics
# baseline-characteristics export (the folder written by
# UEHCoreAnalytics::runCharacterizationAnalyses, e.g. <outputFolder>/baselineCharacteristics).
#
# Rows    = requested characteristics (age, age bins, index year, Charlson,
#           cohort overlap with PhenotypeLibrary cohorts, ConditionEraGroupOverlap
#           for selected concept ids).
# Columns = all cohorts that were characterized.
# Continuous values -> "median (Q1-Q3)" from temporal_covariate_value_dist.
# Categorical values -> "% (95% CI)" (Wilson score interval) from
#           temporal_covariate_value.
#
# Note on time_id: windowed covariates (analysis 973 cohort overlap, analysis
# 204 ConditionEraGroupOverlap) are read at `timeId` (1 = [-9999, 0], all time
# prior to index). Demographics (age, age groups, index year) and the Charlson
# index are time-invariant: their values sit at time_id = -1 and their
# distributions at time_id = 0, so those are read there.

# ---- parameters --------------------------------------------------------------
exportFolder <- "/Users/andreikiselev/Documents/Research_Questions/RQ2_BPA/output/v0.3/MarketScan_combined_2026_BPA_refactored 2/baselineCharacteristics"
timeId       <- 1   # window for the windowed covariates; see temporal_time_ref.csv
outputFile   <- file.path(exportFolder, paste0("baselineCharacteristics_time", timeId, "_extract.csv"))

phenotypeCohortIds  <- c(770, 288, 923, 931)  # PhenotypeLibrary cohorts, analysis 973
conditionConceptIds <- c(433736, 443784, 316139, 40481919, 317576, 4329847,
                         312327, 313217, 444247, 255573, 80502, 75053)  # analysis 204

# ---- read the export ---------------------------------------------------------
library(readr)
ref    <- read_csv(file.path(exportFolder, "temporal_covariate_ref.csv"),        show_col_types = FALSE)
val    <- read_csv(file.path(exportFolder, "temporal_covariate_value.csv"),      show_col_types = FALSE)
dist   <- read_csv(file.path(exportFolder, "temporal_covariate_value_dist.csv"), show_col_types = FALSE)
coh     <- read_csv(file.path(exportFolder, "cohort.csv"),                       show_col_types = FALSE)
concept <- read_csv(file.path(exportFolder, "concept.csv"),                      show_col_types = FALSE)
counts  <- read_csv(file.path(exportFolder, "cohort_count.csv"),                 show_col_types = FALSE)

# this export holds a single database; keep only its rows
dbId   <- unique(val$database_id)[1]
val    <- val[val$database_id == dbId, ]
dist   <- dist[dist$database_id == dbId, ]
counts <- counts[counts$database_id == dbId, ]

# cohorts that were actually characterized (present in the temporal value table),
# excluding the phenotype covariate cohorts themselves
cohortIds <- sort(unique(val$cohort_id[val$time_id == timeId]))
cohortIds <- setdiff(cohortIds, phenotypeCohortIds)

nTab <- setNames(counts$cohort_subjects, as.character(counts$cohort_id))  # N per cohort for CIs

# ---- helpers -----------------------------------------------------------------
wilson <- function(k, n, z = qnorm(0.975)) {
  if (is.na(k) || is.na(n) || n == 0) return(c(NA_real_, NA_real_))
  p <- k / n
  denom <- 1 + z^2 / n
  center <- (p + z^2 / (2 * n)) / denom
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / denom
  pmax(0, pmin(1, c(center - half, center + half)))  # clamp away -0.0 / >1
}
fmtCont <- function(med, q1, q3) sprintf("%.1f (%.1f-%.1f)", med, q1, q3)
fmtCat  <- function(k, n) {
  ci <- wilson(k, n)
  sprintf("%.1f (%.1f-%.1f)", 100 * k / n, 100 * ci[1], 100 * ci[2])
}

# continuous characteristic: median (IQR) from the dist table (time_id = 0, time-invariant)
contCells <- function(covId) {
  d <- dist[dist$time_id == 0 & dist$covariate_id == covId, ]
  vapply(cohortIds, function(cc) {
    r <- d[d$cohort_id == cc, ]
    if (nrow(r) == 0) NA_character_ else fmtCont(r$median_value, r$p_25_value, r$p_75_value)
  }, character(1))
}

# categorical characteristic: % (95% CI) from the value table
catCells <- function(covId, timeIdUse) {
  v <- val[val$time_id == timeIdUse & val$covariate_id == covId, ]
  vapply(cohortIds, function(cc) {
    r <- v[v$cohort_id == cc, ]
    k <- if (nrow(r) == 0) 0 else r$sum_value  # absent row = zero count in this cohort
    n <- nTab[as.character(cc)]
    if (is.na(n) || n == 0) NA_character_ else fmtCat(k, n)
  }, character(1))
}

covName <- function(covId) ref$covariate_name[ref$covariate_id == covId][1]

# ---- build the table: rows = variables, columns = cohorts --------------------
rows <- list()
addRow <- function(label, cells) {
  rows[[length(rows) + 1L]] <<- c(list(characteristic = label),
                                  setNames(as.list(cells), as.character(cohortIds)))
}

# 1. Age (continuous, time-invariant -> dist at time_id 0)
addRow(paste0(covName(1002), " - median (IQR)"), contCells(1002))

# 2. Age bins (analysis 3, categorical, values at time_id -1)
for (cv in sort(ref$covariate_id[ref$analysis_id == 3])) {
  addRow(paste0(covName(cv), " - % (95% CI)"), catCells(cv, -1))
}

# 3. Index year (analysis 6, categorical, values at time_id -1)
for (cv in sort(ref$covariate_id[ref$analysis_id == 6])) {
  addRow(paste0(covName(cv), " - % (95% CI)"), catCells(cv, -1))
}

# 4. Charlson index (covariate 1901, continuous, time-invariant -> dist at time_id 0)
addRow(paste0(covName(1901), " - median (IQR)"), contCells(1901))

# 5. Cohort overlap with the PhenotypeLibrary cohorts (analysis 973, covariate_id = <cohortId>973)
for (pid in phenotypeCohortIds) {
  cv <- pid * 1000 + 973
  nm <- sub("^cohort: ", "", covName(cv))
  addRow(sprintf("Cohort overlap: %s (cohort %d) - %% (95%% CI)", nm, pid), catCells(cv, timeId))
}

# 6. ConditionEraGroupOverlap (analysis 204, covariate_id = <conceptId>204)
conceptNames <- setNames(concept$concept_name, as.character(concept$concept_id))  # from concept.csv
for (cid in conditionConceptIds) {
  cv <- cid * 1000 + 204
  if (!(cv %in% ref$covariate_id)) {
    nm0 <- conceptNames[as.character(cid)]
    warning("No ConditionEraGroupOverlap covariate for concept ", cid,
            " (", if (is.na(nm0)) "unknown" else nm0, ") - skipping")
    next
  }
  nm <- sub("^condition_era group: ", "", covName(cv))
  if (is.na(nm)) nm <- conceptNames[as.character(cid)]
  addRow(sprintf("ConditionEraGroupOverlap: %s (concept %d) - %% (95%% CI)", nm, cid), catCells(cv, timeId))
}

out <- do.call(rbind, lapply(rows, function(r) as.data.frame(r, stringsAsFactors = FALSE)))
names(out) <- c("characteristic", as.character(cohortIds))

# embed the cohort names as the first row, so the extract file is self-describing
cohortNames <- setNames(coh$cohort_name, as.character(coh$cohort_id))[as.character(cohortIds)]
nameRow <- c(list(characteristic = "cohort_name"),
             setNames(as.list(cohortNames), as.character(cohortIds)))
out <- rbind(as.data.frame(nameRow, stringsAsFactors = FALSE, check.names = FALSE), out)

write.table(out, outputFile, sep = ",", row.names = FALSE, col.names = TRUE, quote = TRUE, na = "")

# cohort id -> name mapping for the columns
map <- coh[coh$cohort_id %in% cohortIds, c("cohort_id", "cohort_name")]
write.csv(map, file.path(exportFolder, paste0("baselineCharacteristics_time", timeId, "_cohorts.csv")),
          row.names = FALSE, na = "")

cat("Wrote", nrow(out), "characteristics x", length(cohortIds), "cohorts to:\n  ", outputFile, "\n")
print(map, row.names = FALSE)
