-- NYC 311 Service Requests | Exploratory Data Analysis
-- File: 03_exploratory_analysis.sql

-- Dataset: NYC 311 Service Requests (January 2020-September 2026)
-- Records: 1,399,950
-- Source: NYC Open Data
-- Method: Stratified sampling by month and borough
-- Analysis table: service_requests_clean

-- Sampling limitation:
-- Monthly sample sizes were set during extraction.
-- Raw sample counts do not represent actual NYC request volumes.
-- Interpret borough and time comparisons cautiously.
-- Resolution hours measure time to recorded closure, not necessarily
-- time to complete the underlying service. Open/invalid durations are excluded.
-- MEDIAN() is available in the SQL environment used for this project.

-- ============================================================
-- 1. SAMPLE COVERAGE AND REPRESENTATIVENESS
-- ============================================================

-- 1.1 Monthly sample coverage

SELECT
    created_year,
    created_month,
    COUNT(*) AS sampled_requests
FROM service_requests_clean
GROUP BY created_year, created_month
ORDER BY created_year, created_month;

-- All 81 months represented (Jan 2020-Sep 2026)
-- 2020-2025: 16,666 requests per month
-- Jan-Sep 2026: 22,222 requests per month
-- Monthly counts reflect extraction quotas, not actual request volume

-- 1.2 Borough representation in the sample

SELECT
    COALESCE(borough, 'Missing') AS borough,
    COUNT(*) AS sampled_requests,
    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM service_requests_clean),
        2
    ) AS pct_of_sample
FROM service_requests_clean
GROUP BY borough
ORDER BY sampled_requests DESC;

-- Brooklyn has the largest sample share (30.04%)
-- Staten Island has the smallest (4.25%)
-- Unspecified: 3,061; missing borough: 2,393
-- Borough proportions may reflect the sampling method

-- 1.3 Borough representation by year

SELECT
    created_year,
    COALESCE(borough, 'Missing') AS borough,
    COUNT(*) AS sampled_requests,
    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER (PARTITION BY created_year),
        2
    ) AS pct_of_year_sample
FROM service_requests_clean
GROUP BY created_year, borough
ORDER BY created_year, sampled_requests DESC;

-- Brooklyn consistently has the largest sample share (~29-31%).
-- Borough proportions remain relatively stable across years.
-- Missing and unspecified borough values decline after 2020.
-- Geographic comparisons remain subject to sampling limitations.

-- 1.4 Complaint-type coverage by year

SELECT
    created_year,
    COUNT(DISTINCT complaint_type_clean) AS distinct_complaint_types,
    COUNT(*) AS sampled_requests
FROM service_requests_clean
GROUP BY created_year
ORDER BY created_year;

-- Complaint-type coverage ranges from 167 to 185 categories.
-- 2021 has the most categories (185); 2020 has the fewest (167).
-- Variation may reflect classification changes or sample coverage.
-- Annual counts reflect sampling quotas, not actual NYC volume.

-- 1.5 Complaint-type consistency across years

SELECT
    complaint_type_clean,
    COUNT(DISTINCT created_year) AS years_present,
    MIN(created_year) AS first_year,
    MAX(created_year) AS last_year,
    COUNT(*) AS sampled_requests
FROM service_requests_clean
GROUP BY complaint_type_clean
ORDER BY years_present ASC, sampled_requests DESC;

-- Major complaint types are represented in all seven years.
-- Some categories appear only during specific periods.
-- Limited coverage may reflect classification or sampling changes.
-- Preserve original category distinctions in trend comparisons.

-- 1.6 Summary of complaint-type coverage

WITH complaint_coverage AS (
    SELECT
        complaint_type_clean,
        COUNT(DISTINCT created_year) AS years_present
    FROM service_requests_clean
    GROUP BY complaint_type_clean
)
SELECT
    years_present,
    COUNT(*) AS complaint_types
FROM complaint_coverage
GROUP BY years_present
ORDER BY years_present;

