/* ==========================================================================
   Stacking the Deck: SEC Form 4 Analytics in the Gaming and Casino Sector
   SQL query library (SQL Server, casinofire database)
   ISA 4060 Big Data Analytics, Utah Tech University
   Team: Maxwell Jones, Justin Becerra, Seer Child, Gabe Monaghan

   Each query is numbered and commented. Q1 to Q3 profile the raw data,
   Q4 builds the company-year dataset, Q5 checks the imported SEC tables.
   ========================================================================== */
USE casinofire;
GO

/* --------------------------------------------------------------------------
   Q1. Profiling: how filings are labeled by document type
   Purpose: confirm Form 4 is stored as '4' and amendments as '4/A' before
   filtering. Result: 4 = 3,412,645 filings; 4/A = 91,239; plus Forms 3 and 5.
   -------------------------------------------------------------------------- */
SELECT DOCUMENT_TYPE, COUNT(*) AS N
FROM dbo.SUBMISSION_MASTER
GROUP BY DOCUMENT_TYPE
ORDER BY N DESC;
GO

/* --------------------------------------------------------------------------
   Q2. Profiling: range of transaction dates
   Purpose: find invalid dates. Result: 1982-03-01 to 2047-05-24, both typos.
   Filings run Jan 2006 to mid-2023, so the study keeps 2006 to 2022.
   -------------------------------------------------------------------------- */
SELECT MIN(TRANS_DATE) AS FIRST_DATE, MAX(TRANS_DATE) AS LAST_DATE
FROM dbo.NONDERIV_TRANS_MASTER;
GO

/* --------------------------------------------------------------------------
   Q3. Profiling: do casino tickers match the right companies?
   Purpose: check ticker-to-company matches. Result: tickers were reused by
   unrelated companies (Alfacell under ACEL, Emrise under ERI, RSC Holdings
   under RRR), so casino companies are identified by CIK instead.
   -------------------------------------------------------------------------- */
SELECT ISSUERCIK, ISSUERTRADINGSYMBOL, ISSUERNAME,
       MIN(FILING_DATE) AS FIRST_FILING, MAX(FILING_DATE) AS LAST_FILING
FROM dbo.SUBMISSION_MASTER
WHERE UPPER(LTRIM(RTRIM(ISSUERTRADINGSYMBOL))) IN
 ('MGM','WYNN','LVS','CZR','ERI','BYD','GDEN','RRR','PENN','CHDN','MCRI','CNTY','FLL',
  'BALY','TRWH','LNW','SGMS','EVRI','ACEL','DKNG','RSI','INSE')
GROUP BY ISSUERCIK, ISSUERTRADINGSYMBOL, ISSUERNAME
ORDER BY ISSUERTRADINGSYMBOL;
GO

/* --------------------------------------------------------------------------
   Q4. Company-year dataset for all issuers, 2006 to 2022
   Purpose: aggregate millions of Form 4 transactions into one row per company
   per year. Filters to Form 4 and 4/A, flags 10b5-1 plan sales from footnote
   text, takes one reporting owner per filing, and builds counts of
   discretionary buys and sales, mechanical transactions, insiders, roles,
   shares and dollar values.
   Result: 101,521 company-years across 15,794 companies (saved as
   company_year_dataset_2006_2022.csv, imported as dbo.COMPANY_YEAR_TRADES).
   -------------------------------------------------------------------------- */
