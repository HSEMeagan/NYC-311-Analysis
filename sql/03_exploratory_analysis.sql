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

with complaint_counts AS (
	select 
		borough,
		complaint_type_clean,
		count(*) as total_requests
	from service_requests_clean src 
	where borough IS NOT NULL AND borough <> 'Unspecified'
	group by borough, complaint_type_clean 
),
ranked_complaints AS (
	select
		borough, 
		complaint_type_clean,
		total_requests,
		row_number() over (
			partition by borough
			order by total_requests DESC 
		) as complaint_rank
	from complaint_counts 
)
select 
	borough,
	complaint_rank,
	complaint_type_clean,
	total_requests
from ranked_complaints 
where complaint_rank <= 5
order by borough, complaint_rank;

-- Illegal Parking ranks #1 in Brooklyn, Queens, and Staten Island.
-- Noise - Residential ranks #1 in the Bronx and Manhattan.
-- HEAT/HOT WATER ranks #2 in the Bronx.
-- Manhattan's top 5 includes Encampment.
-- Borough patterns reflect sampled requests, not population-adjusted rates.


-- 2.3 Compare Illegal Parking proportions across boroughs

select 
	borough,
	count(*) as total_requests,
	sum( 
		case
			when complaint_type_clean = 'Illegal Parking'
			then 1
			else 0
		end
	)  as illegal_parking_requests,
	round(
		sum( 
			case
				when complaint_type_clean = 'Illegal Parking'
				then 1
				else 0
			end
		) * 100.0 / count(*),
		2
	) as pct_illegal_parking
from service_requests_clean src 
where borough is not null and borough <> 'Unspecified'
group by borough
order by pct_illegal_parking desc;

-- Queens (16.37%) and Brooklyn (16.27%) had the highest
--   proportions of Illegal Parking requests in the sample.
-- Brooklyn had the highest count (68,418), but Queens
--   had a slightly higher percentage.
-- Manhattan had the lowest proportion among the five boroughs (8.43%).
-- Percentages reflect sampled 311 requests, not actual
--   borough-wide complaint rates or parking prevalence.


-- 2.4 Compare top complaint patterns by season

with complaint_counts as (
	select
		created_season,
		complaint_type_clean,
		count(*) as total
	from service_requests_clean src 
	group by created_season, complaint_type_clean
),
ranked_complaints as (
	select
		created_season,
		complaint_type_clean,
		total,
		row_number() over (
			partition by created_season
			order BY total desc
		) as complaint_rank
	from complaint_counts
)
select 
	created_season,
	complaint_rank,
	complaint_type_clean,
	total
from ranked_complaints 
where complaint_rank <=5
order by created_season, complaint_rank;

/*
Findings:
- Illegal Parking ranked first in fall, spring, and summer.
- HEAT/HOT WATER ranked first in winter (52,227 requests).
- Noise - Street/Sidewalk ranked third in summer.
- Damaged Tree entered the top five only in summer.
- Seasonal rankings describe the sampled records and do not
- establish NYC-wide seasonal complaint volumes.
*/

-- 2.5 HEAT/HOT WATER share by season 

select
	created_season,
	count(*) as total,
	sum(
		case 
			when complaint_type_clean = 'HEAT/HOT WATER'
			then 1
			else 0
		end
	) as heat_requests,
	round( 
		sum(
			case 
				when complaint_type_clean = 'HEAT/HOT WATER'
				then 1
				else 0
			end
		) * 100.0 / count(*),
		2
	) as pct_heat_requests
from service_requests_clean src 
group by created_season
order by pct_heat_requests desc;

/*
Findings:
- HEAT/HOT WATER accounted for 15.16% of winter requests,
  compared with 1.10% during summer.
- Fall (7.02%) and spring (5.65%) fell between these extremes.
- This indicates a strong seasonal pattern within the sample.
*/


-- 2.6 HEAT/HOT WATER share by borough
select 
	borough,
	count(*) as total_requests,
	sum( 
		case
			when complaint_type_clean = 'HEAT/HOT WATER'
			then 1
			else 0
		end
	)  as heat_requests,
	round(
		sum( 
			case
				when complaint_type_clean = 'HEAT/HOT WATER'
				then 1
				else 0
			end
		) * 100.0 / count(*),
		2
	) as pct_heat
