-- =============================================================
-- STARS - Script 06: Demo and test script (for report screenshots)
-- Run AFTER scripts 01-05, top to bottom, in ONE session.
-- Lines marked "Expected: ORA-..." are meant to fail. The error IS the proof.
-- =============================================================
SET SERVEROUTPUT ON;
SET DEFINE OFF;

-- -------------------------------------------------------------
-- PART A: Objects and data
-- -------------------------------------------------------------

-- [SCREENSHOT 01] Every STARS object and its status
SELECT object_type, COUNT(*) AS total,
       SUM(CASE WHEN status = 'VALID' THEN 1 ELSE 0 END) AS valid
FROM   user_objects
WHERE  object_type IN ('TABLE','SEQUENCE','INDEX','VIEW','SYNONYM','FUNCTION',
                       'PROCEDURE','TRIGGER','PACKAGE','PACKAGE BODY')
GROUP BY object_type
ORDER BY object_type;

-- [SCREENSHOT 02] Sequences and their next numbers
SELECT sequence_name, min_value, increment_by, last_number
FROM   user_sequences
WHERE  sequence_name LIKE 'SEQ%'
ORDER BY sequence_name;

-- [SCREENSHOT 03] Views: ticket details and technician workload
SELECT ticket_id, title, priority_name, status_name, technician, sla_status
FROM   vw_ticket_details
ORDER BY ticket_id;

SELECT technician, team_name, open_tickets, max_open_tickets, load_pct, resolved_tickets
FROM   vw_technician_workload
ORDER BY load_pct DESC, technician;

-- [SCREENSHOT 04] Views: SLA compliance, asset history, recurring issues
SELECT * FROM vw_sla_compliance ORDER BY target_hours;
SELECT asset_tag, model, holder, assigned_date, returned_date, ticket_count
FROM   vw_asset_history WHERE asset_tag = 'STR-LT-0002';
SELECT * FROM vw_recurring_issues;

-- [SCREENSHOT 05] Simple views: WITH CHECK OPTION and WITH READ ONLY at work
SELECT emp_id, first_name, last_name, is_active FROM vw_active_employees WHERE ROWNUM <= 5;
UPDATE vw_active_employees SET is_active = 'N' WHERE emp_id = 1008;
-- Expected: ORA-01402 view WITH CHECK OPTION where-clause violation
DELETE FROM vw_available_assets;
-- Expected: ORA-42399 cannot perform a DML operation on a read-only view

-- [SCREENSHOT 06] Synonyms
SELECT COUNT(*) AS total_tickets FROM tickets;
SELECT technician, open_tickets FROM workload WHERE open_tickets > 0;
SELECT ticket_id, title, sla_status FROM ticket_list WHERE sla_status IN ('Overdue','At Risk');

-- -------------------------------------------------------------
-- PART B: Functions
-- -------------------------------------------------------------

-- [SCREENSHOT 07] fn_sla_status, fn_tech_open_tickets, fn_hours_to_resolve
SELECT ticket_id, title, fn_sla_status(ticket_id) AS sla_status
FROM   ticket ORDER BY ticket_id;

SELECT tech_id, fn_tech_open_tickets(tech_id) AS open_tickets
FROM   technician ORDER BY tech_id;

SELECT ticket_id, fn_hours_to_resolve(ticket_id) AS hours_to_resolve
FROM   resolution ORDER BY ticket_id;

-- -------------------------------------------------------------
-- PART C: Triggers
-- -------------------------------------------------------------

-- [SCREENSHOT 08] T1 trg_ticket_bi: we send status 4 (Closed) and no due date.
-- The trigger forces Open, picks the ticket number and works out the SLA deadline.
INSERT INTO ticket (requester_emp_id, category_id, priority_id, status_id, title, description, channel)
VALUES (1002, 2, 3, 4, 'Teams keeps signing me out', 'Teams asks me to sign in again every hour.', 'Portal');
COMMIT;
SELECT ticket_id, status_id, priority_id,
       TO_CHAR(created_at, 'YYYY-MM-DD HH24:MI') AS created_at,
       TO_CHAR(due_at,     'YYYY-MM-DD HH24:MI') AS due_at
FROM   ticket WHERE title = 'Teams keeps signing me out';
-- This new ticket is 5016. It is used in the steps below.