WITH plan_flag AS (            -- filings whose footnotes mention a 10b5-1 trading plan
    SELECT DISTINCT ACCESSION_NUMBER
    FROM dbo.FOOTNOTES_MASTER
    WHERE FOOTNOTE_TXT LIKE '%10b5-1%' OR FOOTNOTE_TXT LIKE '%10b5 1%'
),
owners AS (                    -- one row per filing: owner key plus role flags
    SELECT ACCESSION_NUMBER,
           MIN(RPTOWNERCIK) AS RPTOWNERCIK,
           MAX(CASE WHEN RPTOWNER_RELATIONSHIP LIKE '%Officer%'  THEN 1 ELSE 0 END) AS IS_OFFICER,
           MAX(CASE WHEN RPTOWNER_RELATIONSHIP LIKE '%Director%' THEN 1 ELSE 0 END) AS IS_DIRECTOR,
           MAX(CASE WHEN RPTOWNER_RELATIONSHIP LIKE '%10%'       THEN 1 ELSE 0 END) AS IS_10PCT
    FROM dbo.REPORTINGOWNER_MASTER
    GROUP BY ACCESSION_NUMBER
),
trades AS (
    SELECT s.ISSUERCIK, s.ISSUERTRADINGSYMBOL, s.ISSUERNAME,
           YEAR(t.TRANS_DATE)             AS YR,
           DATEPART(QUARTER, t.TRANS_DATE) AS QTR,
           UPPER(LTRIM(RTRIM(t.TRANS_CODE))) AS CODE,
           ISNULL(t.TRANS_SHARES, 0)      AS SHARES,
           ISNULL(t.TRANS_SHARES, 0) * ISNULL(t.TRANS_PRICEPERSHARE, 0) AS TRADE_VALUE,
           CASE WHEN p.ACCESSION_NUMBER IS NULL THEN 0 ELSE 1 END AS IS_PLAN,
           CASE WHEN UPPER(LTRIM(RTRIM(t.DIRECT_INDIRECT_OWNERSHIP))) = 'I' THEN 1 ELSE 0 END AS IS_INDIRECT,
           o.RPTOWNERCIK, ISNULL(o.IS_OFFICER, 0) AS IS_OFFICER,
           ISNULL(o.IS_DIRECTOR, 0) AS IS_DIRECTOR, ISNULL(o.IS_10PCT, 0) AS IS_10PCT
    FROM dbo.NONDERIV_TRANS_MASTER t
    JOIN dbo.SUBMISSION_MASTER s ON s.ACCESSION_NUMBER = t.ACCESSION_NUMBER
    LEFT JOIN owners o           ON o.ACCESSION_NUMBER = t.ACCESSION_NUMBER
    LEFT JOIN plan_flag p        ON p.ACCESSION_NUMBER = t.ACCESSION_NUMBER
    WHERE s.DOCUMENT_TYPE IN ('4', '4/A')
      AND t.TRANS_DATE >= '2006-01-01'
      AND t.TRANS_DATE <  '2023-01-01'
),
classified AS (
    SELECT *,
           CASE WHEN CODE = 'P' THEN 'BUY'
                WHEN CODE = 'S' AND IS_PLAN = 0 THEN 'SELL'
                ELSE 'MECH' END AS CLS
    FROM trades
)
SELECT
    ISSUERCIK,
    MAX(ISSUERTRADINGSYMBOL)                                   AS TICKER,
    REPLACE(MAX(ISSUERNAME), ',', '')                          AS ISSUERNAME,
    YR,
    -- activity counts
    COUNT(*)                                                   AS N_TRANS_ALL,
    SUM(CASE WHEN CLS = 'BUY'  THEN 1 ELSE 0 END)              AS N_BUYS,
    SUM(CASE WHEN CLS = 'SELL' THEN 1 ELSE 0 END)              AS N_SELLS,
    SUM(CASE WHEN CLS IN ('BUY','SELL') THEN 1 ELSE 0 END)     AS N_DISC,
    SUM(CASE WHEN CODE = 'S' AND IS_PLAN = 1 THEN 1 ELSE 0 END) AS N_PLAN_SELLS,
    -- mechanical breakdown
    SUM(CASE WHEN CODE IN ('M','X','C') THEN 1 ELSE 0 END)     AS N_OPTION_EX,
    SUM(CASE WHEN CODE = 'F' THEN 1 ELSE 0 END)                AS N_TAX_WITHHOLD,
    SUM(CASE WHEN CODE = 'A' THEN 1 ELSE 0 END)                AS N_GRANTS,
    SUM(CASE WHEN CODE = 'G' THEN 1 ELSE 0 END)                AS N_GIFTS,
    -- who is trading
    COUNT(DISTINCT RPTOWNERCIK)                                AS N_INSIDERS,
    COUNT(DISTINCT CASE WHEN CLS = 'BUY'  THEN RPTOWNERCIK END) AS N_INSIDERS_BUYING,
    COUNT(DISTINCT CASE WHEN CLS = 'SELL' THEN RPTOWNERCIK END) AS N_INSIDERS_SELLING,
    SUM(CASE WHEN CLS IN ('BUY','SELL') AND IS_OFFICER  = 1 THEN 1 ELSE 0 END) AS N_OFFICER_DISC,
    SUM(CASE WHEN CLS IN ('BUY','SELL') AND IS_DIRECTOR = 1 THEN 1 ELSE 0 END) AS N_DIRECTOR_DISC,
    SUM(CASE WHEN CLS IN ('BUY','SELL') AND IS_10PCT = 1 AND IS_OFFICER = 0 AND IS_DIRECTOR = 0
             THEN 1 ELSE 0 END)                                AS N_10PCT_ONLY_DISC,
    SUM(CASE WHEN CLS IN ('BUY','SELL') AND IS_INDIRECT = 1 THEN 1 ELSE 0 END) AS N_INDIRECT_DISC,
    -- amounts
    SUM(CASE WHEN CLS = 'BUY'  THEN SHARES ELSE 0 END)         AS SHARES_BOUGHT,
    SUM(CASE WHEN CLS = 'SELL' THEN SHARES ELSE 0 END)         AS SHARES_SOLD,
    SUM(CASE WHEN CLS = 'BUY'  THEN TRADE_VALUE ELSE 0 END)    AS BUY_VALUE,
    SUM(CASE WHEN CLS = 'SELL' THEN TRADE_VALUE ELSE 0 END)    AS SELL_VALUE,
    MAX(CASE WHEN CLS IN ('BUY','SELL') THEN TRADE_VALUE ELSE 0 END) AS MAX_TRADE_VALUE,
    -- timing
    COUNT(DISTINCT CASE WHEN CLS IN ('BUY','SELL') THEN QTR END) AS N_QTRS_ACTIVE