from service_requests_clean src 
where borough is not null and borough <> 'Unspecified'
group by borough
order by pct_heat desc;

/*
Findings:
- The Bronx had the highest proportion of HEAT/HOT WATER
  requests (12.10%), followed by Manhattan (8.07%).
- Staten Island had the lowest proportion (1.76%).
- Results describe complaint composition within the sample,
  not borough-wide rates of heating problems.
*/

-- 2.7 HEAT/HOT WATER share by borough and season

select 
	borough,
	created_season,
	count(*) as total_requests,
	sum( 
		case
			when complaint_type_clean = 'HEAT/HOT WATER'
			then 1
			else 0
		end
	)  as heat_requests,
	round(
		sum( 
			case
				when complaint_type_clean = 'HEAT/HOT WATER'
				then 1
				else 0
			end
		) * 100.0 / count(*),
		2
	) as pct_heat
from service_requests_clean src 
where borough is not null and borough <> 'Unspecified'
group by borough, created_season
order by created_season, pct_heat desc;

/*
Findings:
- The Bronx had the highest proportion of HEAT/HOT WATER
  requests in every season.
- In winter, HEAT/HOT WATER accounted for 24.15% of sampled
  Bronx requests, compared with 17.11% in Manhattan and
  3.98% in Staten Island.
- All five boroughs had their highest HEAT/HOT WATER
  percentages in winter and lowest in summer.
- These percentages describe the sampled complaint mix,
  not population-adjusted rates of heating problems.
*/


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

/*
Findings:
- Smoking had the longest median resolution time among
  complaint types with at least 100 valid resolution records
  (18,297.14 hours; approximately 762 days).
- New Tree Request followed at 13,230.26 hours
  (approximately 551 days) across 5,404 requests.
- Several complaint categories had median closure times
  exceeding six months.
- Differences may reflect category-specific workflows
  and closure procedures rather than service efficiency alone.
- Results exclude requests without valid resolution times.
*/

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


/*
Findings:
- Smoking had the longest median resolution time among
  complaint types with at least 100 valid closure records:
  18,297.14 hours (approximately 762 days).
- All 1,046 sampled Smoking complaints were created
  between 2020 and 2024.
- Of these requests, 838 (80.1%) were closed on
  June 4, 2024, and 207 (19.8%) on June 3, 2024.
- Only one request was closed on May 31, 2024.
- The concentration of closure dates suggests a possible
  administrative batch-closure event.
- The unusually long median may therefore reflect
  administrative closure practices rather than typical
  service response times.
*/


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
ORDER BY requests desc
limit 10;

/*
Findings — New Tree Request Resolution Times

- New Tree Request had a median recorded closure time
  of 13,230.26 hours across 5,404 requests.
- Closure dates were highly concentrated:
  1,974 requests (36.5%) closed on May 13, 2025;
  562 (10.4%) on April 22, 2025;
  299 (5.5%) on June 3, 2025.
- These three dates account for 52.5% of sampled
  New Tree Request closures with valid durations.
- This suggests possible bulk or administrative
  closure activity, but the underlying cause
  cannot be confirmed from these records alone.
- Recorded closure times should not automatically
  be interpreted as actual service completion times.
*/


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

/*
Findings:
- EDC had the highest median recorded closure interval (1,864.06 hours)
  across 8,439 valid durations; TLC followed (1,143.58 hours)
  across 9,536.
- DPR's average (3,819.00 hours) greatly exceeded its median
  (285.74 hours), consistent with a right-skewed distribution.
- NYPD had a median of 0.95 hours across 614,565 records.
- Differences across agencies cannot be interpreted as direct
  differences in service quality without accounting for complaint mix.
*/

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

/*
Findings — EDC Resolution Times

- All 8,439 EDC requests with valid resolution times
  were categorized as Noise - Helicopter.
- EDC's median closure time (1,864.06 hours) therefore
  matches the median for Noise - Helicopter complaints.
- EDC's agency-level median reflects a single complaint
  category in the sample, limiting comparisons with
  agencies handling different types of requests.
*/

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