-- [SCREENSHOT 09] T1: no new ticket on a retired asset (rule 20)
INSERT INTO ticket (requester_emp_id, asset_id, category_id, priority_id, title, description, channel)
VALUES (1003, 3012, 1, 3, 'Old laptop is slow', 'Test ticket on a retired laptop.', 'Portal');
-- Expected: ORA-20004 Asset 3012 is retired

-- [SCREENSHOT 10] T2 trg_ticket_bu: status cannot skip a step (rule 8)
UPDATE ticket SET status_id = 4 WHERE ticket_id = 5016;      -- Open -> Closed
-- Expected: ORA-20002

-- [SCREENSHOT 11] T2: cannot resolve without a resolution record (rule 9)
UPDATE ticket SET status_id = 2 WHERE ticket_id = 5016;      -- Open -> In Progress (allowed)
UPDATE ticket SET status_id = 3 WHERE ticket_id = 5016;      -- In Progress -> Resolved
-- Expected: ORA-20003
ROLLBACK;

-- [SCREENSHOT 12] T2: a new priority moves the SLA deadline (rule 4)
SELECT ticket_id, priority_id, TO_CHAR(due_at, 'YYYY-MM-DD HH24:MI') AS due_before FROM ticket WHERE ticket_id = 5016;
UPDATE ticket SET priority_id = 2 WHERE ticket_id = 5016;    -- Medium (24h) -> High (8h)
SELECT ticket_id, priority_id, TO_CHAR(due_at, 'YYYY-MM-DD HH24:MI') AS due_after  FROM ticket WHERE ticket_id = 5016;
ROLLBACK;

-- [SCREENSHOT 13] T3 trg_asset_assignment_biu: asset status follows the hand-out
SELECT asset_id, asset_tag, asset_status FROM asset WHERE asset_id = 3010;      -- In Stock
INSERT INTO asset_assignment (assignment_id, asset_id, emp_id, assigned_date, condition_notes)
VALUES (seq_asset_assign.NEXTVAL, 3010, 1002, SYSDATE, 'Keyboard for HR desk');
SELECT asset_id, asset_tag, asset_status FROM asset WHERE asset_id = 3010;      -- now Assigned

-- [SCREENSHOT 14] T3: a retired asset cannot be assigned (rule 20)
INSERT INTO asset_assignment (assignment_id, asset_id, emp_id, assigned_date, condition_notes)
VALUES (seq_asset_assign.NEXTVAL, 3012, 1002, SYSDATE, 'Test');
-- Expected: ORA-20005
ROLLBACK;

-- [SCREENSHOT 15] T4 trg_employee_bd: cannot delete an employee with open tickets or assets (rule 14)
DELETE FROM employee WHERE emp_id = 1001;
-- Expected: ORA-20008 ... Set is_active = 'N' instead of deleting

-- -------------------------------------------------------------
-- PART D: Procedures
-- -------------------------------------------------------------

-- [SCREENSHOT 16] sp_assign_ticket: assign 5016 to Ravi Patel, then try Julia Novak (on leave)
BEGIN
  sp_assign_ticket(5016, 503, 'Teams sign-in problem');
END;
/
BEGIN
  sp_assign_ticket(5016, 510, 'Test');
END;
/
-- Expected: ORA-20012 Technician 510 is not available

-- [SCREENSHOT 17] sp_change_status: 5016 moves to In Progress and the change is logged
BEGIN
  sp_change_status(5016, 'In Progress', 503, 'Clearing saved sign-in data.');
END;
/
SELECT update_id, update_type, old_value, new_value, update_text
FROM   ticket_update WHERE ticket_id = 5016 ORDER BY update_id;

-- -------------------------------------------------------------
-- PART E: Cursors and exceptions (business rules)
-- -------------------------------------------------------------

-- [SCREENSHOT 18] Cursor demo 1 - workload rule: warn when a technician is at 80% of their limit.
-- Explicit cursor (OPEN / FETCH / CLOSE), %ROWTYPE and a user-defined exception.
-- We lower Chloe Martin's limit to 1 for the demo, then undo it.
UPDATE technician SET max_open_tickets = 1 WHERE tech_id = 504;

DECLARE
  CURSOR c_tech IS
    SELECT tc.tech_id,
           e.first_name || ' ' || e.last_name AS tech_name,
           tc.max_open_tickets,
           tc.is_available
    FROM   technician tc
    JOIN   employee e ON e.emp_id = tc.emp_id
    ORDER BY tc.tech_id;
  r_tech       c_tech%ROWTYPE;
  v_open       NUMBER;
  e_near_limit EXCEPTION;
