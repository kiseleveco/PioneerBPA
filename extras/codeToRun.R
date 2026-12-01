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

# ==============================================================================
# PioneerBPA - study execution script
#
# This is the single file a site edits and runs to execute the study. Only
# site-specific values live here (connection, schemas, database id, output
# folder, study-specific parameters); everything else is declared in
# inst/settings/*.csv or handled by UEHCoreAnalytics. Call PioneerBPA::execute().
# ==============================================================================

library(PioneerBPA)

# ------------------------------------------------------------------------------
# 1. Site-specific database connection  (edit these for every site)
# ------------------------------------------------------------------------------
source("../credentials.r")

JDBC <- "/home/a_kiselev/Jdbc"
connectionDetails <- DatabaseConnector::createConnectionDetails(
  dbms        = DBMS,
  user        = USER,
  password    = PASSWORD,
  server      = SERVER,
  port        = DB_PORT,
  pathToDriver = JDBC
)

# ------------------------------------------------------------------------------
# 2. Core config: schemas, base cohort table, database id, output folder
# ------------------------------------------------------------------------------
config <- UEHCoreAnalytics::createCoreConfig(
  connectionDetails        = connectionDetails,
  cdmDatabaseSchema        = "marketscan_ccaemdcr_prod_merged",          # read-only CDM
  vocabularyDatabaseSchema = "marketscan_ccaemdcr_prod_merged",          # usually same as CDM
  cohortDatabaseSchema     = "marketscan_ccaemdcr_aug2025_results",      # write-enabled; needs read/write/delete
  cohortTable              = "cohortBPA",
  databaseId               = "MarketScan_combined_2026",                 # short identifier, no spaces
  outputFolder             = file.path("/home/a_kiselev/output",
                                       "MarketScan_combined_2026_BPA_v0.1"),
  minCellCount             = 5
)

databaseName        <- "MarketScan combined 2026"
databaseDescription <- "MarketScan combined 2026"

# Temp table emulation (Oracle / some Spark configs)
options(sqlRenderTempEmulationSchema = NULL)

# ------------------------------------------------------------------------------
# 3. Study-specific parameters that are NOT in CSVs
# ------------------------------------------------------------------------------
# Cohort definition ids (from inst/settings/CohortsToCreate.csv)
targetMetastasis <- 1768
targetBones      <- 1769
bpaZa            <- 1770
bpaDenosumab     <- 1771
adt              <- 1772
arpi             <- 1773
chemo            <- 1774

# Sensitivity arguments (alendronic acid / any-BPA cohorts)
bpaAa  <- 1823
bpaAll <- 1822

# Competing-risk (death) cohort id for the Aalen-Johansen analysis, if any:
deathCohortId <- NULL   # e.g. deathCohortId <- 1802

# IR / TTE stratification: subset of c("sex", "ageGroup", "charlson", "comorbidity")
stratifyBy <- NULL
runAalenJohansen <- FALSE

## Comparative effectiveness (denosumab vs ZA) options
## RxNorm INGREDIENT concept ids for denosumab and zoledronic acid (and their
## descendants are excluded automatically). These MUST be filled in, otherwise
## the exposure leaks into the propensity model and invalidates it.
excludedCovariateConceptIds <- read.csv(
  system.file("settings", "conceptsToExclude.csv", package = "PioneerBPA"),
  header = FALSE
)$V1

psMethod <- "matching"   # or "weighting" (stabilized IPTW)

# ------------------------------------------------------------------------------
# 4. Run options
# ------------------------------------------------------------------------------
generateCohorts              <- FALSE
createDerivedCohorts         <- TRUE
runDiagnostics               <- FALSE
runDrugExposureDiagnostics   <- FALSE
runIRandTTEAnalysis          <- FALSE
runComparativeEffectiveness  <- FALSE
runTreatmentPatterns         <- FALSE
runSensitivity               <- TRUE   # isolated sensitivity cohorts + counts (needs bpaAa / bpaAll)

# ------------------------------------------------------------------------------
# 5. Execute the study
# ------------------------------------------------------------------------------
PioneerBPA::execute(
  config                      = config,
  targetMetastasis            = targetMetastasis,
  targetBones                 = targetBones,
  bpaZa                       = bpaZa,
  bpaDenosumab                = bpaDenosumab,
  bpaAa                       = bpaAa,
  bpaAll                      = bpaAll,
  adt                         = adt,
  arpi                        = arpi,
  chemo                       = chemo,
  derivedCohortTable          = "cohortTableNew",
  databaseName                = databaseName,
  databaseDescription         = databaseDescription,
  deathCohortId               = deathCohortId,
  generateCohorts             = generateCohorts,
  createDerivedCohorts        = createDerivedCohorts,
  runDiagnostics              = runDiagnostics,
  runDrugExposureDiagnostics  = runDrugExposureDiagnostics,
  runIRandTTEAnalysis         = runIRandTTEAnalysis,
  runComparativeEffectiveness = runComparativeEffectiveness,
  runTreatmentPatterns        = runTreatmentPatterns,
  runSensitivity              = runSensitivity,
  stratifyBy                  = stratifyBy,
  runAalenJohansen            = runAalenJohansen,
  psMethod                    = psMethod,
  excludedCovariateConceptIds = excludedCovariateConceptIds
)