FROM classified
GROUP BY ISSUERCIK, YR
ORDER BY ISSUERCIK, YR;
GO

/* --------------------------------------------------------------------------
   Q5. Check the three imported tables
   Purpose: confirm every row loaded from the Python outputs.
   Expected: SEC_COMPANY_SIZE 2,546; SEC_HISTORICAL_SIC 2,546;
   COMPANY_YEAR_TRADES 101,521 (4 typo-price cells over $10 quadrillion
   could not be read and were left blank).
   -------------------------------------------------------------------------- */
SELECT 'SEC_COMPANY_SIZE' AS table_name, COUNT(*) AS row_count FROM dbo.SEC_COMPANY_SIZE
UNION ALL SELECT 'SEC_HISTORICAL_SIC', COUNT(*) FROM dbo.SEC_HISTORICAL_SIC
UNION ALL SELECT 'COMPANY_YEAR_TRADES', COUNT(*) FROM dbo.COMPANY_YEAR_TRADES;
GO

/* --------------------------------------------------------------------------
   Q6. Duplicate check: amended filings (4/A) that repeat an original trade
   Purpose: measure how many 4/A transactions report the same trade (same
   issuer, insider, date, code and shares) already on an original Form 4,
   since Q4 counts both. Small share = note it as a limitation; large share =
   rerun Q4 without the duplicates.
   Result: pending.
   -------------------------------------------------------------------------- */
