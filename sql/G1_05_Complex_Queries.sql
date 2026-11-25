-- =============================================================
-- STARS - Script 05: Complex queries
-- Joins, single-row and group functions, subqueries, set operators,
-- analytic functions, ROLLUP and WITH. Run after script 04.
-- Take one screenshot per query (markers below).
-- =============================================================

-- [SCREENSHOT Q01] INNER JOIN (6 tables): every ticket with its names, not IDs
SELECT t.ticket_id,
       t.title,
       c.category_name,
       p.priority_name,
       s.status_name,
       e.first_name || ' ' || e.last_name AS requester,
       d.dept_name
FROM   ticket t
JOIN   category c      ON c.category_id = t.category_id
JOIN   priority p      ON p.priority_id = t.priority_id
JOIN   ticket_status s ON s.status_id   = t.status_id
JOIN   employee e      ON e.emp_id      = t.requester_emp_id
JOIN   department d    ON d.dept_id     = e.dept_id
ORDER BY t.ticket_id;

-- [SCREENSHOT Q02] LEFT OUTER JOIN: every non-IT employee and how many tickets they raised (zero included)
SELECT e.emp_id,
       e.first_name || ' ' || e.last_name AS employee,
       e.is_active,
       COUNT(t.ticket_id) AS tickets_raised
FROM   employee e
LEFT JOIN ticket t ON t.requester_emp_id = e.emp_id
WHERE  e.emp_id NOT IN (SELECT emp_id FROM technician)
GROUP BY e.emp_id, e.first_name, e.last_name, e.is_active
ORDER BY tickets_raised DESC, employee;

-- [SCREENSHOT Q03] SELF JOIN: reopened tickets next to their original ticket (rule 13)
SELECT r.ticket_id AS reopened_ticket,
       r.title     AS reopened_title,
       o.ticket_id AS original_ticket,
       o.title     AS original_title,
       ROUND(CAST(r.created_at AS DATE) - CAST(o.closed_at AS DATE), 1) AS days_after_close
FROM   ticket r
JOIN   ticket o ON o.ticket_id = r.original_ticket_id;

-- [SCREENSHOT Q04] GROUP BY + HAVING: categories with 2 or more tickets
SELECT c.category_name,
       COUNT(*) AS total_tickets,
       SUM(CASE WHEN s.is_closed_state = 'N' THEN 1 ELSE 0 END) AS not_closed
FROM   ticket t
JOIN   category c      ON c.category_id = t.category_id
JOIN   ticket_status s ON s.status_id   = t.status_id
GROUP BY c.category_name
HAVING COUNT(*) >= 2
ORDER BY total_tickets DESC;

-- [SCREENSHOT Q05] Group functions per technician: resolved, SLA met, average/min/max hours
SELECT e.first_name || ' ' || e.last_name AS technician,
       COUNT(*) AS resolved,
       SUM(CASE WHEN r.resolved_at <= t.due_at THEN 1 ELSE 0 END) AS met_sla,
       ROUND(AVG(fn_hours_to_resolve(t.ticket_id)), 1) AS avg_hours,
       MIN(fn_hours_to_resolve(t.ticket_id)) AS fastest_hours,
       MAX(fn_hours_to_resolve(t.ticket_id)) AS slowest_hours
FROM   resolution r
JOIN   ticket t      ON t.ticket_id = r.ticket_id
JOIN   technician tc ON tc.tech_id  = r.tech_id
JOIN   employee e    ON e.emp_id    = tc.emp_id
GROUP BY e.first_name, e.last_name
ORDER BY resolved DESC, technician;

-- [SCREENSHOT Q06] Nested subquery: tickets that took longer than the average fix time
SELECT t.ticket_id,
       t.title,
       fn_hours_to_resolve(t.ticket_id) AS hours_to_resolve
FROM   ticket t
JOIN   resolution r ON r.ticket_id = t.ticket_id
WHERE  fn_hours_to_resolve(t.ticket_id) >
       (SELECT AVG(fn_hours_to_resolve(ticket_id)) FROM resolution)
ORDER BY hours_to_resolve DESC;

-- [SCREENSHOT Q07] Correlated subquery: assets that cost more than the average for their type
SELECT a.asset_tag,
       ty.type_name,
       a.model,
       a.purchase_cost
FROM   asset a
JOIN   asset_type ty ON ty.asset_type_id = a.asset_type_id
WHERE  a.purchase_cost > (SELECT AVG(a2.purchase_cost)
                          FROM   asset a2
                          WHERE  a2.asset_type_id = a.asset_type_id)
ORDER BY ty.type_name;

-- [SCREENSHOT Q08] EXISTS: employees holding an asset whose warranty has ended
SELECT e.emp_id,
       e.first_name || ' ' || e.last_name AS employee
FROM   employee e
WHERE  EXISTS (SELECT 1
               FROM   asset_assignment aa
               JOIN   asset a ON a.asset_id = aa.asset_id
               WHERE  aa.emp_id = e.emp_id
               AND    aa.returned_date IS NULL
               AND    a.warranty_end_date < SYSDATE)
ORDER BY e.emp_id;

-- [SCREENSHOT Q09] NOT EXISTS: vendors we buy from that have no assets on record
SELECT v.vendor_id, v.vendor_name
FROM   vendor v
WHERE  NOT EXISTS (SELECT 1 FROM asset a WHERE a.vendor_id = v.vendor_id);

