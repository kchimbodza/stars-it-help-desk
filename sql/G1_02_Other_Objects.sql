-- =============================================================
-- STARS - Script 02: Other objects
-- Sequences, indexes, views, synonyms and table comments
-- Run AFTER script 01 and BEFORE script 03 (inserts use the sequences)
-- =============================================================

-- ---------- 1. SEQUENCES (16) ----------
-- Drop old STARS sequences so numbering starts fresh
BEGIN
  FOR s IN (SELECT sequence_name FROM user_sequences
            WHERE sequence_name IN ('SEQ_DEPT','SEQ_TEAM','SEQ_VENDOR','SEQ_ASSET_TYPE','SEQ_CATEGORY',
                                    'SEQ_PRIORITY','SEQ_STATUS','SEQ_EMP','SEQ_TECH','SEQ_ASSET',
                                    'SEQ_ASSET_ASSIGN','SEQ_TICKET','SEQ_TICKET_ASSIGN',
                                    'SEQ_TICKET_UPDATE','SEQ_RESOLUTION','SEQ_AUDIT'))
  LOOP
    EXECUTE IMMEDIATE 'DROP SEQUENCE ' || s.sequence_name;
  END LOOP;
END;
/

-- Different start numbers make IDs easy to read (5001 = a ticket, 3001 = an asset)
CREATE SEQUENCE seq_dept          START WITH 10   INCREMENT BY 10 NOCACHE;
CREATE SEQUENCE seq_team          START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_vendor        START WITH 201  INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_asset_type    START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_category      START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_priority      START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_status        START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_emp           START WITH 1001 INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_tech          START WITH 501  INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_asset         START WITH 3001 INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_asset_assign  START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_ticket        START WITH 5001 INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_ticket_assign START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_ticket_update START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_resolution    START WITH 1    INCREMENT BY 1  NOCACHE;
CREATE SEQUENCE seq_audit         START WITH 1    INCREMENT BY 1  NOCACHE;

-- ---------- 2. INDEXES ----------
-- Foreign key columns (faster joins, no table locks on parent delete)
CREATE INDEX idx_emp_dept          ON employee (dept_id);
CREATE INDEX idx_emp_name          ON employee (last_name, first_name);   -- composite index
CREATE INDEX idx_tech_team         ON technician (team_id);
CREATE INDEX idx_category_team     ON category (team_id);
CREATE INDEX idx_asset_type        ON asset (asset_type_id);
CREATE INDEX idx_asset_vendor      ON asset (vendor_id);
CREATE INDEX idx_asset_status      ON asset (asset_status);
CREATE INDEX idx_aa_asset          ON asset_assignment (asset_id);
CREATE INDEX idx_aa_emp            ON asset_assignment (emp_id);
CREATE INDEX idx_ticket_requester  ON ticket (requester_emp_id);
CREATE INDEX idx_ticket_asset      ON ticket (asset_id);
CREATE INDEX idx_ticket_status     ON ticket (status_id);
CREATE INDEX idx_ticket_cat_pri    ON ticket (category_id, priority_id);  -- composite index
CREATE INDEX idx_ticket_original   ON ticket (original_ticket_id);
CREATE INDEX idx_ta_ticket         ON ticket_assignment (ticket_id);
CREATE INDEX idx_ta_tech           ON ticket_assignment (tech_id);
CREATE INDEX idx_tu_ticket         ON ticket_update (ticket_id);
CREATE INDEX idx_res_tech          ON resolution (tech_id);

-- Function-based index: case-insensitive vendor search
CREATE INDEX idx_vendor_upper ON vendor (UPPER(vendor_name));

-- Business rule 3: only ONE current technician per ticket (row with no unassigned_at)
CREATE UNIQUE INDEX ux_ticket_current_tech
  ON ticket_assignment (CASE WHEN unassigned_at IS NULL THEN ticket_id END);

-- Business rule 19: an asset is held by only ONE employee at a time
CREATE UNIQUE INDEX ux_asset_current_holder
  ON asset_assignment (CASE WHEN returned_date IS NULL THEN asset_id END);

-- ---------- 3. VIEWS (2 simple + 5 complex) ----------

-- V1 (simple): active staff only. WITH CHECK OPTION stops changes that hide a row.
CREATE OR REPLACE VIEW vw_active_employees AS
SELECT emp_id, first_name, last_name, email, job_title, dept_id, is_active
FROM   employee
WHERE  is_active = 'Y'
WITH CHECK OPTION;