WITH tx AS (           -- every Form 4 / 4/A transaction in the study period, one owner per filing
    SELECT s.DOCUMENT_TYPE, s.ISSUERCIK, o.RPTOWNERCIK,
           t.TRANS_DATE, t.TRANS_CODE, t.TRANS_SHARES
    FROM dbo.NONDERIV_TRANS_MASTER t
    JOIN dbo.SUBMISSION_MASTER s ON s.ACCESSION_NUMBER = t.ACCESSION_NUMBER
    JOIN (SELECT ACCESSION_NUMBER, MIN(RPTOWNERCIK) AS RPTOWNERCIK
          FROM dbo.REPORTINGOWNER_MASTER GROUP BY ACCESSION_NUMBER) o
         ON o.ACCESSION_NUMBER = s.ACCESSION_NUMBER
    WHERE s.DOCUMENT_TYPE IN ('4', '4/A')
      AND t.TRANS_DATE >= '2006-01-01' AND t.TRANS_DATE < '2023-01-01'
),
orig AS (              -- unique trades reported on original Form 4s
    SELECT DISTINCT ISSUERCIK, RPTOWNERCIK, TRANS_DATE, TRANS_CODE, TRANS_SHARES
    FROM tx WHERE DOCUMENT_TYPE = '4'
),
amend AS (             -- 4/A trades, flagged if the same trade is already in an original
    SELECT CASE WHEN o.ISSUERCIK IS NULL THEN 0 ELSE 1 END AS is_dup
    FROM tx a
    LEFT JOIN orig o
      ON o.ISSUERCIK = a.ISSUERCIK AND o.RPTOWNERCIK = a.RPTOWNERCIK
     AND o.TRANS_DATE = a.TRANS_DATE AND o.TRANS_CODE = a.TRANS_CODE
     AND o.TRANS_SHARES = a.TRANS_SHARES
    WHERE a.DOCUMENT_TYPE = '4/A'
)
SELECT (SELECT COUNT(*) FROM tx WHERE DOCUMENT_TYPE = '4') AS original_rows,
       COUNT(*)    AS amendment_rows,
       SUM(is_dup) AS amendment_duplicates
FROM amend;
GO

/* --------------------------------------------------------------------------
   Q7. Data quality: how insider roles are written
   Purpose: the 10% owner count in Q4 is 0 for every company, so the filter
   LIKE '%10%' does not match the data. This shows the actual values so the
   role flags can be fixed.
   Result: pending.
   -------------------------------------------------------------------------- */
SELECT TOP 20 RPTOWNER_RELATIONSHIP, COUNT(*) AS N
FROM dbo.REPORTINGOWNER_MASTER
GROUP BY RPTOWNER_RELATIONSHIP
ORDER BY N DESC;
GO

/* --------------------------------------------------------------------------
   Q8. Outliers: company-years with a single trade over $2 billion
   Purpose: count typo-price trades so they can be excluded from dollar
   comparisons, and confirm whether any involve casino operators.
   Expected: about 744 company-years overall.
   Result: pending.
   -------------------------------------------------------------------------- */
SELECT COUNT(*)             AS flagged_company_years,
       SUM(casino_operator) AS flagged_casino_years
FROM dbo.COMPANY_YEAR_TRADES
WHERE max_trade_value > 2000000000;
GO

/* ==========================================================================
   PLANNED QUERIES (not written yet)
   Q9   Final view: COMPANY_YEAR_TRADES + SEC_COMPANY_SIZE + SEC_HISTORICAL_SIC,
        with the leisure-peer rule, casino flag and Las Vegas HQ flag
   Q10  Fix the duplicate 4/A amendments (depends on the Q6 result)
   Q11  Fix the 10% owner role flag (depends on the Q7 result)
   Q12  Summary by industry group: casinos, hotels, recreation, restaurants,
        cruise lines
   Q13  Las Vegas vs. other casino operators summary
   Q14  Quarterly casino insider selling, 2006 to 2022 (2008 and 2020 marked)
   Q15  Top casino insiders by dollars sold
   Q16  Export of the final view for Python (final_dataset.csv)

   NOTE: This query library is a working draft and is still subject to change.
   Queries will be added, revised and re-run as the project develops, and
   results marked "pending" will be filled in once each query is run.
   Last updated: Nov 23, 2026.
   ========================================================================== */
