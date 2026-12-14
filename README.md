# PioneerBPA

Real-world utilization of Bone Protective Agents in metastatic prostate cancer

- **Analytics use case(s):** Characterization
- **Study type:** Clinical Application
- **Tags:** Prostate cancer, Bone metastases, Bone protective agents
- **Data model:** OMOP CDM v5.x
- **Study package status:** In development

## Introduction

`PioneerBPA` is an OHDSI ([HADES](https://ohdsi.github.io/Hades/)) study package that
describes the real-world utilization of **bone protective agents (BPA)** —
zoledronic acid (ZA) and denosumab — among patients with **metastatic prostate
cancer** who have bone metastases and are receiving systemic treatment
(androgen deprivation therapy [ADT], androgen receptor pathway inhibitors
[ARPI], and/or chemotherapy).

The package runs entirely against an OMOP CDM database. It instantiates the
study cohorts, assembles a target population, derives the treatment-combination
cohorts of interest, and characterizes them with
[CohortDiagnostics](https://ohdsi.github.io/CohortDiagnostics/).

## Features

- Built on the shared [UEHCoreAnalytics](https://github.com/kiseleveco/UEHCoreAnalytics)
  core library (`Remotes` points at `@HEAD`; the release actually installed is
  pinned in `renv.lock` to `v0.1` = `418c8b2`): cohort generation, derived-cohort
  building, characterization, incidence rates, and time-to-event are delegated
  to the core; this package keeps only its study-specific steps.
- Generates the base study cohorts with
  [CohortGenerator](https://ohdsi.github.io/CohortGenerator/) via the core.
- Declares the derived cohorts (BPA / no-BPA populations and the
  ZA/denosumab × ADT/ARPI/chemo treatment combinations) in
  `inst/settings/DerivedCohorts.csv` using the core grammar — no hand-written
  derivation SQL.
- Characterizes the derived cohorts plus the two anchor base cohorts (1923, 1769)
  with one CohortDiagnostics call via the core, with study overrides in
  `inst/settings/CharacterizationSettings.csv` — including **phenotype overlap**:
  the PhenotypeLibrary cohorts in `inst/settings/PhenotypeCohorts.csv` are
  instantiated into the cohort table and added as cohort-based binary covariates
  (analysis id 973), so each characterized cohort also reports overlap with those
  phenotypes.

## Requirements

- R (>= 4.3.3)
- Java (for [DatabaseConnector](https://ohdsi.github.io/DatabaseConnector/) /
  the JDBC drivers)
- A database account with:
  - **read** access to the OMOP CDM schema, and
  - **read / write / delete** access to a results (work) schema.

## Installation

1. Install the HADES dependencies listed in `DESCRIPTION` (via
   [`renv`](https://rstudio.github.io/renv/), which this package uses, or your
   preferred method):

   ```r
   install.packages("renv")
   renv::restore()
   ```

2. Install the package itself:

   ```r
   remotes::install_local("path/to/PioneerBPA")
   # or, during development:
   devtools::install(".")
   ```

## How to run

The single file a site edits and runs is [`extras/codeToRun.R`](extras/codeToRun.R).
Copy it, fill in the site-specific connection details, schema names, and
database id, then source it. It builds one
`UEHCoreAnalytics::createCoreConfig()` object and calls the package's main
entry point, `execute(config, ...)`.

A minimal example:

```r
library(PioneerBPA)

connectionDetails <- DatabaseConnector::createConnectionDetails(
  dbms         = "...",
  user         = "...",
  password     = "...",
  server       = "...",
  port         = ...,
  pathToDriver = "/path/to/jdbc"
)

config <- UEHCoreAnalytics::createCoreConfig(
  connectionDetails        = connectionDetails,
  cdmDatabaseSchema        = "your_cdm",           # read-only CDM
  vocabularyDatabaseSchema = "your_cdm",           # usually same as CDM
  cohortDatabaseSchema     = "your_results",       # read/write/delete
  cohortTable              = "cohortBPA",
  databaseId               = "YourDb",
  outputFolder             = "/path/to/output",
  minCellCount             = 5
)

PioneerBPA::execute(config)
```

`execute()` runs the study steps, each individually switchable via its
`generateCohorts` / `createDerivedCohorts` / `runDiagnostics` /
`runDrugExposureDiagnostics` / `runIRandTTEAnalysis` /
`runComparativeEffectiveness` / `runTreatmentPatterns`
/ `runSensitivity` arguments so a site can re-run just part of the study.

Results are written under `outputFolder`: cohort counts and optional cohort
statistics; a `baselineCharacteristics/` folder (CohortDiagnostics, including
the analysis-973 PhenotypeLibrary overlap covariates);
`incidenceRates/` and `timeToEvent/` folders (IR + Kaplan-Meier, optional
Aalen-Johansen); a `comparativeEffectiveness/` folder (propensity plot,
comparability decision, covariate balance, Cox HRs); a `treatmentPatterns/`
folder; and a `sensitivity/` folder.

## Package structure

Shared analytics (cohort generation, derived cohorts, characterization, IR,
TTE) come from the pinned **UEHCoreAnalytics** core library; this package's
`R/` holds only the main entry point and the study-specific steps:

| File | Function | Role |
|------|----------|------|
| `R/execute.R` | `execute()` | **Main entry point** — builds on a `UEHCoreAnalytics` config object and orchestrates core + study-specific steps. |
| `R/runTreatmentPatternAnalysis.R` | `runTreatmentPatternAnalysis()` | Dosing-regimen (continuous-exposure) episodes by interval band, denosumab/ZA switching, time to first BPA. |

The sensitivity step needs no package function at all: `execute()` calls
`UEHCoreAnalytics::createDerivedCohorts` directly with
`DerivedCohortsSensitivity.csv` into its own table (`appendToBase = FALSE`)
and reports the counts to a `sensitivity/` folder.

Supporting resources under `inst/`:

- `inst/cohorts/` — Circe cohort definitions (JSON).
- `inst/sql/sql_server/` — ATLAS cohort SQL (ids 1769–1823 and 1923) plus the
  study-specific treatment-pattern scripts. All derivation SQL is gone:
  derived cohorts are declared, not coded.
- `inst/settings/CohortsToCreate.csv` — base cohorts to generate (ids 1769–1823
  and 1923).
- `inst/settings/DerivedCohorts.csv` — main derived cohorts (ids 90100–90304) in
  the UEHCoreAnalytics grammar (`cohortId, cohortName, anchorCohortId, start,
  end, where`; see the core's `inst/doc/DerivedCohorts.md`), compiled by
  `UEHCoreAnalytics::createDerivedCohorts()`.
- `inst/settings/DerivedCohortsSensitivity.csv` — the isolated sensitivity set
  (90100/90200/90300/90400 + arms 90210/90220/90230/90240 with AA 1823 and
  any-BPA 1822), same grammar, built into its own table with
  `appendToBase = FALSE`.
- `inst/settings/IRsettings.csv` — target/outcome pairs for the core IR + TTE
  analyses (also the outcome source for comparative effectiveness).
- `inst/settings/CohortMethodSettings.csv` — comparative-effectiveness plan
  for the core `runComparativeEffectiveness()` (arms 90210 vs 90220, PS
  method, risk window, thresholds, `excludedConceptsFile`). Every parameter is
  written out explicitly (no hidden core defaults), so the analysis is fully
  reproducible from this one file; see the core's
  `inst/doc/ComparativeEffectiveness.md` for the parameter reference.
- `inst/settings/conceptsToExclude.csv` — RxNorm ingredient concept ids excluded
  from the propensity model (read via `excludedConceptsFile`).
- `inst/settings/CharacterizationSettings.csv` — overrides of the core's
  default FeatureExtraction temporal settings (the study's time windows), used
  by the `runDiagnostics` step over the derived cohorts + base 1923/1769.
- `inst/settings/PhenotypeCohorts.csv` — PhenotypeLibrary cohort ids used as
  overlap covariates (analysis id 973) in the `runDiagnostics` step: 770
  (essential hypertension), 288 (type 2 diabetes), 923 (kidney disease),
  931 (falls). The core instantiates them into the cohort table; they are never
  characterized themselves.
- `inst/settings/DrugExposureSettings.csv` — `useDrugExposure = TRUE` only,
  restricted to `includedCovariateConceptIds = 21604147` + descendants
  (`addDescendantsToInclude = TRUE`), single −30..+365 day window; used by the
  `runDrugExposureDiagnostics` step, which is the core
  `runCharacterizationAnalyses` restricted to the derived cohorts with these
  settings (output in `drugExposureDiagnostics/`). Add more drug concepts as
  repeated `includedCovariateConceptIds` rows.

## Cohorts

**Base cohorts** (`inst/settings/CohortsToCreate.csv`):

| id | Cohort |
|----|--------|
| 1923 | Metastatic prostate cancer with a treatment |
| 1769 | Bone metastatic site |
| 1770 | Zoledronic acid (ZA) |
| 1771 | Denosumab |
| 1772 | ADT |
| 1773 | ARPI |
| 1774 | Chemotherapy |
| 1775–1779, 1810, 1812, 1813 | Safety outcomes (see `IRsettings.csv`) |
| 1822, 1823 | Any BPA; alendronic acid (AA, sensitivity set) |
| 1924, 1925 | Using Drug + Procedure concepts for index events. To be used in case DB has these types of recoeds |

**Derived cohorts** (`inst/settings/DerivedCohorts.csv`, core grammar): the
bone-metastasis index (90100), the BPA (90200) and no-BPA (90300) populations,
the denosumab (90210) and ZA (90220) first-agent splits, and their ADT / ARPI
/ chemotherapy combinations (90211–90214, 90221–90224, 90301–90304). Rows are
in build order; each anchors on a base cohort or an earlier derived row.
90200 is a **new-user** cohort: no ZA/denosumab before the index window
(`OUT(1770;1771,-36500,-31)`) and at least one dose within −30..+∞ of the 90100
index (`IN(1770;1771,-30,36500)`); prevalent users are excluded. Full semantics
and deviations are documented in `inst/settings/Cohorts_description.txt`.

## Comparative effectiveness (denosumab vs ZA)

`UEHCoreAnalytics::runComparativeEffectiveness()` (core) compares the two
first-agent arms — denosumab (`90210`) vs zoledronic acid (`90220`) — with the
OHDSI `CohortMethod` framework: LASSO-regularized propensity scores (`Cyclops`),
propensity-score matching (default) or stabilized IPTW weighting, and Cox
proportional-hazards models over a 3-year risk window for the outcomes in
`IRsettings.csv`. The whole analysis plan lives in
`inst/settings/CohortMethodSettings.csv` (see the core's
`inst/doc/ComparativeEffectiveness.md` for all parameters); `targetId` /
`comparatorId` / `outcomeIds` can also be passed as function arguments from
`codeToRun.R` and override the CSV.

Before any outcome model is fit it writes a **propensity-score plot** and a
**comparability decision** (adequate sample size and overlap); if overlap is
inadequate the outcome models are skipped unless `forceIfNotComparable = TRUE`.

**Required input:** `inst/settings/conceptsToExclude.csv` (pointed to by the
`excludedConceptsFile` setting) must list the RxNorm **ingredient** concept ids
for denosumab and zoledronic acid (not the cohort ids 1770/1771); their
descendants are excluded automatically. Leaving it empty logs a warning,
because the exposure would otherwise leak into the propensity model.

Outputs land in `<outputFolder>/comparativeEffectiveness/`:
`ps_90210_vs_90220.png`, `psModelMetrics.csv`, `comparabilityDecision.csv`,
`covariateBalance*.{csv,png}`, `correlatedCovariatePairs.csv` (if any), and
`outcomeModelResults.csv` (hazard ratios with 95% CIs).

## Treatment patterns (dosing regimens & switching)

`runTreatmentPatternAnalysis()` reconstructs each patient's dosing timeline for
the two arms — denosumab (`90210`) and ZA (`90220`) — from the individual
administration events (cohorts `1771` / `1770`) and splits it into
**continuous-exposure episodes** by dosing-interval band:

- **Denosumab:** every 3–5 weeks, or every 4–7 months.
- **ZA:** every 3–5 weeks, every 11–13 weeks, or every 10–13 months.

An episode is a *maximal run of consecutive administrations whose gaps all fall
in the same band*, so different regimens (e.g. 3–5 wk vs 11–13 wk) are never
merged; a gap outside every band ends the episode. Per arm it reports, for each
band, the number of individuals, the average continuous-treatment length, and
the average number of doses — plus two summary rows: `ALL` (mean index →
last-dose span and dose count over the whole arm) and `NO_REGIMEN` (the same for
patients who match no band). It also detects **switching** to the other agent
more than 30 days after index.

It also reports the **time from the bone-metastasis date to the first BPA
administration** (cohort `90100` → `90200`), overall and by first agent: number
of individuals, mean with a t-based 95% CI, SD, median and interquartile range.
Values can be negative, because the BPA window opens 30 days before the
bone-metastasis date.

Outputs land in `<outputFolder>/treatmentPatterns/`:
`treatmentPatternRegimens.csv`, `treatmentSwitch.csv` and `timeToFirstBpa.csv`.

## Refreshing cohort definitions from Atlas

`inst/settings/insertCohortDefinition.R` uses
[ROhdsiWebApi](https://ohdsi.github.io/ROhdsiWebApi/) to pull cohort definitions
from a WebAPI/Atlas instance into `inst/`. This regenerates the JSON/SQL
resources and is separate from the analysis code above.

## License

`PioneerBPA` is licensed under Apache License 2.0.
