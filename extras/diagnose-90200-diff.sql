-- ============================================================================
-- Diagnose the 90200 (any BPA) count difference between the main run
-- (derived table: CohortTableNew) and the ueh-core-refactor run
-- (derived table: CohrotTableNew_refactor), same base table cohortBPA.
--
-- Run on the RESULTS schema (e.g. marketscan_ccaemdcr_aug2025_results).
-- Redshift-safe: no correlated scalar subqueries; aggregates via JOINs.
--
-- Base cohorts: 1768 metastasis, 1769 bone site, 1770 ZA, 1771 denosumab.
-- Rules under comparison (window opens at bone_date - 30):
--   main     : per-drug new-user. recorded(d) = first-ever dose of d >= b-30.
--              90200 = recorded(1770) OR recorded(1771).
--   refactor : class-level. 90200 = LEAST(first_za, first_dn) >= b-30
--              (FIRST OF 1770;1771 anchored on 90100, whose start = bone date).
-- ============================================================================

-- Q1: counts per derived cohort in both tables (confirm the deltas; entries vs subjects)
SELECT 'main' AS run, cohort_definition_id, COUNT(*) AS entries, COUNT(DISTINCT subject_id) AS subjects
FROM CohortTableNew
GROUP BY cohort_definition_id
UNION ALL
SELECT 'refactor', cohort_definition_id, COUNT(*), COUNT(DISTINCT subject_id)
FROM CohrotTableNew_refactor
GROUP BY cohort_definition_id
ORDER BY cohort_definition_id, run;

-- Q2: subjects in refactor-90200 but NOT in main-90200 (the +10)
SELECT r.subject_id, r.cohort_start_date AS refactor_90200_start
FROM CohrotTableNew_refactor r
LEFT JOIN CohortTableNew m
  ON m.subject_id = r.subject_id AND m.cohort_definition_id = 90200
WHERE r.cohort_definition_id = 90200
  AND m.subject_id IS NULL
ORDER BY r.subject_id;

-- Q3: subjects in main-90200 but NOT in refactor-90200 (opposite direction)
SELECT m.subject_id, m.cohort_start_date AS main_90200_start
FROM CohortTableNew m
LEFT JOIN CohrotTableNew_refactor r
  ON r.subject_id = m.subject_id AND r.cohort_definition_id = 90200
WHERE m.cohort_definition_id = 90200
  AND r.subject_id IS NULL
ORDER BY m.subject_id;

-- Q4: per-subject rule recomputation for ALL 90100 members, joined to what each
--     table actually contains. This is the main query: it shows, per subject,
--     the base-cohort evidence (met/bone/ZA/denosumab first doses), the 90100
--     start in each table (anchor check), the 90200 start in each table, and
--     both rules' verdicts.
WITH met AS (
  SELECT subject_id, MIN(cohort_start_date) AS met_date
  FROM cohortBPA WHERE cohort_definition_id = 1768 GROUP BY 1
), bone AS (
  SELECT subject_id, MIN(cohort_start_date) AS first_bone, MAX(cohort_start_date) AS last_bone, COUNT(*) AS n_bone
  FROM cohortBPA WHERE cohort_definition_id = 1769 GROUP BY 1
), za AS (
  SELECT subject_id, MIN(cohort_start_date) AS first_za, COUNT(*) AS n_za
  FROM cohortBPA WHERE cohort_definition_id = 1770 GROUP BY 1
), dn AS (
  SELECT subject_id, MIN(cohort_start_date) AS first_dn, COUNT(*) AS n_dn
  FROM cohortBPA WHERE cohort_definition_id = 1771 GROUP BY 1
), m90100 AS (
  SELECT subject_id, cohort_start_date AS main_90100_start FROM CohortTableNew WHERE cohort_definition_id = 90100
), r90100 AS (
  SELECT subject_id, cohort_start_date AS ref_90100_start FROM CohrotTableNew_refactor WHERE cohort_definition_id = 90100
), m90200 AS (
  SELECT subject_id, cohort_start_date AS main_90200_start FROM CohortTableNew WHERE cohort_definition_id = 90200
), r90200 AS (
  SELECT subject_id, cohort_start_date AS ref_90200_start FROM CohrotTableNew_refactor WHERE cohort_definition_id = 90200
)
SELECT COALESCE(m90100.subject_id, r90100.subject_id) AS subject_id,
       met.met_date,
       bone.first_bone, bone.last_bone, bone.n_bone,
       za.first_za, za.n_za,
       dn.first_dn, dn.n_dn,
       m90100.main_90100_start,
       r90100.ref_90100_start,
       m90200.main_90200_start,
       r90200.ref_90200_start,
       -- main rule: per-drug new-user, window vs main 90100 start (bone date)
       CASE WHEN za.first_za >= DATEADD(day, -30, m90100.main_90100_start)
              OR dn.first_dn >= DATEADD(day, -30, m90100.main_90100_start)
            THEN 1 ELSE 0 END AS main_rule_90200,
       -- refactor rule: FIRST OF first-ever doses, window vs refactor 90100 start
       CASE WHEN LEAST(COALESCE(za.first_za, DATE '9999-12-31'), COALESCE(dn.first_dn, DATE '9999-12-31'))
                 >= DATEADD(day, -30, r90100.ref_90100_start)
            THEN 1 ELSE 0 END AS refactor_rule_90200,
       CASE WHEN m90200.subject_id IS NOT NULL THEN 1 ELSE 0 END AS in_main_90200,
       CASE WHEN r90200.subject_id IS NOT NULL THEN 1 ELSE 0 END AS in_refactor_90200