BEGIN
  OPEN c_tech;
  LOOP
    FETCH c_tech INTO r_tech;
    EXIT WHEN c_tech%NOTFOUND;
    v_open := fn_tech_open_tickets(r_tech.tech_id);
    BEGIN
      IF r_tech.is_available = 'Y' AND v_open >= r_tech.max_open_tickets * 0.8 THEN
        RAISE e_near_limit;
      END IF;
      DBMS_OUTPUT.PUT_LINE(RPAD(r_tech.tech_name, 18) || v_open || ' of ' || r_tech.max_open_tickets || '  OK');
    EXCEPTION
      WHEN e_near_limit THEN
        DBMS_OUTPUT.PUT_LINE(RPAD(r_tech.tech_name, 18) || v_open || ' of ' || r_tech.max_open_tickets ||
                             '  NEAR LIMIT - do not assign more');
    END;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Checked ' || c_tech%ROWCOUNT || ' technicians.');
  CLOSE c_tech;
END;
/
ROLLBACK;   -- put Chloe's limit back to 15

-- [SCREENSHOT 19] Cursor demo 2 - asset life cycle rule: flag assets past (or near) their expected life.
-- Cursor with a parameter, nested cursor FOR loops, ADD_MONTHS.
DECLARE
  CURSOR c_assets (cp_type asset_type.type_name%TYPE) IS
    SELECT a.asset_tag,
           a.model,
           ADD_MONTHS(a.purchase_date, ty.expected_life_months) AS replace_by
    FROM   asset a
    JOIN   asset_type ty ON ty.asset_type_id = a.asset_type_id
    WHERE  ty.type_name = cp_type
    AND    a.asset_status <> 'Retired'
    ORDER BY replace_by;
  v_flagged PLS_INTEGER := 0;
BEGIN
  FOR t IN (SELECT type_name FROM asset_type ORDER BY type_name) LOOP
    FOR a IN c_assets(t.type_name) LOOP
      IF a.replace_by < SYSDATE THEN
        v_flagged := v_flagged + 1;
        DBMS_OUTPUT.PUT_LINE(RPAD(t.type_name, 11) || RPAD(a.asset_tag, 13) || RPAD(a.model, 24) ||
                             'REPLACE NOW (life ended ' || TO_CHAR(a.replace_by, 'YYYY-MM') || ')');
      ELSIF a.replace_by < ADD_MONTHS(SYSDATE, 12) THEN
        v_flagged := v_flagged + 1;
        DBMS_OUTPUT.PUT_LINE(RPAD(t.type_name, 11) || RPAD(a.asset_tag, 13) || RPAD(a.model, 24) ||
                             'Plan to replace by ' || TO_CHAR(a.replace_by, 'YYYY-MM'));
      END IF;
    END LOOP;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(v_flagged || ' asset(s) need a replacement plan.');
END;
/

-- [SCREENSHOT 20] Exception demo: predefined errors, a named trigger error and OTHERS
DECLARE
  v_emp     employee%ROWTYPE;
  v_tech_id technician.tech_id%TYPE;
  e_no_resolution EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_no_resolution, -20003);   -- give the trigger error a name
BEGIN
  -- 1. NO_DATA_FOUND
  BEGIN
    SELECT * INTO v_emp FROM employee WHERE emp_id = 9999;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('1. NO_DATA_FOUND: employee 9999 does not exist.');
  END;

  -- 2. TOO_MANY_ROWS
  BEGIN
    SELECT tech_id INTO v_tech_id FROM technician WHERE team_id = 1;
  EXCEPTION
    WHEN TOO_MANY_ROWS THEN
      DBMS_OUTPUT.PUT_LINE('2. TOO_MANY_ROWS: the Service Desk has more than one technician.');
  END;

  -- 3. DUP_VAL_ON_INDEX (rule 7: asset tag must be unique)
  BEGIN
    INSERT INTO asset VALUES (seq_asset.NEXTVAL, 1, 201, 'STR-LT-0001', 'TEST-SERIAL-1', 'Test laptop',
                              SYSDATE, 100, NULL, 'In Stock');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      DBMS_OUTPUT.PUT_LINE('3. DUP_VAL_ON_INDEX: asset tag STR-LT-0001 is already used.');
  END;

  -- 4. Error from trigger T2, caught by name (rule 9). 5016 is In Progress with no resolution.
  BEGIN
    UPDATE ticket SET status_id = 3 WHERE ticket_id = 5016;
  EXCEPTION
    WHEN e_no_resolution THEN
      DBMS_OUTPUT.PUT_LINE('4. Named trigger error: ' || SQLERRM);
  END;

  -- 5. CHECK constraint broken, caught by OTHERS
  BEGIN
    UPDATE technician SET max_open_tickets = 0 WHERE tech_id = 502;
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('5. OTHERS: ' || SQLCODE || ' ' || SUBSTR(SQLERRM, 1, 70));
  END;