-- V2 (simple): assets ready to hand out. Read only.
CREATE OR REPLACE VIEW vw_available_assets AS
SELECT asset_id, asset_tag, model, asset_status, warranty_end_date
FROM   asset
WHERE  asset_status = 'In Stock'
WITH READ ONLY;

-- V3 (complex): one row per ticket with names, current technician and SLA status
CREATE OR REPLACE VIEW vw_ticket_details AS
SELECT t.ticket_id,
       t.title,
       c.category_name,
       p.priority_name,
       s.status_name,
       e.first_name || ' ' || e.last_name   AS requester,
       d.dept_name,
       a.asset_tag,
       te.first_name || ' ' || te.last_name AS technician,
       t.original_ticket_id,
       t.created_at,
       t.due_at,
       r.resolved_at,
       CASE
         WHEN r.resolved_at IS NOT NULL AND r.resolved_at <= t.due_at THEN 'Met'
         WHEN r.resolved_at IS NOT NULL THEN 'Breached'
         WHEN s.is_closed_state = 'Y' THEN 'N/A'
         WHEN CAST(t.due_at AS DATE) < SYSDATE THEN 'Overdue'
         WHEN (CAST(t.due_at AS DATE) - SYSDATE) * 24 < p.resolution_hours * 0.25 THEN 'At Risk'
         ELSE 'On Track'
       END AS sla_status
FROM ticket t
JOIN category c       ON c.category_id = t.category_id
JOIN priority p       ON p.priority_id = t.priority_id
JOIN ticket_status s  ON s.status_id   = t.status_id
JOIN employee e       ON e.emp_id      = t.requester_emp_id
JOIN department d     ON d.dept_id     = e.dept_id
LEFT JOIN asset a     ON a.asset_id    = t.asset_id
LEFT JOIN ticket_assignment ta ON ta.ticket_id = t.ticket_id AND ta.unassigned_at IS NULL
LEFT JOIN technician tc ON tc.tech_id = ta.tech_id
LEFT JOIN employee te   ON te.emp_id  = tc.emp_id
LEFT JOIN resolution r  ON r.ticket_id = t.ticket_id;

-- V4 (complex): technician workload against their limit
CREATE OR REPLACE VIEW vw_technician_workload AS
SELECT x.*,
       ROUND(x.open_tickets / x.max_open_tickets * 100) AS load_pct
FROM (
  SELECT tc.tech_id,
         e.first_name || ' ' || e.last_name AS technician,
         st.team_name,
         tc.tech_level,
         tc.is_available,
         tc.max_open_tickets,
         (SELECT COUNT(*)
          FROM   ticket_assignment ta
          JOIN   ticket t         ON t.ticket_id = ta.ticket_id
          JOIN   ticket_status s  ON s.status_id = t.status_id
          WHERE  ta.tech_id = tc.tech_id
          AND    ta.unassigned_at IS NULL
          AND    s.status_name IN ('Open','In Progress')) AS open_tickets,
         (SELECT COUNT(*) FROM resolution r WHERE r.tech_id = tc.tech_id) AS resolved_tickets
  FROM technician tc
  JOIN employee e      ON e.emp_id   = tc.emp_id
  JOIN support_team st ON st.team_id = tc.team_id
) x;

-- V5 (complex): SLA compliance by priority (group functions)
CREATE OR REPLACE VIEW vw_sla_compliance AS
SELECT p.priority_name,
       p.resolution_hours AS target_hours,
       COUNT(r.resolution_id) AS resolved_tickets,
       SUM(CASE WHEN r.resolved_at <= t.due_at THEN 1 ELSE 0 END) AS met_sla,
       ROUND(100 * SUM(CASE WHEN r.resolved_at <= t.due_at THEN 1 ELSE 0 END)
                 / NULLIF(COUNT(r.resolution_id), 0), 1) AS sla_met_pct,
       ROUND(AVG((CAST(r.resolved_at AS DATE) - CAST(t.created_at AS DATE)) * 24), 1) AS avg_hours_to_resolve
FROM priority p
LEFT JOIN ticket t     ON t.priority_id = p.priority_id
LEFT JOIN resolution r ON r.ticket_id   = t.ticket_id
GROUP BY p.priority_id, p.priority_name, p.resolution_hours;

