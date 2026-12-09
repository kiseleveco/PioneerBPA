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

#' Execute the PioneerBPA study
#'
#' Runs the full PioneerBPA analysis end to end on top of the shared
#' \code{UEHCoreAnalytics} core library. Each analytical step is individually
#' switchable so a site can (re)run just part of the study. The steps run in
#' the following order:
#' \enumerate{
#'   \item \strong{generateCohorts} - instantiate the base study cohorts on the
#'     CDM with \code{UEHCoreAnalytics::generateStudyCohorts}.
#'   \item \strong{createDerivedCohorts} - build the derived cohorts declared
#'     in \code{inst/settings/DerivedCohorts.csv} (core grammar) with
#'     \code{UEHCoreAnalytics::createDerivedCohorts}, appended into the base
#'     cohort table so all later single-table analyses see base + derived
#'     cohorts.
#'   \item \strong{runDiagnostics} - characterise ALL cohorts present in the
#'     base cohort table (base + appended derived) with one
#'     \code{UEHCoreAnalytics::runCharacterizationAnalyses} call
#'     (\code{cohortIds = NULL}; study overrides in
#'     \code{inst/settings/CharacterizationSettings.csv}).
#'   \item \strong{runPhenotypeOverlap} - characterise exactly the cohort set
#'     of the \strong{runDiagnostics} step (captured from the cohort table)
#'     again, this time with the PhenotypeLibrary cohorts listed in
#'     \code{inst/settings/PhenotypeCohorts.csv} instantiated into the cohort
#'     table and added as cohort-overlap binary covariates (analysis id 973)
#'     via the core's \code{overlapCohortPackage} argument; exported to
#'     \code{phenotypeOverlap/}.
#'   \item \strong{runDrugExposureDiagnostics} - focused drug-exposure
#'     characterisation of the derived cohorts: the same core call over the
#'     cohort table with the base cohorts excluded and
#'     \code{settingsFile = "DrugExposureSettings.csv"} (\code{useDrugExposure =
#'     TRUE} only, single -30..+365 day window) and the non-covariate
#'     diagnostics off.
#'   \item \strong{runIRandTTEAnalysis} - incidence rates and time-to-event
#'     (Kaplan-Meier, optional Aalen-Johansen) for the safety outcomes in
#'     \code{inst/settings/IRsettings.csv} with
#'     \code{UEHCoreAnalytics::runIncidenceRates} and
#'     \code{UEHCoreAnalytics::runTimeToEvent}.
#'   \item \strong{runComparativeEffectiveness} - compare denosumab (90210)
#'     vs zoledronic acid (90220) with
#'     \code{UEHCoreAnalytics::runComparativeEffectiveness} (analysis plan in
#'     \code{inst/settings/CohortMethodSettings.csv}).
#'   \item \strong{runTreatmentPatterns} - dosing regimens and denosumab/ZA
#'     switching with \code{\link{runTreatmentPatternAnalysis}}.
#'   \item \strong{runSensitivity} - isolated sensitivity derived cohorts via
#'     \code{UEHCoreAnalytics::createDerivedCohorts} with
#'     \code{derivedCohortsFile = sensitivityCohortsFile} and
#'     \code{derivedCohortTable = sensitivityCohortTable},
#'     \code{appendToBase = FALSE} (main tables untouched); cohort counts are
#'     reported to \code{sensitivity/sensitivityCohortCounts.csv}.
#' }
#'
#' @param config                 A config object created by
#'   \code{UEHCoreAnalytics::createCoreConfig} (connection details, CDM /
#'   vocabulary / cohort schemas, base cohort table, database id, output
#'   folder, min cell count).
#' @param derivedCohortTable     Name of the derived cohort table. Default
#'   \code{"cohortTableNew"}.
#' @param sensitivityCohortTable Name of the isolated sensitivity derived
#'   cohort table. Default \code{"cohortTableNewSensitivity"}.
#' @param sensitivityCohortsFile Name of the sensitivity derived-cohort CSV in
#'   \code{inst/settings/}. Default \code{"DerivedCohortsSensitivity.csv"}.
#' @param databaseName           Human-readable database name (defaults to
#'   \code{config$databaseId}).
#' @param databaseDescription    Longer database description (defaults to
#'   \code{config$databaseId}).
#' @param deathCohortId          Optional \code{cohort_definition_id} of a
#'   death cohort, used as the competing risk when
#'   \code{runAalenJohansen = TRUE}. Set in \code{extras/codeToRun.R}.
#' @param generateCohorts        Logical. Run the cohort generation step.
#' @param createDerivedCohorts   Logical. Run the derived cohort step.
#' @param runDiagnostics         Logical. Run the characterization step.
#' @param runPhenotypeOverlap    Logical. Run the phenotype-overlap
#'   characterization step (core
#'   \code{overlapCohortPackage = "PhenotypeLibrary"}, ids from
#'   \code{inst/settings/PhenotypeCohorts.csv}).
#' @param runDrugExposureDiagnostics Logical. Run the focused drug-exposure
#'   characterization step (core, \code{DrugExposureSettings.csv}).
#' @param runIRandTTEAnalysis    Logical. Run the incidence-rate /
#'   time-to-event safety analysis step.
#' @param runComparativeEffectiveness Logical. Run the comparative-effectiveness
#'   (core CohortMethod) step.
#' @param runTreatmentPatterns   Logical. Run the treatment-pattern / switch
#'   analysis step.
#' @param runSensitivity         Logical. Run the isolated sensitivity cohort
#'   analysis. Default \code{FALSE}.
#' @param incrementalCohorts     Logical. Passed to the core cohort generation
#'   as \code{incremental}.
#' @param includeCohortStats     Logical. Passed to the core cohort generation.
#' @param stratifyBy             Optional stratification for IR / TTE, a subset
#'   of \code{c("sex", "ageGroup", "charlson", "comorbidity")} (core).
#' @param runAalenJohansen       Logical. Add Aalen-Johansen CIFs with
#'   \code{deathCohortId} as competing risk to the TTE analysis (core).
#' @param packageName            Name of this package.
#'
#' @export
execute <- function(config,
                    derivedCohortTable     = "cohortTableNew",
                    sensitivityCohortTable = "cohortTableNewSensitivity",
                    sensitivityCohortsFile = "DerivedCohortsSensitivity.csv",
                    databaseName           = NULL,
                    databaseDescription    = NULL,
                    deathCohortId          = NULL,
                    generateCohorts        = TRUE,
                    createDerivedCohorts   = TRUE,
                    runDiagnostics         = TRUE,
                    runPhenotypeOverlap    = TRUE,
                    runDrugExposureDiagnostics = TRUE,
                    runIRandTTEAnalysis    = TRUE,
                    runComparativeEffectiveness = TRUE,
                    runTreatmentPatterns   = TRUE,
                    runSensitivity         = FALSE,
                    incrementalCohorts     = TRUE,
                    includeCohortStats     = TRUE,
                    stratifyBy             = NULL,
                    runAalenJohansen       = FALSE,
                    packageName            = "PioneerBPA") {

  # validateCoreConfig() returns invisible(TRUE), not the config - call it for
  # its checks only, never assign its return value back to config
  UEHCoreAnalytics::validateCoreConfig(config)
  if (is.null(databaseName))        databaseName        <- config$databaseId
  if (is.null(databaseDescription)) databaseDescription <- config$databaseId

  if (!dir.exists(config$outputFolder)) {
    dir.create(config$outputFolder, recursive = TRUE)
  }

  # --------------------------------------------------------------------------
  # 1. Generate the base study cohorts (core: CohortGenerator)
  # --------------------------------------------------------------------------
  if (generateCohorts) {
    ParallelLogger::logInfo("Generating study cohorts")
    UEHCoreAnalytics::generateStudyCohorts(
      config             = config,
      studyPackage       = packageName,
      incremental        = incrementalCohorts,
      includeCohortStats = includeCohortStats
    )
  }

  # --------------------------------------------------------------------------
  # 2. Build the derived cohorts (core: declared in DerivedCohorts.csv, no
  #    study SQL) and append them into the base cohort table so base +
  #    derived cohorts share one table for the single-call analyses below.
  # --------------------------------------------------------------------------
  if (createDerivedCohorts) {
    ParallelLogger::logInfo("Building derived cohorts")
    UEHCoreAnalytics::createDerivedCohorts(
      config             = config,
      studyPackage       = packageName,
      derivedCohortTable = derivedCohortTable,
      appendToBase       = TRUE
    )
  }

  # --------------------------------------------------------------------------
  # Cohort ids of the runDiagnostics step: every cohort_definition_id
  # currently in the base cohort table (base + appended derived), minus any
  # PhenotypeLibrary overlap ids left over from an earlier overlap run. The
  # phenotype-overlap step below reuses exactly this set, so the overlap
  # cohorts themselves are never characterized.
  # --------------------------------------------------------------------------
  diagnosticsCohortIds <- NULL
  if (runDiagnostics || runPhenotypeOverlap) {
    overlapIds <- read.csv(
      system.file("settings", "PhenotypeCohorts.csv", package = packageName),
      stringsAsFactors = FALSE
    )$cohortId
    connection <- DatabaseConnector::connect(config$connectionDetails)
    diagnosticsCohortIds <- sort(unique(DatabaseConnector::querySql(
      connection,
      paste0("SELECT DISTINCT cohort_definition_id FROM ",
             config$cohortDatabaseSchema, ".", config$cohortTable)
    )$cohort_definition_id))
    DatabaseConnector::disconnect(connection)
    diagnosticsCohortIds <- setdiff(diagnosticsCohortIds, overlapIds)
  }

  # --------------------------------------------------------------------------
  # 3. Characterize ALL cohorts in the base cohort table - base + appended
  #    derived (core: one executeDiagnostics call; with cohortIds = NULL and no
  #    derivedCohortsFile the core lists every cohort_definition_id present in
  #    config$cohortTable; study overrides in CharacterizationSettings.csv).
  #    Concept-based diagnostics are off: appended derived cohorts carry no
  #    Circe JSON (the core forces these off as well).
  # --------------------------------------------------------------------------
  if (runDiagnostics) {

    cohortIds <- read.csv(
    system.file("settings", "DerivedCohorts.csv", package = packageName))$cohortId
    cohortIds <- c(cohortIds, 1923, 1769)
    ParallelLogger::logInfo("Running characterization analyses ")
    UEHCoreAnalytics::runCharacterizationAnalyses(
      config                    = config,
      studyPackage              = packageName,
      cohortIds                 = cohortIds,   # all ids in config$cohortTable (base + derived)
      derivedCohortTable        = derivedCohortTable,
      derivedCohortsFile         = "DerivedCohorts.csv",
      runBreakdownIndexEvents   = FALSE,
      runInclusionStatistics    = FALSE,
      runIncludedSourceConcepts = FALSE,
      runOrphanConcepts         = FALSE
    )
  }

  # --------------------------------------------------------------------------
  # 3b. Phenotype overlap (core overlapCohortPackage): re-run characterization
  #     on exactly the runDiagnostics cohort set, with the PhenotypeLibrary
  #     cohorts from inst/settings/PhenotypeCohorts.csv instantiated into the
  #     cohort table and added as cohort-based binary covariates (analysis id
  #     973). The overlap cohorts are NOT characterized themselves; results go
  #     to the phenotypeOverlap/ subfolder.
  # --------------------------------------------------------------------------
  if (runPhenotypeOverlap) {
    ParallelLogger::logInfo("Running phenotype-overlap characterization (PhenotypeLibrary covariates)")
    UEHCoreAnalytics::runCharacterizationAnalyses(
      config                    = config,
      studyPackage              = packageName,
      cohortIds                 = diagnosticsCohortIds,
      overlapCohortPackage      = "PhenotypeLibrary",
      overlapCohortsFile        = "PhenotypeCohorts.csv",
      exportSubFolder           = "phenotypeOverlap",
      derivedCohortTable        = derivedCohortTable,
      derivedCohortsFile         = "DerivedCohorts.csv",
      runTemporalCohortCharacterization = TRUE,  # carries the analysis-973 overlap covariates
      runBreakdownIndexEvents   = FALSE,
      runInclusionStatistics    = FALSE,
      runIncludedSourceConcepts = FALSE,
      runVisitContext           = FALSE,
      runCohortRelationship     = FALSE,
      runIncidenceRate          = FALSE,
      runOrphanConcepts         = FALSE,
      runTimeSeries             = FALSE
    )
  }

  # --------------------------------------------------------------------------
  # 4. Focused drug-exposure characterization of the derived cohorts (core:
  #    same single executeDiagnostics call over the cohort table, minus the
  #    base cohorts; DrugExposure-only settings file; non-covariate
  #    diagnostics switched off)
  # --------------------------------------------------------------------------
  if (runDrugExposureDiagnostics) {
    ParallelLogger::logInfo("Running drug-exposure diagnostics (derived cohorts)")
    baseIds <- read.csv(
      system.file("settings", "CohortsToCreate.csv", package = packageName),
      stringsAsFactors = FALSE
    )$cohortId
    UEHCoreAnalytics::runCharacterizationAnalyses(
      config                        = config,
      studyPackage                  = packageName,
      cohortIds                     = NULL,
      excludeCohortIds              = baseIds,  # derived cohorts only
      settingsFile                  = "DrugExposureSettings.csv",  # useDrugExposure = TRUE only
      exportSubFolder               = "drugExposureDiagnostics",
      runTemporalCohortCharacterization = TRUE,
      runBreakdownIndexEvents       = FALSE,
      runInclusionStatistics        = FALSE,
      runIncludedSourceConcepts     = FALSE,
      runVisitContext               = FALSE,
      runCohortRelationship         = FALSE,
      runIncidenceRate              = FALSE,
      runOrphanConcepts             = FALSE,
      runTimeSeries                 = FALSE
    )
  }

  # --------------------------------------------------------------------------
  # 5. Incidence rates + time-to-event for the safety outcomes
  #    (core: IRsettings.csv; KM 3-year, optional Aalen-Johansen)
  # --------------------------------------------------------------------------
  if (runIRandTTEAnalysis) {
    ParallelLogger::logInfo("Running incidence-rate analysis")
    UEHCoreAnalytics::runIncidenceRates(
      config       = config,
      studyPackage = packageName,
      stratifyBy   = stratifyBy
    )
    ParallelLogger::logInfo("Running time-to-event analysis")
    UEHCoreAnalytics::runTimeToEvent(
      config                 = config,
      studyPackage           = packageName,
      runAalenJohansen       = runAalenJohansen,
      competingRiskCohortId  = deathCohortId,
      stratifyBy             = stratifyBy
    )
  }

  # --------------------------------------------------------------------------
  # 6. Comparative effectiveness: denosumab (90210) vs zoledronic acid (90220)
  #    (core CohortMethod analysis; the analysis plan lives in
  #    inst/settings/CohortMethodSettings.csv; the two arms co-reside in the
  #    base cohort table after step 2)
  # --------------------------------------------------------------------------
  if (runComparativeEffectiveness) {
    ParallelLogger::logInfo("Running comparative effectiveness analysis")
    UEHCoreAnalytics::runComparativeEffectiveness(
      config       = config,
      studyPackage = packageName
    )
  }

  # --------------------------------------------------------------------------
  # 7. Treatment-pattern (dosing regimen) and denosumab/ZA switch analysis
  #    (study-specific; reads administration events 1770/1771 from the base
  #    cohort table and the arm cohorts 90210/90220 from the derived table)
  # --------------------------------------------------------------------------
  if (runTreatmentPatterns) {
    ParallelLogger::logInfo("Running treatment-pattern analysis")
    runTreatmentPatternAnalysis(
      connectionDetails    = config$connectionDetails,
      cohortDatabaseSchema = config$cohortDatabaseSchema,
      drugCohortTable      = config$cohortTable,
      armCohortTable       = derivedCohortTable,
      databaseId           = config$databaseId,
      outputFolder         = config$outputFolder,
      minCellCount         = config$minCellCount,
      packageName          = packageName
    )
  }

  # --------------------------------------------------------------------------
  # 8. Sensitivity cohorts (core: isolated spec file + isolated derived
  #    table, appendToBase = FALSE so the main tables are never touched;
  #    counts reported to sensitivity/sensitivityCohortCounts.csv)
  # --------------------------------------------------------------------------
  if (runSensitivity) {
    ParallelLogger::logInfo("Running sensitivity cohort analysis")
    counts <- UEHCoreAnalytics::createDerivedCohorts(
      config             = config,
      studyPackage       = packageName,
      derivedCohortTable = sensitivityCohortTable,
      derivedCohortsFile = sensitivityCohortsFile,
      appendToBase       = FALSE
    )
    spec <- read.csv(
      system.file("settings", sensitivityCohortsFile, package = packageName),
      stringsAsFactors = FALSE
    )
    sensFolder <- file.path(config$outputFolder, "sensitivity")
    if (!dir.exists(sensFolder)) {
      dir.create(sensFolder, recursive = TRUE)
    }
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
  }

  invisible(NULL)
}