END;
/

-- -------------------------------------------------------------
-- PART F: Packages
-- -------------------------------------------------------------

-- [SCREENSHOT 21] pkg_ticket: one ticket through the whole life cycle, then reopened
DECLARE
  v_id     ticket.ticket_id%TYPE;
  v_reopen ticket.ticket_id%TYPE;
BEGIN
  v_id := pkg_ticket.create_ticket(1005, 'Network', 'High', 'Wi-Fi drops in warehouse',
                                   'Handheld scanners lose Wi-Fi in the north warehouse.', 'Phone');
  sp_assign_ticket(v_id, 506, 'Wi-Fi coverage problem');
  pkg_ticket.change_priority(v_id, 'Critical', 501, 'Warehouse shipping has stopped.');
  sp_change_status(v_id, 'In Progress', 506, 'Checking the access points.');
  pkg_ticket.resolve_ticket(v_id, 506, 'Fixed', 'Access point failure',
                            'Replaced the failed access point in the north warehouse.');
  pkg_ticket.close_ticket(v_id, 501);
  v_reopen := pkg_ticket.reopen_ticket(v_id, 'Wi-Fi dropped again at the loading dock.');
END;
/
SELECT ticket_id, title, priority_name, status_name, original_ticket_id, sla_status
FROM   vw_ticket_details WHERE ticket_id >= 5016 ORDER BY ticket_id;

SELECT u.ticket_id, u.update_type, u.old_value, u.new_value, u.update_text
FROM   ticket_update u WHERE u.ticket_id > 5016 ORDER BY u.update_id;

-- [SCREENSHOT 22] pkg_ticket: package exceptions
DECLARE
  v_id ticket.ticket_id%TYPE;
BEGIN
  BEGIN
    v_id := pkg_ticket.create_ticket(1010, 'Software', 'Low', 'Test', 'Inactive employee test');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM);
  END;
  BEGIN
    v_id := pkg_ticket.create_ticket(1002, 'Printing', 'Low', 'Test', 'Bad category test');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM);
  END;
  BEGIN
    pkg_ticket.resolve_ticket(5014, 508, 'Fixed', NULL, 'Test');   -- 5014 is still Open
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM);
  END;
  BEGIN
    v_id := pkg_ticket.reopen_ticket(5013, 'Test');                 -- 5013 is not finished
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM);
  END;
END;
/

-- [SCREENSHOT 23] pkg_asset: assign, history, return, and blocked actions
BEGIN
  pkg_asset.assign_asset(3010, 1002, 'Keyboard for HR desk');
  pkg_asset.print_history('STR-LT-0002');
  pkg_asset.return_asset(3010, 'Returned, works fine');

  BEGIN pkg_asset.assign_asset(3012, 1002);          -- retired
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  BEGIN pkg_asset.assign_asset(3010, 1010);          -- inactive employee
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;

  BEGIN pkg_asset.retire_asset(3001);                -- still assigned, open ticket
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
END;
/
SELECT asset_tag, model, warranty_end_date, pkg_asset.warranty_days_left(asset_id) AS days_left
FROM   asset ORDER BY days_left NULLS LAST;

-- [SCREENSHOT 24] pkg_report: SLA, workload, overdue and recurring issue reports
BEGIN
  pkg_report.sla_report;
  pkg_report.workload_report;
  pkg_report.overdue_tickets;
  pkg_report.recurring_issues(2);
  DBMS_OUTPUT.PUT_LINE('Tickets from Finance: ' || pkg_report.dept_ticket_count('Finance'));
END;
/

-- [SCREENSHOT 25] T5 and T6: the audit log filled in behind the scenes
SELECT audit_id, table_name, action, record_id, changed_by,
       TO_CHAR(changed_at, 'YYYY-MM-DD HH24:MI:SS') AS changed_at, details
FROM   audit_log
ORDER BY audit_id;
