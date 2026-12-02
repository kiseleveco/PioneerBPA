# Copyright 2026 Observational Health Data Sciences and Informatics
#
# This file is part of PioneerBPA
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

#' Run the isolated sensitivity cohort analysis
#'
#' Builds an \strong{independent} set of derived cohorts declared in
#' \code{inst/settings/DerivedCohortsSensitivity.csv} (core grammar) via
#' \code{UEHCoreAnalytics::createDerivedCohorts()} into its \strong{own}
#' derived cohort table (\code{sensitivityCohortTable}), with
#' \code{appendToBase = FALSE}: the main cohort table and the main derived
#' cohort table are never touched. The sensitivity cohort set (base ids:
#' 1768 metastasis, 1769 bone site, 1770 ZA, 1771 denosumab, 1822 any BPA,
#' 1823 AA, 1772 ADT, 1773 ARPI, 1774 chemo) is:
#' \itemize{
#'   \item 90100 - bone-metastasis index
#'   \item 90200 - any BPA (ZA / denosumab / AA), earliest start wins,
#'     ties ZA > denosumab > AA
#'   \item 90210 / 90220 / 90230 / 90240 - first-agent arms: denosumab / ZA /
#'     AA / other BPA (any-BPA 1822 only, no ZA/denosumab/AA)
#'   \item 90300 - no ZA and no denosumab, with systemic treatment
#'   \item 90400 - no BPA of any kind (no ZA, denosumab, AA, or other-BPA),
#'     with systemic treatment
#' }
#' Only the cohort counts are reported, to
#' \code{config$outputFolder/sensitivity/sensitivityCohortCounts.csv}; counts
#' below \code{config$minCellCount} are suppressed with
#' \code{UEHCoreAnalytics::suppressSmallCells}.
#'
#' @param config                  A config object created by
#'   \code{UEHCoreAnalytics::createCoreConfig}.
#' @param sensitivityCohortTable  Name of the isolated sensitivity derived
#'   cohort table. Default \code{"cohortTableNewSensitivity"}.
#' @param sensitivityCohortsFile  Name of the sensitivity derived-cohort CSV in
#'   \code{inst/settings/} of the study package. Default
#'   \code{"DerivedCohortsSensitivity.csv"}.
#' @param packageName             Name of this package.
#'
#' @export
runSensitivityAnalysis <- function(config,
                                   sensitivityCohortTable = "cohortTableNewSensitivity",
                                   sensitivityCohortsFile = "DerivedCohortsSensitivity.csv",
                                   packageName            = "PioneerBPA") {

  config <- UEHCoreAnalytics::validateCoreConfig(config)

  sensFolder <- file.path(config$outputFolder, "sensitivity")
  if (!dir.exists(sensFolder)) {
    dir.create(sensFolder, recursive = TRUE)
  }

  # --------------------------------------------------------------------------
  # 1. Build the ISOLATED sensitivity derived cohorts (core, separate spec
  #    file + separate table; appendToBase = FALSE keeps the main tables
  #    untouched)
  # --------------------------------------------------------------------------
  ParallelLogger::logInfo("Sensitivity: building isolated derived cohorts in ",
                          sensitivityCohortTable)
  counts <- UEHCoreAnalytics::createDerivedCohorts(
    config             = config,
    studyPackage       = packageName,
    derivedCohortTable = sensitivityCohortTable,
    derivedCohortsFile = sensitivityCohortsFile,
    appendToBase       = FALSE
  )

  # --------------------------------------------------------------------------
  # 2. Report the cohort counts (names from the spec, small cells suppressed)
  # --------------------------------------------------------------------------
  spec <- read.csv(
    system.file("settings", sensitivityCohortsFile, package = packageName),
    stringsAsFactors = FALSE
  )
  report <- merge(
    data.frame(cohortId = as.double(spec$cohortId),
               cohortName = spec$cohortName, stringsAsFactors = FALSE),
    counts, by = "cohortId", all.x = TRUE
  )
  report$databaseId <- config$databaseId
  report <- UEHCoreAnalytics::suppressSmallCells(
    report,
    intersect(c("cohortEntries", "cohortSubjects"), names(report)),
    config$minCellCount
  )
  report <- report[order(report$cohortId), ]

  readr::write_excel_csv(
    report, file.path(sensFolder, "sensitivityCohortCounts.csv"), na = ""
  )
  ParallelLogger::logInfo("Sensitivity cohort counts written to ",
                          file.path(sensFolder, "sensitivityCohortCounts.csv"))

  invisible(report)
}