-- In this coverage check, 129 complaint types appear in all seven years;
-- 94 appear in fewer than seven years. These totals may differ from
-- the 217 categories in the valid-resolution-time check.
-- Category coverage varies, so year-to-year comparisons require caution.

-- ============================================================
-- 2. COMPLAINT TYPE, BOROUGH, AND SEASONAL PATTERNS
-- ============================================================

-- 2.1 Identify the 10 most common complaint types

SELECT
    complaint_type_clean,
    COUNT(*) AS total_requests,
    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM service_requests_clean),
        2
    ) AS pct_of_sample
FROM service_requests_clean
GROUP BY complaint_type_clean
ORDER BY total_requests DESC
LIMIT 10;

-- Illegal Parking is the most common complaint (12.95%).
-- Noise - Residential ranks second (11.33%).
-- Top 5 complaint types account for 41.33% of sampled requests.
-- Noise complaints appear in 3 of the top 10 categories.

-- 2.2 Identify the 5 most common complaint types by borough

WITH complaint_counts AS (
    SELECT
        borough,
        complaint_type_clean,
        COUNT(*) AS total_requests
    FROM service_requests_clean src
    WHERE borough IS NOT NULL AND borough <> 'Unspecified'
    GROUP BY borough, complaint_type_clean
),
ranked_complaints AS (
    SELECT
        borough,
        complaint_type_clean,
        total_requests,
        ROW_NUMBER() OVER (
            PARTITION BY borough
            ORDER BY total_requests DESC
        ) AS complaint_rank
    FROM complaint_counts
)
SELECT
    borough,
    complaint_rank,
    complaint_type_clean,
    total_requests
FROM ranked_complaints
WHERE complaint_rank <= 5
ORDER BY borough, complaint_rank;

-- Illegal Parking ranks #1 in Brooklyn, Queens, and Staten Island.
-- Noise - Residential ranks #1 in the Bronx and Manhattan.
-- HEAT/HOT WATER ranks #2 in the Bronx.
-- Manhattan's top 5 includes Encampment.
-- Borough patterns reflect sampled requests, not population-adjusted rates.

-- 2.3 Compare Illegal Parking proportions across boroughs

