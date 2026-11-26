USE casinofire;
SELECT CASE WHEN TRANS_DATE < '2005-01-01' THEN '1. Before 2005'
            WHEN TRANS_DATE < '2006-01-01' THEN '2. 2005'
            ELSE '3. 2024 or later (future, typo)' END AS date_group,
       COUNT(*) AS n_trades,
       MIN(TRANS_DATE) AS earliest, MAX(TRANS_DATE) AS latest
FROM dbo.NONDERIV_TRANS_MASTER
WHERE TRANS_DATE < '2006-01-01' OR TRANS_DATE >= '2024-01-01'
GROUP BY CASE WHEN TRANS_DATE < '2005-01-01' THEN '1. Before 2005'
              WHEN TRANS_DATE < '2006-01-01' THEN '2. 2005'
              ELSE '3. 2024 or later (future, typo)' END
ORDER BY date_group;