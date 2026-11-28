/*
============================================================
CREDIT RISK ANALYTICS PROJECT
SQL ANALYSIS - MYSQL 8.0+
============================================================

Purpose:
Analyze borrower and loan-level data to understand observed
default patterns, affordability, credit history, loan grades,
loan purposes, and portfolio-level risk indicators.

Source table:
    credit_risk_dataset

Analysis table:
    credit_risk_cleaned

Loan status:
    1 = Defaulted
    0 = Non-defaulted

IMPORTANT:
- Keep the original credit_risk_dataset table unchanged.
- This script rebuilds credit_risk_cleaned from the source.
- The cleaning rule excludes records where age > 100 or
  employment length > 60 years, matching the original project.
- Other suspicious values are flagged for review, not silently
  removed or imputed.
- This is descriptive analysis, not a credit-scoring model,
  regulatory assessment, or actual loss forecast.

Run this script against a working copy of your database.
The DROP TABLE statement below only drops credit_risk_cleaned.

============================================================
SECTION 1 - INITIAL DATA CHECK
============================================================
*/

-- Confirm that the source table exists and inspect its records.
SELECT *
FROM credit_risk_dataset;

-- Check the original source row count.
SELECT COUNT(*) AS source_record_count
FROM credit_risk_dataset;


/*
============================================================
SECTION 2 - CREATE A REPRODUCIBLE ANALYSIS TABLE
============================================================

Purpose:
Create a separate analysis table so the original source data
is preserved.

The record_id is a technical row identifier only. It is not a
borrower/customer ID because the dataset does not provide one.

Cleaning rule retained from the original project:
Exclude age > 100 and employment length > 60 years.

Rows with other suspicious values are retained for investigation
and are highlighted in Section 6.
*/

DROP TABLE IF EXISTS credit_risk_cleaned;

CREATE TABLE credit_risk_cleaned AS
SELECT *
FROM credit_risk_dataset
WHERE (person_age IS NULL OR person_age <= 100)
  AND (person_emp_length IS NULL OR person_emp_length <= 60);

-- Add a technical identifier to the analysis table.
ALTER TABLE credit_risk_cleaned
ADD COLUMN record_id INT NOT NULL AUTO_INCREMENT PRIMARY KEY FIRST;

-- Compare source and analysis row counts.
SELECT
    (SELECT COUNT(*) FROM credit_risk_dataset) AS source_records,
    (SELECT COUNT(*) FROM credit_risk_cleaned) AS analysis_records;


/*
============================================================
SECTION 3 - BASIC DATA PROFILING
============================================================
*/

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT loan_status) AS distinct_status_values,
    MIN(person_age) AS min_age,
    MAX(person_age) AS max_age,
    MIN(loan_amnt) AS min_loan_amount,
    MAX(loan_amnt) AS max_loan_amount
FROM credit_risk_cleaned;


/*
============================================================
SECTION 4 - DEFAULT STATUS DISTRIBUTION
============================================================

Purpose:
Understand the number and percentage of defaulted and
non-defaulted records in the analysis table.
*/

SELECT
    loan_status,
    CASE
        WHEN loan_status = 1 THEN 'Defaulted'
        WHEN loan_status = 0 THEN 'Non-defaulted'
        ELSE 'Unknown / Invalid'
    END AS loan_status_label,
    COUNT(*) AS record_count,
    ROUND(
        100.0 * COUNT(*) /
        NULLIF((SELECT COUNT(*) FROM credit_risk_cleaned), 0),
        2
    ) AS record_pct
FROM credit_risk_cleaned
GROUP BY loan_status
ORDER BY loan_status;


/*
============================================================
SECTION 5 - MISSING VALUE ANALYSIS
============================================================

Purpose:
Identify missing values across borrower, loan, and
credit-history fields.
*/

SELECT
    COUNT(*) AS total_records,
    SUM(person_age IS NULL) AS missing_age,
    SUM(person_income IS NULL) AS missing_income,
    SUM(person_home_ownership IS NULL) AS missing_home_ownership,
    SUM(person_emp_length IS NULL) AS missing_emp_length,
    SUM(loan_intent IS NULL) AS missing_loan_intent,
    SUM(loan_grade IS NULL) AS missing_loan_grade,
    SUM(loan_amnt IS NULL) AS missing_loan_amount,
    SUM(loan_int_rate IS NULL) AS missing_interest_rate,
    SUM(loan_status IS NULL) AS missing_loan_status,
    SUM(loan_percent_income IS NULL) AS missing_income_ratio,
    SUM(cb_person_default_on_file IS NULL) AS missing_previous_default,
    SUM(cb_person_cred_hist_length IS NULL) AS missing_credit_history
FROM credit_risk_cleaned;


/*
============================================================
SECTION 6 - INVALID / SUSPICIOUS VALUE CHECKS
============================================================

Purpose:
Flag potentially invalid values for investigation.

These checks do not delete or modify records. The project
should document any additional cleaning decisions separately.
*/

