Клиенты с непрерывной историей за год

-- Шаг 1: фильтруем транзакции за нужный период
WITH filtered AS (
    SELECT *
    FROM transactions_info
    WHERE date_new >= '2015-06-01'
      AND date_new < '2016-06-01'
),

-- Шаг 2: считаем кол-во уникальных месяцев по каждому клиенту
monthly_activity AS (
    SELECT
        ID_client,
        COUNT(DISTINCT DATE_FORMAT(date_new, '%Y-%m')) AS active_months
    FROM filtered
    GROUP BY ID_client
),

-- Шаг 3: оставляем только тех, у кого ровно 12 месяцев (непрерывная история)
loyal_clients AS (
    SELECT ID_client
    FROM monthly_activity
    WHERE active_months = 12
),

-- Шаг 4: считаем метрики по этим клиентам
client_stats AS (
    SELECT
        f.ID_client,
        ROUND(SUM(f.Sum_payment) / COUNT(f.Id_check), 2)         AS avg_check,
        ROUND(SUM(f.Sum_payment) / 12, 2)                        AS avg_monthly_sum,
        COUNT(f.Id_check)                                        AS total_operations
    FROM filtered f
    INNER JOIN loyal_clients lc ON f.ID_client = lc.ID_client
    GROUP BY f.ID_client
)

SELECT
    cs.ID_client,
    ci.Gender,
    ci.Age,
    cs.avg_check,
    cs.avg_monthly_sum,
    cs.total_operations
FROM client_stats cs
LEFT JOIN customer_info ci ON cs.ID_client = ci.Id_client
ORDER BY cs.ID_client;







2. Aналитика в разрезе месяцев

WITH filtered AS (
    SELECT
        t.*,
        DATE_FORMAT(t.date_new, '%Y-%m')  AS month_key,
        c.Gender
    FROM transactions_info t
    LEFT JOIN customer_info c ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01'
      AND t.date_new < '2016-06-01'
),

-- Общие итоги за год (для долей)
totals AS (
    SELECT
        COUNT(Id_check)      AS total_ops_year,
        SUM(Sum_payment)     AS total_sum_year
    FROM filtered
),

-- Агрегат по месяцам
monthly AS (
    SELECT
        month_key,
        ROUND(AVG(Sum_payment), 2)                      AS avg_check_month,
        COUNT(Id_check)                                 AS ops_count,
        COUNT(DISTINCT ID_client)                       AS unique_clients,
        SUM(Sum_payment)                                AS sum_month
    FROM filtered
    GROUP BY month_key
)

-- 2.1–2.4: средний чек, кол-во операций, кол-во клиентов, доли
SELECT
    m.month_key,
    m.avg_check_month,
    m.ops_count                                                   AS total_ops_in_month,
    ROUND(m.ops_count / 12.0, 2)                                  AS avg_ops_per_month,  -- среднее по году
    m.unique_clients,
    ROUND(m.ops_count * 100.0 / t.total_ops_year, 2)              AS pct_of_year_ops,
    ROUND(m.sum_month * 100.0 / t.total_sum_year, 2)              AS pct_of_year_sum
FROM monthly m
CROSS JOIN totals t
ORDER BY m.month_key;


-- 2.5: % соотношение M / F / Unknown по месяцам + их доля затрат
WITH filtered AS (
    SELECT
        DATE_FORMAT(t.date_new, '%Y-%m') AS month_key,
        COALESCE(c.Gender, 'Unknown')    AS gender,
        t.Sum_payment
    FROM transactions_info t
    LEFT JOIN customer_info c ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01'
      AND t.date_new < '2016-06-01'
),

monthly_gender AS (
    SELECT
        month_key,
        gender,
        COUNT(*)             AS ops_count,
        SUM(Sum_payment)     AS total_sum
    FROM filtered
    GROUP BY month_key, gender
),

monthly_totals AS (
    SELECT
        month_key,
        COUNT(*)             AS month_ops_total,
        SUM(Sum_payment)     AS month_sum_total
    FROM filtered
    GROUP BY month_key
)

SELECT
    mg.month_key,
    mg.gender,
    mg.ops_count,
    ROUND(mg.ops_count * 100.0 / mt.month_ops_total, 2)    AS pct_ops,
    ROUND(mg.total_sum * 100.0 / mt.month_sum_total, 2)    AS pct_sum
FROM monthly_gender mg
JOIN monthly_totals mt ON mg.month_key = mt.month_key
ORDER BY mg.month_key, mg.gender;



3. Возрастные группы

WITH aged AS (
    SELECT
        t.ID_client,
        t.Id_check,
        t.Sum_payment,
        t.date_new,
        CASE
            WHEN c.Age IS NULL                        THEN 'Unknown'
            WHEN c.Age BETWEEN 0  AND 19              THEN '0-19'
            WHEN c.Age BETWEEN 20 AND 29              THEN '20-29'
            WHEN c.Age BETWEEN 30 AND 39              THEN '30-39'
            WHEN c.Age BETWEEN 40 AND 49              THEN '40-49'
            WHEN c.Age BETWEEN 50 AND 59              THEN '50-59'
            WHEN c.Age BETWEEN 60 AND 69              THEN '60-69'
            ELSE '70+'
        END AS age_group,
        CONCAT('Q', QUARTER(t.date_new), '-', YEAR(t.date_new)) AS quarter_key
    FROM transactions_info t
    LEFT JOIN customer_info c ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01'
      AND t.date_new < '2016-06-01'
),

-- Итого за год по группам
year_totals AS (
    SELECT
        SUM(Sum_payment) AS grand_total_sum,
        COUNT(Id_check)  AS grand_total_ops
    FROM aged
),

-- По возрастным группам за весь период
by_age AS (
    SELECT
        age_group,
        COUNT(Id_check)          AS total_ops,
        ROUND(SUM(Sum_payment), 2) AS total_sum
    FROM aged
    GROUP BY age_group
),

-- Поквартально по возрастным группам
by_age_quarter AS (
    SELECT
        age_group,
        quarter_key,
        COUNT(Id_check)              AS ops_in_quarter,
        ROUND(SUM(Sum_payment), 2)   AS sum_in_quarter,
        ROUND(AVG(Sum_payment), 2)   AS avg_check_quarter
    FROM aged
    GROUP BY age_group, quarter_key
)

-- Итог за год + доли
SELECT
    ba.age_group,
    ba.total_ops,
    ba.total_sum,
    ROUND(ba.total_ops  * 100.0 / yt.grand_total_ops, 2)  AS pct_ops,
    ROUND(ba.total_sum  * 100.0 / yt.grand_total_sum, 2)  AS pct_sum,
    baq.quarter_key,
    baq.ops_in_quarter,
    baq.sum_in_quarter,
    baq.avg_check_quarter
FROM by_age ba
CROSS JOIN year_totals yt
JOIN by_age_quarter baq ON ba.age_group = baq.age_group
ORDER BY ba.age_group, baq.quarter_key;