/*
Findings — TLC Resolution Times

- TLC handled multiple complaint categories with
  substantially different median closure times.
- For Hire Vehicle Complaint had 4,891 requests
  and a median closure time of 1,704.91 hours.
- Taxi Complaint had 1,859 requests and a median
  closure time of 2,062.80 hours.
- Lost Property had 2,528 requests but a much
  shorter median closure time of 24.94 hours.
- These three categories accounted for approximately
  97.3% of TLC requests with valid resolution times.
- Agency-level medians can obscure differences
  between individual complaint categories.
*/

-- 3.3 Recorded resolution times by borough (not yet analyzed).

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

/*
Findings — Resolution Times by Borough

- Staten Island had the longest median recorded closure
  time (24.54 hours), followed by the Bronx (11.55 hours).
- Queens had the shortest median (5.10 hours).
- Staten Island's median was approximately 4.8 times
  that of Queens.
- Average closure times substantially exceeded medians
  across all five boroughs, indicating right-skewed
  distributions.
- Differences may reflect complaint-type composition
  rather than borough-level service performance.
- Results include only requests with valid resolution
  times and reflect the sampled dataset.
*/

select
	borough,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	count(*) as requests
from service_requests_clean
where resolution_hours is not null
	and complaint_type_clean = 'Illegal Parking'
	AND borough IS NOT NULL
	AND borough <> 'Unspecified'
group by borough
order by median_hours desc;

/*
Findings — Illegal Parking Resolution Times by Borough

- The Bronx had the longest median recorded closure
  time for Illegal Parking (1.69 hours).
- Manhattan had the shortest median (0.73 hours).
- Staten Island's Illegal Parking median was only
  1.02 hours, despite having the longest overall
  borough median (24.54 hours).
- Borough rankings changed when comparing a single
  complaint type rather than all requests.
- This suggests complaint composition may influence
  overall borough-level resolution comparisons.
*/



select
	complaint_type_clean,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	count(*) as requests
from service_requests_clean
where borough = 'STATEN ISLAND'
	and borough is not null
	AND borough <> 'Unspecified'
	and resolution_hours is not null
group by complaint_type_clean
order by requests desc
limit 10;

/*
Findings — Staten Island Complaint Composition

- Staten Island had the longest overall median recorded
  closure time among the five boroughs (24.54 hours).
- Several common complaint types had longer medians:
  Request Large Bulky Item Collection (61.08 hours),
  Missed Collection (60.62 hours), and
  Damaged Tree (90.96 hours).
- These three categories accounted for 8,619 requests
  with valid closure times, approximately 15% of
  Staten Island's valid closure records.
- Illegal Parking and Noise - Residential had much
  shorter medians of 1.02 and 0.68 hours, respectively.
- Complaint-type composition may contribute to
  Staten Island's higher overall median, but these
  results do not establish how much it explains.
- Categories with very small sample sizes should
  be excluded from comparative rankings.
*/


select
	complaint_type_clean,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	count(*) as requests
from service_requests_clean
where borough = 'STATEN ISLAND'
	and borough
	is not null
	AND borough <> 'Unspecified'
	and resolution_hours is not null
group by complaint_type_clean
HAVING COUNT(*) >= 100
ORDER BY median_hours DESC
LIMIT 10;

/*
Findings — Staten Island's Longest Closure Times

- Among complaint types with at least 100 valid closure
  records, New Tree Request had the longest median
  (22,324.61 hours; 600 requests).
- Food Establishment followed with a median of
  15,632.32 hours across 149 requests.
- Root/Sewer/Sidewalk Condition ranked third with
  a median of 3,814.80 hours across 481 requests.
- Several categories had substantially longer closure
  times than Staten Island's overall median.
- These results identify long-duration categories but
  do not establish their contribution to the borough's
  overall median.
*/



select
	borough,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	count(*) as requests
from service_requests_clean
where resolution_hours is not null
	and complaint_type_clean = 'Request Large Bulky Item Collection'
	AND borough IS NOT NULL
	AND borough <> 'Unspecified'
group by borough
order by median_hours desc;

