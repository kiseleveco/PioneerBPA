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
#'   \item \strong{runDiagnostics} - characterise ALL cohorts (base + derived,
#'     \code{cohortIds = NULL}) with one
#'     \code{UEHCoreAnalytics::runCharacterizationAnalyses} call (study
#'     overrides in \code{inst/settings/CharacterizationSettings.csv}).
#'   \item \strong{runDrugExposureDiagnostics} - focused drug-exposure
#'     characterisation of the derived cohorts: the same core call with
#'     \code{settingsFile = "DrugExposureSettings.csv"} (\code{useDrugExposure =
#'     TRUE} only, single -30..+365 day window) and the non-covariate
#'     diagnostics off.
#'   \item \strong{runIRandTTEAnalysis} - incidence rates and time-to-event
#'     (Kaplan-Meier, optional Aalen-Johansen) for the safety outcomes in
#'     \code{inst/settings/IRsettings.csv} with
#'     \code{UEHCoreAnalytics::runIncidenceRates} and
#'     \code{UEHCoreAnalytics::runTimeToEvent}.
#'   \item \strong{runComparativeEffectiveness} - compare denosumab (90210)
#'     vs zoledronic acid (90220) with \code{\link{runCohortMethodAnalysis}}.
#'   \item \strong{runTreatmentPatterns} - dosing regimens and denosumab/ZA
#'     switching with \code{\link{runTreatmentPatternAnalysis}}.
#'   \item \strong{runSensitivity} - isolated sensitivity cohorts (own target
#'     + derived tables) with \code{\link{runSensitivityAnalysis}}.
#' }
#'
#' @param config                 A config object created by
#'   \code{UEHCoreAnalytics::createCoreConfig} (connection details, CDM /
#'   vocabulary / cohort schemas, base cohort table, database id, output
#'   folder, min cell count).
#' @param targetMetastasis       \code{cohort_definition_id} of the metastatic
#'   prostate cancer cohort (used by the sensitivity analysis).
#' @param targetBones            \code{cohort_definition_id} of the bone
#'   metastatic site cohort (sensitivity analysis).
#' @param bpaZa                  \code{cohort_definition_id} of the zoledronic
#'   acid (ZA) cohort.
#' @param bpaDenosumab           \code{cohort_definition_id} of the denosumab
#'   cohort.
#' @param bpaAa                  \code{cohort_definition_id} of the alendronic
#'   acid cohort (sensitivity analysis only; \code{NULL} skips it).
#' @param bpaAll                 \code{cohort_definition_id} of the any-BPA
#'   cohort (sensitivity analysis only).
#' @param adt                    \code{cohort_definition_id} of the ADT cohort.
#' @param arpi                   \code{cohort_definition_id} of the ARPI cohort.
#' @param chemo                  \code{cohort_definition_id} of the
#'   chemotherapy cohort.
#' @param derivedCohortTable     Name of the derived cohort table. Default
#'   \code{"cohortTableNew"}.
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
#' @param runDrugExposureDiagnostics Logical. Run the focused drug-exposure
#'   characterization step (core, \code{DrugExposureSettings.csv}).
#' @param runIRandTTEAnalysis    Logical. Run the incidence-rate /
#'   time-to-event safety analysis step.
#' @param runComparativeEffectiveness Logical. Run the comparative-effectiveness
#'   (CohortMethod) step.
#' @param runTreatmentPatterns   Logical. Run the treatment-pattern / switch
#'   analysis step.
#' @param runSensitivity         Logical. Run the isolated sensitivity cohort
#'   analysis (needs \code{bpaAa} and \code{bpaAll}). Default \code{FALSE}.
#' @param incrementalCohorts     Logical. Passed to the core cohort generation
#'   as \code{incremental}.
#' @param includeCohortStats     Logical. Passed to the core cohort generation.
#' @param stratifyBy             Optional stratification for IR / TTE, a subset
#'   of \code{c("sex", "ageGroup", "charlson", "comorbidity")} (core).
#' @param runAalenJohansen       Logical. Add Aalen-Johansen CIFs with
#'   \code{deathCohortId} as competing risk to the TTE analysis (core).
#' @param psMethod               Propensity-score adjustment for the
#'   comparative-effectiveness step: \code{"matching"} (default) or
#'   \code{"weighting"}.
#' @param excludedCovariateConceptIds Concept ids of the denosumab and
#'   zoledronic acid ingredients (and descendants) to exclude from the
#'   propensity-model covariates.
#' @param cmRiskWindowStart,cmRiskWindowEnd Time-at-risk window (days) for the
#'   comparative-effectiveness Cox models. Defaults \code{1} and \code{1095}.
#' @param cmMinCohortSize        Minimum subjects per arm for the comparative
#'   analysis. Default 100.
#' @param cmMinOutcomeEvents     Minimum events per arm to fit a Cox model.
#'   Default 10.
#' @param packageName            Name of this package.
#'
#' @export
execute <- function(config,
                    targetMetastasis       = 1768,
                    targetBones            = 1769,
                    bpaZa                  = 1770,
                    bpaDenosumab           = 1771,
                    bpaAa                  = NULL,
                    bpaAll                 = NULL,
                    adt                    = 1772,
                    arpi                   = 1773,
                    chemo                  = 1774,
                    derivedCohortTable     = "cohortTableNew",
                    databaseName           = NULL,
                    databaseDescription    = NULL,
                    deathCohortId          = NULL,
                    generateCohorts        = TRUE,
                    createDerivedCohorts   = TRUE,
                    runDiagnostics         = TRUE,
                    runDrugExposureDiagnostics = TRUE,
                    runIRandTTEAnalysis    = TRUE,
                    runComparativeEffectiveness = TRUE,
                    runTreatmentPatterns   = TRUE,
                    runSensitivity         = FALSE,
                    incrementalCohorts     = TRUE,
                    includeCohortStats     = TRUE,
                    stratifyBy             = NULL,
                    runAalenJohansen       = FALSE,
                    psMethod               = c("matching", "weighting"),
                    excludedCovariateConceptIds = c(),
                    cmRiskWindowStart      = 1,
                    cmRiskWindowEnd        = 1095,
                    cmMinCohortSize        = 100,
                    cmMinOutcomeEvents     = 10,
                    packageName            = "PioneerBPA") {

  config <- UEHCoreAnalytics::validateCoreConfig(config)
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
  # 3. Characterize ALL cohorts - base + derived (core: one executeDiagnostics
  #    call; cohortIds = NULL selects every cohort from CohortsToCreate.csv and
  #    DerivedCohorts.csv; study overrides in CharacterizationSettings.csv).
  #    derivedCohortsFile/derivedCohortTable are still passed: the derived ids
  #    are NOT in CohortsToCreate.csv, so without the file the core would not
  #    know them and would skip the 90xxx cohorts. appendDerivedCohorts = FALSE
  #    because step 2 already appended them into the base cohort table.
  #    Concept-based diagnostics are off: derived cohorts are pre-built in a
  #    table and carry no Circe JSON (the core forces these off as well).
  # --------------------------------------------------------------------------
  if (runDiagnostics) {
    ParallelLogger::logInfo("Running characterization analyses (all cohorts)")
    UEHCoreAnalytics::runCharacterizationAnalyses(
      config                    = config,
      studyPackage              = packageName,
      cohortIds                 = NULL,   # all base + derived cohorts
      derivedCohortsFile        = "DerivedCohorts.csv",
      derivedCohortTable        = derivedCohortTable,
      appendDerivedCohorts      = FALSE,  # already appended in step 2
      runBreakdownIndexEvents   = FALSE,
      runInclusionStatistics    = FALSE,
      runIncludedSourceConcepts = FALSE,
      runOrphanConcepts         = FALSE
    )
  }

  # --------------------------------------------------------------------------
  # 4. Focused drug-exposure characterization of the derived cohorts (core:
  #    same single executeDiagnostics call, but with the DrugExposure-only
  #    settings file and the non-covariate diagnostics switched off)
  # --------------------------------------------------------------------------
  if (runDrugExposureDiagnostics) {
    ParallelLogger::logInfo("Running drug-exposure diagnostics (derived cohorts)")
    derivedIds <- read.csv(
      system.file("settings", "DerivedCohorts.csv", package = packageName),
      stringsAsFactors = FALSE
    )$cohortId
    UEHCoreAnalytics::runCharacterizationAnalyses(
      config                        = config,
      studyPackage                  = packageName,
      cohortIds                     = derivedIds,   # derived cohorts only
      settingsFile                  = "DrugExposureSettings.csv",  # useDrugExposure = TRUE only
      derivedCohortsFile            = "DerivedCohorts.csv",
      derivedCohortTable            = derivedCohortTable,
      appendDerivedCohorts          = FALSE,  # already appended in step 2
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
  #    (study-specific CohortMethod analysis; the two arms co-reside in the
  #    base cohort table after step 2)
  # --------------------------------------------------------------------------
  if (runComparativeEffectiveness) {
    ParallelLogger::logInfo("Running comparative effectiveness analysis")
    runCohortMethodAnalysis(
      connectionDetails           = config$connectionDetails,
      cdmDatabaseSchema           = config$cdmDatabaseSchema,
      cohortDatabaseSchema        = config$cohortDatabaseSchema,
      cohortTable                 = config$cohortTable,
      excludedCovariateConceptIds = excludedCovariateConceptIds,
      psMethod                    = psMethod,
      riskWindowStart             = cmRiskWindowStart,
      riskWindowEnd               = cmRiskWindowEnd,
      minCohortSize               = cmMinCohortSize,
      minOutcomeEvents            = cmMinOutcomeEvents,
      databaseId                  = config$databaseId,
      minCellCount                = config$minCellCount,
      outputFolder                = config$outputFolder,
      packageName                 = packageName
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
  # 8. Sensitivity cohorts (study-specific; isolated: own target + derived
  #    tables, own output folder)
  # --------------------------------------------------------------------------
  if (runSensitivity) {
    ParallelLogger::logInfo("Running sensitivity cohort analysis")
    runSensitivityAnalysis(
      connectionDetails    = config$connectionDetails,
      cohortDatabaseSchema = config$cohortDatabaseSchema,
      cohortTable          = config$cohortTable,
      targetMetastasis     = targetMetastasis,
      targetBones          = targetBones,
      bpaZa                = bpaZa,
      bpaDenosumab         = bpaDenosumab,
      bpaAa                = bpaAa,
      bpaAll               = bpaAll,
      adt                  = adt,
      arpi                 = arpi,
      chemo                = chemo,
      databaseId           = config$databaseId,
      outputFolder         = config$outputFolder,
      minCellCount         = config$minCellCount,
      packageName          = packageName
    )
  }

  invisible(NULL)
}