SELECT
    borough,
    COUNT(*) AS total_requests,
    SUM(
        CASE
            WHEN complaint_type_clean = 'Illegal Parking'
            THEN 1
            ELSE 0
        END
    )  AS illegal_parking_requests,
    ROUND(
        SUM(
            CASE
                WHEN complaint_type_clean = 'Illegal Parking'
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS pct_illegal_parking
FROM service_requests_clean src
WHERE borough IS NOT NULL AND borough <> 'Unspecified'
GROUP BY borough
ORDER BY pct_illegal_parking DESC;

-- Queens (16.37%) and Brooklyn (16.27%) had the highest
--   proportions of Illegal Parking requests in the sample.
-- Brooklyn had the highest count (68,418), but Queens
--   had a slightly higher percentage.
-- Manhattan had the lowest proportion among the five boroughs (8.43%).
-- Percentages reflect sampled 311 requests, not actual
--   borough-wide complaint rates or parking prevalence.

-- 2.4 Compare top complaint patterns by season

WITH complaint_counts AS (
    SELECT
        created_season,
        complaint_type_clean,
        COUNT(*) AS total
    FROM service_requests_clean src
    GROUP BY created_season, complaint_type_clean
),
ranked_complaints AS (
    SELECT
        created_season,
        complaint_type_clean,
        total,
        ROW_NUMBER() OVER (
            PARTITION BY created_season
            ORDER BY total DESC
        ) AS complaint_rank
    FROM complaint_counts
)
SELECT
    created_season,
    complaint_rank,
    complaint_type_clean,
    total
FROM ranked_complaints
WHERE complaint_rank <=5
ORDER BY created_season, complaint_rank;

-- Findings:
-- Illegal Parking ranked first in fall, spring and summer; HEAT/HOT WATER led winter
-- (52,227). Noise - Street/Sidewalk ranked third in summer, when Damaged Tree also entered
-- the top five.

-- 2.5 HEAT/HOT WATER share by season

SELECT
    created_season,
    COUNT(*) AS total,
    SUM(
        CASE
            WHEN complaint_type_clean = 'HEAT/HOT WATER'
            THEN 1
            ELSE 0
        END
    ) AS heat_requests,
    ROUND(
        SUM(
            CASE
                WHEN complaint_type_clean = 'HEAT/HOT WATER'
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS pct_heat_requests
FROM service_requests_clean src
GROUP BY created_season
ORDER BY pct_heat_requests DESC;

-- Findings:
-- HEAT/HOT WATER represented 15.16% of winter requests, 7.02% in fall, 5.65% in spring and
-- 1.10% in summer.

-- 2.6 HEAT/HOT WATER share by borough
SELECT
    borough,
    COUNT(*) AS total_requests,
    SUM(
        CASE
            WHEN complaint_type_clean = 'HEAT/HOT WATER'
            THEN 1
            ELSE 0
        END
    )  AS heat_requests,
    ROUND(
        SUM(
            CASE
                WHEN complaint_type_clean = 'HEAT/HOT WATER'
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS pct_heat
FROM service_requests_clean src
WHERE borough IS NOT NULL AND borough <> 'Unspecified'
GROUP BY borough
ORDER BY pct_heat DESC;

-- Findings:
-- The Bronx had the highest HEAT/HOT WATER share (12.10%), followed by Manhattan (8.07%);
-- Staten Island had the lowest (1.76%).

-- 2.7 HEAT/HOT WATER share by borough and season

SELECT
    borough,
    created_season,
    COUNT(*) AS total_requests,
    SUM(
        CASE
            WHEN complaint_type_clean = 'HEAT/HOT WATER'
            THEN 1
            ELSE 0
        END
    )  AS heat_requests,
    ROUND(
        SUM(
            CASE
                WHEN complaint_type_clean = 'HEAT/HOT WATER'
                THEN 1
                ELSE 0
            END
        ) * 100.0 / COUNT(*),
        2
    ) AS pct_heat
FROM service_requests_clean src
WHERE borough IS NOT NULL AND borough <> 'Unspecified'
GROUP BY borough, created_season
ORDER BY created_season, pct_heat DESC;

-- Findings:
-- The Bronx led every season. Winter shares were 24.15% in the Bronx, 17.11% in Manhattan
-- and 3.98% in Staten Island. All five boroughs peaked in winter and reached their lowest
-- share in summer.

-- ============================================================
-- 3. RECORDED RESOLUTION TIME ANALYSIS
-- ============================================================

-- 3.1 Resolution times by complaint type
-- Use medians because long closure intervals skew averages.
-- Require at least 100 valid closure durations per category.
-- This threshold is an exploratory filter, not a statistical guarantee.

SELECT
    complaint_type_clean,
    COUNT(*) AS valid_resolution_requests
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
GROUP BY complaint_type_clean
HAVING COUNT(*) >= 100
ORDER BY valid_resolution_requests DESC;

-- Prior exploration: 143 categories had at least 100 valid durations;
-- 74 categories had fewer than 100 (217 total in that check).
-- Note: category totals should be rechecked if cleaning rules change.

SELECT
    complaint_type_clean,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    COUNT(*) AS closed_requests
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
GROUP BY complaint_type_clean
HAVING COUNT(*) >= 100
ORDER BY median_hours DESC
LIMIT 30;

-- Findings:
-- Smoking had the longest median (18,297.14 hours; ~762 days), followed by New Tree
-- Request (13,230.26 hours; ~551 days; 5,404 records). Several categories exceeded six
-- months. Closure procedures may influence these results.

-- 3.1.1 Smoking: investigate unusually long recorded closure times

-- Compare resolution times by year of creation
SELECT
    created_year,
    COUNT(*) AS requests,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours,
    MAX(resolution_hours) AS max_hours,
    MIN(resolution_hours) AS min_hours
FROM service_requests_clean
WHERE complaint_type_clean = 'Smoking'
  AND resolution_hours IS NOT NULL
GROUP BY created_year
ORDER BY created_year;

-- Check whether closure dates cluster together
SELECT
    created_year,
    MIN(closed_date) AS earliest_closed_date,
    MAX(closed_date) AS latest_closed_date,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE complaint_type_clean = 'Smoking'
  AND resolution_hours IS NOT NULL
GROUP BY created_year
ORDER BY created_year;

-- Count requests closed on each date
SELECT
    DATE(closed_date) AS closure_day,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE complaint_type_clean = 'Smoking'
  AND resolution_hours IS NOT NULL
GROUP BY DATE(closed_date)
ORDER BY closure_day;

-- Findings:
-- Of 1,046 Smoking records with valid durations, 838 closed June 4, 2024, 207 on June 3
-- and one on May 31. Creation years span 2020–2024. The clustering suggests possible
-- administrative batch closure.

-- 3.1.2 New Tree Request: compare recorded durations by creation year
SELECT
    created_year,
    COUNT(*) AS requests,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours,
    MAX(resolution_hours) AS max_hours,
    MIN(resolution_hours) AS min_hours
FROM service_requests_clean
WHERE complaint_type_clean = 'New Tree Request'
  AND resolution_hours IS NOT NULL
GROUP BY created_year
ORDER BY created_year;

-- Check whether New Tree Request closure dates are concentrated
SELECT
    DATE(closed_date) AS closure_day,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE complaint_type_clean = 'New Tree Request'
  AND resolution_hours IS NOT NULL
GROUP BY DATE(closed_date)
ORDER BY requests DESC
LIMIT 10;

-- Findings:
-- New Tree Request had a median of 13,230.26 hours (5,404 records). Three dates account
-- for 52.5% of valid closures: May 13, 2025 (1,974), April 22 (562) and June 3 (299).
-- Possible bulk closure; cause unconfirmed.

-- 3.2 Resolution times by agency
-- These comparisons reflect differences in complaint mix and closure
-- workflows, not a direct ranking of agency performance.
SELECT
    agency,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours,
    MAX(resolution_hours) AS max_hours,
    MIN(resolution_hours) AS min_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
GROUP BY agency
HAVING COUNT(*) >= 100
ORDER BY median_hours DESC;

-- Findings:
-- EDC led median closure time (1,864.06 hours; 8,439 records), followed by TLC (1,143.58;
-- 9,536). DPR mean (3,819.00) far exceeded its median (285.74). NYPD median was 0.95 hours
-- (614,565). Complaint mix limits comparisons.

-- 3.2.1 EDC: complaint-type composition
SELECT
    complaint_type_clean,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE agency = 'EDC'
  AND resolution_hours IS NOT NULL
GROUP BY complaint_type_clean
ORDER BY requests DESC;

-- Findings:
-- All 8,439 EDC records with valid durations were Noise - Helicopter; the agency median
-- therefore equals the category median (1,864.06 hours).

-- 3.2.2 TLC: complaint-type composition
SELECT
    complaint_type_clean,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE agency = 'TLC'
  AND resolution_hours IS NOT NULL
GROUP BY complaint_type_clean
ORDER BY requests DESC;

-- Findings:
-- For Hire Vehicle Complaint (4,891; median 1,704.91 hours), Taxi Complaint (1,859;
-- 2,062.80) and Lost Property (2,528; 24.94) account for 97.3% of TLC valid durations.
-- Agency medians obscure category differences.

-- 3.3 Recorded resolution times by borough

SELECT
    borough,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours,
    MAX(resolution_hours) AS max_hours,
    MIN(resolution_hours) AS min_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
  AND borough IS NOT NULL
  AND borough <> 'Unspecified'
GROUP BY borough
ORDER BY median_hours DESC;

-- Findings:
-- Staten Island had the highest median (24.54 hours), followed by the Bronx (11.55);
-- Queens had the lowest (5.10). Staten Island was 4.8 times Queens. Means exceeded medians
-- in all five boroughs; complaint mix may contribute.

-- 3.3.1 Illegal Parking by borough

SELECT
    borough,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
    AND complaint_type_clean = 'Illegal Parking'
    AND borough IS NOT NULL
    AND borough <> 'Unspecified'
GROUP BY borough
ORDER BY median_hours DESC;

-- Findings:
-- Illegal Parking medians ranged from 0.73 hours in Manhattan to 1.69 in the Bronx. Staten
-- Island had a median of 1.02 hours despite its overall median of 24.54. Rankings vary by
-- complaint type.

-- 3.3.2 Staten Island complaint composition

SELECT
    complaint_type_clean,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE borough = 'STATEN ISLAND'
    AND borough IS NOT NULL
    AND borough <> 'Unspecified'
    AND resolution_hours IS NOT NULL
GROUP BY complaint_type_clean
ORDER BY requests DESC
LIMIT 10;

-- Findings:
-- Bulky Item Collection (61.08 hours), Missed Collection (60.62) and Damaged Tree (90.96)
-- account for 8,619 valid durations (~15% of Staten Island). Illegal Parking (1.02) and
-- Noise - Residential (0.68) were much shorter. Complaint mix may contribute to the
-- overall median.

SELECT
    complaint_type_clean,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE borough = 'STATEN ISLAND'
    AND borough IS NOT NULL
    AND borough <> 'Unspecified'
    AND resolution_hours IS NOT NULL
GROUP BY complaint_type_clean
HAVING COUNT(*) >= 100
ORDER BY median_hours DESC
LIMIT 10;

-- Findings:
-- With at least 100 valid durations, New Tree Request led (22,324.61 hours; 600), followed
-- by Food Establishment (15,632.32; 149) and Root/Sewer/Sidewalk Condition (3,814.80;
-- 481). Their contribution to the overall median is not established.

SELECT
    borough,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    COUNT(*) AS requests
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
    AND complaint_type_clean = 'Request Large Bulky Item Collection'
    AND borough IS NOT NULL
    AND borough <> 'Unspecified'
GROUP BY borough
ORDER BY median_hours DESC;

-- Findings:
-- Queens had the highest median (85.37 hours); Staten Island, Brooklyn and Manhattan were
-- near 60–61 hours. The Bronx had the lowest (53.80). Overall borough rankings do not hold
-- for every complaint type.

-- 3.4 Resolution times over time

-- 3.4.1 Annual closure-time trends
SELECT
    created_year,
    COUNT(*) AS requests,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours,
    MIN(resolution_hours) AS minimum,
    MAX(resolution_hours) AS maximum
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
GROUP BY created_year
ORDER BY created_year;

-- Findings:
-- Annual median peaked in 2021 (13.77 hours); mean peaked in 2022 (753.60). Both declined
-- to 5.75 and 136.72 hours in 2026, respectively. Means exceeded medians every year;
-- maxima declined. Shorter follow-up and partial 2026 coverage limit comparisons.

-- 3.4.2 Missing closure intervals by year
SELECT
    created_year,
    COUNT(*) AS requests,
    COUNT(resolution_hours) AS non_null_count,
    COUNT(*) - COUNT(resolution_hours) AS null_count,
    ROUND(
        (COUNT(*) - COUNT(resolution_hours)) * 100.0 / COUNT(*), 2
        )
        AS percent_null
FROM service_requests_clean
GROUP BY created_year
ORDER BY created_year;

-- Findings:
-- Missing durations ranged from 1.12% to 2.81% in 2020–2025, rising to 5.71% in 2026 (3.5
-- times 2025). The 2026 cohort accounts for 34% of missing durations. Missing values are
-- not necessarily unresolved requests.

-- 3.4.3 Monthly missing closure intervals
SELECT
    created_month,
    COUNT(*) AS requests,
    COUNT(resolution_hours) AS non_null_count,
    COUNT(*) - COUNT(resolution_hours) AS null_count,
    ROUND(
        (COUNT(*) - COUNT(resolution_hours)) * 100.0 / COUNT(*), 2
        )
        AS percent_null
FROM service_requests_clean
WHERE created_year = 2026
GROUP BY created_month
ORDER BY created_month;

-- Findings:
-- Missing durations generally increased from 2.03% in January to 16.20% in September 2026
-- (~8 times), despite equal monthly sample sizes. This is consistent with shorter follow-
-- up and possible selection bias.

-- 3.4.4 Monthly closure-time trends
SELECT
    created_year,
    created_month,
    COUNT(*) AS requests,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
GROUP BY created_year, created_month
ORDER BY created_year, created_month;

-- Findings:
-- Across 81 months, means exceeded medians. August 2020 had the highest median (148.75
-- hours) and mean (1,341.18), with 16.87% missing durations. Medians often rose in colder
-- months; seasonality remains unconfirmed.

-- 3.4.5 August 2020 anomaly investigation
SELECT
    complaint_type_clean,
    COUNT(*) AS requests,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours,
    COUNT(resolution_hours) AS non_null_count,
    COUNT(*) - COUNT(resolution_hours) AS null_count,
    ROUND(
        (COUNT(*) - COUNT(resolution_hours)) * 100.0 / COUNT(*), 2
        )
        AS percent_null
FROM service_requests_clean
WHERE created_year = 2020
    AND created_month = 8
GROUP BY complaint_type_clean
ORDER BY requests DESC
LIMIT 10;

-- Findings:
-- Damaged Tree represented 74.12% of August 2020 (12,353 records); the three identified
-- tree categories together represented 77.3%. Damaged Tree median was 172.26 hours; 20.24%
-- lacked valid durations, accounting for ~89% of monthly missing durations. Complaint mix
-- may explain part of the spike.

-- 3.4.6 Anomaly sensitivity analysis

SELECT
    created_year,
    created_month,
    COUNT(*) AS requests,
    ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
    ROUND(AVG(resolution_hours), 2) AS average_hours
FROM service_requests_clean
WHERE resolution_hours IS NOT NULL
    AND created_year = 2020
    AND created_month = 8
    AND complaint_type_clean <> 'Damaged Tree'
GROUP BY created_year, created_month
ORDER BY created_year, created_month;

-- Findings:
-- Excluding Damaged Tree reduced valid records from 13,855 to 4,002.
-- Median closure time decreased from 148.75 to 56.19 hours (-62.22%),
-- while the mean increased from 1,341.18 to 1,723.96 hours (+28.54%).
-- Opposing changes demonstrate sensitivity to complaint composition.
-- The remaining median exceeded adjacent months, indicating that
-- Damaged Tree does not fully explain the anomaly.
-- The filter also excludes NULL complaint types.
-- Sensitivity analysis only; no records were deleted.

-- 3.4.7 Rolling averages

WITH monthly_metrics AS (
    SELECT
        created_year,
        created_month,
        COUNT(*) AS requests,
        ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
        ROUND(AVG(resolution_hours), 2) AS average_hours
    FROM service_requests_clean
    WHERE resolution_hours IS NOT NULL
    GROUP BY created_year, created_month
    ORDER BY created_year, created_month
)
SELECT
    created_year,
    created_month,
    requests,
    median_hours,
    average_hours,
    ROUND(
        AVG(median_hours) OVER (
            ORDER BY created_year, created_month
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
            ), 2
        ) AS rolling_median_avg,
    ROUND(
        AVG(average_hours) OVER (
            ORDER BY created_year, created_month
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
            ), 2
        ) AS rolling_mean_avg
FROM monthly_metrics
ORDER BY created_year, created_month;

-- Findings:
-- August 2020 influenced the rolling median average through October. Rolling mean average
-- peaked at 967.06 hours in November 2022 and generally declined to 106.12 in September
-- 2026. Rolling median averages still fluctuate. Months receive equal weight; January and
-- February 2020 use partial windows. These are averages of monthly metrics, not pooled
-- request statistics. Unequal follow-up and missingness limit performance conclusions.
