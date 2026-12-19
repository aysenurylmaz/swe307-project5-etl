-- =============================================================================
-- SWE 307 Project 5 - Analytical HiveQL Queries (Database: big25)
-- Run with: hive-big25 -f hive/analytics_queries.hql
-- =============================================================================

USE big25;
SET mapreduce.framework.name=local;
SET hive.auto.convert.join=false;

-- Verify row counts loaded by Apache NiFi (JSON format in HDFS)
SELECT 'dept' AS table_name, COUNT(*) AS row_count FROM dept
UNION ALL
SELECT 'emp' AS table_name, COUNT(*) AS row_count FROM emp
UNION ALL
SELECT 'expense' AS table_name, COUNT(*) AS row_count FROM expense;

-- =============================================================================
-- Query 1: Who (with name) spends how much for Food or Appliances?
-- =============================================================================
SELECT
    e.empno,
    e.ename,
    ROUND(SUM(CASE WHEN LOWER(x.type) = 'food' THEN x.payment ELSE 0 END), 2) AS food_spent,
    ROUND(SUM(CASE WHEN LOWER(x.type) = 'appliances' THEN x.payment ELSE 0 END), 2) AS appliances_spent,
    ROUND(SUM(x.payment), 2) AS total_food_and_appliances
FROM emp e
JOIN expense x ON e.empno = x.empno
WHERE LOWER(x.type) IN ('food', 'appliances')
GROUP BY e.empno, e.ename
ORDER BY total_food_and_appliances DESC;

-- =============================================================================
-- Query 2: Which department made the most purchases?
-- =============================================================================
SELECT
    d.deptno,
    d.dname,
    COUNT(*) AS purchase_count,
    ROUND(SUM(x.payment), 2) AS total_spent
FROM dept d
JOIN emp e ON d.deptno = e.deptno
JOIN expense x ON e.empno = x.empno
GROUP BY d.deptno, d.dname
ORDER BY purchase_count DESC
LIMIT 1;

-- =============================================================================
-- Query 3: Who spent the most overall?
-- =============================================================================
SELECT
    e.empno,
    e.ename,
    d.dname,
    COUNT(*) AS purchase_count,
    ROUND(SUM(x.payment), 2) AS total_spent
FROM emp e
JOIN dept d ON e.deptno = d.deptno
JOIN expense x ON e.empno = x.empno
GROUP BY e.empno, e.ename, d.dname
ORDER BY total_spent DESC
LIMIT 1;
