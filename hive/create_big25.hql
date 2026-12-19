-- =============================================================================
-- SWE 307 Project 5 - Apache Hive 'big25' Database & JSON Tables DDL
-- Data is written as NDJSON (one JSON object per line) into HDFS by Apache NiFi.
-- =============================================================================

CREATE DATABASE IF NOT EXISTS big25;
USE big25;

-- 1. Department table (from AWS EC2-2 MySQL big25.dept)
DROP TABLE IF EXISTS dept;
CREATE EXTERNAL TABLE dept (
    deptno INT,
    dname  STRING,
    loc    STRING
)
STORED AS JSONFILE
LOCATION '/user/hive/warehouse/big25.db/dept';

-- 2. Employee table (from AWS EC2-2 MySQL big25.emp)
DROP TABLE IF EXISTS emp;
CREATE EXTERNAL TABLE emp (
    empno    INT,
    ename    STRING,
    job      STRING,
    mgr      INT,
    hiredate STRING,
    sal      DOUBLE,
    comm     DOUBLE,
    deptno   INT,
    img      STRING
)
STORED AS JSONFILE
LOCATION '/user/hive/warehouse/big25.db/emp';

-- 3. Expense table (from AWS EC2-1 MongoDB big25.expense)
DROP TABLE IF EXISTS expense;
CREATE EXTERNAL TABLE expense (
    empno       INT,
    date_time   STRING,
    description STRING,
    type        STRING,
    count       INT,
    payment     DOUBLE
)
STORED AS JSONFILE
LOCATION '/user/hive/warehouse/big25.db/expense';

SHOW TABLES IN big25;