FROM m90100
FULL OUTER JOIN r90100 ON r90100.subject_id = m90100.subject_id
LEFT JOIN met   ON met.subject_id   = COALESCE(m90100.subject_id, r90100.subject_id)
LEFT JOIN bone  ON bone.subject_id  = COALESCE(m90100.subject_id, r90100.subject_id)
LEFT JOIN za    ON za.subject_id    = COALESCE(m90100.subject_id, r90100.subject_id)
LEFT JOIN dn    ON dn.subject_id    = COALESCE(m90100.subject_id, r90100.subject_id)
LEFT JOIN m90200 ON m90200.subject_id = COALESCE(m90100.subject_id, r90100.subject_id)
LEFT JOIN r90200 ON r90200.subject_id = COALESCE(m90100.subject_id, r90100.subject_id);

-- Q5: aggregate the Q4 result into a confusion matrix (rule verdict vs actual table membership)
-- (wrap Q4's WITH ... SELECT as a subquery)
SELECT main_rule_90200, refactor_rule_90200, in_main_90200, in_refactor_90200, COUNT(*) AS n
FROM ( <Q4 without the trailing semicolon> ) q
GROUP BY 1, 2, 3, 4
ORDER BY 1, 2, 3, 4;

-- Q6: anchor check - subjects whose 90100 start date differs between the two tables
--     (if refactor's 90100 start is earlier, its 90200 window opens earlier -> more inclusions)
SELECT m.subject_id, m.main_90100_start, r.ref_90100_start,
       r.ref_90100_start - m.main_90100_start AS start_diff_days
FROM CohortTableNew m
JOIN CohrotTableNew_refactor r
  ON r.subject_id = m.subject_id AND m.cohort_definition_id = 90100 AND r.cohort_definition_id = 90100
WHERE m.cohort_start_date <> r.cohort_start_date;

-- Q7: 90100 members with more than one base bone-metastasis entry (multi-row anchors)
SELECT b.subject_id, b.n_bone, b.first_bone, b.last_bone
FROM bone b
JOIN CohortTableNew m ON m.subject_id = b.subject_id AND m.cohort_definition_id = 90100
WHERE b.n_bone > 1;

-- Q8: base BPA cohorts sanity - rows per subject in 1770/1771
SELECT cohort_definition_id, COUNT(*) AS rows_total, COUNT(DISTINCT subject_id) AS subjects,
       MAX(n) AS max_rows_per_subject
FROM (
  SELECT cohort_definition_id, subject_id, COUNT(*) AS n
  FROM cohortBPA
  WHERE cohort_definition_id IN (1770, 1771)
  GROUP BY 1, 2
) t
GROUP BY 1;