SELECT
    SUM(person_age <= 0) AS invalid_age,
    SUM(person_income <= 0) AS invalid_income,
    SUM(loan_amnt <= 0) AS invalid_loan_amount,
    SUM(person_emp_length < 0) AS invalid_employment_length,
    SUM(loan_int_rate <= 0) AS invalid_interest_rate,
    SUM(loan_percent_income < 0) AS invalid_income_ratio,
    SUM(
        loan_status IS NULL OR loan_status NOT IN (0, 1)
    ) AS invalid_loan_status,
    SUM(cb_person_cred_hist_length < 0) AS invalid_credit_history
FROM credit_risk_cleaned;

-- Inspect records that fail one or more validation checks.
SELECT *
FROM credit_risk_cleaned
WHERE person_age <= 0
   OR person_income <= 0
   OR loan_amnt <= 0
   OR person_emp_length < 0
   OR loan_int_rate <= 0
   OR loan_percent_income < 0
   OR loan_status IS NULL
   OR loan_status NOT IN (0, 1)
   OR cb_person_cred_hist_length < 0;


/*
============================================================
SECTION 7 - DISTINCT CATEGORY VALUES
============================================================

Purpose:
Review categorical values before using them for segmentation.
*/

SELECT DISTINCT person_home_ownership
FROM credit_risk_cleaned
ORDER BY person_home_ownership;

SELECT DISTINCT loan_intent
FROM credit_risk_cleaned
ORDER BY loan_intent;

SELECT DISTINCT loan_grade
FROM credit_risk_cleaned
ORDER BY loan_grade;

SELECT DISTINCT cb_person_default_on_file
FROM credit_risk_cleaned
ORDER BY cb_person_default_on_file;


/*
============================================================
SECTION 8 - PORTFOLIO-LEVEL CREDIT RISK KPIs
============================================================

Important:
defaulted_loan_amount_proxy is the sum of loan amounts
associated with defaulted records. It is NOT actual financial
loss, outstanding principal, or loss given default.
*/

SELECT
    COUNT(*) AS total_loan_records,

    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        AS defaulted_records,

    SUM(CASE WHEN loan_status = 0 THEN 1 ELSE 0 END)
        AS non_defaulted_records,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct,

    ROUND(AVG(loan_amnt), 2) AS avg_loan_amount,
    ROUND(AVG(person_income), 2) AS avg_annual_income,
    ROUND(AVG(loan_int_rate), 2) AS avg_interest_rate,
    SUM(loan_amnt) AS total_recorded_loan_amount,

    SUM(
        CASE WHEN loan_status = 1 THEN loan_amnt ELSE 0 END
    ) AS defaulted_loan_amount_proxy

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1);


/*
============================================================
SECTION 9 - DEFAULT RATE BY AFFORDABILITY BAND
============================================================

Purpose:
Compare observed default rates by loan amount relative to
borrower income.

Assumption:
loan_percent_income is stored as a decimal ratio
(e.g. 0.20 represents 20%).

The bands are exploratory, not regulatory thresholds.
*/

SELECT
    CASE
        WHEN loan_percent_income IS NULL THEN '5. Unknown'
        WHEN loan_percent_income < 0.10 THEN '1. Below 10%'
        WHEN loan_percent_income < 0.20 THEN '2. 10%-20%'
        WHEN loan_percent_income < 0.30 THEN '3. 20%-30%'
        ELSE '4. 30%+'
    END AS affordability_band,

    COUNT(*) AS total_records,
    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        AS defaulted_records,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1)
GROUP BY affordability_band
ORDER BY affordability_band;


/*
============================================================
SECTION 10 - DEFAULT RATE BY PREVIOUS DEFAULT HISTORY
============================================================

Purpose:
Compare observed default rates by the previous-default flag.

This shows association in the dataset; it does not establish
that previous default history causes a later default.
*/

SELECT
    cb_person_default_on_file AS previous_default_flag,
    COUNT(*) AS total_records,

    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        AS defaulted_records,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct,

    ROUND(AVG(loan_amnt), 2) AS avg_loan_amount

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1)
GROUP BY cb_person_default_on_file
ORDER BY default_rate_pct DESC;


/*
============================================================
SECTION 11 - LOAN GRADE + AFFORDABILITY ANALYSIS
============================================================

Purpose:
Combine loan grade and affordability into a two-dimensional
risk segmentation suitable for a Power BI matrix or heatmap.
*/

SELECT
    loan_grade,

    CASE
        WHEN loan_percent_income IS NULL THEN 'Unknown'
        WHEN loan_percent_income < 0.10 THEN 'Below 10%'
        WHEN loan_percent_income < 0.20 THEN '10%-20%'
        WHEN loan_percent_income < 0.30 THEN '20%-30%'
        ELSE '30%+'
    END AS affordability_band,

    COUNT(*) AS total_records,

    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        AS defaulted_records,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct,

    SUM(loan_amnt) AS total_recorded_loan_amount,

    SUM(
        CASE WHEN loan_status = 1 THEN loan_amnt ELSE 0 END
    ) AS defaulted_loan_amount_proxy

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1)
GROUP BY
    loan_grade,
    CASE
        WHEN loan_percent_income IS NULL THEN 'Unknown'
        WHEN loan_percent_income < 0.10 THEN 'Below 10%'
        WHEN loan_percent_income < 0.20 THEN '10%-20%'
        WHEN loan_percent_income < 0.30 THEN '20%-30%'
        ELSE '30%+'
    END