-- V6 (complex): full asset history (who had it, and how many tickets it caused)
CREATE OR REPLACE VIEW vw_asset_history AS
SELECT a.asset_id,
       a.asset_tag,
       ty.type_name,
       v.vendor_name,
       a.model,
       a.asset_status,
       e.first_name || ' ' || e.last_name AS holder,
       aa.assigned_date,
       aa.returned_date,
       (SELECT COUNT(*) FROM ticket t WHERE t.asset_id = a.asset_id) AS ticket_count
FROM asset a
JOIN asset_type ty ON ty.asset_type_id = a.asset_type_id
JOIN vendor v      ON v.vendor_id      = a.vendor_id
LEFT JOIN asset_assignment aa ON aa.asset_id = a.asset_id
LEFT JOIN employee e          ON e.emp_id    = aa.emp_id;

-- V7 (complex): recurring problems (same root cause seen more than once)
CREATE OR REPLACE VIEW vw_recurring_issues AS
SELECT c.category_name,
       r.root_cause,
       COUNT(*)          AS times_seen,
       MAX(r.resolved_at) AS last_seen
FROM resolution r
JOIN ticket t   ON t.ticket_id   = r.ticket_id
JOIN category c ON c.category_id = t.category_id
WHERE r.root_cause IS NOT NULL
GROUP BY c.category_name, r.root_cause
HAVING COUNT(*) > 1;

-- ---------- 4. SYNONYMS (short names for common objects) ----------
-- Private synonyms. Public synonyms need DBA rights, so they are not used.
CREATE OR REPLACE SYNONYM tickets   FOR ticket;
CREATE OR REPLACE SYNONYM techs     FOR technician;
CREATE OR REPLACE SYNONYM ticket_list FOR vw_ticket_details;
CREATE OR REPLACE SYNONYM workload  FOR vw_technician_workload;

-- ---------- 5. ADDITIONAL OBJECTS: table comments (data dictionary) ----------
COMMENT ON TABLE department        IS 'Business units such as Finance or HR';
COMMENT ON TABLE employee          IS 'Every staff member. Raises tickets and holds assets';
COMMENT ON TABLE support_team      IS 'IT support groups, tier 1 to 3';
COMMENT ON TABLE technician        IS 'IT staff who work tickets. Subtype of EMPLOYEE';
COMMENT ON TABLE vendor            IS 'Companies that sell or repair assets';
COMMENT ON TABLE asset_type        IS 'Lookup: laptop, monitor, printer and so on';
COMMENT ON TABLE asset             IS 'Each physical IT item the company owns';
COMMENT ON TABLE asset_assignment  IS 'History of who held which asset';
COMMENT ON TABLE category          IS 'Lookup: ticket categories, each routed to a team';
COMMENT ON TABLE priority          IS 'Lookup: priority levels and SLA hour targets';
COMMENT ON TABLE ticket_status     IS 'Lookup: allowed statuses in workflow order';
COMMENT ON TABLE ticket            IS 'A support request. Centre of the system';
COMMENT ON TABLE ticket_assignment IS 'History of which technician worked a ticket';
COMMENT ON TABLE ticket_update     IS 'Log of status, priority and category changes and notes';
COMMENT ON TABLE resolution        IS 'How a ticket was fixed and its root cause';
COMMENT ON TABLE audit_log         IS 'Audit trail written by triggers';
COMMENT ON COLUMN ticket.due_at    IS 'SLA deadline = created_at + PRIORITY.resolution_hours';

-- ---------- 6. ACCESS CONTROL (optional) ----------
-- Only run this part if your account has CREATE ROLE rights (not on FreeSQL).
-- CREATE ROLE stars_employee;
-- CREATE ROLE stars_technician;
-- CREATE ROLE stars_manager;
-- GRANT SELECT, INSERT ON ticket TO stars_employee;
-- GRANT SELECT, INSERT, UPDATE ON ticket TO stars_technician;
-- GRANT SELECT, INSERT, UPDATE ON ticket_update TO stars_technician;
-- GRANT SELECT, INSERT, UPDATE ON ticket_assignment TO stars_manager;
-- GRANT stars_technician TO stars_manager;

-- Quick check
SELECT object_type, COUNT(*) AS total
FROM   user_objects
WHERE  object_type IN ('SEQUENCE','INDEX','VIEW','SYNONYM')
GROUP BY object_type
ORDER BY object_type;