/*
Findings — Large Bulky Item Collection by Borough

- Queens had the longest median recorded closure time
  (85.37 hours), followed by Staten Island (61.08 hours).
- Staten Island, Brooklyn, and Manhattan had similar
  medians of approximately 60–61 hours.
- The Bronx had the shortest median (53.80 hours).
- Staten Island did not have the longest median for
  this complaint type despite having the longest
  overall borough median.
- This supports further investigation of complaint
  composition when interpreting borough differences.
*/


-- 3.4 — Resolution Times Over Time


-- 3.4.1 Annual closure-time trends
Select 
	created_year,
	count(*) as requests,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	ROUND(avg(resolution_hours), 2) AS average_hours,
	MIN(resolution_hours) as minimum,
	MAX(resolution_hours) as maximum
from service_requests_clean
where resolution_hours is not null
group by created_year
order by created_year;

/*
Findings — Annual Closure-Time Trends

- Median recorded closure time peaked in 2021
  at 13.77 hours and declined to 5.75 hours in 2026.

- Mean closure time peaked in 2022 at 753.60 hours
  and declined to 136.72 hours in 2026.

- Mean closure times substantially exceeded medians
  across all seven years.

- Maximum closure times consistently decreased
  across creation years.

- More recent requests have had less time to close,
  introducing potential right-censoring and selection
  bias into comparisons of completed closure intervals.

- The 2026 sample covers January through September.

- Declining recorded closure times alone do not
  establish improvements in service performance.
*/



-- 3.4.2 — Missing closure intervals by year
Select 
	created_year,
	count(*) as requests,
	count(resolution_hours) as non_null_count,
	count(*) - count(resolution_hours) as null_count,
	ROUND(
		(count(*) - count(resolution_hours)) * 100.0 /count(*), 2
		)
		as percent_null
from service_requests_clean
group by created_year
order by created_year;

/*
Findings — Missing Closure Intervals by Year

- Between 2020 and 2025, the percentage of records
  without valid closure intervals ranged from
  1.12% to 2.81%.

- In 2026, this percentage increased to 5.71%,
  approximately 3.5 times the 2025 percentage.

- The 2026 cohort accounts for approximately 34%
  of all records without valid closure intervals.

- Excluding these records disproportionately affects
  the most recent creation year.

- Unequal observation periods and exclusion rates
  limit the comparability of annual closure metrics.

- Further investigation is needed to distinguish
  unresolved requests from other reasons for
  missing closure intervals.
*/

-- 3.4.3 — Monthly missing closure intervals
Select 
	created_month,
	count(*) as requests,
	count(resolution_hours) as non_null_count,
	count(*) - count(resolution_hours) as null_count,
	ROUND(
		(count(*) - count(resolution_hours)) * 100.0 /count(*), 2
		)
		as percent_null
from service_requests_clean
where created_year = 2026
group by created_month
order by created_month;

/*
Findings — Monthly Missing Closure Intervals (2026)

- The percentage of missing closure intervals
  generally increased throughout 2026.

- January had the lowest percentage (2.03%),
  while September had the highest (16.20%).

- September's exclusion rate was approximately
  eight times that of January.

- Each month contained 22,222 sampled requests,
  eliminating unequal monthly sample sizes as
  an explanation for this pattern.

- These findings are consistent with shorter
  observation periods contributing to missing
  closure intervals in recent months.

- Comparisons based exclusively on valid closure
  intervals may underestimate closure durations
  for more recent creation cohorts.
*/


-- 3.4.4 Monthly closure-time trends
select
	created_year,
	created_month,
	count(*) as requests,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	ROUND(avg(resolution_hours), 2) AS average_hours
from service_requests_clean
where resolution_hours is not NULL 
group by created_year, created_month 
order by created_year, created_month;

/*
Filters to requests created in August 2020.

Groups requests by complaint_type_clean.

Counts total sampled requests.

Counts requests with valid closure intervals.

Calculates median and mean resolution_hours.

Calculates the percentage of requests without
valid closure intervals.

Orders by total requests descending.

Returns the top 10 complaint types.

Retains records with NULL resolution_hours.
*/


-- 3.4.5 — August 2020 anomaly investigation
SELECT 
	complaint_type_clean,
	count(*) as requests,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	ROUND(avg(resolution_hours), 2) AS average_hours,
	count(resolution_hours) as non_null_count,
	count(*) - count(resolution_hours) as null_count,
	ROUND(
		(count(*) - count(resolution_hours)) * 100.0 /count(*), 2
		)
		as percent_null