-- [SCREENSHOT Q10] Single-row functions: asset age and warranty report
SELECT UPPER(a.asset_tag)                                   AS tag,
       INITCAP(ty.type_name)                                AS asset_type,
       SUBSTR(a.serial_no, 1, 6) || '...'                   AS serial_short,
       TO_CHAR(a.purchase_date, 'DD-Mon-YYYY')              AS bought,
       TO_CHAR(a.purchase_cost, '$9,990.00')                AS cost,
       ROUND(MONTHS_BETWEEN(SYSDATE, a.purchase_date))      AS age_months,
       TO_CHAR(ADD_MONTHS(a.purchase_date, ty.expected_life_months), 'YYYY-MM') AS replace_by,
       NVL(TO_CHAR(a.warranty_end_date, 'YYYY-MM-DD'), 'None') AS warranty_end,
       pkg_asset.warranty_days_left(a.asset_id)             AS warranty_days_left,
       DECODE(a.asset_status, 'Retired', 'Yes', 'No')       AS is_retired
FROM   asset a
JOIN   asset_type ty ON ty.asset_type_id = a.asset_type_id
ORDER BY age_months DESC;

-- [SCREENSHOT Q11] Group functions by asset type: count, total, average, cheapest, dearest
SELECT ty.type_name,
       COUNT(a.asset_id)            AS assets,
       SUM(a.purchase_cost)         AS total_cost,
       ROUND(AVG(a.purchase_cost), 2) AS avg_cost,
       MIN(a.purchase_cost)         AS min_cost,
       MAX(a.purchase_cost)         AS max_cost
FROM   asset_type ty
LEFT JOIN asset a ON a.asset_type_id = ty.asset_type_id
GROUP BY ty.type_name
ORDER BY total_cost DESC NULLS LAST;

-- [SCREENSHOT Q12] Which asset types fail most (mission objective)
SELECT ty.type_name,
       COUNT(t.ticket_id)         AS tickets,
       COUNT(DISTINCT a.asset_id) AS assets_with_tickets
FROM   ticket t
JOIN   asset a       ON a.asset_id       = t.asset_id
JOIN   asset_type ty ON ty.asset_type_id = a.asset_type_id
GROUP BY ty.type_name
ORDER BY tickets DESC;

-- [SCREENSHOT Q13] Top 3 vendors by number of tickets (FETCH FIRST)
SELECT v.vendor_name,
       COUNT(*) AS tickets
FROM   ticket t
JOIN   asset a  ON a.asset_id  = t.asset_id
JOIN   vendor v ON v.vendor_id = a.vendor_id
GROUP BY v.vendor_name
ORDER BY tickets DESC, v.vendor_name
FETCH FIRST 3 ROWS ONLY;

-- [SCREENSHOT Q14] Analytic function: rank technicians by tickets resolved
SELECT technician,
       resolved,
       RANK()       OVER (ORDER BY resolved DESC) AS rank_no,
       DENSE_RANK() OVER (ORDER BY resolved DESC) AS dense_rank_no
FROM (
  SELECT e.first_name || ' ' || e.last_name AS technician,
         COUNT(*) AS resolved
  FROM   resolution r
  JOIN   technician tc ON tc.tech_id = r.tech_id
  JOIN   employee e    ON e.emp_id   = tc.emp_id
  GROUP BY e.first_name, e.last_name
);

-- [SCREENSHOT Q15] Set operators: UNION (contact list) and MINUS (departments with no tickets)
SELECT e.first_name || ' ' || e.last_name AS contact_name, e.email AS email, 'Technician' AS contact_type
FROM   employee e
WHERE  e.emp_id IN (SELECT emp_id FROM technician)
UNION
SELECT v.contact_name, v.contact_email, 'Vendor'
FROM   vendor v
ORDER BY contact_type, contact_name;

SELECT dept_name FROM department
MINUS
SELECT d.dept_name
FROM   department d
JOIN   employee e ON e.dept_id = d.dept_id
JOIN   ticket t   ON t.requester_emp_id = e.emp_id;

-- [SCREENSHOT Q16] ROLLUP: tickets by department and status, with subtotals
SELECT CASE WHEN GROUPING(d.dept_name) = 1 THEN 'ALL DEPARTMENTS' ELSE d.dept_name END AS department,
       CASE WHEN GROUPING(s.status_name) = 1 THEN 'All statuses' ELSE s.status_name END AS status,
       COUNT(*) AS tickets
FROM   ticket t
JOIN   ticket_status s ON s.status_id = t.status_id
JOIN   employee e      ON e.emp_id    = t.requester_emp_id
JOIN   department d    ON d.dept_id   = e.dept_id
GROUP BY ROLLUP (d.dept_name, s.status_name)
ORDER BY GROUPING(d.dept_name), d.dept_name, GROUPING(s.status_name), s.status_name;

-- [SCREENSHOT Q17] WITH clause + inline view: each technician against their team average
WITH team_load AS (
  SELECT team_name, AVG(open_tickets) AS avg_open
  FROM   vw_technician_workload
  GROUP BY team_name
)
SELECT w.technician,
       w.team_name,
       w.open_tickets,
       ROUND(tl.avg_open, 2) AS team_avg,
       CASE WHEN w.open_tickets > tl.avg_open THEN 'Above team average' ELSE 'At or below' END AS compared
FROM   vw_technician_workload w
JOIN   team_load tl ON tl.team_name = w.team_name
ORDER BY w.team_name, w.open_tickets DESC;

-- [SCREENSHOT Q18] SLA status of every ticket using our function (inline view + GROUP BY)
SELECT sla_status, COUNT(*) AS tickets
FROM   (SELECT fn_sla_status(ticket_id) AS sla_status FROM ticket)
GROUP BY sla_status
ORDER BY tickets DESC;