ORDER BY default_rate_pct DESC;


/*
============================================================
SECTION 12 - DEFAULT RATE BY HOME OWNERSHIP
============================================================
*/

SELECT
    person_home_ownership,
    COUNT(*) AS total_records,
    ROUND(AVG(person_income), 2) AS avg_annual_income,
    ROUND(AVG(loan_amnt), 2) AS avg_loan_amount,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1)
GROUP BY person_home_ownership
ORDER BY default_rate_pct DESC;


/*
============================================================
SECTION 13 - DEFAULT RATE BY CREDIT HISTORY LENGTH
============================================================

Purpose:
Compare observed default rates across credit-history bands.
The bands are exploratory.
*/

SELECT
    CASE
        WHEN cb_person_cred_hist_length IS NULL THEN 'Unknown'
        WHEN cb_person_cred_hist_length BETWEEN 2 AND 4 THEN '2-4 yrs'
        WHEN cb_person_cred_hist_length BETWEEN 5 AND 9 THEN '5-9 yrs'
        WHEN cb_person_cred_hist_length BETWEEN 10 AND 14 THEN '10-14 yrs'
        WHEN cb_person_cred_hist_length BETWEEN 15 AND 19 THEN '15-19 yrs'
        WHEN cb_person_cred_hist_length BETWEEN 20 AND 24 THEN '20-24 yrs'
        WHEN cb_person_cred_hist_length >= 25 THEN '25+ yrs'
        ELSE 'Below 2 yrs'
    END AS credit_history_band,

    COUNT(*) AS total_records,

    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        AS defaulted_records,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1)
GROUP BY credit_history_band
ORDER BY MIN(cb_person_cred_hist_length);


/*
============================================================
SECTION 14 - TOP HIGHER-RISK LOAN SEGMENTS
============================================================

Purpose:
Identify loan-purpose + loan-grade combinations with higher
observed default rates, requiring at least 100 records.

The 100-record threshold is an exploratory reporting rule,
not a statistical guarantee of reliability.
*/

SELECT
    loan_intent,
    loan_grade,
    COUNT(*) AS total_records,

    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        AS defaulted_records,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1)
GROUP BY loan_intent, loan_grade
HAVING COUNT(*) >= 100
ORDER BY default_rate_pct DESC
LIMIT 10;


/*
============================================================
SECTION 15 - RANKING HIGHER-RISK SEGMENTS
============================================================

Purpose:
Use a window function to rank loan-purpose and loan-grade
segments by observed default rate.

Only segments with at least 100 records are included.
*/

WITH segment_summary AS (
    SELECT
        loan_intent,
        loan_grade,
        COUNT(*) AS total_records,
        SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
            AS defaulted_records,
        ROUND(
            100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
            / NULLIF(COUNT(*), 0),
            2
        ) AS default_rate_pct
    FROM credit_risk_cleaned
    WHERE loan_status IN (0, 1)
    GROUP BY loan_intent, loan_grade
    HAVING COUNT(*) >= 100
)
SELECT
    DENSE_RANK() OVER (ORDER BY default_rate_pct DESC)
        AS risk_rate_rank,
    loan_intent,
    loan_grade,
    total_records,
    defaulted_records,
    default_rate_pct
FROM segment_summary
ORDER BY risk_rate_rank, total_records DESC;


/*
============================================================
SECTION 16 - FINAL VALIDATION / POWER BI RECONCILIATION
============================================================

Purpose:
Produce core figures to reconcile against equivalent Power BI
measures. Ensure the Power BI report uses the same analysis
table and filter context.
*/

SELECT
    COUNT(*) AS valid_records,

    SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        AS defaulted_records,

    SUM(CASE WHEN loan_status = 0 THEN 1 ELSE 0 END)
        AS non_defaulted_records,

    ROUND(
        100.0 * SUM(CASE WHEN loan_status = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0),
        2
    ) AS default_rate_pct

FROM credit_risk_cleaned
WHERE loan_status IN (0, 1);


/*
============================================================
PROJECT NOTES
============================================================

Suggested repository structure:

credit-risk-analytics/
    README.md
    data/
    sql/
        credit_risk_analysis.sql
    powerbi/
        credit_risk_dashboard.pbix
        screenshots/
    documentation/
        data_dictionary.md
        business_insights.md

Suggested Power BI pages:
    1. Portfolio Overview
    2. Risk Segmentation
    3. Affordability & Credit History
    4. Data Quality / Methodology

Interpretation reminders:
- Default rate is a descriptive rate in this dataset.
- Segment differences are associations, not causal findings.
- The defaulted loan amount proxy is not realized credit loss.
- No borrower-level conclusions should be made from record_id.
============================================================
END OF PROJECT
============================================================