from service_requests_clean
where 
	created_year = 2020 
	and created_month = 8
group by complaint_type_clean
order by requests desc
limit 10;

/*
Findings — August 2020 Anomaly Investigation

- Damaged Tree accounted for 12,353 requests,
  representing 74.12% of the monthly sample.

- Tree-related complaint categories collectively
  represented approximately 77.3% of the sample.

- Damaged Tree had a median recorded closure time
  of 172.26 hours and a missing closure interval
  rate of 20.24%.

- Damaged Tree accounted for approximately 89%
  of the month's missing closure intervals.

- The concentration of tree-related complaints
  suggests complaint composition may have
  contributed to the unusually high monthly median.

- External events may explain the unusual complaint
  composition, but causation has not been established.
*/


-- 3.4.6 — Anomaly sensitivity analysis

select
	created_year,
	created_month,
	count(*) as requests,
	ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
	ROUND(avg(resolution_hours), 2) AS average_hours
from service_requests_clean
where resolution_hours is not NULL 
	and created_year = 2020 
	and created_month = 8
	and (complaint_type_clean <> 'Damaged Tree'
		OR complaint_type_clean is null)
group by created_year, created_month 
order by created_year, created_month;

/*
Findings — August 2020 Sensitivity Analysis

- Excluding Damaged Tree reduced the number of
  valid closure records from 13,855 to 4,002.

- Median recorded closure time decreased from
  148.75 to 56.19 hours (62.22% decrease).

- Mean recorded closure time increased from
  1,341.18 to 1,723.96 hours (28.54% increase).

- The opposing changes demonstrate the sensitivity
  of aggregate metrics to complaint composition
  and the distribution of closure durations.

- The remaining median still exceeded those of
  adjacent months, indicating that Damaged Tree
  does not fully account for the anomaly.

- This exclusion was performed for sensitivity
  analysis only. All records are retained in
  the cleaned dataset.
*/


-- 3.4.7 — Rolling averages

with monthly_metrics as (
	select
		created_year,
		created_month,
		count(*) as requests,
		ROUND(MEDIAN(resolution_hours), 2) AS median_hours,
		ROUND(avg(resolution_hours), 2) AS average_hours
	from service_requests_clean
	where resolution_hours is not NULL 
	group by created_year, created_month 
	order by created_year, created_month
)
Select
	created_year,
	created_month,
	requests,
	median_hours,
	average_hours,
	round(
		avg(median_hours) OVER (
			order by created_year, created_month
			rows between 2 preceding and current row
			), 2
		) as rolling_median_avg,
	round(
		avg(average_hours) OVER (
			order by created_year, created_month
			rows between 2 preceding and current row
			), 2
		) as rolling_mean_avg
from monthly_metrics
order by created_year, created_month;

/*
Findings — 3.4.7 Rolling Closure-Time Trends

- Three-month trailing rolling averages smooth
  short-term fluctuations in monthly closure times,
  making longer-term trends easier to identify.

- The August 2020 anomaly continued to influence
  the rolling average of monthly medians through
  October 2020, demonstrating how extreme observations
  can affect multiple rolling windows.

- The rolling average of monthly means peaked at
  967.06 hours in November 2022.

- A general downward trend in the rolling average
  of monthly means is visible from late 2022 onward,
  reaching 106.12 hours in September 2026.

- Rolling averages of monthly medians continued to
  fluctuate throughout the study period, suggesting
  possible seasonal patterns.

Methodological Considerations:

- Each month receives equal weight regardless of
  the number of valid closure records.

- January and February 2020 contain incomplete
  rolling windows due to limited historical data.

- Rolling averages of monthly medians are not
  equivalent to calculating the median of all
  individual requests within a three-month period.

- Shorter observation periods and higher exclusion
  rates in recent months limit the comparability
  of closure-time metrics over time.

- The observed downward trend does not independently
  establish improvements in service delivery
  performance.

Conclusion:

Rolling averages provide a clearer representation
of temporal trends but do not eliminate underlying
selection bias, differences in complaint composition,
or the influence of extreme observations.

These limitations will be explored further during
the statistical analysis phase using Python.
*/
